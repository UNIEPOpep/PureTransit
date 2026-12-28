/// 一条线路某方向的站表。字段语义见 `docs/DATA-CONTRACT.md` §2.5。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import 'stop.dart';

/// 站表 + 上游数字 `routeId`。
final class RouteStations {
  RouteStations({required List<Stop> stops, required this.routeId})
    : stops = List<Stop>.unmodifiable(stops);

  /// 该方向的站点序列，**按站序升序**（1 基）。
  final List<Stop> stops;

  /// 上游顶层 `routeId`，数字形式转成字符串。缺失为 `null`。
  ///
  /// **不退回线路名**：它是 `CMD=116` / `207` 的 `ROUTEID` 入参，传线路名会
  /// 得到 HTTP 500（`DATA-CONTRACT.md` §2.10）。留 `null` 让调用方知道
  /// 「不知道 id」，而不是拿着一个会 500 的值去撞。
  final String? routeId;

  bool get isEmpty => stops.isEmpty;

  @override
  String toString() => 'RouteStations(${stops.length} stops, routeId: $routeId)';
}
