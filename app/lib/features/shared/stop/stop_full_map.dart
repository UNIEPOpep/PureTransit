// 站点详情「全屏地图」（`docs/UI-DESIGN.md` §4.4）。
//
// 为什么要有它：详情页里的迷你地图只有 160dp，两指捏合能放大一点，但单指
// 拖动被让给了外层列表（否则列表滑不动）。真正要看清「这几个站台怎么摆、
// 周边有哪条路」时，需要一个能自由拖动、缩放到街区级的地方。
//
// 三个刻意的选择：
//
// 1. **单指拖动在这里是全开的**。这一页整屏都是地图，没有外层滚动视图要
//    让，手势不再互相抢。
// 2. **复用同一套站点圆点与配色**（`StopMiniMap` 的画法），焦点站加环：
//    两个页面画同一个站簇，样式漂开会让用户以为是两处不同的地方。
// 3. **仍然画天地图来源标注**。换了个页面不等于不用署名（`docs/MAP.md` §1）。

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../design_system/design_system.dart';
import '../../../domain/entities/stop.dart';
import '../map/tianditu_tile_layer.dart';

/// 全屏地图的初始缩放。比迷你地图的 16 再进一级：这一页就是来看细节的。
const double stopFullMapZoom = 17;

/// 打开全屏站点地图。
///
/// [stops] 是这一簇要画出来的站台（主站 + `also` 聚合出的其他站台）。
/// 返回的 Future 在用户返回时完成 —— 调用方一般不需要等它。
Future<void> showStopFullMap(
  BuildContext context, {
  required List<Stop> stops,
  String? focusedStopId,
  MapTileFilter? tileFilter,
  bool? hasKeyOverride,
}) {
  if (stops.isEmpty) {
    // 没有坐标就画不了图。与其推一个空白页，不如什么都不做。
    return Future<void>.value();
  }
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext _) => StopFullMapPage(
        stops: stops,
        focusedStopId: focusedStopId,
        tileFilter: tileFilter,
        hasKeyOverride: hasKeyOverride,
      ),
    ),
  );
}

/// 整屏的站点地图。
class StopFullMapPage extends StatefulWidget {
  const StopFullMapPage({
    required this.stops,
    this.focusedStopId,
    this.tileFilter,
    this.hasKeyOverride,
    super.key,
  });

  final List<Stop> stops;
  final String? focusedStopId;
  final MapTileFilter? tileFilter;
  final bool? hasKeyOverride;

  @override
  State<StopFullMapPage> createState() => _StopFullMapPageState();
}

class _StopFullMapPageState extends State<StopFullMapPage> {
  final MapController _mapController = MapController();

  @override
  Widget build(BuildContext context) {
    final List<Stop> stops = widget.stops;
    final Stop center = stops.firstWhere(
      (Stop stop) => stop.id == widget.focusedStopId,
      orElse: () => stops.first,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(center.name),
        // 站名可能很长（上游带「①分站」这类后缀），给两行，不截成一个字。
        titleTextStyle: context.type.title,
      ),
      body: Stack(
        children: <Widget>[
          TiandituMap(
            mapController: _mapController,
            hasKeyOverride: widget.hasKeyOverride,
            tileFilter: widget.tileFilter,
            initialCenter: center.position,
            initialZoom: stopFullMapZoom,
            // 这一页整屏是地图，单指拖动也开着（不像迷你地图要让给列表）。
            interactive: true,
            overlays: <Widget>[
              MarkerLayer(
                markers: <Marker>[
                  for (final Stop stop in stops)
                    Marker(
                      point: mapLatLng(stop.position),
                      width: _dotSize(stop),
                      height: _dotSize(stop),
                      child: _StopDot(stop: stop, focused: stop.id == widget.focusedStopId),
                    ),
                ],
              ),
            ],
          ),
          const Positioned(left: 8, bottom: 8, child: TiandituAttribution()),
        ],
      ),
    );
  }

  double _dotSize(Stop stop) => stop.id == widget.focusedStopId ? 26 : 20;
}

/// 一个站点圆点。焦点站更大、有描边环，与迷你地图同一套视觉。
class _StopDot extends StatelessWidget {
  const _StopDot({required this.stop, required this.focused});

  final Stop stop;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: focused ? '${stop.name}，当前站' : stop.name,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: focused ? context.colors.ink : context.colors.textMuted.withValues(alpha: 0.85),
          border: Border.all(color: context.colors.surface, width: AppStrokes.focus),
        ),
      ),
    );
  }
}
