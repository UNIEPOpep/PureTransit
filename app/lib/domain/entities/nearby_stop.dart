/// 周边站点。字段语义见 `docs/DATA-CONTRACT.md` §2.9、`docs/PROTOCOL.md` §5。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import 'stop.dart';

/// 一个周边站点，带距查询点的直线距离。
final class NearbyStop {
  const NearbyStop({required this.stop, required this.distanceMeters});

  /// 站点本身。
  final Stop stop;

  /// 距查询点的直线距离，**整数米**，上游给的值原样保留。
  ///
  /// **不用它算「步行时间」**：直线距离不是步行路径长度，按它推算时间会把
  /// 隔着河或高架的两点算成 2 分钟（R2）。要时间得等真正的路径规划。
  final int distanceMeters;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NearbyStop && other.stop == stop && other.distanceMeters == distanceMeters);

  @override
  int get hashCode => Object.hash(stop, distanceMeters);

  @override
  String toString() => 'NearbyStop(${stop.name}, ${distanceMeters}m)';
}
