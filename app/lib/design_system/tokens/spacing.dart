/// 间距刻度。`docs/UI-DESIGN.md` §5.4。
///
/// 刻度只有 4 / 8 / 12 / 16 / 24 / 32 六档。**不要在别处写裸数字**——需要
/// 一个文档里没有的间距时，先问「是不是设计该多一档」，而不是就地加个 10。
/// 节奏感来自「少而固定」，不是来自「每个地方都刚好」。
library;

/// 间距。
abstract final class AppSpacing {
  /// 4dp。图标与文字的最小间隙。
  static const double xs = 4;

  /// 8dp。徽标内边距、紧凑堆叠。
  static const double sm = 8;

  /// 12dp。相关内容之间。
  static const double md = 12;

  /// 16dp。卡片内边距、区块之间。
  static const double lg = 16;

  /// 24dp。区块之间的大间隙。
  static const double xl = 24;

  /// 32dp。页面级分隔。
  static const double xxl = 32;

  /// 页面左右留白。屏宽 ≥ [narrowScreenWidth] 时用它。
  static const double pageHorizontal = 16;

  /// 窄屏（< [narrowScreenWidth]）的页面左右留白。
  static const double pageHorizontalNarrow = 12;

  /// 判定「窄屏」的宽度阈值。
  static const double narrowScreenWidth = 360;

  /// 卡片内边距。
  static const double cardPadding = 16;

  /// 列表行最小高度（§5.4「列表行最小高 56」）。也是无障碍点击区基线。
  static const double listRowMinHeight = 56;

  /// 根据可用宽度取页面左右留白。
  ///
  /// 为什么要函数而不是让调用方判断：`< 360dp` 这个阈值散落在十几个页面里
  /// 迟早会有一个写错成 `<=`。收敛到一处，改的时候只改这里。
  static double pageHorizontalFor(double width) =>
      width < narrowScreenWidth ? pageHorizontalNarrow : pageHorizontal;
}
