// 离线数据包在线更新端口（ADR-0013 阶段二）。
//
// 为什么放 `domain/repositories/`：与 [LocationSource] 同一理由（R3）——
// `features/settings/` 只认这里的纯 Dart 类型，不 import `data/`，
// 网络下载（dio）、磁盘读写与 Drift 导入全部在 `data/staticpack/` 内完成。
//
// 纯 Dart：不 import `flutter/*`、`dio`、`drift`（AGENTS.md R3）。

import '../../core/error/failure.dart';

/// 未配置远端清单地址（构建时没有注入 `PACK_MANIFEST_URL`）。
const String packUpdateNotConfiguredCode = 'PACK_UPDATE_NOT_CONFIGURED';

/// 一次「检查并安装更新」的可能结果。
sealed class PackUpdateResult {
  const PackUpdateResult();
}

/// 远端有可用的签名包，且已通过验签、SHA-256 校验并事务导入。
final class PackUpdateInstalled extends PackUpdateResult {
  const PackUpdateInstalled({
    required this.version,
    required this.routeCount,
    required this.stopCount,
  });

  /// 新安装的包版本（`yyyy.mm.dd`）。
  final String version;

  /// 导入后的线路方向条数与站点条数。
  final int routeCount;
  final int stopCount;
}

/// 远端包版本不高于本机生效版本（或版本格式无法判定新旧时保守视为无需更新）。
final class PackUpdateUpToDate extends PackUpdateResult {
  const PackUpdateUpToDate({required this.currentVersion});

  final String currentVersion;
}

/// 检查或安装失败；当前可用旧包保持不变（ADR-0010 / UI-DESIGN §4.7）。
final class PackUpdateFailed extends PackUpdateResult {
  const PackUpdateFailed(this.failure);

  final Failure failure;

  /// 是否是「本构建未配置更新地址」（UI 据此保持禁用态，不伪装成网络错误）。
  bool get isNotConfigured => failure.code == packUpdateNotConfiguredCode;
}

/// 检查远端版本清单并安装更新包的端口。
///
/// 实现方必须遵守（R10）：
/// - 只返回 [PackUpdateResult] 子类，不向 UI 抛裸异常；
/// - 所有失败转为 [PackUpdateFailed]（内部携带脱敏后的 `Failure`）；
/// - 验签、SHA-256 或事务导入失败时，本机旧包数据不得丢失或被部分覆盖。
abstract interface class PackUpdatePort {
  /// 当前已配置远端清单地址、可以发起检查。为 `false` 时 UI 禁用按钮并说明原因。
  bool get isConfigured;

  /// 拉取版本清单 → 版本比较 → 下载变化文件 → 走统一 `PackInstaller` 验签导入。
  Future<PackUpdateResult> checkAndInstall();
}
