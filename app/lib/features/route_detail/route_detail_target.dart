// `/route/:routeId` 的解析：URL 里的 routeId + dir 怎么变成一个 [RouteDirection]。
//
// 单独一个文件而不是塞进页面：这是纯数据映射，不碰 widget、不碰网络，
// 因而可以在 widget 测试之外直接覆盖边界（线路不存在、方向不存在）。
library;

import '../../domain/entities/direction.dart';
import '../../domain/entities/route_direction.dart';

/// 一条线路在详情页里需要的方向对。
///
/// [direction] 是**实际渲染**的方向，[requestedDirection] 是 URL 要的。
/// 两者可能不同：静态包里只有某一个方向时（离线包按需裁剪、或上游只回了
/// 单向），我们不能假装另一个方向存在，也不能因此把整页判成「未找到线路」。
/// 页面据 [directionAdjusted] 说一句「该方向暂无站序数据」，让用户知道
/// 看到的是另一侧。
final class RouteDetailTarget {
  const RouteDetailTarget({required this.direction, required this.requestedDirection, this.other});

  /// 实际渲染的方向。
  final RouteDirection direction;

  /// URL 里 `?dir=` 解析出来的方向。
  final Direction requestedDirection;

  /// 反向。静态包里没有就是 `null` —— 那时「换向」按钮置灰而不是跳到一个空页。
  final RouteDirection? other;

  /// URL 要的方向在包里不存在，已退回另一个方向。
  bool get directionAdjusted => direction.direction != requestedDirection;
}

/// 按 `routeId` 与方向解析出详情页要用的方向对。
///
/// `routeId` 的两种口径：
/// 1. `Route.id` —— 上游真实 routeId；上游不给时它是线路名兜底值
///    （`Route.idIsFallback`），收藏与地图入口都用它（`map_page.dart` 的
///    `_toggleFavoriteRoute`）。
/// 2. `Route.name` —— 兜底分支，只服务手写链接。两者在 `idIsFallback` 时同值，
///    所以这一支不会制造新的身份。
///
/// 找不到任何候选时返回 `null`：页面必须显示「未找到线路」并且**不发 ETA
/// 请求**（§2.2 的 URL 表）。不要用首条线路顶替 —— 那会把 248 路的到站
/// 时间写在 1 路下面（R2）。
RouteDetailTarget? resolveRouteDetailTarget(
  List<RouteDirection> directions, {
  required String routeId,
  required Direction direction,
}) {
  if (routeId.isEmpty) return null;

  final List<RouteDirection> candidates = <RouteDirection>[
    for (final RouteDirection candidate in directions)
      if (candidate.route.id == routeId || candidate.route.name == routeId) candidate,
  ];
  if (candidates.isEmpty) return null;

  RouteDirection? exact;
  for (final RouteDirection candidate in candidates) {
    if (candidate.direction == direction) {
      exact = candidate;
      break;
    }
  }

  final RouteDirection chosen = exact ?? candidates.first;
  RouteDirection? other;
  for (final RouteDirection candidate in candidates) {
    if (candidate.direction != chosen.direction) {
      other = candidate;
      break;
    }
  }

  return RouteDetailTarget(direction: chosen, requestedDirection: direction, other: other);
}
