/// 多线路配色表。规则见 `docs/MAP.md` §4.3。
///
/// 纯 Dart：不 import `flutter/*`（AGENTS.md R3 同理，且为了能被
/// `package:test` 在纯 Dart VM 里直接覆盖）。颜色以 ARGB 整数保存，
/// `Color` 的构造留给 `route_layer_manager.dart` 那一层。
library;

/// 最多同时显示的线路数（`docs/MAP.md` §4.2）。
///
/// 依据文档原文：「超过 5 条时颜色难以区分，且地图视觉过载」。
const int routeMaxCount = 5;

/// 五条线路的线条颜色，ARGB 整数，顺序即 [colorIndexFor] 的索引。
///
/// **刻意避开地铁用的红 / 绿 / 蓝 / 紫四色**（用户 2026-12-11 反馈：地图上
/// 地铁线已经占掉这四个色相，公交线再用同样的红绿蓝紫，用户会分不清哪条是
/// 地铁、哪条是公交）。这里的五个色相是 **橙 / 橄榄 / 青绿 / 品红 / 石墨**：
///
/// - 与地铁红（hue 0）、绿（120）、蓝（210）、紫（280）的最小色相距离分别是
///   21° / 54° / 37° / 26°（石墨是无彩度中性灰，不参与色相冲突）；
/// - 五个色相彼此的最小色相距离 27°，明度也刻意拉开（`docs/MAP.md` §4.3
///   要求的色盲友好）；
/// - 线是 4dp 带白描边的折线，地铁是细实线，形状上也能分开。
///
/// **不允许再改回红 / 绿 / 蓝 / 紫**：那正是本轮要修的缺陷。
const List<int> routeColorValues = <int>[
  0xFFE65100, // 橙
  0xFF827717, // 橄榄
  0xFF00695C, // 青绿
  0xFFAD1457, // 品红
  0xFF424242, // 石墨（中性灰，无彩度，不会与任何色相冲突）
];

/// 撞色时第 2 条起使用的深色变体，与 [routeColorValues] 同索引、同色系。
///
/// 文档 §4.3：「若两条线哈希撞色，第 2 条起改用同色系的深色变体，并在图例中
/// 标注线路号」。
const List<int> routeColorDarkValues = <int>[
  0xFF8D4E00, // 橙·深（色相 33°，与地铁红拉开 33°，不用 hue 14 的暗红橙）
  0xFF4E4A0F, // 橄榄·深
  0xFF00363A, // 青绿·深
  0xFF78002E, // 品红·深
  0xFF212121, // 石墨·深
];

/// 线条宽（逻辑像素），`docs/MAP.md` §4.3。
const double routeLineWidthDp = 4.0;

/// 白色描边宽（逻辑像素），`docs/MAP.md` §4.3。
const double routeOutlineWidthDp = 1.0;

/// 线条不透明度，`docs/MAP.md` §4.3。
const double routeOpacity = 0.85;

/// 对 `routeId` 求一个**跨会话稳定**的 32 位哈希。
///
/// 为什么不用 `String.hashCode`：`docs/MAP.md` §4.3 的原文是「按
/// `routeId.hashCode % 5`」，但 Dart 只承诺 `hashCode` 在一次运行内一致，
/// **没有承诺跨 SDK 版本、跨平台一致**。而文档同一段的硬要求是「同一
/// `routeId` 永远同色……否则每次打开颜色都变，用户无法建立记忆」。一旦某次
/// SDK 升级改了 `String.hashCode`，用户看到的所有线路会在升级后集体换色。
/// 所以这里自己算：FNV-1a 32 位，只看字符码点，不依赖任何库实现。
///
/// 数值与 `String.hashCode` 不同是预期的——用户不关心哈希值，只关心
/// 「这条线一直是这个颜色」。
int stableHashFor(String routeId) {
  // FNV-1a 32 位：offset basis 2166136261，prime 16777619。
  var hash = 0x811C9DC5;
  for (final unit in routeId.codeUnits) {
    hash ^= unit;
    // 32 位无符号乘法：Dart 的 int 在 VM 上是 64 位，先掩码再取低 32 位。
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// `routeId` 对应的配色索引，恒在 `0 .. routeMaxCount - 1`。
///
/// 纯函数：同一 `routeId` 任何时刻、任何会话、任何进程都返回同一索引
/// （`docs/MAP.md` §4.3「不得随机」）。
int colorIndexFor(String routeId) => stableHashFor(routeId) % routeMaxCount;

/// `routeId` 对应的 ARGB 颜色值（深色变体见 [darkColorValueFor]）。
int colorValueFor(String routeId) => routeColorValues[colorIndexFor(routeId)];

/// `routeId` 在撞色时应改用的深色变体 ARGB 值。
int darkColorValueFor(String routeId) => routeColorDarkValues[colorIndexFor(routeId)];

/// 一条线路在「本次一起显示」这组线路里分到的配色槽位。
///
/// 单独成类型而不是直接返回 `Color`：`Color` 在 `dart:ui`，纯 Dart VM 里
/// 构造不出来，而撞色判定是**该被测试的逻辑**，不能被渲染类型拖住。
final class RouteColorSlot {
  const RouteColorSlot(this.index, {this.usedDarkVariant = false});

  /// 配色索引，`0 .. routeMaxCount - 1`。
  final int index;

  /// 是否因与更早的线路撞色而改用了深色变体。
  final bool usedDarkVariant;

  /// 该槽位对应的 ARGB 整数。
  int get argb => usedDarkVariant ? routeColorDarkValues[index] : routeColorValues[index];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteColorSlot && other.index == index && other.usedDarkVariant == usedDarkVariant);

  @override
  int get hashCode => Object.hash(index, usedDarkVariant);

  @override
  String toString() => 'RouteColorSlot($index${usedDarkVariant ? ', dark' : ''})';
}

/// 为一组**一起显示**的线路分派配色槽位，返回 `routeId -> 槽位`。
///
/// [routeIds] 的顺序即「谁先占坑」的顺序；同一个 `routeId` 重复出现只算一次
/// （3 路上行与 3 路下行是同一条线，理当同色，不算撞色）。
///
/// 撞色处理按 `docs/MAP.md` §4.3：第 2 条起改用同色系的深色变体，并在图例中
/// 标注线路号。深色只做一档——三条不同线路撞到同一索引时第 3 条仍用深色，
/// 此时颜色已不能区分，只能靠图例文字，调用方**不得**省掉图例。
Map<String, RouteColorSlot> assignColorSlots(Iterable<String> routeIds) {
  final slots = <String, RouteColorSlot>{};
  // 已被占用的配色索引 -> 首个占用它的 routeId。
  final claimed = <int, String>{};
  for (final routeId in routeIds) {
    if (slots.containsKey(routeId)) continue;
    final index = colorIndexFor(routeId);
    final owner = claimed[index];
    if (owner == null) {
      claimed[index] = routeId;
      slots[routeId] = RouteColorSlot(index);
    } else {
      slots[routeId] = RouteColorSlot(index, usedDarkVariant: true);
    }
  }
  return slots;
}
