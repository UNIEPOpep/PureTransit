/// 对比表的共站与共线段。`docs/UI-DESIGN.md` §4.1「对比标签」。
///
/// 对比表只持久化 `(routeId, direction, slot, colorVariant, visible, addedAtMs)`
/// —— 站序属于静态包数据，不写进库里。所以「共站」这一块只能**现算**：
/// 用目录把对比条目还原成 [RouteDirection]，再交给
/// `shared_routes.dart` 的 `computeSharedStops` / `computeSharedSegments`。
///
/// 纯 Dart：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../entities/compare_route.dart';
import '../entities/route_direction.dart';
import '../entities/shared_segment.dart';
import '../entities/shared_stop.dart';
import '../entities/direction.dart';
import 'shared_routes.dart';

/// 把对比条目还原成目录里的线路方向。
///
/// 匹配键与 [TerminusIndex] 同一套：`Route.id` 与 `Route.name` 都收
/// （`targetId` 在历史数据里两种都可能是）。目录里找不到的条目**跳过**，
/// 不用同名异向的线路顶替（AGENTS.md R2）。
List<RouteDirection> resolveComparedDirections(
  Iterable<RouteDirection> catalog,
  Iterable<CompareRoute> entries, {
  bool visibleOnly = true,
}) {
  final Map<String, RouteDirection> byKey = <String, RouteDirection>{};
  for (final RouteDirection direction in catalog) {
    byKey.putIfAbsent(_key(direction.route.id, direction.direction), () => direction);
    byKey.putIfAbsent(_key(direction.route.name, direction.direction), () => direction);
  }
  final List<RouteDirection> resolved = <RouteDirection>[];
  final Set<String> seen = <String>{};
  for (final CompareRoute entry in entries) {
    if (visibleOnly && !entry.visible) continue;
    final RouteDirection? direction = byKey[_key(entry.routeId, entry.direction)];
    if (direction == null) continue;
    // 同一条线路可能被 `id` 与 `name` 两种写法各命中一次，去重。
    if (!seen.add(direction.key)) continue;
    resolved.add(direction);
  }
  return resolved;
}

/// 一次共站计算的结果。
final class CompareOverlap {
  CompareOverlap({required List<SharedStop> sharedStops, required this.sharedSegmentCount})
    : sharedStops = List<SharedStop>.unmodifiable(sharedStops);

  /// 至少两条参与计算的线路共用的站点，按首次出现顺序。
  final List<SharedStop> sharedStops;

  /// 至少两条线路同向连续共用的站段数。
  final int sharedSegmentCount;

  /// 没有任何共站时的空结果。
  ///
  /// 用「0 条」而不是 `null`：这里确实算过，结论就是没有共站 ——
  /// 与 `transfersAt` 的「查不到 ⇒ null」不是一回事。
  static final CompareOverlap none = CompareOverlap(
    sharedStops: const <SharedStop>[],
    sharedSegmentCount: 0,
  );
}

/// 算一组线路方向的共站与共线段。
///
/// 隐藏（👁）的线路已在 [resolveComparedDirections] 里剔除：共站表说的是
/// 「你现在看得见这几条线重合在哪」，把隐藏的算进去会多出一批点不开的站。
CompareOverlap computeCompareOverlap(Iterable<RouteDirection> directions) {
  final List<RouteDirection> routes = directions.toList(growable: false);
  if (routes.length < 2) return CompareOverlap.none;
  final List<SharedStop> stops = computeSharedStops(routes);
  if (stops.isEmpty) return CompareOverlap.none;
  final List<SharedSegment> segments = computeSharedSegments(routes);
  return CompareOverlap(sharedStops: stops, sharedSegmentCount: segments.length);
}

String _key(String routeId, Direction direction) => '$routeId/${direction.name}';
