// 共线段通道的几何（`docs/UI-DESIGN.md` §4.1 图层表「共线段通道」）。
//
// 目的：当 2–5 条线路在连续几站走同一条马路时，画一条比线路本身更宽的
// 中性衬底线，压在每条线路的折线**下面**。它不是「另一条线路」——用任何
// 一条线的颜色都会把这份信息读成那条线的属性，所以中性色。
//
// 为什么需要它：没有通道时，三条线在同一段路上会画成三条几乎重合的折线，
// 后画的把先画的盖住，用户只看到最后那条的颜色，误以为这段只有一条线。
//
// 纯 Dart（不 import `flutter/*`）：只算点集与参与线路数，颜色与线宽由渲染层定。

import '../../../../core/coord/gcj02.dart';
import '../../../../core/coord/distance.dart';
import '../../../../domain/entities/shared_segment.dart';
import '../../../../domain/entities/shared_stop.dart';

/// 一条共线段通道。
final class SegmentChannel {
  const SegmentChannel({required this.points, required this.routeCount});

  /// 沿行进方向的道路折线（GCJ-02）。无可用走向数据时用共站锚点。
  final List<GeoPoint> points;

  /// 参与本段的线路方向数（>= 2）。用于视觉粗细，**不**用于配色。
  final int routeCount;
}

/// 把共线段转成通道。
///
/// 空输入返回空表（没有共线就没有通道）。
List<SegmentChannel> channelsFor(
  Iterable<SharedSegment> segments, {
  Map<String, List<GeoPoint>> polylines = const {},
}) {
  return <SegmentChannel>[
    for (final SharedSegment segment in segments)
      SegmentChannel(
        points: _channelPoints(segment, polylines),
        routeCount: segment.routeKeys.length,
      ),
  ];
}

List<GeoPoint> _channelPoints(SharedSegment segment, Map<String, List<GeoPoint>> polylines) {
  for (final key in segment.routeKeys) {
    final shape = polylines[key];
    if (shape == null || shape.length < 2) continue;
    final anchors = <GeoPoint>[
      for (final stop in segment.stops)
        (stop.occurrences.where((item) => item.routeKey == key).firstOrNull?.stop ?? stop.anchor)
            .position,
    ];
    final section = segmentPointsFromPolyline(shape: shape, anchors: anchors);
    if (section.length >= 2) return section;
  }
  return [for (final SharedStop stop in segment.stops) stop.anchor.position];
}

/// 从方向的道路折线中取共站之间的点。
///
/// 折线采样比站序更密：将两个锚点吸附到最近的折线采样点，保留其间所有原始点。
/// 未提供折线、锚点超出静态线路数据 500 m，或两点被吸到同一个点时返回空；
/// 渲染层回退到实际站点的连线，不伪造道路位置。
List<GeoPoint> segmentPointsFromPolyline({
  required List<GeoPoint> shape,
  required List<GeoPoint> anchors,
}) {
  if (shape.length < 2 || anchors.length < 2) return const <GeoPoint>[];
  final int start = _nearestPolylineVertex(shape, anchors.first);
  if (start < 0) return const [];
  var end = start;
  for (final anchor in anchors.skip(1)) {
    end = _nearestPolylineVertex(shape, anchor, from: end + 1);
    if (end < 0) return const [];
  }
  return shape.sublist(start, end + 1);
}

int _nearestPolylineVertex(List<GeoPoint> shape, GeoPoint anchor, {int from = 0}) {
  var bestIndex = -1;
  var bestDistance = double.infinity;
  for (var i = from; i < shape.length; i += 1) {
    final double distance = distanceMeters(shape[i], anchor);
    if (distance < bestDistance) {
      bestIndex = i;
      bestDistance = distance;
    }
  }
  return bestDistance <= 500 ? bestIndex : -1;
}

/// 一个共站点是否值得画「线路数徽标」（≥3 条时数字才有信息量）。
bool shouldBadgeStopCount(int routeCount) => routeCount >= 3;
