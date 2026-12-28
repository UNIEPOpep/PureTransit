// 线路地图页（`docs/UI-DESIGN.md` §4.2 的「地图」入口）。
//
// 这一页只回答一个问题：**这班车现在走到哪了**。所以它只画一层线（这条
// 方向），不加搜索、不加线路选择器、不加收藏面板 —— 那些都在别处。
//
// 走向折线来自静态包（`polylines.json` → `route_polylines` 表），是上游
// `nihelist` 的原样轨迹，**贴着道路**。缺折线时 `RouteLineLayer` 会退回
// 按站点连线，并在页脚如实说明「这条线没有道路走向数据」，而不是假装
// 直连的线就是道路（R2）。
//
// 依赖方向：只 import `domain/`、`design_system/`、`features/shared/`，
// 不 import `data/`（R3）。折线由组合根注入成一个
// `Future<Map<String, List<GeoPoint>>>`，本页不知道它从 sqlite 还是网络来。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/coord/gcj02.dart';
import '../../design_system/design_system.dart' hide Size;
import '../../design_system/design_system.dart' as ds show Size;
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../shared/map/network_traffic.dart';
import '../shared/map/polyline_store.dart';
import '../shared/map/layers/route_bounds.dart';
import '../shared/map/layers/route_line_layer.dart';
import '../shared/map/layers/route_layer_manager.dart';
import '../shared/map/layers/route_traffic_layer.dart';
import '../shared/map/layers/vehicle_layer.dart';
import '../../domain/entities/road_traffic.dart';
import '../shared/map/layers/stop_dot_layer.dart';
import '../shared/map/map_view_toggles.dart';
import '../shared/map/tianditu_tile_layer.dart';
import '../shared/refresh/refresh_visibility.dart';
import 'route_direction_title.dart';

/// 一条线路方向的地图视图。
class RouteMapPage extends StatefulWidget {
  const RouteMapPage({
    required this.direction,
    this.polylineLoader,
    this.boardingIndex,
    this.hasMapKeyOverride,
    this.trafficSource,
    this.onOpenStop,
    this.vehicleFetcher,
    super.key,
  });

  /// 拉这一方向的实时车辆与路况。
  ///
  /// 用户 2026-12-13 第 9 条：地图页看不到车辆位置与路况色块。数据本来就有
  /// （详情页在用同一个端口），只是这一页没接。`null` = 宿主没有车辆数据，
  /// 此时页面只画线路与站点，**不假装没有车**（底部说明里如实写）。
  final VehicleFetcher? vehicleFetcher;

  final RouteDirection direction;

  /// 读走向折线的端口（编码串）。`null` = 这个宿主没有折线数据。
  ///
  /// 不用「传进来的已解码点表」：383×2 条约 30 万点，只有打开这一页时
  /// 才需要解这一条 —— 让页面自己在 `initState` 里按需解，避免调用方
  /// 为了建这个页面先把整条线解开（`polyline_store.dart` 头注）。
  final PolylineLoader? polylineLoader;

  /// 候车站下标（0 基）。给了就在地图上高亮它。
  final int? boardingIndex;

  /// 覆盖 `hasTiandituKey` 的判定，**仅供测试**（`TiandituMap.hasKeyOverride`）。
  final bool? hasMapKeyOverride;
  final TrafficTileSource? trafficSource;

  /// 点站点圆点。`null` 时圆点不可点。
  final ValueChanged<Stop>? onOpenStop;

  /// 整条线一行可走完时的初始缩放；否则按站点包围盒缩到全部可见。
  static const double fitZoom = 14.5;

  @override
  State<RouteMapPage> createState() => _RouteMapPageState();
}

class _RouteMapPageState extends State<RouteMapPage> with RefreshVisibility<RouteMapPage> {
  final MapController _mapController = MapController();

  /// 车辆与路况的刷新控制器。15 秒一轮，与详情页同一个端口与节奏。
  VehicleRefreshController? _vehicles;

  /// 这条方向的配色。用管理器分派而不是「随便挑一个颜色」：只有一条线时
  /// 它必然拿第一个槽位，与首页/对比页里同一条线的颜色一致。
  late final RouteColorAssignment _colors = RouteLayerManager().assignColors(<RouteDirection>[
    widget.direction,
  ]);
  bool _fitDone = false;
  double _zoom = RouteMapPage.fitZoom;

  /// 单线区间色带，独立于全图路况。
  bool _trafficOn = true;

  /// 已解出的折线，键是 `RouteDirection.key`。`null` = 还在读。
  ///
  /// 与「读到但没有折线」（空 Map）分开：前者页脚不该说「没有道路走向
  /// 数据」，那是一个还没得到答案的结论（R2）。
  Map<String, List<GeoPoint>>? _shapes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitToLine());
    unawaited(_loadShapes());
    // 车辆与路况：有这个端口就开起来，15 秒一轮（与详情页同一节奏）。
    // 没有端口时**不建控制器**，页脚会如实说「没有车辆数据」。
    if (widget.vehicleFetcher case final VehicleFetcher fetch) {
      _vehicles = VehicleRefreshController(fetch: fetch, visibility: refreshVisibility)..start();
    }
  }

  @override
  void dispose() {
    _vehicles?.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// 按需解这一条方向的折线。解不出就是空 Map（`PolylineStore` 的约定）。
  Future<void> _loadShapes() async {
    final PolylineLoader? loader = widget.polylineLoader;
    if (loader == null) {
      if (mounted) setState(() => _shapes = const <String, List<GeoPoint>>{});
      return;
    }
    final Map<String, List<GeoPoint>> shapes = await PolylineStore(load: loader)
        .shapesFor(<RouteDirection>[widget.direction]);
    if (!mounted) return;
    setState(() => _shapes = shapes);
  }

  /// 首帧后把视野缩到整条线。
  ///
  /// 放在 `addPostFrameCallback` 里是因为 `MapController.fitCamera` 需要地图
  /// 已经拿到尺寸；在 `initState` 里调会拿到 0×0 的视口，缩放到一个点。
  void _fitToLine() {
    if (_fitDone || !mounted || !(widget.hasMapKeyOverride ?? hasTiandituKey)) return;
    final List<GeoPoint> points = _shapeOrStops();
    if (points.length < 2) {
      // 只有一个站（或没有站）的线路没有「整条线」可框：停在候车站上，
      // 而不是框一个零面积的包围盒（那会缩到最大级别，看起来像坏了）。
      final GeoPoint? single = points.isEmpty ? null : points.first;
      if (single != null) {
        _mapController.move(mapLatLng(single), RouteMapPage.fitZoom);
      }
      _fitDone = true;
      return;
    }
    final List<Stop> stops = widget.direction.stops;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(selectionBoundsPoints(<RouteDirection>[widget.direction])),
        padding: const EdgeInsets.all(AppSpacing.xl),
      ),
    );
    _fitDone = true;
    // `points` 只在判断「有没有两个点以上」时用；框选用的是站点包围盒
    // （`selectionBoundsPoints` 是同一条线在首页用的那套），两处不重复实现。
    assert(points.length >= 2 && stops.isNotEmpty);
  }

  /// 有折线用折线（贴合道路），没有才退回站点坐标。
  ///
  /// 两者的区别只在**画线**上：站的坐标都是真的，只是连出来的直线不是道路。
  /// 页脚会把这件事说清楚。
  List<GeoPoint> _shapeOrStops() {
    final List<GeoPoint>? shape = _shapes?[widget.direction.key];
    if (shape != null && shape.length >= 2) return shape;
    return <GeoPoint>[for (final Stop stop in widget.direction.stops) stop.position];
  }

  @override
  Widget build(BuildContext context) {
    final RouteDirection direction = widget.direction;
    final List<Stop> stops = direction.stops;
    final Stop? boarding = switch (widget.boardingIndex) {
      final int index when index >= 0 && index < stops.length => stops[index],
      _ => null,
    };
    // `_shapes == null` = 还在读，此时不能下「没有走向数据」的结论。
    final bool hasShape = _hasPolyline();

    return Scaffold(
      backgroundColor: context.colors.bg,
      appBar: AppBar(
        toolbarHeight: RouteDirectionTitle.toolbarHeight,
        backgroundColor: context.colors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        title: RouteDirectionTitle(direction: direction),
      ),
      body: TransitMapView(
        mapController: _mapController,
        hasKeyOverride: widget.hasMapKeyOverride,
        trafficSource: widget.trafficSource,
        routeTrafficOn: _trafficOn,
        onRouteTrafficChanged: (next) => setState(() => _trafficOn = next),
        initialZoom: RouteMapPage.fitZoom,
        initialCenter: stops.isEmpty ? null : stops.first.position,
        onZoomChanged: (MapCamera camera) {
          if (!mounted || camera.zoom == _zoom) return;
          setState(() => _zoom = camera.zoom);
        },
        overlays: <Widget>[
          RouteLineLayer(
            routes: <RouteDirection>[direction],
            colors: _colors,
            polylines: _shapes ?? const <String, List<GeoPoint>>{},
          ),
          // 色带自己监听车辆回包，不能等缩放、切换底图才读到新数据。
          if (_trafficOn)
            ListenableBuilder(
              listenable: Listenable.merge([_vehicles]),
              builder: (context, _) => RouteTrafficLayer(
                routes: <RouteDirection>[direction],
                polylines: _shapes ?? const <String, List<GeoPoint>>{},
                traffic: <String, RoadTrafficSegments>{
                  if (_vehicles?.traffic case final RoadTrafficSegments traffic)
                    direction.key: traffic,
                },
              ),
            ),
          StopDotLayer(
            routes: <RouteDirection>[direction],
            colors: _colors,
            focusedStopId: boarding?.id,
            zoom: _zoom,
          ),
          // L5 车辆。放在站点之上：车压在自己的站圆点上，用户才能看出
          // 「这辆车在这一站」。
          if (_vehicles case final VehicleRefreshController controller)
            VehicleLayer(controller: controller),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.sm,
          AppSpacing.pageHorizontal,
          AppSpacing.md,
        ),
        child: _Footnote(
          stopCount: stops.length,
          boarding: boarding,
          hasShape: hasShape,
          shapeKnown: _shapes != null,
          onOpenStop: widget.onOpenStop,
        ),
      ),
    );
  }

  bool _hasPolyline() {
    final List<GeoPoint>? shape = _shapes?[widget.direction.key];
    return shape != null && shape.length >= 2;
  }
}

/// 页脚：这条线上有几个站、候车站是哪一站、线是道路走向还是站点直连。
class _Footnote extends StatelessWidget {
  const _Footnote({
    required this.stopCount,
    required this.boarding,
    required this.hasShape,
    required this.shapeKnown,
    this.onOpenStop,
  });

  final int stopCount;
  final Stop? boarding;

  /// `true` = 有 `nihelist` 原样轨迹（贴路）；`false` = 退到站点直连。
  final bool hasShape;

  /// 折线是否已经读完。`false` 时不显示「没有道路走向数据」——那还没证实。
  final bool shapeKnown;

  final ValueChanged<Stop>? onOpenStop;

  @override
  Widget build(BuildContext context) {
    final Stop? station = boarding;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (shapeKnown)
          Text(
            hasShape ? '走向来自上游轨迹，贴着道路' : '这条线没有道路走向数据，线段是站点直连',
            style: context.type.caption.copyWith(
              color: hasShape ? context.colors.textMuted : context.colors.warn,
            ),
            maxLines: 2,
          )
        else
          Text('正在读取走向…', style: context.type.caption),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                station == null ? '$stopCount 站 · 未选择候车站' : '$stopCount 站 · 候车站 ${station.name}',
                style: context.type.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (station != null && onOpenStop != null)
              BusButton(
                label: '站点详情',
                variant: Variant.outlined,
                tone: Tone.neutral,
                size: ds.Size.small,
                expand: false,
                onPressed: () => onOpenStop?.call(station),
              ),
          ],
        ),
      ],
    );
  }
}
