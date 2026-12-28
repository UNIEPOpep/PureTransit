/// 拉取「线路某方向的站点序列」的结果。见 `docs/DATA-CONTRACT.md` §2.5。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../../core/error/failure.dart';
import 'direction.dart';
import 'route_stations.dart';

/// 站点序列查询结果。三个子类型互斥且穷尽（与 [RealtimeResult] 同款做法）。
sealed class RouteStationsResult {
  const RouteStationsResult();
}

/// 成功拿到站表。
///
/// **空站表仍是成功**：上游给了 `data: []` 说明这条线这个方向确实没站
/// （数据缺失或线路停运），与「请求失败」是两件事，不可合并（R2）。
final class RouteStationsSuccess extends RouteStationsResult {
  const RouteStationsSuccess({
    required this.lineName,
    required this.direction,
    required this.stations,
  });

  /// 请求用的线路原名（带「路」）。
  final String lineName;

  /// 请求的方向。
  final Direction direction;

  /// 解析出的站表与数字 `routeId`。
  final RouteStations stations;

  @override
  String toString() =>
      'RouteStationsSuccess($lineName/${direction.name}, ${stations.stops.length} stops)';
}

/// 真失败：网络、解析、上游业务错误码。
final class RouteStationsError extends RouteStationsResult {
  const RouteStationsError(this.failure);

  /// 已脱敏的失败详情。
  final Failure failure;

  @override
  String toString() => 'RouteStationsError(${failure.code})';
}
