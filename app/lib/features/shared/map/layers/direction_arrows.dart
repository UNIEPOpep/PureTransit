// 方向箭头的几何（`docs/UI-DESIGN.md` §4.1 图层表「方向箭头」）。
//
// 为什么单独一个纯函数文件：箭头位置与角度是**几何**，不是渲染。放这里
// 就能在 `package:test` 里逐点断言「正东是 90°、正南是 180°」这种容易写反
// 的细节，而不必截图比对。
//
// 角度约定与屏幕坐标一致：**0 = 朝北，顺时针为正**。这正好等于
// `atan2(东分量, 北分量)`，因为地图在上北下南的朝向里，经度增大向右、
// 纬度增大向上。
//
// 纯 Dart（不 import `flutter/*`）：角度用弧度表达，交给渲染层转成旋转。

import 'dart:math' as math;

import '../../../../core/coord/gcj02.dart';
import '../../../../core/coord/distance.dart';
import '../../../../domain/entities/route_direction.dart';
import '../../../../domain/entities/stop.dart';

/// 一个方向箭头。
final class DirectionArrow {
  const DirectionArrow({required this.position, required this.angleRadians});

  /// 箭头位置：该区间两站的中点（GCJ-02）。
  ///
  /// 用中点而不是「距起点 30%」之类的比例：中点对两站之间任何形状的线路
  /// 都是最稳的选择，而按比例放会在站距极短的相邻区间里挤成一团。
  final GeoPoint position;

  /// 朝向，0 = 正北，顺时针为正（弧度，范围 `[0, 2π)`）。
  final double angleRadians;
}

/// 沿 [direction] 的站序，为每个足够长的区间生成一个箭头。
///
/// [minSegmentMeters] 是「太短的区间不放箭头」的下限：站距只有几米时，
/// 箭头会与上一个/下一个叠在一起，变成一片噪点而不是方向指示。默认 20 米
/// —— 小于这个距离在常见缩放级别下两站本来就重合。
List<DirectionArrow> arrowsAlong(RouteDirection direction, {double minSegmentMeters = 20.0}) {
  final List<Stop> stops = direction.stops;
  if (stops.length < 2) return const <DirectionArrow>[];

  final List<DirectionArrow> arrows = <DirectionArrow>[];
  for (var i = 0; i + 1 < stops.length; i++) {
    final Stop from = stops[i];
    final Stop to = stops[i + 1];
    if (distanceMeters(from.position, to.position) < minSegmentMeters) continue;

    final double dLat = to.position.latitude - from.position.latitude;
    final double dLng = to.position.longitude - from.position.longitude;
    if (dLat == 0 && dLng == 0) continue;

    arrows.add(
      DirectionArrow(
        position: GeoPoint(
          (from.position.latitude + to.position.latitude) / 2,
          (from.position.longitude + to.position.longitude) / 2,
        ),
        // 0 指北、顺时针为正 ⇒ atan2(东, 北)。经度向东为正，纬度向北为正。
        angleRadians: _bearingRadians(east: dLng, north: dLat),
      ),
    );
  }
  return arrows;
}

/// 由「东分量 / 北分量」求朝向角，归一到 `[0, 2π)`。
double _bearingRadians({required double east, required double north}) {
  final double raw = math.atan2(east, north);
  return raw < 0 ? raw + 2 * math.pi : raw;
}
