/// 静态包 `manifest.json` 的解析、规范序列化与 Ed25519 验签。
///
/// 算法与管道**逐字一致**（`docs/ARCHITECTURE.md` §6，ADR-0010 校验流程）：
///
/// ```
/// signature = base64(ed25519(sha256(canonical(manifest_without_signature))))
/// ```
///
/// 三个能让验签「永远失败但两边单测都绿」的细节，这里逐条钉住：
///
/// 1. **签的是 32 字节 SHA-256 摘要**，不是 manifest 文本。
/// 2. **规范序列化** = 键排序、无空格、UTF-8、不转义非 ASCII。
///    本项目不使用 Dart 的 `jsonEncode` 来生成规范字节：它的键序是插入序，
///    且对 `/` 与 `\u007f` 的处理由实现决定。这里手写序列化器，语义照
///    Python `json.dumps(sort_keys=True, separators=(",", ":"),
///    ensure_ascii=False)`。
/// 3. **验签前必须摘掉 `signature`**，否则签名覆盖了它自己。
///
/// ## 为什么浮点数一律拒绝
///
/// `manifest.json` 的字段只有字符串、整数、布尔、null、数组、对象。浮点数一旦
/// 出现在被签名的载荷里，规范字节就取决于两种语言各自的浮点格式化（Python
/// 输出 `1e-05`，Dart 输出 `1e-5`），摘要必然对不上。这时**必须报错**，而不是
/// 算出一个看起来正常、实际错误的摘要（AGENTS.md R2）。
///
/// 反过来，非被签名的文件（`stops.json` 的经纬度）可以含浮点 —— 它们走
/// SHA-256 逐字节校验，不参与规范序列化。
library;

import 'dart:convert';
import 'dart:typed_data';

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';

/// `manifest.json` 的文件名。ADR-0010 校验流程第 1 步。
const String manifestFileName = 'manifest.json';

/// `meta.json` 的文件名（§6.1）。
const String metaFileName = 'meta.json';

/// 规范序列化过程中可能出现的失败。
///
/// 单独一个异常类型而不是复用 [Failure]：规范序列化是纯函数，它不该知道
/// 用户看到什么文案；调用方在验签失败时统一翻译成 `PACK_SIGNATURE_INVALID`。
final class CanonicalJsonError implements Exception {
  const CanonicalJsonError(this.message);

  final String message;

  @override
  String toString() => 'CanonicalJsonError: $message';
}

/// 把 [payload] 序列化成规范字节。
///
/// 语义与 Python 的
/// `json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False)`
/// 一致。`payload` 应当是 `jsonDecode` 的产物，因此只可能出现
/// `String` / `int` / `bool` / `null` / `List` / `Map<String, dynamic>`。
///
/// 遇到以下情况抛 [CanonicalJsonError]：
/// - **浮点数**（`double`）：跨语言格式化不一致，见文件头注释；
/// - 非字符串的键（`Map` 的键必须都是 `String`）；
/// - 其它类型（`Uint8List`、自定义对象等）。
Uint8List canonicalBytes(Object? payload) {
  final StringBuffer buffer = StringBuffer();
  _writeValue(buffer, payload);
  return Uint8List.fromList(utf8.encode(buffer.toString()));
}

void _writeValue(StringBuffer out, Object? value) {
  if (value == null) {
    out.write('null');
    return;
  }
  if (value is bool) {
    out.write(value ? 'true' : 'false');
    return;
  }
  if (value is int) {
    out.write(value.toString());
    return;
  }
  if (value is double) {
    throw const CanonicalJsonError('规范序列化不接受浮点数：跨语言格式化不一致，无法保证摘要相同');
  }
  if (value is String) {
    _writeString(out, value);
    return;
  }
  if (value is List) {
    out.write('[');
    for (int index = 0; index < value.length; index += 1) {
      if (index > 0) {
        out.write(',');
      }
      _writeValue(out, value[index]);
    }
    out.write(']');
    return;
  }
  if (value is Map) {
    // 键按**码点**排序，与 Python 的 `sort_keys=True` 一致。
    // Dart 的 `String.compareTo` 逐 UTF-16 码元比较，在 BMP 内与码点序相同；
    // 超出 BMP 的字符会以代理对出现，两个代理码元都大于任何 BMP 私用区字符
    // 之前的位置 —— 这与 Python 按码点排序在这些字符上的结果不同。manifest
    // 的键全部是本项目自定的 ASCII 键，但这里仍显式按码点比较，避免将来
    // 有人加中文键时悄悄分叉。
    final List<String> keys = <String>[];
    for (final Object? key in value.keys) {
      if (key is! String) {
        throw CanonicalJsonError('对象的键必须是字符串，实际是 ${key.runtimeType}');
      }
      keys.add(key);
    }
    keys.sort(_compareByCodePoint);
    out.write('{');
    for (int index = 0; index < keys.length; index += 1) {
      if (index > 0) {
        out.write(',');
      }
      _writeString(out, keys[index]);
      out.write(':');
      _writeValue(out, value[keys[index]]);
    }
    out.write('}');
    return;
  }
  throw CanonicalJsonError('规范序列化不支持的类型：${value.runtimeType}');
}

/// 按 Unicode 码点比较，等价于 Python 的字符串排序。
int _compareByCodePoint(String left, String right) {
  final List<int> a = left.runes.toList(growable: false);
  final List<int> b = right.runes.toList(growable: false);
  final int shared = a.length < b.length ? a.length : b.length;
  for (int index = 0; index < shared; index += 1) {
    if (a[index] != b[index]) {
      return a[index] < b[index] ? -1 : 1;
    }
  }
  if (a.length == b.length) {
    return 0;
  }
  return a.length < b.length ? -1 : 1;
}

/// 写一个 JSON 字符串字面量（含引号）。
///
/// 转义表与 Python `json.dumps(ensure_ascii=False)` 一致：
/// - `"`、`\`、`\n`、`\r`、`\t`、`\b`、`\f` 用**短转义**；
/// - 其余 U+0000–U+001F 用 `\u00XX`（小写十六进制）；
/// - `/` **不**转义；
/// - U+007F（DEL）与所有非 ASCII 字符**不**转义，按 UTF-8 原样写出。
void _writeString(StringBuffer out, String value) {
  out.write('"');
  for (final int rune in value.runes) {
    switch (rune) {
      case 0x22:
        out.write(r'\"');
      case 0x5C:
        out.write(r'\\');
      case 0x0A:
        out.write(r'\n');
      case 0x0D:
        out.write(r'\r');
      case 0x09:
        out.write(r'\t');
      case 0x08:
        out.write(r'\b');
      case 0x0C:
        out.write(r'\f');
      default:
        if (rune < 0x20) {
          out.write(r'\u');
          out.write(rune.toRadixString(16).padLeft(4, '0'));
        } else {
          out.writeCharCode(rune);
        }
    }
  }
  out.write('"');
}

/// `manifest.files[]` 的一项（§6）。
final class ManifestFile {
  const ManifestFile({required this.path, required this.sha256, required this.byteCount});

  final String path;

  /// 小写十六进制 SHA-256（64 字符）。
  final String sha256;

  final int byteCount;

  /// 从 `files[]` 的单个元素解析。
  ///
  /// 字段缺失或类型不符时抛 [FormatException] —— 一个格式坏掉的 manifest 不是
  /// 「校验失败」，是「这份 manifest 根本读不懂」，两者在调用方要分开处理。
  factory ManifestFile.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('manifest.files[] 的元素不是对象');
    }
    final Object? path = raw['path'];
    final Object? sha256 = raw['sha256'];
    final Object? bytes = raw['bytes'];
    if (path is! String || path.isEmpty) {
      throw const FormatException('manifest.files[].path 缺失或不是非空字符串');
    }
    if (sha256 is! String || sha256.length != 64) {
      throw FormatException('manifest.files[].sha256 不是 64 字符：$sha256');
    }
    if (bytes is! int || bytes < 0) {
      throw FormatException('manifest.files[].bytes 不是非负整数：$bytes');
    }
    return ManifestFile(path: path, sha256: sha256, byteCount: bytes);
  }
}

/// 解析好的 manifest。
final class PackManifest {
  const PackManifest({
    required this.version,
    required this.generatedAt,
    required this.coverageFrom,
    required this.coverageTo,
    required this.files,
    required this.signature,
    required this.raw,
  });

  /// `version`，日期串（如 `2026.10.31`）。ADR-0010 明确不是整数。
  final String version;

  final String generatedAt;

  /// `coverage.from`，`coverage` 为 null 时为 null。
  final String? coverageFrom;

  /// `coverage.to`，同上。
  final String? coverageTo;

  final List<ManifestFile> files;

  /// base64 原文。验签用，也留着排障比对。
  final String signature;

  /// 原始解析结果（去掉 `signature` 之前的完整对象）。
  ///
  /// 留着是因为**不能**从解析后的字段重新构造一份再验签：那样验的是
  /// 「我以为它长什么样」，而不是「它实际写了什么」。多出一个未知字段就会被
  /// 悄悄丢掉，签名却对不上，排障时看不出原因。
  final Map<String, dynamic> raw;

  /// `coverage` 是否为 null（= 包内没有统计）。
  bool get hasCoverage => coverageFrom != null && coverageTo != null;

  /// 从解析好的 JSON 对象构造。字段不合规时抛 [FormatException]。
  factory PackManifest.fromJson(Map<String, dynamic> raw) {
    final Object? version = raw['version'];
    final Object? generatedAt = raw['generated_at'];
    final Object? signature = raw['signature'];
    final Object? files = raw['files'];
    if (version is! String || version.isEmpty) {
      throw const FormatException('manifest.version 缺失或不是非空字符串');
    }
    if (generatedAt is! String || generatedAt.isEmpty) {
      throw const FormatException('manifest.generated_at 缺失或不是非空字符串');
    }
    if (signature is! String || signature.isEmpty) {
      throw const FormatException('manifest.signature 缺失或不是非空字符串');
    }
    if (files is! List) {
      throw const FormatException('manifest.files 缺失或不是数组');
    }

    String? coverageFrom;
    String? coverageTo;
    final Object? coverage = raw['coverage'];
    if (coverage != null) {
      if (coverage is! Map<String, dynamic>) {
        throw const FormatException('manifest.coverage 不是对象也不是 null');
      }
      final Object? from = coverage['from'];
      final Object? to = coverage['to'];
      if (from is! String || to is! String) {
        throw const FormatException('manifest.coverage.from/to 必须都是字符串');
      }
      coverageFrom = from;
      coverageTo = to;
    }

    return PackManifest(
      version: version,
      generatedAt: generatedAt,
      coverageFrom: coverageFrom,
      coverageTo: coverageTo,
      files: List<ManifestFile>.unmodifiable(files.map(ManifestFile.fromJson)),
      signature: signature,
      raw: raw,
    );
  }
}

/// 验签结果。**不抛异常**，失败也是返回值（`docs/ai/CONVENTIONS.md` §3.1）。
final class SignatureCheck {
  const SignatureCheck({required this.ok, this.message = ''});

  final bool ok;

  /// 失败原因（中文，可直接进 `Failure.raw`）。成功时为空串。
  final String message;

  /// 把失败翻译成 [Failure]。`ok` 为真时调用它是编程错误。
  Failure toFailure({DateTime? at}) =>
      Failure.fromException(ErrorCodes.packSignatureInvalid, StateError(message), null, at);
}

/// 校验 [manifest] 的签名（同步版）。
///
/// [verify] 是一个只做「Ed25519 验签」的函数（`(message, signature) -> bool`），
/// 由调用方注入。这样做有两个原因：
/// - 本文件的规范序列化因此可以在没有异步运行时的地方直接跑；
/// - 验签实现换库时，规范序列化的测试不受影响。
///
/// 生产路径用 [checkSignatureAsync]：`package:cryptography` 只提供异步 API。
///
/// 返回的 [SignatureCheck] 在以下情况失败：签名不是合法 base64、签名不是 64
/// 字节、规范序列化失败（载荷含浮点等）、验签不通过。
SignatureCheck checkSignature(
  PackManifest manifest, {
  required Uint8List publicKey,
  required bool Function(Uint8List message, Uint8List signature) verify,
}) {
  return switch (_prepare(manifest, publicKey)) {
    _Prepared(:final Uint8List digest, :final Uint8List signature) =>
      verify(digest, signature)
          ? const SignatureCheck(ok: true)
          : const SignatureCheck(ok: false, message: '签名与规范摘要不匹配'),
    _PreparationFailed(:final SignatureCheck reason) => reason,
  };
}

/// 校验 [manifest] 的签名（异步版，生产路径用这个）。
Future<SignatureCheck> checkSignatureAsync(
  PackManifest manifest, {
  required Uint8List publicKey,
  required Future<bool> Function(Uint8List message, Uint8List signature) verify,
}) async {
  return switch (_prepare(manifest, publicKey)) {
    _Prepared(:final Uint8List digest, :final Uint8List signature) =>
      await verify(digest, signature)
          ? const SignatureCheck(ok: true)
          : const SignatureCheck(ok: false, message: '签名与规范摘要不匹配'),
    _PreparationFailed(:final SignatureCheck reason) => reason,
  };
}

/// 算出「该被验的 32 字节摘要」与「签名原始字节」，或给出失败原因。
///
/// 两个入口（同步 / 异步）共用这一段，返回 sealed 结果而不是写进字段：
/// 模块级可变状态在多份包并行校验时会互相覆盖，且失败原因会串到另一个调用。
_Preparation _prepare(PackManifest manifest, Uint8List publicKey) {
  if (publicKey.length != 32) {
    return const _PreparationFailed(SignatureCheck(ok: false, message: 'Ed25519 公钥必须是 32 字节'));
  }

  final Uint8List signature;
  try {
    signature = base64Decode(manifest.signature);
  } on FormatException catch (error) {
    return _PreparationFailed(
      SignatureCheck(ok: false, message: 'signature 不是合法 base64：${error.message}'),
    );
  }
  if (signature.length != 64) {
    return _PreparationFailed(
      SignatureCheck(ok: false, message: 'Ed25519 签名必须是 64 字节，实际 ${signature.length}'),
    );
  }

  final Uint8List canonical;
  try {
    canonical = canonicalBytes(unsignedManifest(manifest.raw));
  } on CanonicalJsonError catch (error) {
    return _PreparationFailed(SignatureCheck(ok: false, message: error.message));
  }

  return _Prepared(digest: sha256Digest(canonical), signature: signature);
}

/// [_prepare] 的结果：要么可以验，要么说明为什么不能验。
sealed class _Preparation {
  const _Preparation();
}

final class _Prepared extends _Preparation {
  const _Prepared({required this.digest, required this.signature});

  final Uint8List digest;
  final Uint8List signature;
}

final class _PreparationFailed extends _Preparation {
  const _PreparationFailed(this.reason);

  final SignatureCheck reason;
}

/// 摘掉 `signature` 后的副本。不改原对象。
Map<String, dynamic> unsignedManifest(Map<String, dynamic> raw) {
  final Map<String, dynamic> copy = Map<String, dynamic>.of(raw);
  copy.remove('signature');
  return copy;
}

/// 对 [message] 求 SHA-256，返回 32 字节。
///
/// 手写实现而不是 `package:crypto`：这是验签的最后一环，必须能独立被测，
/// 而 `package:crypto` 的 `sha256.convert` 返回的是 Digest 对象，测试里比对
/// 十六进制字符串更直接。实现是标准 FIPS 180-4，见同目录测试里的官方向量。
Uint8List sha256Digest(List<int> message) {
  final int bitLength = message.length * 8;
  final int paddingLength = (56 - (message.length + 1) % 64 + 64) % 64;
  final Uint8List padded = Uint8List(message.length + 1 + paddingLength + 8)
    ..setRange(0, message.length, message)
    ..[message.length] = 0x80;
  final ByteData lengthBytes = ByteData.sublistView(padded, padded.length - 8);
  // 大端写入 64 位长度。Dart 的 int 是 64 位有符号，用两个 32 位字写更稳。
  lengthBytes.setUint32(0, (bitLength >> 32) & 0xFFFFFFFF);
  lengthBytes.setUint32(4, bitLength & 0xFFFFFFFF);

  const List<int> k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, //
    0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
    0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
    0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
    0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
    0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  final List<int> h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];

  final Uint32List w = Uint32List(64);
  final ByteData view = ByteData.sublistView(padded);
  for (int offset = 0; offset < padded.length; offset += 64) {
    for (int index = 0; index < 16; index += 1) {
      w[index] = view.getUint32(offset + index * 4);
    }
    for (int index = 16; index < 64; index += 1) {
      final int s0 = _rotr(w[index - 15], 7) ^ _rotr(w[index - 15], 18) ^ (w[index - 15] >> 3);
      final int s1 = _rotr(w[index - 2], 17) ^ _rotr(w[index - 2], 19) ^ (w[index - 2] >> 10);
      w[index] = (w[index - 16] + s0 + w[index - 7] + s1) & 0xFFFFFFFF;
    }

    int a = h[0];
    int b = h[1];
    int c = h[2];
    int d = h[3];
    int e = h[4];
    int f = h[5];
    int g = h[6];
    int hh = h[7];

    for (int index = 0; index < 64; index += 1) {
      final int s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final int ch = (e & f) ^ (~e & g);
      final int temp1 = (hh + s1 + ch + k[index] + w[index]) & 0xFFFFFFFF;
      final int s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final int maj = (a & b) ^ (a & c) ^ (b & c);
      final int temp2 = (s0 + maj) & 0xFFFFFFFF;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xFFFFFFFF;
    }

    h[0] = (h[0] + a) & 0xFFFFFFFF;
    h[1] = (h[1] + b) & 0xFFFFFFFF;
    h[2] = (h[2] + c) & 0xFFFFFFFF;
    h[3] = (h[3] + d) & 0xFFFFFFFF;
    h[4] = (h[4] + e) & 0xFFFFFFFF;
    h[5] = (h[5] + f) & 0xFFFFFFFF;
    h[6] = (h[6] + g) & 0xFFFFFFFF;
    h[7] = (h[7] + hh) & 0xFFFFFFFF;
  }

  final Uint8List out = Uint8List(32);
  final ByteData outView = ByteData.sublistView(out);
  for (int index = 0; index < 8; index += 1) {
    outView.setUint32(index * 4, h[index]);
  }
  return out;
}

int _rotr(int value, int amount) => ((value >> amount) | (value << (32 - amount))) & 0xFFFFFFFF;

/// 把摘要写成小写十六进制。
String hexOf(List<int> bytes) => bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

/// 供测试与排障用的便利函数：直接对一个对象求规范摘要。
Uint8List canonicalDigest(Object? payload) => sha256Digest(canonicalBytes(payload));

/// 判断两个 manifest 是否指向同一份包内容（忽略 `signature` 与生成时间）。
///
/// 用于「同一版本重复下载」时避免无谓重导入。
bool sameContent(PackManifest left, PackManifest right) {
  if (left.version != right.version || left.files.length != right.files.length) {
    return false;
  }
  for (int index = 0; index < left.files.length; index += 1) {
    final ManifestFile a = left.files[index];
    final ManifestFile b = right.files[index];
    if (a.path != b.path || a.sha256 != b.sha256 || a.byteCount != b.byteCount) {
      return false;
    }
  }
  return true;
}
