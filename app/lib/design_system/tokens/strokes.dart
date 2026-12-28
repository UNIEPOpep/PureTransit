/// 线宽与尺寸。`docs/UI-DESIGN.md` §5.4。
///
/// 线宽与尺寸分两个类：`AppStrokes` 是描边/线条，`AppSizes` 是控件尺寸。
/// 混在一起会让「焦点环外扩 2」和「图标 20」看起来同一类，实际上前者是
/// 描边参数、后者是布局参数，改动的触发条件完全不同。
library;

/// 描边与线条宽度（dp）。
abstract final class AppStrokes {
  /// 1dp。分割线、卡片描边。
  static const double hairline = 1;

  /// 2dp。焦点环宽度。
  static const double focus = 2;

  /// 2dp。焦点环与控件之间的间隙（外扩）。
  static const double focusOffset = 2;

  /// 3dp。轨线主干（纵向轨线用）。
  static const double rail = 3;

  /// 10dp。横向轨线的**色带**宽度。
  ///
  /// 2026-12-13 由 3dp 的细线改成色带（用户原话：「学掌上公交」）。掌上公交的
  /// 横向轨线是一条宽色带，路况颜色填满整条带宽，站序文字压在上方 —— 细线
  /// 只能靠线的颜色表达路况，一屏看下来几乎看不出绿和橙的差别。
  static const double railBand = 10;

  /// 2dp。轨线上的方向箭头（纵向）。
  static const double railArrow = 2;

  /// 1.6dp。色带里的白色方向箭头。
  ///
  /// 比 [railArrow] 细一点：白箭头压在彩带上，2dp 会在 10dp 带宽里显得臃肿，
  /// 把「›」糊成一坨。
  static const double railBandArrow = 1.6;

  /// 5dp。地图线路。
  static const double mapRoute = 5;

  /// 2dp。地图线路两侧的衬底。
  static const double mapCasing = 2;

  /// 14dp。共线走廊底衬。
  static const double sharedCorridor = 14;
}

/// 控件尺寸（dp）。
abstract final class AppSizes {
  /// 48dp。无障碍最小触控目标（Material 与 WCAG 2.5.5 的共同下限）。
  static const double minTouchTarget = 48;

  /// 16dp。小图标。
  static const double iconSmall = 16;

  /// 20dp。中图标，最常用。
  static const double iconMedium = 20;

  /// 24dp。大图标，导航/主操作。
  static const double iconLarge = 24;

  /// 24dp。地图上车辆胶囊的高度。
  static const double vehiclePillHeight = 24;

  /// 18dp。候车站标记外环直径。
  static const double stopRingOuter = 18;

  /// 10dp。候车站标记内环直径。
  static const double stopRingInner = 10;
}
