/// 静态包安装：验签 → 逐文件校验 → 事务导入，失败保留旧版。
///
/// 这是 ADR-0010「校验流程（客户端）」的完整实现，把一个已落到本地的包目录
/// 变成数据库里的数据。`staticpack_importer.dart` 只负责「事务里怎么写」，
/// 本文件负责「什么条件下才允许写」以及「失败之后旧数据还在不在」。
///
/// ## 三种失败必须留下同一个后置条件：旧包仍在用
///
/// | 失败 | 错误码 | 事务是否开过 |
/// |---|---|---|
/// | 签名不对 | `PACK_SIGNATURE_INVALID` | 没开 |
/// | 文件摘要不对 | `PACK_CHECKSUM_MISMATCH` | 没开 |
/// | 导入中途失败 | `PACK_IMPORT_FAILED` | 开了，已回滚 |
///
/// 前两种在**写任何一行之前**就被挡下，所以「旧包还在」是天然的；第三种靠
/// drift 的事务回滚。三条路径都不删旧数据 —— 本文件**没有**任何「失败后清理」
/// 逻辑，因为正确的清理就是「什么都不做」。
library;

import 'package:drift/drift.dart';

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';
import '../../../core/log/log.dart';
import '../local/app_database.dart' as db;
import 'ed25519_verifier.dart';
import 'manifest.dart';
import 'pack_verifier.dart';
import 'staticpack_importer.dart';

/// 安装结果。
final class PackInstallOutcome {
  const PackInstallOutcome._({required this.installed, this.result, this.failure, this.version});

  /// 成功安装。
  ///
  /// 不是 `const` 构造：初始化列表里要读 `result.version`，而读实例字段
  /// 不是常量表达式（Dart 会在编译期拒绝，报「Not a constant expression」）。
  PackInstallOutcome.installed(PackImportResult result)
    : this._(installed: true, result: result, version: result.version);

  /// 失败，旧包仍在用。
  PackInstallOutcome.failed(Failure failure, {String? version})
    : this._(installed: false, failure: failure, version: version);

  final bool installed;

  /// 成功时的导入摘要。
  final PackImportResult? result;

  /// 失败原因（已脱敏）。
  final Failure? failure;

  /// 失败时若不涉及「包本身」的版本信息，这里是 null。
  final String? version;
}

/// 把静态包装进数据库。
final class PackInstaller {
  PackInstaller({
    required db.AppDatabase database,
    Ed25519Verifier? verifier,
    DateTime Function()? now,
  }) : _database = database,
       _verifier = verifier,
       _now = now ?? DateTime.now;

  final db.AppDatabase _database;

  /// null 表示用默认的 [Ed25519Verifier]（内置发布公钥）。
  ///
  /// 测试**必须**注入一个已知公钥的验签器：内置公钥是占位值时
  /// [Ed25519Verifier] 会在构造时抛错，那正是「忘记填公钥」应当被发现的方式。
  final Ed25519Verifier? _verifier;

  final DateTime Function() _now;

  Ed25519Verifier get _effectiveVerifier => _verifier ?? Ed25519Verifier();

  /// 安装 [source] 里的包。
  ///
  /// **不抛异常**：所有失败都变成 [PackInstallOutcome.failed]。「包装不上」是
  /// 一个可预期的日常结果（远端还没更新、签名轮换期间、磁盘满了），把调用方
  /// 逼进 try/catch 只会让调用方开始写 `catch (_) {}`（R10）。
  Future<PackInstallOutcome> install(PackSource source) async {
    final PackVerification verification;
    try {
      final Ed25519Verifier verifier = _effectiveVerifier;
      verification = await verifyPack(source, publicKey: verifier.publicKey, verify: verifier.call);
    } on Failure catch (failure) {
      // 内置公钥不合法：配置错误，但对外就是「装不上」。
      return PackInstallOutcome.failed(failure);
    } catch (error, stackTrace) {
      return PackInstallOutcome.failed(
        Failure.fromException(ErrorCodes.packDownloadFailed, error, stackTrace, _now()),
      );
    }

    if (!verification.ok) {
      return PackInstallOutcome.failed(
        verification.toFailure(at: _now()),
        version: verification.manifest?.version,
      );
    }

    try {
      final PackImportResult result = await PackImporter(
        _database,
        now: _now,
      ).import(source, verification: verification);
      return PackInstallOutcome.installed(result);
    } on Failure catch (failure) {
      // 事务已回滚（见 PackImporter），旧包仍在用。
      return PackInstallOutcome.failed(failure, version: verification.manifest?.version);
    } catch (error, stackTrace) {
      return PackInstallOutcome.failed(
        Failure.fromException(ErrorCodes.packImportFailed, error, stackTrace, _now()),
        version: verification.manifest?.version,
      );
    }
  }
}

/// 当前生效包的版本；没有导入过任何包时为 null。
Future<String?> activePackVersion(db.AppDatabase database) async {
  final db.PackMetaData? row = await (database.select(
    database.packMeta,
  )..where((t) => t.isActive.equals(true))).getSingleOrNull();
  return row?.version;
}

/// 全部导入过的版本，最新在前（`pack_meta` 保留多条，ADR-0010）。
Future<List<db.PackMetaData>> packHistory(db.AppDatabase database) async {
  return (database.select(
    database.packMeta,
  )..orderBy([(t) => OrderingTerm(expression: t.importedAtMs, mode: OrderingMode.desc)])).get();
}

/// 下载器的抽象。
///
/// T5.2 的验证命令是 `flutter test test/data/staticpack/`，测试里**不能**联网
/// （AGENTS.md R4），所以真正的网络实现不在 T5.2 范围内：先把「下载物 → 校验 →
/// 导入」这条链路做完并用内存/目录包测透，联网部分等有了托管位置再补。
/// 这个接口存在的意义是让调用方已经可以按「先拿到一个 PackSource」的方式编码。
abstract interface class PackDownloader {
  /// 下载 [version]（null = 最新）到本地临时目录，返回可读的 [PackSource]。
  ///
  /// 失败抛 [Failure]（`PACK_DOWNLOAD_FAILED`）。返回的 source 由调用方负责清理。
  Future<PackSource> download({String? version});
}

/// 内存包的构造助手，供测试与「已下载到内存」的场景使用。
///
/// 从 [ManifestFile] 列表与字节映射构造 —— 这样测试能精确控制「manifest 说
/// 有什么」与「实际给什么」，从而分别触发 `PACK_FILE_MISSING` 与
/// `PACK_CHECKSUM_MISMATCH`。
MemoryPackSource packSourceOf({
  required Uint8List manifestBytes,
  Map<String, Uint8List> files = const <String, Uint8List>{},
}) {
  return MemoryPackSource(<String, Uint8List>{manifestFileName: manifestBytes, ...files});
}

/// 打一条「包安装失败」日志，但不输出包内容或签名（R6/R7）。
///
/// `Failure.raw` 已在构造时脱敏，这里只落错误码。
void logInstallFailure(Failure failure) {
  log.w('静态包安装失败', name: 'staticpack', error: failure.code);
}
