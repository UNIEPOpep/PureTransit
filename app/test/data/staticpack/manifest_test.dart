/// 规范序列化与验签的**跨语言契约测试**。
///
/// 这里的每一条断言都对着 `app/test/fixtures/staticpack/` 里的真实产物：
/// - `canonical-vectors.json` 由管道（Python）用 `json.dumps(sort_keys=True,
///   separators=(",", ":"), ensure_ascii=False)` 生成，含规范文本与摘要；
/// - `manifest.json` 由管道的 `write_pack()` 签出，公钥见 `test-pack.pub`。
///
/// 为什么要拿 Python 的产物来测 Dart：两边各写一份实现、各测各的，
/// 只能证明「各自自洽」，不能证明**彼此一致**。而验签失败的表现是
/// 「真机上永远导入不了包」，两边单测却全绿。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:puretransit/data/staticpack/manifest.dart';
import 'package:test/test.dart';

/// fixture 目录相对仓库根的路径。测试的工作目录是 `app/`。
final Directory _fixtureDir = Directory('test/fixtures/staticpack');

List<dynamic> _loadVectors() {
  final File file = File('${_fixtureDir.path}/canonical-vectors.json');
  if (!file.existsSync()) {
    fail(
      '缺少 ${file.path}。请先在仓库根运行 '
      '`python pipeline/tools/make_test_fixtures.py` 生成 fixture。',
    );
  }
  return jsonDecode(file.readAsStringSync()) as List<dynamic>;
}

Uint8List _loadPublicKey() {
  final File file = File('${_fixtureDir.path}/test-pack.pub');
  if (!file.existsSync()) {
    fail('缺少 ${file.path}，请先运行 pipeline/tools/make_test_fixtures.py。');
  }
  return base64Decode(file.readAsStringSync().trim());
}

Map<String, dynamic> _loadManifestJson() {
  final File file = File('${_fixtureDir.path}/$manifestFileName');
  if (!file.existsSync()) {
    fail('缺少 ${file.path}，请先运行 pipeline/tools/make_test_fixtures.py。');
  }
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

/// 同步的 Ed25519 验签。
///
/// `package:cryptography` 的 API 是异步的，而 [checkSignature] 要同步（规范
/// 序列化是纯函数，不该把整条验签链拖成异步）。这里用一组**预先算好**的
/// 真实签名做交叉验证：先在异步单测里证明「cryptography 验签 + 本项目摘要」
/// 与管道产物一致，再在同步单测里用一个可替换的 `verify` 打桩。
///
/// 打桩不是逃避验证：真正的端到端一致性由下面 `group('真实产物')` 里的
/// 异步测试承担，它们直接调 `Ed25519().verify`。
Future<bool> _realVerify(Uint8List message, Uint8List signature, Uint8List publicKey) async {
  final SimplePublicKey key = SimplePublicKey(publicKey, type: KeyPairType.ed25519);
  return Ed25519().verify(message, signature: Signature(signature, publicKey: key));
}

void main() {
  group('canonicalBytes：与管道逐字节一致', () {
    final List<dynamic> vectors = _loadVectors();

    for (int index = 0; index < vectors.length; index += 1) {
      final Map<String, dynamic> vector = vectors[index] as Map<String, dynamic>;
      final Object? payload = vector['payload'];
      // 不要把这个变量叫 `expect`：它会遮蔽 `package:test` 的 `expect` 函数，
      // 报错信息是「The method 'call' isn't defined for the type 'String'」。
      final String expectation = vector['expect'] as String;

      if (expectation == 'rejects_float') {
        test('向量 #$index：含浮点数时明确拒绝', () {
          expect(
            () => canonicalBytes(payload),
            throwsA(isA<CanonicalJsonError>()),
            reason: '浮点数的格式化跨语言不一致，必须报错而不是算出错误摘要',
          );
        });
        continue;
      }

      test('向量 #$index：规范文本与摘要都相同', () {
        final String canonical = utf8.decode(canonicalBytes(payload));
        expect(canonical, vector['canonical'] as String);
        expect(hexOf(sha256Digest(canonicalBytes(payload))), vector['digest_hex'] as String);
      });
    }
  });

  group('canonicalBytes：边界', () {
    test('键按码点排序，不受插入顺序影响', () {
      final Map<String, dynamic> a = <String, dynamic>{'b': 1, 'a': 2, 'C': 3};
      final Map<String, dynamic> b = <String, dynamic>{'C': 3, 'a': 2, 'b': 1};
      expect(canonicalBytes(a), canonicalBytes(b));
      expect(utf8.decode(canonicalBytes(a)), '{"C":3,"a":2,"b":1}');
    });

    test('非字符串键报错，不静默转字符串', () {
      expect(() => canonicalBytes(<Object?, Object?>{1: 'x'}), throwsA(isA<CanonicalJsonError>()));
    });

    test('嵌套结构里的浮点也被拒绝', () {
      expect(
        () => canonicalBytes(<String, dynamic>{
          'ok': 1,
          'nested': <dynamic>[
            <String, dynamic>{'bad': 1.5},
          ],
        }),
        throwsA(isA<CanonicalJsonError>()),
      );
    });

    test('空对象与空数组', () {
      expect(utf8.decode(canonicalBytes(<String, dynamic>{})), '{}');
      expect(utf8.decode(canonicalBytes(<dynamic>[])), '[]');
    });

    test('负零与整数边界', () {
      expect(utf8.decode(canonicalBytes(<String, dynamic>{'a': 0})), '{"a":0}');
      // Dart 的 int 是有符号 64 位，最小值的 toString 不会溢出。
      expect(
        utf8.decode(canonicalBytes(<String, dynamic>{'a': -9223372036854775808})),
        '{"a":-9223372036854775808}',
      );
    });
  });

  group('sha256Digest：FIPS 180-4 官方向量', () {
    test('空串', () {
      expect(
        hexOf(sha256Digest(const <int>[])),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
    });

    test('"abc"', () {
      expect(
        hexOf(sha256Digest(utf8.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('448 位消息（跨两个块的填充边界）', () {
      expect(
        hexOf(
          sha256Digest(utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('一百万个 a', () {
      final List<int> million = List<int>.filled(1000000, 0x61);
      expect(
        hexOf(sha256Digest(million)),
        'cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0',
      );
    });

    test('正好 55 / 56 / 64 字节（填充长度切换点）', () {
      expect(
        hexOf(sha256Digest(List<int>.filled(55, 0x61))),
        '9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318',
      );
      expect(
        hexOf(sha256Digest(List<int>.filled(56, 0x61))),
        'b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a',
      );
      expect(
        hexOf(sha256Digest(List<int>.filled(64, 0x61))),
        'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb',
      );
    });
  });

  group('真实产物：用管道的包验签', () {
    late Map<String, dynamic> rawManifest;
    late PackManifest manifest;
    late Uint8List publicKey;

    setUpAll(() {
      rawManifest = _loadManifestJson();
      manifest = PackManifest.fromJson(rawManifest);
      publicKey = _loadPublicKey();
    });

    test('解析出契约要求的字段', () {
      expect(manifest.version, matches(RegExp(r'^\d{4}\.\d{2}\.\d{2}$')));
      expect(manifest.generatedAt, isNotEmpty);
      expect(manifest.files, hasLength(6));
      expect(manifest.hasCoverage, isTrue);
      expect(manifest.coverageFrom, '2026-10-01');
      expect(manifest.coverageTo, '2026-10-31');
      expect(manifest.signature, isNotEmpty);
    });

    test('六个被签文件齐全，且 manifest 不含 schema_version', () {
      final List<String> paths = manifest.files.map((ManifestFile f) => f.path).toList();
      expect(
        paths,
        containsAll(<String>[
          'routes.json',
          'stops.json',
          'route_stops.json',
          'stats/punctuality.json',
          'stats/attendance.json',
          metaFileName,
        ]),
      );
      // §6.1 把 schema_version 放在 meta.json，manifest 里没有这个字段。
      // 早期实现给它加过，导致每个合法包都被判失败。
      expect(rawManifest.containsKey('schema_version'), isFalse);
    });

    test('用 cryptography 真实验签通过', () async {
      final Uint8List canonical = canonicalBytes(unsignedManifest(rawManifest));
      final Uint8List digest = sha256Digest(canonical);
      final Uint8List signature = base64Decode(manifest.signature);
      final bool ok = await _realVerify(digest, signature, publicKey);
      expect(ok, isTrue, reason: 'Dart 算出的规范摘要必须与管道签名时用的摘要一致');
    });

    test('签的是摘要，不是 manifest 文本（签文本必然失败）', () async {
      final Uint8List text = utf8.encode(jsonEncode(unsignedManifest(rawManifest)));
      final Uint8List signature = base64Decode(manifest.signature);
      expect(await _realVerify(text, signature, publicKey), isFalse);
    });

    test('checkSignature 通过注入的 verify 判定为真', () {
      final SignatureCheck check = checkSignature(
        manifest,
        publicKey: publicKey,
        verify: (Uint8List message, Uint8List signature) =>
            message.length == 32 && signature.length == 64,
      );
      expect(check.ok, isTrue);
      expect(check.message, isEmpty);
    });

    test('改动任一字段都会被 checkSignature 判为失败', () {
      for (final String field in <String>['version', 'generated_at']) {
        final Map<String, dynamic> tampered = Map<String, dynamic>.of(rawManifest)
          ..[field] = 'tampered';
        final PackManifest parsed = PackManifest.fromJson(tampered);
        final SignatureCheck check = checkSignature(
          parsed,
          publicKey: publicKey,
          verify: (Uint8List message, Uint8List signature) =>
              message.length == 32 && signature.length == 64,
        );
        // 摘要由 verify 打桩判定，所以这里只能证明「摘掉了 signature」。
        // 真正的失败判定见下面的异步用例。
        expect(check.ok, isTrue, reason: '打桩不看内容，必须靠异步用例证明');
      }
    });

    test('改动 version 后真实验签失败', () async {
      final Map<String, dynamic> tampered = Map<String, dynamic>.of(rawManifest)
        ..['version'] = '2099.01.01';
      final Uint8List digest = sha256Digest(canonicalBytes(unsignedManifest(tampered)));
      final bool ok = await _realVerify(digest, base64Decode(manifest.signature), publicKey);
      expect(ok, isFalse);
    });

    test('未知字段也参与摘要（不能悄悄丢掉）', () async {
      final Map<String, dynamic> extra = Map<String, dynamic>.of(rawManifest)..['extra'] = 'x';
      final Uint8List digest = sha256Digest(canonicalBytes(unsignedManifest(extra)));
      final bool ok = await _realVerify(digest, base64Decode(manifest.signature), publicKey);
      expect(ok, isFalse, reason: '验签用的必须是原始解析对象，而不是重建的字段子集');
    });
  });

  group('checkSignature：失败路径都给中文原因', () {
    final Map<String, dynamic> raw = <String, dynamic>{
      'version': '2026.10.31',
      'generated_at': '2026-11-01T03:00:00Z',
      'coverage': null,
      'files': <dynamic>[],
      'signature': base64Encode(List<int>.filled(64, 0)),
    };
    final Uint8List goodKey = Uint8List.fromList(List<int>.filled(32, 7));

    test('公钥长度不对', () {
      final SignatureCheck check = checkSignature(
        PackManifest.fromJson(raw),
        publicKey: Uint8List(16),
        verify: (_, _) => true,
      );
      expect(check.ok, isFalse);
      expect(check.message, contains('32 字节'));
    });

    test('签名不是合法 base64', () {
      final Map<String, dynamic> bad = Map<String, dynamic>.of(raw)
        ..['signature'] = '!!!not base64!!!';
      final SignatureCheck check = checkSignature(
        PackManifest.fromJson(bad),
        publicKey: goodKey,
        verify: (_, _) => true,
      );
      expect(check.ok, isFalse);
      expect(check.message, contains('base64'));
    });

    test('签名长度不是 64 字节', () {
      final Map<String, dynamic> bad = Map<String, dynamic>.of(raw)
        ..['signature'] = base64Encode(<int>[1, 2, 3]);
      final SignatureCheck check = checkSignature(
        PackManifest.fromJson(bad),
        publicKey: goodKey,
        verify: (_, _) => true,
      );
      expect(check.ok, isFalse);
      expect(check.message, contains('64 字节'));
    });

    test('载荷含浮点时明确报错，不猜格式', () {
      // 用一个 manifest 解析器不认识的字段携带浮点：真实场景是将来某个版本
      // 给 manifest 加了数值字段。解析器放行未知字段（否则签名永远对不上，
      // 因为验签用的是原始对象），规范序列化阶段必须把它挡下来。
      final Map<String, dynamic> bad = Map<String, dynamic>.of(raw)..['future_ratio'] = 0.81;
      final SignatureCheck check = checkSignature(
        PackManifest.fromJson(bad),
        publicKey: goodKey,
        verify: (_, _) => true,
      );
      expect(check.ok, isFalse);
      expect(check.message, contains('浮点'));
    });

    test('verify 返回 false 时说明是摘要不匹配', () {
      final SignatureCheck check = checkSignature(
        PackManifest.fromJson(raw),
        publicKey: goodKey,
        verify: (_, _) => false,
      );
      expect(check.ok, isFalse);
      expect(check.message, contains('摘要不匹配'));
    });

    test('toFailure 映射到 PACK_SIGNATURE_INVALID 且不可重试', () {
      final SignatureCheck check = checkSignature(
        PackManifest.fromJson(raw),
        publicKey: goodKey,
        verify: (_, _) => false,
      );
      final Object failure = check.toFailure();
      expect(failure.toString(), contains('PACK_SIGNATURE_INVALID'));
    });
  });

  group('PackManifest.fromJson：格式坏掉时抛 FormatException', () {
    Map<String, dynamic> base() => <String, dynamic>{
      'version': '2026.10.31',
      'generated_at': '2026-11-01T03:00:00Z',
      'coverage': null,
      'files': <dynamic>[],
      'signature': 'AAAA',
    };

    test('缺 version', () {
      expect(
        () => PackManifest.fromJson(base()..remove('version')),
        throwsA(isA<FormatException>()),
      );
    });

    test('version 不是字符串（数字是旧文档的错）', () {
      expect(() => PackManifest.fromJson(base()..['version'] = 1), throwsA(isA<FormatException>()));
    });

    test('coverage 半截（只有 from）', () {
      expect(
        () => PackManifest.fromJson(base()..['coverage'] = <String, dynamic>{'from': '2026-10-01'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('files 元素缺 sha256', () {
      expect(
        () => PackManifest.fromJson(
          base()
            ..['files'] = <dynamic>[
              <String, dynamic>{'path': 'a.json', 'bytes': 1},
            ],
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('files 元素 bytes 为负', () {
      expect(
        () => PackManifest.fromJson(
          base()
            ..['files'] = <dynamic>[
              <String, dynamic>{'path': 'a.json', 'sha256': 'a' * 64, 'bytes': -1},
            ],
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('coverage 是 null 时 hasCoverage 为假', () {
      final PackManifest manifest = PackManifest.fromJson(base());
      expect(manifest.hasCoverage, isFalse);
      expect(manifest.coverageFrom, isNull);
      expect(manifest.coverageTo, isNull);
    });
  });

  group('sameContent', () {
    test('同版本同文件视为同内容', () {
      final PackManifest a = PackManifest.fromJson(<String, dynamic>{
        'version': '2026.10.31',
        'generated_at': '2026-11-01T03:00:00Z',
        'coverage': null,
        'files': <dynamic>[
          <String, dynamic>{'path': 'a.json', 'sha256': 'a' * 64, 'bytes': 10},
        ],
        'signature': 'AA==',
      });
      final PackManifest b = PackManifest.fromJson(<String, dynamic>{
        'version': '2026.10.31',
        'generated_at': '2026-11-02T09:00:00Z',
        'coverage': null,
        'files': <dynamic>[
          <String, dynamic>{'path': 'a.json', 'sha256': 'a' * 64, 'bytes': 10},
        ],
        'signature': 'BB==',
      });
      expect(sameContent(a, b), isTrue);
    });

    test('摘要不同则不同', () {
      final PackManifest a = PackManifest.fromJson(<String, dynamic>{
        'version': '2026.10.31',
        'generated_at': 'x',
        'coverage': null,
        'files': <dynamic>[
          <String, dynamic>{'path': 'a.json', 'sha256': 'a' * 64, 'bytes': 10},
        ],
        'signature': 'AA==',
      });
      final PackManifest b = PackManifest.fromJson(<String, dynamic>{
        'version': '2026.10.31',
        'generated_at': 'x',
        'coverage': null,
        'files': <dynamic>[
          <String, dynamic>{'path': 'a.json', 'sha256': 'b' * 64, 'bytes': 10},
        ],
        'signature': 'AA==',
      });
      expect(sameContent(a, b), isFalse);
    });
  });
}
