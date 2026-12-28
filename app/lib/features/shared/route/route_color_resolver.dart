// 线路配色解析。`docs/UI-DESIGN.md` §5.2 / §6.4 的纯函数层，要求 100% 单测。
//
// 规则（文档 §5.2）：
// 1. 底色槽位 = `FNV-1a(routeId) mod 5` —— 跨会话稳定，所以哈希必须自己算
//    （`String.hashCode` 不保证跨 SDK 一致，见 `features/map/route_palette.dart`
//    的注释）。
// 2. 撞色（同一次叠加里已有同槽位的线）时，第 2 条起用该槽位的深色变体。
// 3. 第三次撞色回到基础色（槽位只有 5 个，第 6 条线起必然重复）。
// 4. 深色变体的分配要**持久化**（D7 的 `compare_entries.colorVariant`）：
//    否则用户每次进 App 看到的撞色线路颜色都不一样。
//
// 这个文件只算「应该用哪个槽位 + 哪个变体」，不产生 `Color`：
// 纯函数层不认识 `Color`，映射由 `features/shared/route/route_swatch.dart` 做。

/// 色板槽位数（`docs/UI-DESIGN.md` §5.2：5 条线）。
const int routeSlotCount = 5;

/// 变体：基础色 / 深色。
enum RouteColorVariant {
  /// 槽位基础色。
  base,

  /// 同色系深色变体（撞色时用）。
  dark,
}

/// 一条线在地图上的配色。
final class RouteColorSlot {
  const RouteColorSlot({required this.slot, required this.variant});

  /// 0..4。
  final int slot;

  /// 基础色或深色变体。
  final RouteColorVariant variant;

  /// 持久化用的编码，写进 `compare_entries.colorVariant`。
  ///
  /// 编码成 `slot * 2 + variant`（0..9），比存两个字段省事，也便于以后
  /// 扩槽位时保持向后兼容（旧值是 0..9，新槽位从 10 起）。
  int get code => slot * 2 + (variant == RouteColorVariant.dark ? 1 : 0);

  /// 从持久化编码还原。越界值返回 `null` —— 宁可让调用方回落到
  /// `resolveRouteColor` 重算，也不要拿一个读不懂的数字去索引色板。
  static RouteColorSlot? fromCode(int code) {
    if (code < 0) return null;
    final int slot = code ~/ 2;
    if (slot >= routeSlotCount) return null;
    return RouteColorSlot(
      slot: slot,
      variant: code.isEven ? RouteColorVariant.base : RouteColorVariant.dark,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteColorSlot && other.slot == slot && other.variant == variant);

  @override
  int get hashCode => Object.hash(slot, variant);

  @override
  String toString() => 'RouteColorSlot($slot.${variant.name})';
}

/// 对线路标识求槽位索引。
///
/// 与 `features/map/route_palette.dart` 的 `stableHashFor` 同一算法（FNV-1a
/// 32 位）。这里重写一遍而不是 import 那边：`features/shared/` 不该依赖
/// `features/map/`（§6.2 规则 3），而把它下沉到 `domain/` 又会让纯 UI 的
/// 配色进入业务层。两处各有一份，靠 [routeSlotOf] 的测试锁定一致性。
int routeSlotOf(String routeId) => stableHashFor(routeId) % routeSlotCount;

/// FNV-1a 32 位。逐字符码点，不依赖库实现。
int stableHashFor(String value) {
  var hash = 0x811C9DC5;
  for (final int unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// 给一批线路分配配色。
///
/// 输入顺序即叠加顺序（用户添加的顺序）。同槽位第 2 次出现 → 深色变体；
/// 第 3 次起回基础色（文档：「第三次撞色回基础色」）。
///
/// [pinned] 用于 D7 的持久化：`routeId -> code`。命中时直接用存档值，
/// **不重算** —— 这样用户上次看到的颜色这次还是一样，即使叠加顺序变了。
Map<String, RouteColorSlot> resolveRouteColors(
  List<String> routeIds, {
  Map<String, int> pinned = const <String, int>{},
}) {
  final Map<String, RouteColorSlot> result = <String, RouteColorSlot>{};
  final Map<int, int> usedPerSlot = <int, int>{};
  for (final String routeId in routeIds) {
    final int? code = pinned[routeId];
    final RouteColorSlot? pinnedSlot = code == null ? null : RouteColorSlot.fromCode(code);
    final RouteColorSlot slot = pinnedSlot ?? resolveRouteColor(routeId, usedPerSlot: usedPerSlot);
    result[routeId] = slot;
    usedPerSlot[slot.slot] = (usedPerSlot[slot.slot] ?? 0) + 1;
  }
  return result;
}

/// 单条线的配色。`usedPerSlot` 记录**本批已用掉**的槽位次数。
RouteColorSlot resolveRouteColor(String routeId, {Map<int, int> usedPerSlot = const <int, int>{}}) {
  final int slot = routeSlotOf(routeId);
  final int used = usedPerSlot[slot] ?? 0;
  // 第 1 次：基础色；第 2 次：深色；第 3 次起：回到基础色。
  final RouteColorVariant variant = used % 2 == 1 ? RouteColorVariant.dark : RouteColorVariant.base;
  return RouteColorSlot(slot: slot, variant: variant);
}

/// 线型叠加序号 → 虚线图案（`docs/UI-DESIGN.md` §5.2）。
///
/// 返回值是 `flutter_map` 的 `StrokePattern` 参数形态：`null` 表示实线，
/// 否则是 dash 长度数组。纯数据，不含 `StrokePattern` 类型。
///
/// 文档：① 实线 ② `[12,6]` ③ `[2,5]` ④ `[12,4,2,4]` ⑤ `[20,8]`。
List<double>? routeDashPattern(int overlayIndex) {
  return switch (overlayIndex) {
    0 => null,
    1 => const <double>[12, 6],
    2 => const <double>[2, 5],
    3 => const <double>[12, 4, 2, 4],
    _ => const <double>[20, 8],
  };
}
