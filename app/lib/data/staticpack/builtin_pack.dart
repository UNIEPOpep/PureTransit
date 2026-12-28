/// 启动时把 APK 内置的静态包导进本机数据库（ADR-0013 阶段一）。
///
/// ## 做与不做
///
/// 做：读 `assets/staticpack/v1/manifest.json` → 与本机 `pack_meta` 的生效版本
/// 比一次 → 需要更新时走完整的 [PackInstaller]（验签 → 逐文件摘要 → 单事务
/// 导入 → 失败回滚）。
///
/// **不做**：不绕过验签（内置不等于可信，见 `asset_pack_source.dart` 头注）；
/// 不覆盖比内置包更新的本机包（否则装新版本 App 会把阶段二下好的新数据打回
/// 旧版，用户看到统计倒退）。
///
/// ## 为什么失败不抛异常
///
/// 「内置包装不上」是一个可预期的日常结果：签名轮换期间公钥还没更新、构建时
/// 忘了拷 assets、包本身坏了。任何一种都不该让 App 开不了机 —— 目录为空时
/// 选择器会如实说「还没有数据包」，搜索与实时车辆照常可用。所以这里把失败
/// 折成返回值 + 一条日志，**不**向上抛（R10：不静默，但也不炸）。
library;

import 'dart:convert';
import 'dart:typed_data';

import '../../core/error/failure.dart';
import '../../core/log/log.dart';
import '../local/app_database.dart' as db;
import '../local/catalog_dao.dart';
import 'asset_pack_source.dart';
import 'ed25519_verifier.dart';
import 'manifest.dart';
import 'pack_installer.dart';
import 'pack_verifier.dart';

/// 一次启动内导入内置包的结果。
enum BuiltinPackOutcome {
  /// 本机已有一个不比内置包旧的包，什么都没做。
  keptExisting,

  /// 从 assets 导入了内置包。
  installed,

  /// 这台设备的 APK 里没有内置包（例如开发构建没拷 assets）。
  absent,

  /// 有内置包但装不上；原因见 [BuiltinPackReport.failure]。
  failed,
}

/// 结果与诊断信息。
final class BuiltinPackReport {
  const BuiltinPackReport({
    required this.outcome,
    this.builtinVersion,
    this.previousVersion,
    this.installedVersion,
    this.failure,
  });

  final BuiltinPackOutcome outcome;

  /// assets 里那个包的版本。
  final String? builtinVersion;

  /// 导入前本机生效的版本（`null` = 之前没有任何包）。
  final String? previousVersion;

  /// 导入成功后本机生效的版本。
  final String? installedVersion;

  /// 失败原因（已脱敏）。
  final Failure? failure;

  /// 是否真的写入了数据。
  bool get didInstall => outcome == BuiltinPackOutcome.installed;
}

/// 比较两个包版本串。
///
/// 返回负数表示 [a] 比 [b] 旧，0 表示相同，正数表示更新。
///
/// **为什么不能直接比字符串**：版本串是 `yyyy.mm.dd` 形态，按字典序比在补零
/// 正确时等价，但一旦某次打包产出 `2026.1.5`（未补零），字典序会把
/// `2026.1.5` 判成比 `2026.10.1` 新 —— 那是错的。所以逐段按数值比。
///
/// 段数不同或某段不是整数时返回 `null`（**无法比较**），由调用方决定保守做法，
/// 而不是猜一个顺序。这是 R2：宁可不动数据，也不编一个「它更新」。
int? comparePackVersions(String a, String b) {
  final List<int>? left = _numericParts(a);
  final List<int>? right = _numericParts(b);
  if (left == null || right == null) return null;
  if (left.length != right.length) return null;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return left[i] - right[i];
  }
  return 0;
}

List<int>? _numericParts(String version) {
  if (version.isEmpty) return null;
  final List<int> parts = <int>[];
  for (final String chunk in version.split('.')) {
    final int? value = int.tryParse(chunk);
    // 空段（`1..2`）与负数都不接受：它们不是日期版本。
    if (value == null || value < 0 || chunk.isEmpty) return null;
    parts.add(value);
  }
  return parts;
}

/// 启动时导入内置静态包。
///
/// [database] 必填（要查生效版本、要导入）；[bundle]/[root] 与 [verifier]
/// 只为测试注入，生产用默认值。
Future<BuiltinPackReport> installBuiltinPack({
  required db.AppDatabase database,
  PackSource? source,
  Ed25519Verifier? verifier,
  DateTime Function()? now,
}) async {
  final PackSource packs = source ?? AssetPackSource();
  final String? previous = await CatalogDao(database).activePackVersion();

  // 1. 读内置包的 manifest，只为拿版本号。**不在这里验签** —— 验签在
  //    `PackInstaller` 里做，走的是同一条路径。这里读失败只说明「没有内置包」
  //    或「assets 里的 manifest 坏了」，都不该让启动失败。
  final PackManifest? builtin = await _readBuiltinManifest(packs);
  if (builtin == null) {
    return BuiltinPackReport(outcome: BuiltinPackOutcome.absent, previousVersion: previous);
  }

  // 2. 决定要不要导。三条规则，都偏保守：
  //    - 本机没有包 → 导；
  //    - 本机版本比内置旧 → 导；
  //    - 本机版本与内置相同、或更新、或**无法比较** → 不动。
  //    「无法比较」不动是刻意的：编一个顺序会让统计在设备之间不一致。
  if (previous != null) {
    final int? order = comparePackVersions(builtin.version, previous);
    if (order == null) {
      log.w('内置包版本 ${builtin.version} 与本机 ${previous} 无法比较，保留本机包', name: 'staticpack');
      return BuiltinPackReport(
        outcome: BuiltinPackOutcome.keptExisting,
        builtinVersion: builtin.version,
        previousVersion: previous,
      );
    }
    if (order <= 0) {
      return BuiltinPackReport(
        outcome: BuiltinPackOutcome.keptExisting,
        builtinVersion: builtin.version,
        previousVersion: previous,
      );
    }
  }

  // 3. 走完整导入：验签、逐文件摘要、单事务写入、失败回滚。
  final PackInstaller installer = PackInstaller(database: database, verifier: verifier, now: now);
  final PackInstallOutcome outcome = await installer.install(packs);
  if (!outcome.installed) {
    final Failure? failure = outcome.failure;
    log.w(
      '内置包 ${builtin.version} 导入失败，继续用本机数据',
      name: 'staticpack',
      error: failure?.code ?? 'unknown',
    );
    return BuiltinPackReport(
      outcome: BuiltinPackOutcome.failed,
      builtinVersion: builtin.version,
      previousVersion: previous,
      failure: failure,
    );
  }

  return BuiltinPackReport(
    outcome: BuiltinPackOutcome.installed,
    builtinVersion: builtin.version,
    previousVersion: previous,
    installedVersion: outcome.version,
  );
}

/// 读内置包 manifest。缺文件或 JSON 坏都返回 `null`（附日志）。
Future<PackManifest?> _readBuiltinManifest(PackSource source) async {
  final Uint8List? bytes = await source.read(manifestFileName);
  if (bytes == null) return null;
  try {
    // 严格解码：宽松解码会把坏字节变成 U+FFFD，让「文件坏了」看起来像
    // 「JSON 格式不对」，排查方向会被带偏（同 `pack_verifier.dart`）。
    final Object? decoded = jsonDecode(utf8.decode(bytes, allowMalformed: false));
    if (decoded is! Map<String, dynamic>) {
      log.w('内置包 manifest 顶层不是对象', name: 'staticpack');
      return null;
    }
    return PackManifest.fromJson(decoded);
  } on FormatException catch (error) {
    log.w('内置包 manifest 读不懂：${error.message}', name: 'staticpack');
    return null;
  }
}
