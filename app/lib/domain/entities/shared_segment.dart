/// 共线段的建模。规则见 `docs/MAP.md` §4.4（「连续相同的站点序列（>= 2 站）」）。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import 'shared_stop.dart';

/// 至少两条线路**同向**连续共用的若干站。
///
/// 「连续」严格要求：这些共站在每一条参与线路的站序里都必须首尾相接，中间
/// 不能夹着别的站。中间夹了一站的共站对**不算**共线段——那不是同一段路，
/// 画成一条线会让人以为两车走同一条道（`docs/MAP.md` §4.4 的「连续」）。
///
/// 「同向」也是硬要求：A 线 `x→y`、B 线 `y→x` 走的是同一条马路的两侧，不是
/// 共线段。只允许 `x→y` 与 `x→y` 相配。
final class SharedSegment {
  SharedSegment({required this.stops, required List<String> routeKeys})
    : routeKeys = List<String>.unmodifiable(routeKeys),
      assert(stops.length >= 2, '共线段至少要有 2 个连续共站（docs/MAP.md §4.4）');

  /// 段上的共站，按行进方向排列，**至少 2 个**。
  final List<SharedStop> stops;

  /// 参与本段的线路方向键，按首次出现顺序。
  final List<String> routeKeys;

  /// 段上共站的数量。
  int get length => stops.length;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SharedSegment &&
          other.stops.length == stops.length &&
          other.routeKeys.length == routeKeys.length &&
          _sameStops(other.stops) &&
          _sameKeys(other.routeKeys));

  bool _sameStops(List<SharedStop> other) {
    for (var i = 0; i < stops.length; i++) {
      if (stops[i] != other[i]) return false;
    }
    return true;
  }

  bool _sameKeys(List<String> other) {
    for (var i = 0; i < routeKeys.length; i++) {
      if (routeKeys[i] != other[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(stops), Object.hashAll(routeKeys));

  @override
  String toString() => 'SharedSegment(${stops.length} stops: ${routeKeys.join(",")})';
}
