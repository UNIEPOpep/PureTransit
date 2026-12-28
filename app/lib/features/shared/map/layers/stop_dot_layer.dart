// L2 站点层。见 `docs/MAP.md` §4.1 与 `docs/ai/TASKS.md` T2.2。
//
// 这个文件是薄薄一层适配：把 `route_stop_points.dart` 算好的点交给
// `CircleLayer`。能算的都留在纯 Dart 那边，理由见那个文件的头注。
//
// **坐标必须过 `mapLatLng`**：`Stop.position` 是内部标准 GCJ-02，地图库吃
// WGS-84。漏转一次会整体偏移 400–600 米，而且不会报任何错
// （`tianditu_tile_layer.dart` 头注）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../../domain/entities/route_direction.dart';
import 'route_layer_manager.dart';
import 'route_stop_points.dart';
import 'stop_visibility.dart';
import '../tianditu_tile_layer.dart';

/// L2 站点小圆点层。
///
/// 只画**选中线路**的站点。未选中任何线路时给空列表 —— 不画任何点，
/// 也不猜用户想看哪条线（R2）。
class StopDotLayer extends StatelessWidget {
  const StopDotLayer({
    super.key,
    required this.routes,
    required this.colors,
    this.focusedStopId,
    this.zoom,
  });

  /// 当前选中的线路方向。顺序决定去重时「共站归谁」。
  final List<RouteDirection> routes;

  /// 配色分配。取不到颜色的线路用中性灰，而不是随便挑一个颜色 ——
  /// 挑错了会把两条不相干的线画成同色，比灰色更难发现是错的。
  final RouteColorAssignment? colors;

  /// 当前焦点站的 `Stop.id`。为空表示没有焦点站。
  ///
  /// 焦点站画成实心大点 + 深色描边：收藏时会把它带进收藏（作为乘车站），
  /// 所以用户必须能看见「现在选的是哪一站」。看不见的话就会出现
  /// 「我以为收藏的是这站、结果记成了上一站」这类说不清的错。
  final String? focusedStopId;

  /// 当前缩放级别。`null` = 不知道，此时**照常画**（宁可多画也不吞掉）。
  ///
  /// 传了它就按 `docs/UI-DESIGN.md` §4.1 的门控：< 14 不画站点 —— 低缩放下
  /// 一个路口能塞进十几个点，画出来是一团糊，反而看不出线路走向。
  final double? zoom;

  @override
  Widget build(BuildContext context) {
    final double? zoom = this.zoom;
    if (zoom != null && !shouldShowStopDots(zoom)) {
      // 焦点站仍然画：它是用户主动选中的那个站，低缩放下消失会让人以为
      // 「刚刚点的站不见了」。
      final String? focused = focusedStopId;
      if (focused == null) return const SizedBox.shrink();
    }
    final points = stopPointsFor(routes);
    final String? focused = focusedStopId;
    final bool gated = zoom != null && !shouldShowStopDots(zoom);
    final circles = <CircleMarker>[
      for (final point in points)
        if (!gated || point.stop.id == focusedStopId)
          CircleMarker(
            point: mapLatLng(point.stop.position),
            radius: point.stop.id == focused ? focusedStopRadiusPx : stopDotRadiusPx,
            color: _colorFor(point).withValues(alpha: stopDotOpacity),
            borderStrokeWidth: point.stop.id == focused
                ? focusedStopBorderWidthPx
                : stopDotBorderWidthPx,
            borderColor: Colors.white.withValues(
              alpha: point.stop.id == focused ? 1.0 : stopDotOpacity,
            ),
          ),
    ];
    // 焦点站再叠一层描边环。只靠「变大一点」在密集站点里看不出来 ——
    // 而这一层是外面套的环，与相邻圆点尺寸无关，缩放到 11 级也认得出。
    if (focused != null) {
      for (final point in points) {
        if (point.stop.id == focused) {
          circles.add(
            CircleMarker(
              point: mapLatLng(point.stop.position),
              radius: focusedStopRadiusPx + focusedStopHaloGapPx,
              color: Colors.transparent,
              borderStrokeWidth: focusedStopHaloWidthPx,
              borderColor: _colorFor(point),
            ),
          );
        }
      }
    }
    return CircleLayer(circles: circles);
  }

  Color _colorFor(RouteStopPoint point) {
    final assigned = colors?.colorOf(point.routeKey);
    // 取不到颜色说明调用方漏传了该线路的配色。灰色是刻意选择的「显眼的错」：
    // 屏幕上出现一片灰点会立刻被看见，而随手挑一个颜色会让错误藏起来。
    return assigned ?? const Color(0xFF757575);
  }
}
