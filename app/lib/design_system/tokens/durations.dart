/// 动效时长。`docs/UI-DESIGN.md` §7.1。
///
/// 为什么用 `Duration` 常量而不是毫秒 int：调用方几乎总是要传给
/// `AnimationController(duration:)` 或 `Tween`，直接给 `Duration` 少一次换算，
/// 也少一次「这里到底是 ms 还是 s」的误读。
library;

/// 动效时长。
abstract final class AppDurations {
  /// 150ms。小状态切换：按下反馈、Chip 选中。
  static const Duration fast = Duration(milliseconds: 150);

  /// 250ms。默认时长：展开、淡入淡出。
  static const Duration base = Duration(milliseconds: 250);

  /// 350ms。大幅位移：面板弹出、页面元素重排。
  static const Duration slow = Duration(milliseconds: 350);

  /// 180ms。离场。**比入场快**——离开不需要被看清楚。
  static const Duration exit = Duration(milliseconds: 180);

  /// 100ms。系统开启「减弱动画」时唯一保留的淡变时长（§7.3）。
  static const Duration reducedMotion = Duration(milliseconds: 100);
}
