// 地图页的底图档位与实时路况开关：两页共用同一组浮钮。
//
// 为什么抽出来：用户 2026-12-18 说「地图页喊你做的标准/卫星底图切换呢？实时路况
// 开关呢？」—— App 里其实有**两个**「地图页」：线路详情的 `/route/:id/map`
// （`RouteMapPage`）和对比地图 `/compare/map`（`CompareMapPage`）。两个都得有，
// 而不是只给其中一个加一套 —— 用户从来分不清「地图页」指哪个，只会觉得「这次又有
// 一次没有」。
//
// 原来这组按钮写在 `features/map/map_page.dart`，而那个页面**没有任何路由能进去**
// （只有测试在用），用户在 App 里永远看不到。把浮钮搬到这里之后，两个真实可达的
// 地图页各挂一份，`map_page.dart` 也随之改用它 —— 一份实现，三处使用。

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../core/coord/gcj02.dart';
import '../../../design_system/design_system.dart';
import 'bus_map.dart';
import 'network_traffic.dart';
import 'tianditu_tile_layer.dart';

/// 两个可达地图页共用这一个图层栈。路网在底图之上、所有公交覆盖物之下。
class TransitMapView extends StatefulWidget {
  const TransitMapView({
    super.key,
    required this.mapController,
    required this.initialZoom,
    required this.initialCenter,
    required this.overlays,
    this.hasKeyOverride,
    this.trafficSource,
    this.onZoomChanged,
    this.routeTrafficOn = false,
    this.onRouteTrafficChanged,
  });

  final MapController mapController;
  final double initialZoom;
  final GeoPoint? initialCenter;
  final List<Widget> overlays;
  final bool? hasKeyOverride;
  final TrafficTileSource? trafficSource;
  final ValueChanged<MapCamera>? onZoomChanged;
  final bool routeTrafficOn;
  final ValueChanged<bool>? onRouteTrafficChanged;

  @override
  State<TransitMapView> createState() => _TransitMapViewState();
}

class _TransitMapViewState extends State<TransitMapView> {
  MapBaseLayer _base = MapBaseLayer.standard;
  bool _networkOn = false;

  @override
  Widget build(BuildContext context) {
    final hasMap = widget.hasKeyOverride ?? hasTiandituKey;
    final source = widget.trafficSource ?? TrafficTileSource.configured;
    final visible = _networkOn && hasMap ? source : null;
    return Stack(
      children: [
        TiandituMap(
          mapController: widget.mapController,
          hasKeyOverride: widget.hasKeyOverride,
          initialZoom: widget.initialZoom,
          initialCenter: widget.initialCenter,
          onZoomChanged: widget.onZoomChanged,
          baseLayer: _base,
          tileFilter: mapTileFilterFor(context),
          overlays: [
            if (visible != null) NetworkTrafficLayer(source: visible),
            ...widget.overlays,
          ],
        ),
        if (hasMap)
          Positioned(
            left: AppSpacing.md,
            right: MediaQuery.sizeOf(context).width / 2,
            bottom: AppSpacing.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (visible != null)
                  Material(
                    color: context.colors.surface,
                    borderRadius: AppRadiiShape.allMd,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      child: Text('路况 © ${visible.credit}', style: context.type.caption),
                    ),
                  ),
                const TiandituAttribution(),
              ],
            ),
          ),
        if (hasMap)
          Positioned(
            right: AppSpacing.sm,
            bottom: AppSpacing.lg,
            top: AppSpacing.sm,
            child: Align(
              alignment: Alignment.bottomRight,
              child: SingleChildScrollView(
                child: MapViewToggles(
                  baseLayer: _base,
                  onBaseLayerChanged: (next) {
                    if (next != _base) setState(() => _base = next);
                  },
                  networkOn: source == null ? null : _networkOn,
                  onNetworkTap: source == null
                      ? () => BusToast.show(context, '暂未接入全路网实时路况')
                      : () => setState(() => _networkOn = !_networkOn),
                  trafficOn: widget.routeTrafficOn,
                  onTrafficChanged: widget.onRouteTrafficChanged,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 未接入图源时可查原因，但不宣称有可切换的全图数据。
class MapViewToggles extends StatelessWidget {
  const MapViewToggles({
    required this.baseLayer,
    required this.onBaseLayerChanged,
    required this.trafficOn,
    this.onTrafficChanged,
    this.networkOn,
    this.onNetworkTap,
    this.showBaseLayer = true,
    super.key,
  });

  final MapBaseLayer baseLayer;
  final ValueChanged<MapBaseLayer> onBaseLayerChanged;

  /// 单线区间和全图路网互不修改。
  final bool trafficOn;
  final ValueChanged<bool>? onTrafficChanged;
  final bool? networkOn;
  final VoidCallback? onNetworkTap;

  /// 是否给出底图切换。对比地图给（它也要看底图），线路地图也给。
  final bool showBaseLayer;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        if (onNetworkTap case final tap?) ...[
          _TrafficToggle(label: '全图路况', on: networkOn, onTap: tap),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (onTrafficChanged case final change?) ...<Widget>[
          _TrafficToggle(label: '线路路况', on: trafficOn, onTap: () => change(!trafficOn)),
          if (showBaseLayer) const SizedBox(height: AppSpacing.sm),
        ],
        if (showBaseLayer) _BaseLayerToggle(value: baseLayer, onChanged: onBaseLayerChanged),
      ],
    );
  }
}

/// 实时路况开关。一个按钮，按一下关、再按一下开。
///
/// 为什么不做 `Switch`：浮钮只有 40dp 宽，`Switch` 光拇指就要 32dp，再配标签
/// 必然换行；而这个开关只有两种状态、点一次切一次，按钮足够。关掉时图标与文字
/// 一起变灰，**不隐藏** —— 隐藏会让用户找不到重新打开的入口。
class _TrafficToggle extends StatelessWidget {
  const _TrafficToggle({required this.label, required this.on, required this.onTap});

  final String label;
  final bool? on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color fg = on == true ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      value: switch (on) {
        true => '已开启',
        false => '已关闭',
        null => '未接入',
      },
      // `excludeSemantics` 会连 InkWell 的点击动作一起挡掉，读屏只剩「按钮」
      // 却按不动。所以这里自己带 `onTap`。
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: AppRadiiShape.allMd,
        elevation: 2,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.traffic_outlined, size: 18, color: fg),
                const SizedBox(width: 6),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: on == true ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (on == null)
                      Text('未接入', style: theme.textTheme.labelSmall?.copyWith(color: fg)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 标准 / 卫星两档底图。纵向两个按钮，共用一个 10dp 圆角的卡片。
///
/// **文案是「标准 / 卫星」，不是「标准地图 / 卫星地图」**：按钮只有 40dp 宽，
/// 多两个字就要换行或被截断，而「卫星」两个字已经说清了。
class _BaseLayerToggle extends StatelessWidget {
  const _BaseLayerToggle({required this.value, required this.onChanged});

  final MapBaseLayer value;
  final ValueChanged<MapBaseLayer> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.92),
      borderRadius: AppRadiiShape.allMd,
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _BaseLayerButton(
            label: '标准',
            icon: Icons.map_outlined,
            selected: value == MapBaseLayer.standard,
            onTap: () => onChanged(MapBaseLayer.standard),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _BaseLayerButton(
            label: '卫星',
            icon: Icons.satellite_alt_outlined,
            selected: value == MapBaseLayer.satellite,
            onTap: () => onChanged(MapBaseLayer.satellite),
          ),
        ],
      ),
    );
  }
}

class _BaseLayerButton extends StatelessWidget {
  const _BaseLayerButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color fg = selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label 底图',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
