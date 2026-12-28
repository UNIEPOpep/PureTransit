// 站点详情的迷你地图（`docs/UI-DESIGN.md` §4.4「迷你地图 160dp」）。
//
// 四个刻意的选择：
//
// 1. **两指缩放开、单指拖动关**（`interactionFlags`）。真机现场
//    （2026-12-11）：这块 160dp 的小图原本完全不能动，想看清几个站台怎么摆
//    没有任何办法。但也不能全开：它与线路列表同处一个纵向滚动视图，单指
//    拖动被地图吃掉后，用户往下滑想多看两条线路时列表纹丝不动。折中是
//    「单指拖动留给列表、两指捏合归地图」，另配一个全屏入口（[onExpand]）
//    去那里随便拖。
// 2. **初始缩放 16**。160dp 高的小窗配 13 级只能看到几个街区外的主干道，
//    站点圆点在 14 级以下还被门控掉（`stop_visibility.dart`），缩略图会
//    变成一张没有标记的底图 —— 那就等于没有缩略图。
// 3. **多站台全画、焦点站加环**。`?also=` 聚合出的多个站台彼此相距几十米，
//    在小窗里同屏可见；只画主站会让人以为其他站台在别处。
// 4. **全屏按钮只在有去处时画**。没有 [onExpand] 就不画 —— 一个点了没反应
//    的按钮比没有按钮更糟。

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../design_system/design_system.dart';
import '../../../domain/entities/stop.dart';
import '../map/tianditu_tile_layer.dart';

/// 迷你地图高度（dp）。§4.4 的稿子上写死 160。
const double stopMiniMapHeight = 160;

/// 迷你地图缩放级别。理由见文件头注第 2 条。
const double stopMiniMapZoom = 16;

/// 焦点站在迷你地图上的圆点半径（px）。
const double stopMiniMapFocusRadius = 7;

/// 非焦点站台的圆点半径（px）。
const double stopMiniMapDotRadius = 5;

/// 站点详情页的迷你地图。
class StopMiniMap extends StatefulWidget {
  const StopMiniMap({
    required this.stops,
    this.focusedStopId,
    this.tileFilter,
    this.hasKeyOverride,
    this.onTap,
    this.onExpand,
    super.key,
  });

  /// 要画出来的站点（主站 + `also` 聚合出的其他站台）。
  final List<Stop> stops;

  /// 焦点站（AppBar 上那个站）的 `Stop.id`。它画得大一圈并加描边环。
  final String? focusedStopId;

  /// 瓦片滤镜。深色主题传 [mapTileFilterFor] 的结果。
  final MapTileFilter? tileFilter;

  /// 覆盖「有没有天地图 key」的判定，**仅供测试**（同 `TiandituMap`）。
  final bool? hasKeyOverride;

  /// 点缩略图。`null` = 不可点（没有更大的一处可去）。
  final VoidCallback? onTap;

  /// 右上角「全屏地图」。`null` = 不画这个按钮。
  ///
  /// 与 [onTap] 分开：点图是「看这一带」，全屏是「我要拖要看细节」。
  /// 两个意图不同，入口也就不该合成一个。
  final VoidCallback? onExpand;

  @override
  State<StopMiniMap> createState() => _StopMiniMapState();
}

class _StopMiniMapState extends State<StopMiniMap> {
  // `MapController` 必须在 State 上建：每次 build 新建一个会让 `FlutterMap`
  // 每帧重挂载，缩略图会闪。
  final MapController _mapController = MapController();

  @override
  Widget build(BuildContext context) {
    final List<Stop> stops = widget.stops;
    if (stops.isEmpty) {
      // 没有坐标就画不了图。空白 160dp 的方块会让人以为地图在加载。
      return const SizedBox.shrink();
    }
    final Stop center = _centerStop(stops);
    final Widget map = ClipRRect(
      borderRadius: AppRadiiShape.allMd,
      child: SizedBox(
        height: stopMiniMapHeight,
        child: TiandituMap(
          mapController: _mapController,
          hasKeyOverride: widget.hasKeyOverride,
          tileFilter: widget.tileFilter,
          initialCenter: center.position,
          initialZoom: stopMiniMapZoom,
          // 单指拖动留给外层列表（`drag` 关掉），两指捏合归地图。
          // 旋转永远关掉：上北下南对公交场景不能丢（`docs/MAP.md` §4.1）。
          interactionFlags: InteractiveFlag.pinchZoom,
          // 160dp 塞不下整块缺 key 说明（会溢出），缩略图只放一行结论。
          compactMissingKeyNotice: true,
          overlays: <Widget>[_dots(context, stops)],
        ),
      ),
    );
    final Widget framed = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadiiShape.allMd,
        border: Border.all(color: context.colors.border, width: AppStrokes.hairline),
      ),
      child: map,
    );
    return Stack(
      children: <Widget>[
        if (widget.onTap == null)
          framed
        else
          GestureDetector(onTap: widget.onTap, behavior: HitTestBehavior.opaque, child: framed),
        if (widget.onExpand case final VoidCallback expand)
          Positioned(right: 4, top: 4, child: _ExpandButton(onPressed: expand)),
        // 来源标注是使用天地图的义务（`docs/MAP.md` §1），缩略图也不能省：
        // 它仍然是在展示天地图的瓦片。
        const Positioned(left: 4, bottom: 4, child: TiandituAttribution()),
      ],
    );
  }

  /// 取焦点站为中心；焦点站不在列表里时退回第一个。
  Stop _centerStop(List<Stop> stops) {
    final String? focused = widget.focusedStopId;
    if (focused != null) {
      for (final Stop stop in stops) {
        if (stop.id == focused) return stop;
      }
    }
    return stops.first;
  }

  Widget _dots(BuildContext context, List<Stop> stops) {
    final String? focused = widget.focusedStopId;
    return CircleLayer(
      circles: <CircleMarker>[
        for (final Stop stop in stops)
          CircleMarker(
            point: mapLatLng(stop.position),
            radius: stop.id == focused ? stopMiniMapFocusRadius : stopMiniMapDotRadius,
            color: stop.id == focused
                ? context.colors.ink
                : context.colors.textMuted.withValues(alpha: 0.85),
            borderStrokeWidth: AppStrokes.focus,
            borderColor: context.colors.surface,
          ),
      ],
    );
  }
}

/// 迷你地图右上角的「全屏地图」按钮。
///
/// 白底圆形 + 深色图标：底图颜色不可控（浅色街道、深色夜间滤镜、卫星图），
/// 半透明背景在某种底图上一定糊掉，不透明才在任何底图上都读得出来。
class _ExpandButton extends StatelessWidget {
  const _ExpandButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Tooltip(
          message: '全屏地图',
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Icon(Icons.open_in_full, size: 18, color: context.colors.textPrimary),
          ),
        ),
      ),
    );
  }
}
