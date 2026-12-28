/// 静态包的整包校验：`manifest.json` → 验签 → 逐文件 SHA-256。
///
/// 对应 ADR-0010「校验流程（客户端）」的 1–4 步，**第 5 步（事务导入）不在这里**，
/// 见 `staticpack_importer.dart`。分开的理由是：校验是纯读、可以完全离线、失败
/// 只需要一个错误码；导入会写库、必须能回滚。两件事的失败后果不同，混在一起
/// 就没法单独断言「签名错了但旧包还在」。
///
/// 顺序是**先验签、后校验文件摘要**，与管道 `verify_directory()` 一致，理由是
/// 安全：签名证明「这份 manifest 是作者签的」，之后 manifest 里列的摘要才值得
/// 作为信任锚。反过来的话，攻击者可以改 manifest 的 `files[]` 让它匹配被替换
/// 的文件，逐个摘要都「对得上」，而整包已经被换掉。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';
import 'manifest.dart';

/// 读文件的能力。
///
/// 用抽象而不是直接 `dart:io`，是为了让「目录」与「内存里的假包」走同一条
/// 校验路径：测试能构造任意坏包而不碰磁盘，生产则读解压后的临时目录。
abstract interface class PackSource {
  /// 读 [path] 的**原始字节**。文件不存在返回 null（不抛异常）。
  ///
  /// 返回 null 与「空文件」必须区分：manifest 里 `bytes: 0` 的文件是合法的，
  /// 而缺失的文件是 `PACK_FILE_MISSING`。
  Future<Uint8List?> read(String path);
}

/// 校验失败的原因。
///
/// 前三个与 `docs/ERRORS.md` §3.5 的错误码一一对应；后两个是「这份包读不懂」，
/// 归到 `PACK_CHECKSUM_MISMATCH`：客户端能做的处置相同（拒绝该包、用旧数据），
/// 而新增错误码需要同步改 `ERRORS.md` 与 UI 文案，不在 T5.2 范围内。
enum PackProblem {
  /// `manifest.json` 不存在或不是合法 JSON 对象。
  manifestUnreadable,

  /// 签名不对（含：签名不是合法 base64、载荷无法规范序列化）。
  signatureInvalid,

  /// 某个文件缺失。
  fileMissing,

  /// 某个文件的字节数与 `manifest.files[].bytes` 不符。
  sizeMismatch,

  /// 某个文件的 SHA-256 与 `manifest.files[].sha256` 不符。
  checksumMismatch,

  /// manifest 内部字段不合规（版本为空、路径越界等）。
  malformedManifest,
}

/// 一次校验的完整结果。
final class PackVerification {
  const PackVerification._({
    required this.ok,
    this.problem,
    this.detail = '',
    this.manifest,
    this.checkedFiles = const <String>[],
  });

  /// 通过。
  const PackVerification.passed(PackManifest manifest, List<String> checkedFiles)
    : this._(ok: true, manifest: manifest, checkedFiles: checkedFiles);

  /// 失败。
  const PackVerification.failed(PackProblem problem, String detail)
    : this._(ok: false, problem: problem, detail: detail);

  final bool ok;

  /// 失败原因分类；`ok` 为真时为 null。
  final PackProblem? problem;

  /// 给人看的中文说明（进 `Failure.raw`，会被 `redact()`）。
  final String detail;

  /// 校验通过时的 manifest；失败时为 null。
  final PackManifest? manifest;

  /// 已通过摘要校验的文件路径（按 manifest 顺序）。
  final List<String> checkedFiles;

  /// 翻译成 [Failure]。**不抛异常**：调用方拿到结果自己决定怎么展示。
  Failure toFailure({DateTime? at}) {
    final ErrorSpec spec = switch (problem) {
      PackProblem.signatureInvalid => ErrorCodes.packSignatureInvalid,
      PackProblem.fileMissing ||
      PackProblem.sizeMismatch ||
      PackProblem.checksumMismatch ||
      PackProblem.manifestUnreadable ||
      PackProblem.malformedManifest => ErrorCodes.packChecksumMismatch,
      null => ErrorCodes.packChecksumMismatch,
    };
    return Failure.of(spec, raw: detail.isEmpty ? null : detail, at: at);
  }
}

/// 校验 [source] 里的整包。
///
/// [publicKey] 是 32 字节 Ed25519 公钥（硬编码在客户端，见 ADR-0010 后续约束）。
/// [verify] 是注入的 Ed25519 验签函数（生产传 `Ed25519().verify` 的包装）。
///
/// 不做的事（明确写下来，免得被当成遗漏）：
/// - **不**检查 `version` 是否比本地新（`PACK_VERSION_INCOMPATIBLE` 属于导入
///   策略，不是包本身的问题）；
/// - **不**校验 `stats/*.json` 的字段语义（那是 `pipeline/validate.py` 的职责，
///   客户端只关心「字节没被改」）；
/// - **不**解压、不写盘。
Future<PackVerification> verifyPack(
  PackSource source, {
  required Uint8List publicKey,
  required Future<bool> Function(Uint8List message, Uint8List signature) verify,
}) async {
  final Uint8List? manifestBytes = await source.read(manifestFileName);
  if (manifestBytes == null) {
    return const PackVerification.failed(PackProblem.manifestUnreadable, '包内没有 manifest.json');
  }

  final Object? decoded;
  try {
    // 严格解码：`allowMalformed` 会把坏字节变成 U+FFFD，让「文件坏了」
    // 看起来像「JSON 语法错了」。
    decoded = jsonDecode(utf8.decode(manifestBytes, allowMalformed: false));
  } on FormatException catch (error) {
    return PackVerification.failed(
      PackProblem.manifestUnreadable,
      'manifest.json 不是合法 UTF-8 JSON：${error.message}',
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return const PackVerification.failed(PackProblem.manifestUnreadable, 'manifest.json 顶层不是对象');
  }

  final PackManifest manifest;
  try {
    manifest = PackManifest.fromJson(decoded);
  } on FormatException catch (error) {
    return PackVerification.failed(
      PackProblem.malformedManifest,
      'manifest 字段不合规：${error.message}',
    );
  }

  // 第 2–3 步：验签。**在所有文件校验之前**，理由见文件头。
  final SignatureCheck signatureCheck = await checkSignatureAsync(
    manifest,
    publicKey: publicKey,
    verify: verify,
  );
  if (!signatureCheck.ok) {
    return PackVerification.failed(PackProblem.signatureInvalid, signatureCheck.message);
  }

  // 第 4 步：逐文件摘要。
  final List<String> checked = <String>[];
  for (final ManifestFile entry in manifest.files) {
    // 路径越界：`../` 或绝对路径能让 `File(dir/path)` 读到包外的东西，
    // 而摘要照样「匹配」—— 读的是本地文件，等于把一个任意读变成一个
    // 看起来合法的「包内容」。管道侧 `verify_directory` 也拒绝越界。
    if (!_isSafeRelativePath(entry.path)) {
      return PackVerification.failed(
        PackProblem.malformedManifest,
        'manifest.files[].path 越界或形状非法：${entry.path}',
      );
    }

    final Uint8List? bytes = await source.read(entry.path);
    if (bytes == null) {
      return PackVerification.failed(PackProblem.fileMissing, 'manifest 列出的文件不存在：${entry.path}');
    }
    if (bytes.length != entry.byteCount) {
      return PackVerification.failed(
        PackProblem.sizeMismatch,
        '${entry.path} 大小不符：期望 ${entry.byteCount}，实际 ${bytes.length}',
      );
    }
    final String actual = hexOf(sha256Digest(bytes));
    if (actual != entry.sha256.toLowerCase()) {
      return PackVerification.failed(
        PackProblem.checksumMismatch,
        '${entry.path} 的 SHA-256 不符：期望 ${entry.sha256}，实际 $actual',
      );
    }
    checked.add(entry.path);
  }

  return PackVerification.passed(manifest, List<String>.unmodifiable(checked));
}

/// `path` 是否是安全的包内相对路径。
///
/// 规则（与管道 `_is_within` 同义）：
/// - 非空；
/// - 不以 `/` 或 `\` 开头（绝对路径）；
/// - 不含盘符（`C:`）；
/// - 任何一段都不是 `..`；
/// - 不含 `\0`。
bool _isSafeRelativePath(String path) {
  if (path.isEmpty || path.contains('\u0000')) {
    return false;
  }
  if (path.startsWith('/') || path.startsWith(r'\')) {
    return false;
  }
  // Windows 盘符：`C:foo` 也是相对于 C 盘当前目录的路径。
  if (path.length >= 2 && path[1] == ':') {
    return false;
  }
  for (final String segment in path.split(RegExp(r'[/\\]'))) {
    if (segment == '..') {
      return false;
    }
  }
  return true;
}

/// 把目录包成 [PackSource]。
///
/// 只在这里 import `dart:io`，[verifyPack] 本身因此可以在没有文件系统的
/// 测试里跑（用 [MemoryPackSource]）。
final class DirectoryPackSource implements PackSource {
  DirectoryPackSource(this.root);

  /// 包的根目录（解压后的临时目录，或 MVP 阶段打进 APK 后用 asset 方式读）。
  final Directory root;

  @override
  Future<Uint8List?> read(String path) async {
    final File file = File(
      '${root.path}${Platform.pathSeparator}'
      '${path.replaceAll('/', Platform.pathSeparator)}',
    );
    if (!await file.exists()) {
      return null;
    }
    return file.readAsBytes();
  }
}

/// 内存里的假包，供测试与「已下载到内存」的场景使用。
final class MemoryPackSource implements PackSource {
  MemoryPackSource(Map<String, Uint8List> files) : _files = Map<String, Uint8List>.of(files);

  /// 从字符串构造，方便测试。
  factory MemoryPackSource.fromStrings(Map<String, String> files) =>
      MemoryPackSource(<String, Uint8List>{
        for (final MapEntry<String, String> entry in files.entries)
          entry.key: Uint8List.fromList(utf8.encode(entry.value)),
      });

  final Map<String, Uint8List> _files;

  @override
  Future<Uint8List?> read(String path) async => _files[path];

  /// 供测试篡改内容。
  void put(String path, Uint8List bytes) => _files[path] = bytes;

  /// 供测试删文件。
  void remove(String path) => _files.remove(path);

  /// 现有路径（按插入顺序）。
  List<String> get paths => _files.keys.toList(growable: false);
}
