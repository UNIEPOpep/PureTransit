// L3 线路层。见 `docs/MAP.md` §4.1（「每条线一个 Polyline 图层」）与 T2.2。
//
// 一个 `PolylineLayer` 里放多条 `Polyline`，而不是每条线各一个
// `PolylineLayer`：`docs/MAP.md` §4.1 的「每条线一个 Polyline 图层」说的是
// **一线路一条折线**（不把多条线混进一条折线里），而不是必须嵌套 N 个
// `PolylineLayer`。后者每层各占一次重绘，5 条线时纯属浪费；且共站层要压
// 在线路之上，层级数越少越容易检查顺序。
//
// **坐标必须过 `mapLatLng`**（`Stop.position` 是 GCJ-02，地图库吃 WGS-84）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../../core/coord/gcj02.dart';
import '../../../../domain/entities/route_direction.dart';
import 'route_layer_manager.dart';
import 'route_palette.dart';
import '../tianditu_tile_layer.dart';

/// L3 线路折线层。
class RouteLineLayer extends StatelessWidget {
  const RouteLineLayer({
    super.key,
    required this.routes,
    required this.colors,
    this.polylines = const <String, List<GeoPoint>>{},
  });

  final List<RouteDirection> routes;
  final RouteColorAssignment? colors;

  /// 已解码的走向折线，键是 `RouteDirection.key`（`'229路/upper'`）。
  ///
  /// **为空不是错误**：旧包没有 `polylines.json`、或者这条方向本来就缺折线时
  /// 这里就是空的。此时用站点坐标连折线（也就是之前的行为）——退到直连
  /// 是**有据可查的降级**，因为站点坐标本身是真的，只是线不是道路走向。
  /// 这不是 R2 违规：R2 禁止的是「拿猜测值冒充事实」，而这里是「用已知的
  /// 站点连出近似的线」，且地图上有来源说明。
  final Map<String, List<GeoPoint>> polylines;

  @override
  Widget build(BuildContext context) {
    final polylines = <Polyline>[];
    for (final RouteDirection route in routes) {
      final Polyline? line = _polylineFor(route);
      // 少于两个点的「线」画不出来，且 `PolylineLayer` 会直接断言失败
      // （`LatLngBounds cannot be created with an empty List of LatLng`）。
      // 站表与折线都缺的方向是真会出现的：静态包里某条线的 `nihelist`
      // 没抓到、站表又正好这一版为空。整页陪崩没有道理，这一条如实不画。
      if (line != null) polylines.add(line);
    }
    // `cullingMargin` 保持默认：线路只在屏幕附近才进 painter。`null` 会关掉
    // 剔除，在 5 条线时看不出差别，但真有几条长线时会白白多算。
    return PolylineLayer(polylines: polylines);
  }

  Polyline? _polylineFor(RouteDirection route) {
    final color = colors?.colorOf(route.key) ?? const Color(0xFF757575);
    final List<GeoPoint>? shape = polylines[route.key];
    // 有折线就用折线（贴着道路），没有才退到连站。`shape` 长度 < 2 视为
    // 没有：一个点的「线」画不出来，`decodePolyline` 也只在完整解出时才返回
    // 非空，但这里再挡一次，避免调用方直接塞进脏数据。
    final List<GeoPoint> points = (shape != null && shape.length >= 2)
        ? shape
        : <GeoPoint>[for (final stop in route.stops) stop.position];
    if (points.length < 2) return null;
    return Polyline(
      points: [for (final GeoPoint point in points) mapLatLng(point)],
      // 白描边是为了在深色底图（楼房、水面）上仍看得清；`MAP.md` §4.3 定的是
      // 4 dp 线宽 + 1 dp 白描边，两个值都取自 `route_palette.dart`。
      strokeWidth: routeLineWidthDp,
      color: color.withValues(alpha: routeOpacity),
      borderStrokeWidth: routeOutlineWidthDp,
      borderColor: Colors.white.withValues(alpha: routeOpacity),
      // T2.2 一律实线：线型区分（§7 无障碍）不在本轮验收清单内，
      // 提前引入 dashed 属于超范围，且会让「哪条线是虚线」变成半成品。
      pattern: const StrokePattern.solid(),
    );
  }
}
