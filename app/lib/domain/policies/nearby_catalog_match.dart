// 「周边站点」到「静态包里的站」的匹配（`docs/UI-DESIGN.md` §4.1）。
//
// 为什么需要：CMD=106 **不返回站点 id**（`parsers/nearby_stops.dart:16`），
// 解析层用「站名 + 坐标」合成一个 id。那个 id 是给列表做键用的，**不是**
// 静态包里的 `stops.id`，直接拿它开站点详情会得到「未找到」。
//
// 匹配规则与共站判定同源：规范化站名相同 **且** 距离 ≤ 50 m
// （`docs/MAP.md` §4.4）。多条候选时取最近的一条；超出容差不匹配 ——
// 把 3 公里外的同名站当成「就是这一站」会让用户点进错的线路表（R2）。
//
// 纯 Dart：不 import `flutter/*`（可在纯 Dart VM 里覆盖）。

import '../../core/coord/distance.dart';
import '../entities/direction.dart';
import '../entities/nearby_stop.dart';
import '../entities/route.dart';
import '../entities/route_direction.dart';
import '../entities/stop.dart';
import 'shared_routes.dart';

/// 静态包目录里与 [nearby] 对应的那个站；找不到时 `null`。
///
/// 返回 `null` 是**正常结果**：周边站点可能不在内置包里（包按需裁剪），
/// 此时调用方应退回「按站名搜索」，而不是编一个 id。
String? resolveCatalogStopId(Iterable<RouteDirection> directions, NearbyStop nearby) {
  final String normalized = normalizeStopName(nearby.stop.name);
  if (normalized.isEmpty) return null;

  Stop? best;
  double bestDistance = double.infinity;
  for (final RouteDirection direction in directions) {
    for (final Stop stop in direction.stops) {
      if (normalizeStopName(stop.name) != normalized) continue;
      final double meters = distanceMeters(stop.position, nearby.stop.position);
      if (meters > sharedStopToleranceMeters) continue;
      if (meters < bestDistance) {
        bestDistance = meters;
        best = stop;
      }
    }
  }
  return best?.id;
}

/// 按线路名在静态包目录里找线路 id；找不到返回 `null`。
///
/// 「附近」卡片上的方向行点下去要开**那条线**，而 CMD=106 只给线路名
/// （`RouteBadge` 画的也是线路名）。名字 → id 的映射只能从目录里查。
///
/// 同名的多个方向共用同一个 `Route`，所以按名字命中第一条就够；找不到时
/// 调用方应退回「按线路名搜索」，而不是编一个 id（R2）。
String? resolveRouteIdByName(Iterable<RouteDirection> directions, String routeName) {
  final String target = routeName.trim();
  if (target.isEmpty) return null;
  for (final RouteDirection direction in directions) {
    final Route route = direction.route;
    if (route.name == target) return route.id;
    if (route.displayName.trim() == target) return route.id;
  }
  return null;
}

/// [routeId] 这条线路 [direction] 方向上叫 [stopName] 的站是第几站（**1 基**，
/// 即 URL 的 `seq` 参数）；对不上返回 `null`。
///
/// 为什么允许 `null` 而不是编一个序号：附近的站台名来自 CMD=106，站表来自
/// 静态包，两边站名规范化后仍可能不同（「大十字①」vs「大十字」）。编一个
/// 序号会让详情页高亮错的站、ETA 也问错站 —— 宁可不带 `seq`，让详情页
/// 用默认候车站（R2）。
///
/// [stopId] 是**首选**判据：调用方若已经从共站规则（同站名且 ≤ 50 m）定出
/// 静态包里的具体站，就用 id 精确匹配；不给 id 才退回按规范化站名找。
///
/// 站表里同名多站时取第一个：上游同一方向不会重复停靠同名列（`DATA-CONTRACT.md`
/// §2.6.2 的站表按 `stationOrder` 严格递增），真出现重复说明数据异常，
/// 取第一站是确定的降级行为。
int? resolveStationSequence(
  Iterable<RouteDirection> directions, {
  required String routeId,
  required Direction direction,
  required String stopName,
  String? stopId,
}) {
  final String normalized = normalizeStopName(stopName);
  if (normalized.isEmpty && stopId == null) return null;
  for (final RouteDirection candidate in directions) {
    if (candidate.route.id != routeId) continue;
    if (candidate.direction != direction) continue;
    if (stopId != null) {
      for (int i = 0; i < candidate.stops.length; i += 1) {
        if (candidate.stops[i].id == stopId) return i + 1;
      }
    }
    for (int i = 0; i < candidate.stops.length; i += 1) {
      if (normalizeStopName(candidate.stops[i].name) != normalized) continue;
      return i + 1;
    }
  }
  return null;
}
