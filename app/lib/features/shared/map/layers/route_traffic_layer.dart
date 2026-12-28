// L3.5 路况色带层：把线路折线按**逐路段路况**上色。
//
// 用户 2026-12-13 第 9 条：「为什么点地图按钮之后看不到实时路况色块和车辆位置？」
//
// 路况数据来自 CMD=104 的 `speedlist[]`（`docs/DATA-CONTRACT.md` §2.4.6）：
// 长度 = 站数 − 1，第 i 个元素是「第 i 站到第 i+1 站」那一段路的通行状况。
//
// ## 为什么不能直接把「第 i 段」画成第 i 站到第 i+1 站的直线
//
// 那会得到一条由站点直连的锯齿线，而底图上明明有贴着道路的折线（`polylines.json`
// 的 755 个点）。用户上一轮已经为「狗屎折线」骂过一次（m15406 第 5 条），
// 再把线画歪等于把修好的东西改回去。
//
// ## 做法：把折线上的每个点归到最近的一站
//
// 折线是沿道路的一串点，站是道路旁边的点。对折线上每个点，找**最近的那一站**
// （用 GCJ-02 平面近似距离，贵阳尺度误差可忽略），于是折线被切成一串
// 「属于第 k 站」的连续区段。相邻两个点若归属不同站，就在两点中点处断开 ——
// 也就是把分界放在两站之间的路中间，而不是硬切在站点上。
//
// 这是**近似**，必须说明：`speedlist` 说的是「站 i 到站 i+1 之间那段路」，
// 而折线点归属只能靠几何邻近推断，遇到绕行（立交、单行）时归站可能与实际
// 行车顺序差一两站。所以：
//
// - 色带**只用于看颜色**，不提供任何数值（§2.4.6 规则④：`speed` 是上游估计
//   值，不展示）；
// - 没有 `speedlist` 时整条**不画色带**（退回线路本来的颜色），
//   绝不默认绿（§2.4.6 规则②）；
// - 段数与站数对不上时整条丢弃（`RoadTrafficSegments.alignedTo`），
//   不在中间断开（规则③）。
//
// 纯 UI 计算放在 `features/shared/`：不 import `data/`（AGENTS.md R3）。

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/coord/gcj02.dart';
import '../../../../domain/entities/road_traffic.dart';
import '../../../../domain/entities/route_direction.dart';
import '../../../../domain/entities/stop.dart';
import '../../../../design_system/theme/theme_context.dart';
import '../../route/route_rail.dart' show RailTrafficColors;
import '../tianditu_tile_layer.dart';

/// 一段同色的路况色带。
///
/// [points] 已经转成地图坐标（WGS-84），可以直接交给 `Polyline`。
final class TrafficBand {
  const TrafficBand({required this.traffic, required this.points});

  /// 这一段的通行状况。
  final RoadTraffic traffic;

  /// 这一段的折线点（至少 2 个）。
  final List<LatLng> points;

  @override
  String toString() => 'TrafficBand(${traffic.name}, ${points.length} pts)';
}

/// 把一条线路的折线按路况切成若干段。
///
/// [shape] 是沿道路的折线（GCJ-02），[stops] 是这一方向的站表，
/// [traffic] 是逐路段路况。任何一项缺失或长度不符都返回空表 ——
/// 调用方据此**不画**色带，而不是画一条猜的。
List<TrafficBand> buildTrafficBands({
  required List<GeoPoint> shape,
  required List<Stop> stops,
  required RoadTrafficSegments? traffic,
}) {
  if (shape.length < 2 || stops.length < 2) {
    return const <TrafficBand>[];
  }
  final RoadTrafficSegments? aligned = traffic?.alignedTo(stops.length);
  if (aligned == null || !aligned.hasKnown) {
    return const <TrafficBand>[];
  }

  // 折线点 → 最近站的 0 基下标。
  final List<int> owner = <int>[
    for (final GeoPoint point in shape) _nearestStopIndex(point, stops),
  ];

  final List<TrafficBand> bands = <TrafficBand>[];
  List<LatLng> current = <LatLng>[mapLatLng(shape.first)];
  // 第一段：从首点到第一个点，归到它最近那一站的**上游**段。
  // `owner[0]` 若就是第 0 站，段号取 0（第 0 站到第 1 站之间）。
  int currentSegment = owner.first.clamp(0, stops.length - 2);

  for (int i = 1; i < shape.length; i += 1) {
    final int segment = owner[i].clamp(0, stops.length - 2);
    if (segment == currentSegment) {
      current.add(mapLatLng(shape[i]));
      continue;
    }
    // 分界放在两个点中间：先把中点收进当前段，再从它开始新段，
    // 这样两段首尾相接、不留缝，也不会有一段的端点跑到另一段的站上去。
    final LatLng boundary = LatLng(
      (shape[i - 1].latitude + shape[i].latitude) / 2,
      (shape[i - 1].longitude + shape[i].longitude) / 2,
    );
    final LatLng boundaryMap = mapLatLng(GeoPoint(boundary.latitude, boundary.longitude));
    current.add(boundaryMap);
    if (current.length >= 2) {
      bands.add(TrafficBand(traffic: aligned.at(currentSegment), points: current));
    }
    current = <LatLng>[boundaryMap, mapLatLng(shape[i])];
    currentSegment = segment;
  }
  if (current.length >= 2) {
    bands.add(TrafficBand(traffic: aligned.at(currentSegment), points: current));
  }
  return bands;
}

/// 离 [point] 最近的那一站（0 基）。
///
/// 用**平面近似**而不是大圆距离：贵阳南北跨度约 40km，这个尺度上
/// `Δlat × 111320` 的误差远小于站点间距（实测相邻站中位间距约 400m）。
/// 纯几何推断，不做任何「站序」假设 —— 折线点的物理顺序就是行车顺序。
int _nearestStopIndex(GeoPoint point, List<Stop> stops) {
  int best = 0;
  double bestDistance = double.infinity;
  for (int i = 0; i < stops.length; i += 1) {
    final Stop stop = stops[i];
    if (!hasReliablePosition(stop)) continue;
    final double dLat = (stop.position.latitude - point.latitude) * 111320;
    final double dLng =
        (stop.position.longitude - point.longitude) *
        111320 *
        math.cos(point.latitude * math.pi / 180);
    final double d = dLat * dLat + dLng * dLng;
    if (d < bestDistance) {
      bestDistance = d;
      best = i;
    }
  }
  return best;
}

/// 站坐标是否可用（不是 0,0 占位）。
///
/// 与 `domain/policies/default_boarding_stop.dart` 的 `hasReliableStopPosition`
/// 同一条判定，这里内联一份：`features/` 不该 import `domain/policies` 里
/// 与选址相关的规则文件（那条规则服务的是「默认候车站」，与地图无关）。
bool hasReliablePosition(Stop stop) {
  final GeoPoint position = stop.position;
  return !(position.latitude == 0 && position.longitude == 0);
}

/// L3.5 路况色带层。放在 `RouteLineLayer` **之上**、站点圆点之下。
///
/// 色带比线路细一点（8dp vs 5dp 的线）—— 压在线路上时线本身当描边，
/// 用户仍能看出这是一条公交线，而不是一块漂浮的色块。
class RouteTrafficLayer extends StatelessWidget {
  const RouteTrafficLayer({
    super.key,
    required this.routes,
    this.polylines = const <String, List<GeoPoint>>{},
    this.traffic = const <String, RoadTrafficSegments>{},
    this.bandWidth = 8,
  });

  /// 当前显示的线路方向。
  final List<RouteDirection> routes;

  /// 已解码的走向折线，键是 `RouteDirection.key`。
  final Map<String, List<GeoPoint>> polylines;

  /// 每个方向的路况，键是 `RouteDirection.key`。缺失 = 这一轮没拿到。
  final Map<String, RoadTrafficSegments> traffic;

  /// 色带宽度（dp）。
  final double bandWidth;

  @override
  Widget build(BuildContext context) {
    final RailTrafficColors palette = RailTrafficColors.from(context.colors);
    final List<Polyline> lines = <Polyline>[];
    for (final RouteDirection route in routes) {
      final RoadTrafficSegments? segments = traffic[route.key];
      final List<GeoPoint>? shape = polylines[route.key];
      if (segments == null || shape == null) continue;
      final List<TrafficBand> bands = buildTrafficBands(
        shape: shape,
        stops: route.stops,
        traffic: segments,
      );
      for (final TrafficBand band in bands) {
        lines.add(
          Polyline(
            points: band.points,
            strokeWidth: bandWidth,
            color: palette.of(band.traffic).withValues(alpha: 0.9),
            borderStrokeWidth: 0,
            pattern: const StrokePattern.solid(),
          ),
        );
      }
    }
    if (lines.isEmpty) return const SizedBox.shrink();
    return PolylineLayer(polylines: lines);
  }
}
