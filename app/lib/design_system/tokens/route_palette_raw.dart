/// 线路色板的原始值。`docs/UI-DESIGN.md` §5.2、`docs/MAP.md` §4.3。
///
/// 两层结构：**槽位色**（5 个基础色）+ **撞色变体**（同色系深色）。
/// 分配规则（`FNV-1a(routeId) mod 5`、第三次撞色回基础色）属于
/// `theme/route_palette.dart` 的行为，不在这里。
library;

import 'dart:ui' show Color;

import 'raw_colors.dart';

/// 5 个槽位的基础色。
abstract final class RoutePaletteRaw {
  /// 槽位 0：橙（与地铁红拉开 33°）。
  static const Color slot0 = RawColors.rawRouteOrange;

  /// 槽位 1：橄榄（黄绿偏暗，与地铁绿拉开 54°）。
  static const Color slot1 = RawColors.rawRouteOlive;

  /// 槽位 2：青绿（深，与地铁蓝/绿都拉开）。
  static const Color slot2 = RawColors.rawRouteTeal;

  /// 槽位 3：品红（与地铁紫蓝拉开 26°）。
  static const Color slot3 = RawColors.rawRouteMagenta;

  /// 槽位 4：石墨（中性灰，不参与色相冲突）。
  static const Color slot4 = RawColors.rawRouteGraphite;

  /// 基础色，按槽位。
  static const List<Color> base = <Color>[slot0, slot1, slot2, slot3, slot4];

  /// 撞色深色变体（同槽位）。
  static const List<Color> dark = <Color>[
    RawColors.rawRouteOrangeDark,
    RawColors.rawRouteOliveDark,
    RawColors.rawRouteTealDark,
    RawColors.rawRouteMagentaDark,
    RawColors.rawRouteGraphiteDark,
  ];

  /// 槽位数量。
  static const int slotCount = 5;
}
