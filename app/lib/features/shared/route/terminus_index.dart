// 「某个线路方向往哪开、起点是哪、第 N 站叫什么」的查表。
// `docs/UI-DESIGN.md` §4.1 / §4.2 / §4.4。
//
// 为什么要有这一层：收藏与对比只持久化 `(kind, targetId, direction)`，**不含
// 终点站名**（终点站属于静态包数据，不是用户选择）。而展示时又必须说方向
// （同一线路的上下行是两条不同的收藏，只写「线路方向」用户分不清是哪条）。
//
// 所以把「targetId + direction → 车站信息」做成一次 O(1) 查表：静态包目录在
// 启动时已经是内存里的 `List<RouteDirection>`，每次展示都去遍历它会变成
// 「画一屏收藏遍历一遍 383 条线路」。
//
// 查不到就返回 `null` —— 静态包换版后旧收藏可能对不上，此时 UI 必须如实说
// 「方向未知」，不得拿另一方向的终点顶替（AGENTS.md R2）。
//
// 纯 Dart：不 import `flutter/*`、`data/`（R3）。

import '../../../domain/entities/direction.dart';
import '../../../domain/entities/route_direction.dart';
import '../../../domain/entities/stop.dart';

/// 一个线路方向的起终点与站序摘要。
///
/// 三个字段都是**可选**：站表为空时整条线路都不入索引，因为「不知道有几站」
/// 与「有 0 站」是两件事（R2）。
final class RouteEndpoints {
  const RouteEndpoints({required this.origin, required this.terminus, required this.stops});

  /// 首站站名。
  final String origin;

  /// 末站站名。
  final String terminus;

  /// 按站序排好的站名（1 基下标在查询时转换）。
  final List<String> stops;

  int get stopCount => stops.length;
}

/// 线路方向的起终点与站序索引。
final class TerminusIndex {
  TerminusIndex(Iterable<RouteDirection> directions) {
    for (final RouteDirection direction in directions) {
      final RouteEndpoints? endpoints = _endpointsOf(direction);
      if (endpoints == null) continue;
      // 两个键都收：`Route.id` 是上游 routeId（可能缺失，此时退回线路名，
      // 见 `Route.idIsFallback`），而收藏/对比历史数据里两种都可能是
      // `targetId`。`putIfAbsent` 保证先到的顺序不被覆盖。
      _byKey.putIfAbsent(_key(direction.route.id, direction.direction), () => endpoints);
      _byKey.putIfAbsent(_key(direction.route.name, direction.direction), () => endpoints);
      // 终点站单独一张表：既有的 `terminusOf` 与 `entries` 契约保持不变，
      // 免得这一层加上站序后把老调用方（对比行、读屏标签）一起改掉。
      _terminusByKey.putIfAbsent(_key(direction.route.id, direction.direction), () {
        return endpoints.terminus;
      });
      _terminusByKey.putIfAbsent(_key(direction.route.name, direction.direction), () {
        return endpoints.terminus;
      });
    }
  }

  final Map<String, RouteEndpoints> _byKey = <String, RouteEndpoints>{};
  final Map<String, String> _terminusByKey = <String, String>{};

  /// 查某线路方向的终点站名；不知道时 `null`。
  ///
  /// [routeId] 可以是 `Route.id`，也可以是带「路」的线路名（两者都建了索引）。
  String? terminusOf(String routeId, Direction direction) =>
      _terminusByKey[_key(routeId, direction)];

  /// 查某线路方向的首站站名；不知道时 `null`。
  String? originOf(String routeId, Direction direction) => _byKey[_key(routeId, direction)]?.origin;

  /// 查某线路方向的站数；不知道时 `null`（**不是 0**）。
  int? stopCountOf(String routeId, Direction direction) =>
      _byKey[_key(routeId, direction)]?.stopCount;

  /// 查某线路方向第 [sequence] 站的站名。
  ///
  /// [sequence] 是 **1 基**站序（与上游 `STATIONORDER` 同口径）。0、负数与
  /// 越界一律返回 `null` —— 拿第 1 站顶替 0 就是把不知道包装成知道（R2）。
  String? stopNameAt(String routeId, Direction direction, int sequence) {
    if (sequence < 1) return null;
    final RouteEndpoints? endpoints = _byKey[_key(routeId, direction)];
    if (endpoints == null) return null;
    if (sequence > endpoints.stops.length) return null;
    return endpoints.stops[sequence - 1];
  }

  /// 全部已知终点站，便于测试与排查。
  Map<String, String> get entries => Map<String, String>.unmodifiable(_terminusByKey);

  static String _key(String routeId, Direction direction) => '$routeId/${direction.name}';

  /// 该方向的起终点与站序。站表为空时返回 `null`，不猜。
  static RouteEndpoints? _endpointsOf(RouteDirection direction) {
    final List<Stop> stops = direction.stops;
    if (stops.isEmpty) return null;
    final List<String> names = <String>[for (final Stop stop in stops) stop.name.trim()];
    // 首末站名缺失时整条不入索引：只有中间站的话，「起点」写不出来，
    // 半条记录会让收藏卡显示「→ 某某」而没有左边。
    if (names.first.isEmpty || names.last.isEmpty) return null;
    return RouteEndpoints(origin: names.first, terminus: names.last, stops: names);
  }
}
