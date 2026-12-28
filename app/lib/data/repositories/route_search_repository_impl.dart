// 线路 / 站点检索仓储的 `CMD=102/119/103/115/106` 实现。
//
// 契约：`docs/DATA-CONTRACT.md` §2.5（103）、§2.6（102/119）、§2.9（115/106）、
// §2.9.1（为什么没有「任意站名搜索」）。
//
// 这一层只做三件事，不做判断：
//   1. 领域方向枚举 -> 上游 `DIRECTION` 字符串（`direction_param.dart`）；
//   2. 领域键（`RouteDirectionKey`）-> 上游请求参数；
//   3. 把客户端的四种结果原样上抛。
//
// 关于「不做判断」的边界：
// - **精确过滤不在这一层**。搜「3」不返回「13路」是 `MygolbsClient.searchLines`
//   的职责（它已经做了，见 `client.dart` 的 `_searchVia`）。在这里再过滤一遍
//   会得到两份规则，改一处忘一处时会出现「有时准有时不准」。
// - **空结果不转成失败**。`LineSearchSuccess.entries` 为空表示没找到；把它抛成
//   `Failure` 会让 UI 显示「搜索失败」，而真实答案是「查无此线」（R2）。
// - **`stationsOf` 的 `routeId` 缺失不补**。缺了它只是拿不到 116/207 的班次表，
//   站表本身仍然有效（`RouteStations.routeId` 的注释）。

import '../../core/coord/gcj02.dart';
import '../../domain/entities/line_search_result.dart';
import '../../domain/entities/nearby_stops_result.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/route_stations_result.dart';
import '../../domain/repositories/route_search_repository.dart';
import '../mygolbs/client.dart';
import '../mygolbs/direction_param.dart';

/// 用掌上公交的内部接口实现 [RouteSearchRepository]。
///
/// 不缓存、不并发：限流是全局单例令牌桶（`core/net/rate_limiter.dart`），
/// 在这一层加并发只会绕过它（`docs/DATA-CONTRACT.md` §2.2）。
final class RouteSearchRepositoryImpl implements RouteSearchRepository {
  const RouteSearchRepositoryImpl(this._client);

  final MygolbsClient _client;

  @override
  Future<LineSearchResult> searchLines({required String query}) =>
      _client.searchLines(query: query);

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) => _client
      .fetchRouteStations(lineName: key.routeName, direction: upstreamDirection(key.direction));

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) =>
      _client.fetchStationRoutes(stationName: stationName);

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) =>
      _client.fetchNearbyStops(latitude: center.latitude, longitude: center.longitude);
}
