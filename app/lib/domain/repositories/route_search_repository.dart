// 线路与站点检索的仓储接口。
//
// 纯 Dart，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
// 实现放 `data/repositories/`，契约见 `docs/DATA-CONTRACT.md` §2.6 / §2.9。
//
// 为什么把四条命令收在一个接口里：它们共同构成「用户想找一条线 / 一个站」这一
// 件事，且**共享同一个限流桶**。拆成四个接口会让组合根不得不把同一个
// `MygolbsClient` 传四次，而调用方仍得知道「先搜线路、再拿站表」这个顺序 ——
// 顺序是业务流程，属于本接口，不属于 UI。

import '../../core/coord/gcj02.dart';
import '../entities/line_search_result.dart';
import '../entities/nearby_stops_result.dart';
import '../entities/route_direction_key.dart';
import '../entities/route_stations_result.dart';

/// 线路 / 站点检索。
abstract interface class RouteSearchRepository {
  /// 按线路名搜索（`CMD=102`，兜底 `CMD=119`）。
  ///
  /// **结果已被精确过滤**：搜 `3` 不会返回 `13路`（`DATA-CONTRACT.md` §2.6.2
  /// 红线）。空列表表示「没找到」，不是失败。
  Future<LineSearchResult> searchLines({required String query});

  /// 取某线路某方向的站表（`CMD=103`）。
  ///
  /// 副产物是数字 `routeId`，它是 `CMD=116` / `207` 的唯一合法入参。
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key});

  /// 取某个**站名**经停的线路（`CMD=115`）。
  ///
  /// 入参是站名不是 id（上游没有可用站点 id）。空结果的语义是
  /// 「这个站名没有查出线路」，**不等于**「该站没有公交经过」（§2.9）——
  /// 调用方不得据此下断言（R2）。
  Future<LineSearchResult> routesOfStation({required String stationName});

  /// 取 [center] 周边约 500 m 内的站点（`CMD=106`），已按距离升序。
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center});
}
