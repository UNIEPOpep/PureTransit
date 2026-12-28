/// 形状与阴影。`docs/UI-DESIGN.md` §5.4。
///
/// 浅色用三层阴影表达层级，深色**不用阴影**（靠表面色阶 + 描边）。
/// 这条差异不写成注释而写成结构：`AppShapes` 带 `elevated` 标志，
/// 深色主题下 `cardShadow` 直接返回空列表，调用方没法「忘掉深色不用阴影」。
library;

import 'package:flutter/painting.dart';

import '../tokens/raw_colors.dart';

/// 阴影规格。
final class AppShapes {
  const AppShapes._({required this.elevated});

  /// 浅色：有阴影。
  static const AppShapes light = AppShapes._(elevated: true);

  /// 深色：无阴影。
  static const AppShapes dark = AppShapes._(elevated: false);

  /// 这一套是否用阴影表达层级。
  final bool elevated;

  /// e1：卡片。`0 1 2 rgba(16,24,40,.06)`。
  List<BoxShadow> get cardShadow => elevated
      ? const <BoxShadow>[
          BoxShadow(color: RawColors.rawShadow06, offset: Offset(0, 1), blurRadius: 2),
        ]
      : const <BoxShadow>[];

  /// e2：浮层、拖起的卡片。`0 4 12 rgba(16,24,40,.08)`。
  List<BoxShadow> get raisedShadow => elevated
      ? const <BoxShadow>[
          BoxShadow(color: RawColors.rawShadow08, offset: Offset(0, 4), blurRadius: 12),
        ]
      : const <BoxShadow>[];

  /// e3：面板。`0 -2 16 rgba(16,24,40,.10)`。
  List<BoxShadow> get sheetShadow => elevated
      ? const <BoxShadow>[
          BoxShadow(color: RawColors.rawShadow10, offset: Offset(0, -2), blurRadius: 16),
        ]
      : const <BoxShadow>[];
}
