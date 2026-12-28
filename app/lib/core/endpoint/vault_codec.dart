/// L1 端点分片的拼装算法。见 `SECURITY.md` §2 与 ADR-0011 §L1。
///
/// 这个文件**刻意不含任何端点数据**：它只是算法。真实分片在
/// `vault_data.dart`（由 `pipeline/tools/gen_vault.dart` 生成）。
///
/// 把算法与数据分开，是为了让算法能被单元测试覆盖 —— 测试里用合成
/// 分片验证往返，不需要真实域名，也就不违反红线 R1。
library;

import 'dart:convert';

/// 相邻分片之间掩码的步长。
///
/// 改动它会让已生成的 `vault_data.dart` 全部失效，必须同时重新生成。
/// 值 7 来自 ADR-0011 的参考实现。
const int vaultShardStride = 7;

/// 把若干分片按掩码异或还原成原始字节。
///
/// 分片按顺序首尾相接构成完整明文；第 `k` 段的第 `i` 个字节，
/// 用的是掩码下标 `(base + i + vaultShardStride * k) % mask.length`，
/// 其中 `base` 是前面所有分片的长度之和。
///
/// **为什么用 `base` 而不是段内下标**：这样「把同一段明文切成几段」
/// 不影响结果 —— 切成 1 段、3 段还是 7 段，还原出的字节完全相同。
/// 生成器因此可以自由调整分片数量而无需改动本算法。
///
/// 任一分片为空、或掩码为空时抛 [StateError]：那是构建产物损坏，
/// 不是运行时输入错误，应当立刻暴露（AGENTS.md R10）。
List<int> assembleVaultBytes({required List<List<int>> shards, required List<int> mask}) {
  if (shards.isEmpty) {
    throw StateError('分片列表为空：vault_data.dart 尚未生成（见 ADR-0011）。');
  }
  if (mask.isEmpty) {
    throw StateError('掩码为空：vault_data.dart 已损坏。');
  }
  for (var k = 0; k < shards.length; k++) {
    if (shards[k].isEmpty) {
      throw StateError('第 $k 段分片为空：vault_data.dart 已损坏。');
    }
  }

  final bytes = <int>[];
  var base = 0;
  for (var k = 0; k < shards.length; k++) {
    final shard = shards[k];
    for (var i = 0; i < shard.length; i++) {
      bytes.add(shard[i] ^ mask[(base + i + vaultShardStride * k) % mask.length]);
    }
    base += shard.length;
  }
  return bytes;
}

/// [assembleVaultBytes] 的字符串版本：拼装后按 UTF-8 解码。
///
/// 解码失败说明分片与掩码版本不匹配（例如生成器改过切分规则但没重新生成），
/// 抛 [StateError] 并带上原因，不返回半截字符串。
String decodeVault({required List<List<int>> shards, required List<int> mask}) {
  final bytes = assembleVaultBytes(shards: shards, mask: mask);
  try {
    return utf8.decode(bytes);
  } on FormatException catch (e) {
    throw StateError(
      '端点分片解码失败，vault_data.dart 与 vault_codec.dart 版本不一致？'
      '（${e.message}）',
    );
  }
}
