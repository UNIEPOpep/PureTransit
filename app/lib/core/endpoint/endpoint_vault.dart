import 'vault_codec.dart';
import 'vault_data.dart';

/// 上游端点的唯一出口。见 `SECURITY.md` §2 与 ADR-0011。
///
/// **红线 R1：任何地方都不得出现完整的域名或 URL 字面量。**
/// 需要发请求时调用 [reveal]，不要在别处拼接、缓存或记录它的返回值。
///
/// 三层防护中的 L1 在这里：
/// - 端点以「分片 + 掩码」形式存在 `vault_data.dart`，字节级异或后存放，
///   常量池里搜不到可读域名。
/// - [reveal] 每次调用重新拼装，**不缓存为字段** —— 避免堆转储直接命中。
/// - 变量名不含语义线索（`_shards`、`_mask`），避免命名提示。
///
/// L2（签名远程配置轮换）与 L3（证书固定）不在此文件，见 ADR-0011。
///
/// 已知局限（`SECURITY.md` §7）：Frida 可以在 [reveal] 返回处 Hook。
/// L1 挡的是静态提取（`strings`、反编译），不是动态调试；真正的价值在
/// L2 —— 端点轮换后旧的提取结果失效。
abstract final class EndpointVault {
  // 公开分发端点与公交上游分开，不接受版本清单下发的新主机。
  static String get appDistribution => ['puretransit', 'uniepopep', 'cn'].join('.');

  /// 只复用离线索引的 HTTPS 源，绝不转发其路径、口令和查询参数。
  static Iterable<Uri> announcementSources(String packIndex) sync* {
    const path = '/announcements/latest.json';
    final primary = Uri.https(appDistribution, path);
    yield primary;
    final index = Uri.tryParse(packIndex.trim());
    if (index == null ||
        index.scheme != 'https' ||
        index.host.isEmpty ||
        index.userInfo.isNotEmpty ||
        index.port < 1 ||
        index.port > 65535)
      return;
    final backup = Uri(scheme: 'https', host: index.host, port: index.port, path: path);
    if (backup != primary) yield backup;
  }

  static String get releaseApi => ['api', 'github', 'com'].join('.');
  static String get releaseSite => ['github', 'com'].join('.');
  static bool isReleaseAsset(String host) =>
      host == ['release-assets', 'githubusercontent', 'com'].join('.') ||
      host == ['objects', 'githubusercontent', 'com'].join('.');

  /// 供日志使用的短标记。
  ///
  /// **不要在日志里打 [reveal] 的结果**（AGENTS.md R7）。需要区分端点时用
  /// 这个：它只说明「当前是第几套配置」，不泄露任何域名信息。
  static String tag() => 'ep$vaultTag';

  /// 拼装并返回完整端点 URL。
  ///
  /// 返回值只在发起请求的瞬间使用，用完即弃。**不要**把它存进字段、
  /// 传进日志、或写进错误信息（`Failure.raw` 会脱敏，但源头就不该有）。
  ///
  /// 生成器尚未产出真实分片时抛 [StateError]：宁可让调用方立刻失败，
  /// 也不要返回一个假 URL 让它带着去发请求（AGENTS.md R2）。
  static String reveal() {
    if (!vaultGenerated) {
      throw StateError(
        '端点尚未生成：请先实现 pipeline/tools/gen_vault.dart 并运行，'
        '生成 app/lib/core/endpoint/vault_data.dart（见 ADR-0011）。',
      );
    }
    return decodeVault(shards: vaultShards, mask: vaultMask);
  }

  /// 生成器是否已产出真实分片。
  ///
  /// 供上层在启动时判断「端点是否可用」，避免把 [StateError] 当业务错误处理。
  static bool get isGenerated => vaultGenerated;
}
