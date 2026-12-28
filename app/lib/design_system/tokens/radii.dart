/// 圆角。`docs/UI-DESIGN.md` §5.4。
///
/// `full` 不写具体数值而是足够大（9999），因为它要表达的是「胶囊」：
/// 半径 ≥ 高度的一半，视觉上永远是半圆。写死一个 24 在 48dp 高的按钮上
/// 就不再是胶囊了。
library;

import 'package:flutter/painting.dart';

/// 圆角半径（dp）。
abstract final class AppRadii {
  /// 4dp。极小元素，如色条端点。
  static const double xs = 4;

  /// 8dp。徽标、Chip、小按钮。
  static const double sm = 8;

  /// 16dp。卡片。
  static const double md = 16;

  /// 24dp。面板顶部（底部两角通常为 0，靠 `BorderRadius` 单独给）。
  static const double lg = 24;

  /// 胶囊。取一个大于任何控件高度的值，保证「永远是半圆」。
  static const double full = 9999;
}

/// 常用圆角形状。§6.2 规则 5 要求 `BorderRadius.circular(` 只出现在
/// `tokens/` 下，所以所有圆角对象都在这里构造，主题层只做引用。
abstract final class AppRadiiShape {
  /// 4dp 四面。
  static const BorderRadius allXs = BorderRadius.all(Radius.circular(AppRadii.xs));

  /// 8dp 四面。
  static const BorderRadius allSm = BorderRadius.all(Radius.circular(AppRadii.sm));

  /// 16dp 四面。
  static const BorderRadius allMd = BorderRadius.all(Radius.circular(AppRadii.md));

  /// 24dp 四面。
  static const BorderRadius allLg = BorderRadius.all(Radius.circular(AppRadii.lg));

  /// 胶囊。
  static const BorderRadius pill = BorderRadius.all(Radius.circular(AppRadii.full));

  /// 面板：上两角 24，下两角 0。
  static const BorderRadius sheetTop = BorderRadius.only(
    topLeft: Radius.circular(AppRadii.lg),
    topRight: Radius.circular(AppRadii.lg),
  );

  /// 顶部 16dp（列表首项）。
  static const BorderRadius topMd = BorderRadius.only(
    topLeft: Radius.circular(AppRadii.md),
    topRight: Radius.circular(AppRadii.md),
  );

  /// 底部 16dp（列表末项）。
  static const BorderRadius bottomMd = BorderRadius.only(
    bottomLeft: Radius.circular(AppRadii.md),
    bottomRight: Radius.circular(AppRadii.md),
  );
}
