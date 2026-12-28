/// Ed25519 验签的唯一生产实现。
///
/// 为什么单独一个文件：`manifest.dart` 与 `pack_verifier.dart` 都接受注入的
/// 验签函数，好处是规范序列化的测试不依赖加密库；但**必须有一处**把
/// `package:cryptography` 接上去，否则「注入」就变成了「没人实现」。这一处
/// 就是本文件，它是客户端验签的唯一入口。
///
/// ## 为什么公钥是常量而不是配置项
///
/// ADR-0010「后续约束」：公钥硬编码在客户端，私钥只在作者机器上。公钥不是
/// 秘密，它的作用是「钉住一个作者身份」；做成可配置就等于允许运行时替换，
/// 验签也就失去意义。换密钥只能发新版 App。
///
/// ## 为什么公钥是 base64 的常量而不是字节数组字面量
///
/// 32 字节写成 `0x..` 数组会占 32 行且无法校对。base64 一行可读，且与管道
/// `pipeline/keys/pack.pub` 文件格式一致（那也是一个 base64 行）。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';

/// 发布公钥（base64，32 字节 Ed25519）。
///
/// 与 `pipeline/keys/pack.pub` 是同一个值（`pipeline` 侧用 `--public-key`
/// 传入、这里用 base64 常量钉住）。换密钥只能发新版 App：公钥一旦可配置，
/// 验签就失去意义（见文件头注）。
///
/// [Ed25519Verifier] 仍会检查它是否等于 [placeholderPublicKeyBase64]：全零是
/// **可被识别**的非法值，忘记填时启动即报错，而不是静默地让所有包验签失败。
const String releasePublicKeyBase64 = 'KmgtEYK6cYHhxxg3JCD9YcM2vKnGNJEyWKqfS83mxcs=';

/// 全零公钥：不是合法的 Ed25519 公钥点，用它验签永远不会成功。
///
/// 公开（不是 `_` 私有）是为了让测试能显式断言「占位值会被拒绝」——
/// 若测试依赖 [releasePublicKeyBase64] 恰好等于占位值，发布公钥填好之后
/// 那条断言就会静默变成什么都不测。
const String placeholderPublicKeyBase64 = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';

/// 生产用的验签器。
final class Ed25519Verifier {
  /// 用 [publicKeyBase64] 构造。默认用 [releasePublicKeyBase64]。
  ///
  /// 公钥不合法（不是 base64、不是 32 字节、是全零占位值）时抛 [Failure]，
  /// 错误码 `PACK_SIGNATURE_INVALID`：这是配置错误，不是包的问题，但它导致
  /// 的后果与「签名不匹配」一样（一个包也导不进来），归到同一个码便于 UI
  /// 统一提示「请更新 App」。
  Ed25519Verifier({String publicKeyBase64 = releasePublicKeyBase64})
    : publicKey = _decodeKey(publicKeyBase64);

  final Uint8List publicKey;

  /// 验签：`verify(message, signature) -> Future<bool>`。
  ///
  /// 语义与 `package:cryptography` 的 `Ed25519().verify` 一致：不抛异常，
  /// 结构非法时返回 false（这里额外捕获 `ArgumentError`，因为畸形点会让底层
  /// 抛而不是返回 false）。
  Future<bool> call(Uint8List message, Uint8List signature) async {
    if (signature.length != 64) {
      return false;
    }
    try {
      return await Ed25519().verify(
        message,
        signature: Signature(
          signature,
          publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
        ),
      );
    } on ArgumentError {
      // 畸形签名/公钥点：验签结论就是「不通过」，不是程序错误。
      return false;
    } on StateError {
      return false;
    }
  }

  static Uint8List _decodeKey(String text) {
    final Uint8List key;
    try {
      key = base64Decode(text.trim());
    } on FormatException catch (error) {
      throw Failure.of(
        ErrorCodes.packSignatureInvalid,
        hint: '客户端内置公钥不是合法 base64',
        raw: error.message,
      );
    }
    if (key.length != 32) {
      throw Failure.of(ErrorCodes.packSignatureInvalid, hint: '客户端内置公钥必须是 32 字节，实际 ${key.length}');
    }
    if (text.trim() == placeholderPublicKeyBase64) {
      throw Failure.of(ErrorCodes.packSignatureInvalid, hint: '客户端内置公钥仍是占位值，需填入 pipeline 产出的发布公钥');
    }
    return key;
  }
}
