import 'dart:convert';

import 'package:test/test.dart';

import 'package:puretransit/core/endpoint/endpoint_vault.dart';
import 'package:puretransit/core/endpoint/vault_codec.dart';
import 'package:puretransit/core/endpoint/vault_data.dart';

/// 造一组分片：把 [plaintext] 按 [shardCount] 段切分并用 [mask] 异或。
///
/// 这段逻辑与 `pipeline/tools/gen_vault.dart` 的 `_encode` 必须一致 ——
/// 测试用它验证「生成器 → 编解码器」这条链路，而不是只验证编解码器自洽。
/// 若两边都写错成同一种错误，这里发现不了；所以另有一条用例直接写死
/// 期望字节，见 `assembleVaultBytes: 手算基线`。
///
/// **必须先 `utf8.encode`**：明文里有中文时，按 UTF-16 code unit 切分
/// 会把一个字符劈成两半，还原后再解码必然失败。生成器用的就是
/// `utf8.encode`，测试必须同口径。
List<List<int>> _encodeForTest(String plaintext, List<int> mask, {int shardCount = 3}) {
  final raw = utf8.encode(plaintext);
  final per = (raw.length + shardCount - 1) ~/ shardCount;
  final shards = <List<int>>[];
  var base = 0;
  for (var k = 0; k < shardCount; k++) {
    final start = k * per;
    if (start >= raw.length) {
      shards.add(<int>[]);
      continue;
    }
    final end = start + per > raw.length ? raw.length : start + per;
    final shard = <int>[];
    for (var g = start; g < end; g++) {
      shard.add(raw[g] ^ mask[(base + (g - start) + 7 * k) % mask.length]);
    }
    shards.add(shard);
    base += shard.length;
  }
  return shards;
}

void main() {
  group('assembleVaultBytes: 手算基线', () {
    test('assembleVaultBytes: 单段单字节的异或结果与手算一致', () {
      // 明文 0x41 ('A')，掩码 0x01，第 0 段第 0 字节用 mask[0]。
      // 0x41 ^ 0x01 = 0x40。期望字节写死，防止编解码器同错。
      final bytes = assembleVaultBytes(
        shards: <List<int>>[
          <int>[0x40],
        ],
        mask: <int>[0x01],
      );
      expect(bytes, <int>[0x41]);
    });

    test('assembleVaultBytes: 第 1 段按步长 7 取掩码', () {
      // 掩码长度 8，值 = 下标。第 0 段 1 字节用 mask[0]=0；
      // 第 1 段 base=1，第 0 字节用 mask[(1 + 0 + 7) % 8] = mask[0] = 0。
      // 用全 0 掩码时异或等于恒等，直接读出明文。
      final bytes = assembleVaultBytes(
        shards: <List<int>>[
          <int>[0x41],
          <int>[0x42],
        ],
        mask: List<int>.filled(8, 0),
      );
      expect(bytes, <int>[0x41, 0x42]);
    });

    test('assembleVaultBytes: 掩码非零时步长 7 生效', () {
      // 掩码全 1。第 0 段 mask[(0+0+0)%4]=1 → 明文 = 0x40 ^ 1 = 0x41。
      // 第 1 段 base=1，mask[(1+0+7)%4]=mask[0]=1 → 0x43 ^ 1 = 0x42。
      // 若实现漏了步长 7，第 1 段会用 mask[1]=1，结果相同 —— 所以
      // 掩码必须让不同下标取不同值才能区分，这里用 [1,2,4,8]：
      // 第 1 段 mask[(1+0+7)%4]=mask[0]=1，漏步长则 mask[1]=2，结果不同。
      final bytes = assembleVaultBytes(
        shards: <List<int>>[
          <int>[0x41 ^ 1],
          <int>[0x42 ^ 1],
        ],
        mask: <int>[1, 2, 4, 8],
      );
      expect(bytes, <int>[0x41, 0x42]);
    });
  });

  group('decodeVault: 往返', () {
    test('decodeVault: 三段分片还原出原文', () {
      const plaintext = 'https://example.invalid/Api.do';
      final mask = List<int>.generate(64, (i) => (i * 37 + 11) & 0xFF);
      final shards = _encodeForTest(plaintext, mask);
      expect(shards.length, 3);
      expect(decodeVault(shards: shards, mask: mask), plaintext);
    });

    test('decodeVault: 一段与七段都能还原同一明文', () {
      const plaintext = 'https://example.invalid/x';
      final mask = List<int>.generate(32, (i) => (i * 7 + 3) & 0xFF);
      for (final count in <int>[1, 2, 3, 5, 7]) {
        final shards = _encodeForTest(plaintext, mask, shardCount: count);
        expect(
          decodeVault(shards: shards, mask: mask),
          plaintext,
          reason: '切 $count 段时应还原同一明文',
        );
      }
    });

    test('decodeVault: 末段较短时也能还原', () {
      // 长度 10 切 3 段 → 4/4/2，末段短于前两段。
      const plaintext = '0123456789';
      final mask = List<int>.generate(16, (i) => (i * 5 + 1) & 0xFF);
      final shards = _encodeForTest(plaintext, mask);
      expect(shards.map((s) => s.length).toList(), <int>[4, 4, 2]);
      expect(decodeVault(shards: shards, mask: mask), plaintext);
    });

    test('decodeVault: 中文按 UTF-8 字节切分后能还原', () {
      const plaintext = '问津净途公交/ApiData.do?cmd=104';
      final mask = List<int>.generate(48, (i) => (i * 13 + 7) & 0xFF);
      final shards = _encodeForTest(plaintext, mask);
      // 中文占 3 字节，切分点必然落在字符中间 —— 只要能还原，
      // 就证明整条链路按字节处理而不是按字符。
      expect(decodeVault(shards: shards, mask: mask), plaintext);
    });

    test('decodeVault: 按字符切分（错误的做法）会被 UTF-8 解码拒绝', () {
      // 反例：用 codeUnits 切分中文，还原后字节不是合法 UTF-8 序列。
      // 这条用例锁住「必须 utf8.encode」这个约束，防止后来者改回去。
      const plaintext = '贵阳';
      final mask = List<int>.filled(16, 0);
      final per = (plaintext.codeUnits.length + 2) ~/ 3;
      final shards = <List<int>>[];
      for (var k = 0; k < 3; k++) {
        final start = k * per;
        final end = start + per > plaintext.codeUnits.length
            ? plaintext.codeUnits.length
            : start + per;
        shards.add(
          start >= plaintext.codeUnits.length ? <int>[] : plaintext.codeUnits.sublist(start, end),
        );
      }
      expect(() => decodeVault(shards: shards, mask: mask), throwsA(isA<StateError>()));
    });
  });

  group('decodeVault: 损坏输入', () {
    test('decodeVault: 空分片列表抛 StateError', () {
      expect(() => decodeVault(shards: <List<int>>[], mask: <int>[1]), throwsA(isA<StateError>()));
    });

    test('decodeVault: 空掩码抛 StateError', () {
      expect(
        () => decodeVault(
          shards: <List<int>>[
            <int>[1],
          ],
          mask: <int>[],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('decodeVault: 任一分片为空抛 StateError', () {
      expect(
        () => decodeVault(
          shards: <List<int>>[
            <int>[1],
            <int>[],
          ],
          mask: <int>[1],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('decodeVault: 非法 UTF-8 抛 StateError 而非 FormatException', () {
      // 0xFF 不是合法 UTF-8 起始字节。
      expect(
        () => decodeVault(
          shards: <List<int>>[
            <int>[0xFF, 0xFE],
          ],
          mask: <int>[0],
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('EndpointVault', () {
    test('EndpointVault: 未生成时 reveal 抛 StateError 而不是返回假 URL', () {
      if (vaultGenerated) {
        // 生成器已跑过，这条不适用；换验「已生成则解出的是一个像样的 URL」。
        //
        // 为什么不直接断言等于某个字符串：那会把端点明文写进测试文件，
        // 既违反 R1，也让「端点轮换后测试必红」变成噪声。这里只锁住形态：
        // 有 scheme、有主机、有路径、没有空白 —— 这四条任一不成立都说明
        // 分片或掩码写坏了，而不是上游改了什么。
        final String revealed = EndpointVault.reveal();
        expect(revealed, isNotEmpty);
        expect(revealed, contains('://'));
        expect(revealed.split('://').last, contains('/'));
        expect(revealed, isNot(contains(' ')));
        expect(revealed, isNot(contains('\n')));
        // 解出的串里不得残留 UTF-8 替换字符：那说明掩码与分片版本不匹配，
        // 却恰好没触发 decodeVault 的严格解码（例如长度刚好对得上）。
        expect(revealed, isNot(contains('\uFFFD')));
        return;
      }
      expect(EndpointVault.isGenerated, isFalse);
      expect(
        () => EndpointVault.reveal(),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('端点尚未生成'))),
      );
    });

    test('EndpointVault: tag 只含短标记不含域名', () {
      final tag = EndpointVault.tag();
      expect(tag, startsWith('ep'));
      // tag 是给人看的一句「用的是哪份包」，里面不该夹带任何定位信息：
      // 一个点就是域名的一部分，一条斜杠就是路径的一部分。
      expect(tag, isNot(contains('.')));
      expect(tag, isNot(contains('/')));
    });

    test('EndpointVault: 源码中不出现明文域名', () {
      // 红线 R1 的静态检查：源码文件里不得有完整域名。
      // 这里不读文件（core/ 不碰 dart:io），改由 CI 的 redline job 检查
      // （见 .github/workflows/ci.yml）。本用例只锁住 tag 的形态。
      expect(EndpointVault.tag(), matches(RegExp(r'^ep\d+$')));
    });
  });
}
