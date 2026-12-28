/// 线路色板。`docs/UI-DESIGN.md` §5.2、`docs/MAP.md` §4.3。
///
/// 分配规则是**纯函数**，不依赖任何状态：
///
/// 1. 槽位由 `FNV-1a(routeId) mod 5` 决定 —— 同一线路永远同一槽位，跨会话稳定。
/// 2. 撞色时后加入的线路用同槽位的深色变体；**第三次**撞色回基础色，靠线型区分。
///
/// 「谁先谁后」由调用方（对比集合的 `slot` 顺序）决定，这里只提供
/// 「给定已在用的一组槽位，这条新线路该拿哪个色」的判定。这样色板本身
/// 是纯函数，可以 100% 单测，而「对比集合怎么维护顺序」留给 feature 层。
library;

import 'dart:ui' show Color;

import '../tokens/route_palette_raw.dart';

/// 一条线路在色板里的位置。
///
/// `variant` 是撞色档：0 = 基础色，1 = 深色变体，2 = 再次回基础色
/// （第三次撞色）。这个序号同时也是 `compare_entries.color_variant`
/// 持久化的值（§5.2「变体分配结果持久化」）。
final class RouteColorSlot {
  const RouteColorSlot({required this.slot, required this.variant});

  /// 槽位 0..4。
  final int slot;

  /// 撞色档 0..2。0 基础，1 深色，2 回基础（靠线型区分）。
  final int variant;

  /// 实际颜色。
  Color get color => variant == 1 ? RoutePaletteRaw.dark[slot] : RoutePaletteRaw.base[slot];

  @override
  bool operator ==(Object other) =>
      other is RouteColorSlot && other.slot == slot && other.variant == variant;

  @override
  int get hashCode => Object.hash(slot, variant);

  @override
  String toString() => 'RouteColorSlot(slot: $slot, variant: $variant)';
}

/// 线路色板。
abstract final class RoutePalette {
  /// FNV-1a 32 位哈希。
  ///
  /// 为什么不用 `String.hashCode`：Dart 的 `hashCode` 在不同 Dart 版本、
  /// 不同平台之间**不保证稳定**，而这里要求「跨会话稳定」。设计文档
  /// 明确写了 FNV-1a，就照它实现。
  static int fnv1a(String value) {
    // FNV-1a 32 位：offset basis 2166136261，prime 16777619。
    int hash = 0x811C9DC5;
    for (final int unit in value.codeUnits) {
      hash ^= unit;
      // 保持在 32 位无符号范围内，避免在 int64 平台上越界后行为不同。
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  /// `routeId` 的稳定槽位（0..4）。
  static int slotOf(String routeId) => fnv1a(routeId) % RoutePaletteRaw.slotCount;

  /// 给定「已占用的槽位序列」，返回新线路的色板位置。
  ///
  /// [occupied] 按对比集合的添加顺序排列，元素是已被占用的槽位号。
  /// **不要**把这条线路自己放进去——那样它会被自己算作一次撞色。
  /// 规则：同槽位第 1 条用基础色，第 2 条用深色变体，第 3 条起回基础色
  /// （§5.2「第三次撞色时回到基础色，靠线型区分」）。
  ///
  /// 注意：**返回的 variant 不累加**。第 4 条同槽位线路仍然是 variant 2，
  /// 不是 3 —— 色板只有三档，后面靠线型（叠加序号）继续区分。
  static RouteColorSlot resolve(String routeId, List<int> occupied) {
    final int slot = slotOf(routeId);
    int sameSlot = 0;
    for (final int s in occupied) {
      if (s == slot) sameSlot++;
    }
    final int variant = switch (sameSlot) {
      0 => 0,
      1 => 1,
      _ => 2,
    };
    return RouteColorSlot(slot: slot, variant: variant);
  }

  /// 按持久化的 `(slot, variant)` 还原颜色。
  ///
  /// 迁移或冷启动时用：不重算哈希，直接信数据库里存的值，保证「用户上次
  /// 看到的颜色这次还是这个」。
  static Color colorOf({required int slot, required int variant}) {
    final int safeSlot = slot.clamp(0, RoutePaletteRaw.slotCount - 1);
    if (variant == 1) return RoutePaletteRaw.dark[safeSlot];
    return RoutePaletteRaw.base[safeSlot];
  }
}
