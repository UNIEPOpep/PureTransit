// 新鲜度判定。`docs/UI-DESIGN.md` §3.2 / §6.4 的纯函数层，要求 100% 单测。
//
// 一件事：**数据有多旧**。它不判断「为什么旧」（网络失败、页面隐藏、
// 用户没刷新），那是 RefreshPolicy 与 FailurePresenter 的事。
//
// 纯 Dart：不 import `flutter/*`，时间由调用方给（`Clock` 可选注入）。

/// ETA 的新鲜度档位。
///
/// 阈值出自 `docs/UI-DESIGN.md` §3.2「陈旧阈值」：ETA 用 `computedAt`。
/// 文档只给了「陈旧」这一档的呈现要求（数字降为 textSecondary、显示
/// 「数据更新于 X 分钟前」），没有给具体秒数门槛 —— 门槛取**一个刷新周期的
/// 两倍**（线路详情 15s → 30s；首页 25s → 50s，取整 60s）。这里用两个常量
/// 表达，页面按自己的周期选，避免把 15s 页面的阈值套到 25s 页面上。
final class FreshnessPolicy {
  const FreshnessPolicy({required this.staleAfter});

  /// 超过这个时长就算陈旧。建议传「刷新周期的 2 倍」。
  final Duration staleAfter;

  /// 线路详情 / 分析页：15s 周期 → 30s 判陈旧。
  static const FreshnessPolicy realtime = FreshnessPolicy(staleAfter: Duration(seconds: 30));

  /// 首页收藏 / 附近 / 对比：25s 周期 → 50s 判陈旧。
  static const FreshnessPolicy home = FreshnessPolicy(staleAfter: Duration(seconds: 50));

  /// 站点详情：25–30s 周期 → 60s 判陈旧。
  static const FreshnessPolicy station = FreshnessPolicy(staleAfter: Duration(seconds: 60));

  /// 距 [computedAt] 有多久。[now] 早于 [computedAt]（时钟回拨）时按 0 处理：
  /// 负数年龄会让「X 分钟前」变成「-3 分钟前」。
  Duration ageOf(DateTime computedAt, DateTime now) {
    final Duration age = now.difference(computedAt);
    return age.isNegative ? Duration.zero : age;
  }

  /// 是否陈旧。
  bool isStale(DateTime computedAt, DateTime now) => ageOf(computedAt, now) > staleAfter;

  /// 「数据更新于 X 分钟前」里的 X。
  ///
  /// 不足 1 分钟写「刚刚」：写「0 分钟前」既不像人话，也和「0 分钟」的
  /// 禁忌口径撞车（`docs/PRODUCT.md:50`）。
  String ageText(DateTime computedAt, DateTime now) {
    final Duration age = ageOf(computedAt, now);
    if (age.inSeconds < 60) return '刚刚';
    if (age.inMinutes < 60) return '${age.inMinutes} 分钟前';
    if (age.inHours < 24) return '${age.inHours} 小时前';
    return '${age.inDays} 天前';
  }
}

/// 车辆位置的新鲜度。见 `docs/DATA-CONTRACT.md` 与 `docs/UI-DESIGN.md` §3.2。
enum VehicleFreshness {
  /// ≤30s：正常实时。
  live,

  /// >30s 且 ≤90s：稍旧，仍可当实时显示（可加弱化标注）。
  recent,

  /// >90s 且 ≤5min：显示具体更新时间，**不再冒充实时位置**。
  timestamped,

  /// >5min：不得作为实时位置展示（`docs/UI-DESIGN.md` §3.2）。
  expired,
}

/// 按 `observedAt` 判车辆位置新鲜度。
///
/// 阈值是文档钉死的硬数：30s / 90s / 5min。**不要**改成「3 倍周期」之类的
/// 相对值 —— 130 行的原文写的是秒。
VehicleFreshness vehicleFreshness(DateTime observedAt, DateTime now) {
  final Duration age = now.difference(observedAt);
  // 时钟回拨或未来时间戳（上游时钟比设备快）按最新处理：它至少是刚采到的。
  if (age.isNegative) return VehicleFreshness.live;
  if (age <= const Duration(seconds: 30)) return VehicleFreshness.live;
  if (age <= const Duration(seconds: 90)) return VehicleFreshness.recent;
  if (age <= const Duration(minutes: 5)) return VehicleFreshness.timestamped;
  return VehicleFreshness.expired;
}

/// 车辆位置能否画在地图上。
bool isVehiclePositionDisplayable(DateTime observedAt, DateTime now) =>
    vehicleFreshness(observedAt, now) != VehicleFreshness.expired;
