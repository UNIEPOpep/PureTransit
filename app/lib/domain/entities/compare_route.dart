// 「对比」里的一条线路方向。
//
// 字段对应 `compare_entries` 表（D7）：槽位、颜色变体、可见性与添加时间都由
// 用户选择决定，必须持久化 —— 只存 routeId 的话，重启后颜色会换色、被隐藏的
// 线路会自己冒出来，用户会以为「设置没保存」。
//
// 为什么 `colorVariant` 不是由 routeId 现算：同一线路在不同次安装里可能需要
// 不同的撞色规避结果，算出来的色一旦写进对比表就是用户看到的那个色，重算会跳。
library;

import 'direction.dart';
import 'route_direction.dart';
import 'route_direction_key.dart';

/// 对比列表中的一条（线路 + 方向）。
final class CompareRoute {
  const CompareRoute({
    required this.routeId,
    required this.direction,
    required this.slot,
    this.colorVariant = 0,
    this.visible = true,
    this.addedAtMs = 0,
  });

  /// 线路身份（`routes.id`），不是展示名。展示名会变，不能当请求参数。
  final String routeId;

  /// 上行 / 下行。一条线路的两个方向可以同时进对比。
  final Direction direction;

  /// 用户排出来的位置，0 基，越小越靠前。
  final int slot;

  /// 颜色变体序号，用于同色回避。
  final int colorVariant;

  /// 是否在地图上显示。隐藏不等于移除（`docs/UI-DESIGN.md` §4.1）。
  final bool visible;

  /// 加入时间（毫秒时间戳），仅用于同日排序回退与「最近添加」提示。
  final int addedAtMs;

  /// 找到实际入库的那一行。优先匹配 ID，旧条目才回退到原名，绝不跨方向。
  static CompareRoute? findFor(Iterable<CompareRoute> entries, RouteDirection line) {
    CompareRoute? byName;
    for (final entry in entries) {
      if (entry.direction != line.direction) continue;
      if (entry.routeId == line.route.id) return entry;
      if (entry.routeId == line.route.name) byName ??= entry;
    }
    return byName;
  }

  RouteDirectionKey get key => RouteDirectionKey(routeName: routeId, direction: direction);

  CompareRoute copyWith({int? slot, int? colorVariant, bool? visible, int? addedAtMs}) {
    return CompareRoute(
      routeId: routeId,
      direction: direction,
      slot: slot ?? this.slot,
      colorVariant: colorVariant ?? this.colorVariant,
      visible: visible ?? this.visible,
      addedAtMs: addedAtMs ?? this.addedAtMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CompareRoute &&
      other.routeId == routeId &&
      other.direction == direction &&
      other.slot == slot &&
      other.colorVariant == colorVariant &&
      other.visible == visible &&
      other.addedAtMs == addedAtMs;

  @override
  int get hashCode => Object.hash(routeId, direction, slot, colorVariant, visible, addedAtMs);

  @override
  String toString() => 'CompareRoute($routeId, ${direction.name}, slot: $slot, visible: $visible)';
}
