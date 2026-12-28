// 刷新节奏。`docs/UI-DESIGN.md` §3.1/§3.2 的纯函数层，要求 100% 单测。
//
// 这里只算**什么时候该刷**，不发请求、不碰 Widget。真正的计时与取消在
// `refresh_scheduler.dart`，失败退避的状态也在那里（它需要记住连续失败次数）。
//
// 纯 Dart：不 import `flutter/*`。

import 'dart:math' as math;

/// 各场景的刷新周期（`docs/UI-DESIGN.md` §3.1 表格的逐行翻译）。
enum RefreshScene {
  /// 线路详情（轨线或地图视图）：15s。
  routeDetail,

  /// 线路分析页：15s。
  routeAnalysis,

  /// 首页 · 收藏：25s + 0–5s 抖动。
  homeFavorites,

  /// 首页 · 附近：25s + 0–5s 抖动。
  homeNearby,

  /// 首页 · 对比：25s + 0–5s 抖动。
  homeCompare,

  /// 站点详情：25–30s，取中值 28s。
  stationDetail,

  /// 前台全图路况：每分钟切换一次瓦片版本，不轮询公交接口。
  networkTraffic,
}

/// 刷新节奏策略。
final class RefreshPolicy {
  const RefreshPolicy._({
    required this.baseInterval,
    required this.jitter,
    required this.requestsPerCycle,
  });

  /// 基础周期。
  final Duration baseInterval;

  /// 抖动上限（0 表示无抖动）。
  final Duration jitter;

  /// 一个周期内最多发出几个请求。只用于断言与日志，不驱动调度。
  final int requestsPerCycle;

  /// 场景 → 策略。
  static RefreshPolicy of(RefreshScene scene) => switch (scene) {
    RefreshScene.routeDetail => const RefreshPolicy._(
      baseInterval: Duration(seconds: 15),
      jitter: Duration.zero,
      requestsPerCycle: 2, // 候车站 ETA + 本方向车辆位置，串行
    ),
    RefreshScene.routeAnalysis => const RefreshPolicy._(
      baseInterval: Duration(seconds: 15),
      jitter: Duration.zero,
      requestsPerCycle: 2,
    ),
    RefreshScene.homeFavorites => const RefreshPolicy._(
      baseInterval: Duration(seconds: 25),
      jitter: Duration(seconds: 5),
      requestsPerCycle: 3, // 可见卡片 + 下方 1 张，同时提交、限流器串行放行
    ),
    RefreshScene.homeNearby => const RefreshPolicy._(
      baseInterval: Duration(seconds: 25),
      jitter: Duration(seconds: 5),
      requestsPerCycle: 1, // 只查最近一站
    ),
    RefreshScene.homeCompare => const RefreshPolicy._(
      baseInterval: Duration(seconds: 25),
      jitter: Duration(seconds: 5),
      requestsPerCycle: 3,
    ),
    RefreshScene.stationDetail => const RefreshPolicy._(
      baseInterval: Duration(seconds: 28),
      jitter: Duration(seconds: 2),
      requestsPerCycle: 4, // 每条经停线路方向一次，同时提交、限流器串行放行
    ),
    RefreshScene.networkTraffic => const RefreshPolicy._(
      baseInterval: Duration(minutes: 1),
      jitter: Duration.zero,
      requestsPerCycle: 0, // 调度器只更新版本；实际图片数取决于视口。
    ),
  };

  /// 第 [cycle] 个周期该等多久。
  ///
  /// 抖动范围 `[0, jitter]`，由 `random` 决定。**同一周期的抖动只算一次**：
  /// 若每帧都摇一个新值，周期就永远对不齐，也就无法断言「25s 刷一次」。
  Duration delayFor(int cycle, math.Random random) {
    if (jitter == Duration.zero) return baseInterval;
    final int extraMs = random.nextInt(jitter.inMilliseconds + 1);
    return baseInterval + Duration(milliseconds: extraMs);
  }

  /// 连续失败 [consecutiveFailures] 次后的周期。
  ///
  /// `docs/UI-DESIGN.md` §3.2「失败退避」：**周期翻倍，上限 60s**。
  /// 第 1 次失败不翻倍 —— 文档说的是「连续失败时」，一次偶发超时立刻把周期
  /// 拉长会让用户在网络抖动后看到的全是旧数据。
  Duration backoffAfter(int consecutiveFailures) {
    if (consecutiveFailures <= 1) return baseInterval;
    final int doublings = consecutiveFailures - 1;
    // 先算倍数再乘，避免 Duration * 大数时溢出成负数。
    final int multiplier = 1 << math.min(doublings, 20);
    final int capped = math.min(baseInterval.inMilliseconds * multiplier, 60000);
    return Duration(milliseconds: capped);
  }

  /// 手动刷新（点胶囊 / 下拉）的去重窗口：3s 内的重复触发合并为一次。
  static const Duration manualDedupWindow = Duration(seconds: 3);

  /// 用户操作（切换候车站、手动刷新）后是否该重置计时。
  ///
  /// 文档：「切换候车站或换向时立即请求，并重置计时」。恒为真，单列出来是
  /// 为了让调用点读起来是「按文档做的」，而不是我随手写的。
  bool get resetsTimerOnUserAction => true;
}
