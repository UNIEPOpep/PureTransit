/// 字阶。`docs/UI-DESIGN.md` §5.3。
///
/// 三条硬性约定，都写进 `tokens_test.dart` 了：
///
/// 1. **显式行高**：每个 `TextStyle` 都给 `height`。依赖字体默认行高会让
///    同一段文字在 Android / iOS / 不同字号下基线漂移。
/// 2. **`TextLeadingDistribution.even`**：行高盒均匀分布在文字上下，中文
///    才不会「上紧下松」。
/// 3. **`tnum` 只给数字**：`tnum`（tabular figures）让每个数字等宽，
///    倒计时跳秒时不会左右抖。正文用比例数字更好读，所以**不加**。
///
/// 不指定 `fontFamily`：设计要的是系统字体（Android 上是 Roboto +
/// Noto Sans CJK SC）。写死字体名会在系统缺字时回退到无衬线默认，
/// 且中文与西文混排的字重会不一致。
library;

import 'package:flutter/painting.dart';

/// 字阶。
abstract final class AppTypeScale {
  /// 32/38 Bold，`tnum`，字距 -0.5，缩放上限 1.5×。
  ///
  /// 线路详情顶部双栏 ETA 的主数字。
  ///
  /// 2026-12-11 由 40/44 降到 32/38：真机验收时 40pt 的中文/数字占满半屏
  /// （用户原话「雷霆大字」）。32pt 仍明显大于正文，但留得下「分钟」单位
  /// 与车号在同一张卡片里，不必靠 `FittedBox` 缩到不可读。
  static const TextStyle etaHero = TextStyle(
    fontSize: 32,
    height: 38 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 15/20 SemiBold。「分钟」单位。
  static const TextStyle etaUnit = TextStyle(
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 15/20 SemiBold，`tnum`。「3 站」。
  static const TextStyle etaStops = TextStyle(
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 20/24 SemiBold，`tnum`。收藏卡、列表里的行内 ETA。
  static const TextStyle etaInline = TextStyle(
    fontSize: 20,
    height: 24 / 20,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 22/28 Bold，`tnum`。线路名。
  static const TextStyle routeTitle = TextStyle(
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 20/28 Bold。**城市名 / 页面级主标题**，不加 `tnum`。
  ///
  /// 为什么不复用 [routeTitle]：那次是为「线路名」定义的 22/28 Bold **且带
  /// `tnum`**（线路号要等宽对齐）。城市名是中文，等宽数字对中文宽度没有意义。
  /// 为什么不复用 `etaHero`（32/38）：那是 ETA 主数字的字阶，一进首页就是
  /// 两个字压满屏宽（2026-12-11 真机缺陷）。
  ///
  /// **2026-12-12 由 24/32 降到 20/28**（用户 m17337 第二次指出「'贵阳'那两个
  /// 字那么大你觉得好看吗」）：24pt 仍比小节标题（[title] 20pt）大一档，在
  /// 「城市只是上下文」的位置上依然抢戏。降到与 [title] **同字号**后，层级
  /// 只由字重区分（Bold vs SemiBold）—— 这也是 trackr 的做法。
  ///
  /// 顺带修掉一处文档违规：这个 token 此前**不在** `docs/UI-DESIGN.md` §5.3
  /// 的字阶表里（`grep cityTitle docs/UI-DESIGN.md` 零命中），属于代码自造
  /// 的 token。现已补进文档表。
  static const TextStyle cityTitle = TextStyle(
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w700,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 20/28 SemiBold。页面标题。
  static const TextStyle title = TextStyle(
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 15/22 SemiBold。强调正文。
  static const TextStyle bodyStrong = TextStyle(
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 15/22 Regular。正文。
  static const TextStyle body = TextStyle(
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 14/18 Regular。轨线站名（未选中）。
  static const TextStyle railStop = TextStyle(
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 14/18 SemiBold。轨线站名（当前候车站）。
  static const TextStyle railStopActive = TextStyle(
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 16/22 Medium，`tnum`。发车时刻网格。
  static const TextStyle timeGrid = TextStyle(
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 13/16 Bold，`tnum`。线路徽标。
  static const TextStyle badge = TextStyle(
    fontSize: 13,
    height: 16 / 13,
    fontWeight: FontWeight.w700,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  /// 13/18 Medium。Chip、小按钮。
  static const TextStyle label = TextStyle(
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// 12/16 Regular，`tnum`。时间、样本量、车号。**全局最小字号**。
  static const TextStyle caption = TextStyle(
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );
}
