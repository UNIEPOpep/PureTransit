// 共线段通道层、方向箭头层、用户位置层（`docs/UI-DESIGN.md` §4.1 图层表）。
//
// 三层的绘制顺序（自下而上）：通道 → 线路 → 箭头 → 站点 → 共站 → 车辆 → 用户位置。
// 每一层都只做「把纯几何交给 flutter_map」，几何本身在同目录的
// `segment_channel.dart` / `direction_arrows.dart` / `stop_visibility.dart`。

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/coord/gcj02.dart';
import '../../../../design_system/tokens/map_overlay_colors.dart';
import '../../../../domain/entities/route_direction.dart';
import '../../../../domain/entities/shared_segment.dart';
import '../tianditu_tile_layer.dart';
import 'direction_arrows.dart';
import 'segment_channel.dart';

/// 共线段通道的中性衬底色。值在 `tokens/map_overlay_colors.dart`。
///
/// 刻意不取任何线路色：通道表达的是「几条线共用这一段」，用某条线的颜色
/// 会把它读成那条线的属性（与共站脉冲环同一个理由）。
const Color segmentChannelColor = MapOverlayColors.segmentChannel;

/// 通道线宽。比线路本身（4dp）宽三倍，两侧各露出约 4dp。
///
/// 2026-12-19 由 9dp 加宽到 12dp：9dp 时两侧只露 2.5dp，在卫星底图上几乎看不
/// 出来，用户的原话是「高亮呢？」。共线段是这一页要回答的核心问题之一，
/// 它必须一眼可见。
const double segmentChannelWidthDp = 12.0;

/// 通道的不透明度。
///
/// 0.55 → 0.72：通道压在 4dp 线路**下面**，它越淡越像「线路自己带了阴影」，
/// 越浓才越像「这一段有几条线共用」。0.72 时仍能透出底图道路，不会糊成一块。
const double segmentChannelOpacity = 0.72;

/// 共线段通道层。
///
/// 没有共线段时返回空 `PolylineLayer`：空列表不触发任何绘制，
/// 不必额外判空返回 `SizedBox`。
class SegmentChannelLayer extends StatelessWidget {
  const SegmentChannelLayer({
    super.key,
    required this.segments,
    this.polylines = const <String, List<GeoPoint>>{},
  });

  final List<SharedSegment> segments;
  final Map<String, List<GeoPoint>> polylines;

  @override
  Widget build(BuildContext context) {
    final List<SegmentChannel> channels = channelsFor(segments, polylines: polylines);
    return PolylineLayer(
      polylines: <Polyline>[
        for (final SegmentChannel channel in channels)
          if (channel.points.length >= 2)
            Polyline(
              points: <LatLng>[for (final point in channel.points) mapLatLng(point)],
              strokeWidth: segmentChannelWidthDp,
              color: segmentChannelColor.withValues(alpha: segmentChannelOpacity),
              // 通道不加描边：它的职责是「在下面垫一条更宽的底」，
              // 加了白边反而会在两条线路之间画出一条亮线，看起来像第三条线。
              borderStrokeWidth: 0,
            ),
      ],
    );
  }
}

/// 方向箭头。`›` 画在每个区间中点，随行进方向旋转。
///
/// 用 `MarkerLayer` 而不是给 `Polyline` 加 `pattern`：flutter_map 的虚线图案
/// 不能指向行进方向（它只有固定间隔的短划），而「往哪开」必须由方向决定。
class DirectionArrowLayer extends StatelessWidget {
  const DirectionArrowLayer({super.key, required this.routes});

  final List<RouteDirection> routes;

  /// 单个箭头的像素尺寸。
  static const double arrowSize = 14.0;

  @override
  Widget build(BuildContext context) {
    final List<Marker> markers = <Marker>[];
    for (final RouteDirection route in routes) {
      for (final DirectionArrow arrow in arrowsAlong(route)) {
        markers.add(
          Marker(
            point: mapLatLng(arrow.position),
            width: arrowSize,
            height: arrowSize,
            child: Transform.rotate(
              angle: arrow.angleRadians,
              child: const Icon(
                Icons.navigation,
                size: arrowSize,
                // 与共站环同色系但更淡：箭头是次要提示，不能盖过站点与车辆。
                color: MapOverlayColors.directionArrow,
              ),
            ),
          ),
        );
      }
    }
    return MarkerLayer(markers: markers);
  }
}

/// 用户位置层。
///
/// [position] 为 `null` 时**不画** —— 没有定位就不该在地图上放一个假点
/// （R2）。这与「定位失败要不要说」是两件事：说明文字由调用方给。
class UserLocationLayer extends StatelessWidget {
  const UserLocationLayer({super.key, required this.position});

  final GeoPoint? position;

  /// 蓝点直径。
  static const double dotRadiusPx = 7.0;

  /// 外圈光晕直径。
  static const double haloRadiusPx = 18.0;

  @override
  Widget build(BuildContext context) {
    final GeoPoint? position = this.position;
    if (position == null) return const SizedBox.shrink();

    return CircleLayer(
      circles: <CircleMarker>[
        // 光晕在下：先画的外圈，后画的盖在上面。
        CircleMarker(
          point: mapLatLng(position),
          radius: haloRadiusPx,
          color: MapOverlayColors.userHalo,
          borderStrokeWidth: 0,
        ),
        CircleMarker(
          point: mapLatLng(position),
          radius: dotRadiusPx,
          color: MapOverlayColors.userDot,
          borderStrokeWidth: 2.0,
          borderColor: MapOverlayColors.userDotBorder,
        ),
      ],
    );
  }
}
