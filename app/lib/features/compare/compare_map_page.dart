// 对比地图页（用户 2026-12-15 第 ③ 条「我要求的地图对比呢？？？」）。
//
// 这一页回答的是「这几条线在地图上怎么重叠、各在哪跑」。与 `RouteMapPage`
// 的区别不是「画几条线」，而是**多一条线就多一层解释**：
// - 每条线用自己的颜色（`RouteLayerManager.assignColors`，色板避开地铁四色）；
// - 共线段单独垫一条中性通道（`SegmentChannelLayer`），否则后画的线会把
//   先画的盖住，用户读成「这段只有一条线」；
// - 共站只计数，不叠站点环、站点圆点和站间直线中点箭头；
// - 下面的线路条可以逐条显隐、删除、跳进那条线自己的详情页。
//
// 车辆：**每条可见线路都有自己的轮询**（2026-12-19 改）。
//
// 2026-12-18 之前这里只跟第一条可见线路，理由是「1 请求/秒的令牌桶容不下 5
// 条轮询」。用户的原话是「给我把所有对比路线的车辆都显示，记得做不同线路的
// 车辆标识区分」——他说得对：一条线的轮询周期是 15 秒（`vehicleRefreshInterval`），
// 5 条线一轮也只有 5 个请求，令牌桶按 1 请求/秒排队，第二条线最多晚 4 秒起步，
// 之后各自按自己的周期走，**没有任何一条会被饿死**。真正的代价是切页时
// 要停掉全部轮询，这一点由 `dispose` 与 `_syncVehicles` 共同保证。
//
// 车辆标识按线路分色：标记的底与图标用该线的线路色（与地图上的折线同色），
// 气泡 tooltip 与读屏里带上线路名。两条线同色是可能的（色板只有 5 槽而对比
// 上限也是 5，FNV 哈希会撞），所以线路名必须写在语义里，颜色只是辅助。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/coord/gcj02.dart';
import '../../design_system/design_system.dart';
import '../../domain/entities/compare_route.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../../domain/policies/compare_overlap.dart';
import '../shared/map/network_traffic.dart';
import '../shared/map/layers/map_overlay_layers.dart';
import '../shared/map/tianditu_tile_layer.dart';
import '../shared/map/layers/route_line_layer.dart';
import '../shared/map/layers/route_layer_manager.dart';
import '../shared/map/map_view_toggles.dart';
import '../shared/map/layers/vehicle_layer.dart';
import '../shared/map/polyline_store.dart';
import '../shared/refresh/refresh_visibility.dart';
import '../shared/route/direction_label.dart';
import 'compare_controller.dart';

/// 对比表与地图之间的接线，复用首页持有的控制器。
class LiveCompareMap extends StatelessWidget {
  const LiveCompareMap({
    super.key,
    required this.controller,
    required this.catalog,
    required this.showToast,
    required this.onEmpty,
    this.vehicleFetcherFor,
    this.polylineLoader,
    this.onOpenRoute,
    this.hasMapKeyOverride,
  });

  final CompareController controller;
  final Iterable<RouteDirection> catalog;
  final ValueChanged<String> showToast;
  final VoidCallback onEmpty;
  final VehicleFetcher Function(RouteDirection)? vehicleFetcherFor;
  final PolylineLoader? polylineLoader;
  final ValueChanged<RouteDirection>? onOpenRoute;
  final bool? hasMapKeyOverride;

  Future<void> _remove(BuildContext context, RouteDirection direction) async {
    final entry = CompareRoute.findFor(controller.routes, direction);
    if (entry == null) return;
    final removed = await controller.remove(entry.key);
    if (!context.mounted) return;
    if (!removed) {
      showToast('移除失败，请重试');
      return;
    }
    if (controller.routes.isEmpty) {
      showToast('对比表已清空');
      onEmpty();
      return;
    }
    showToast('已移除 ${direction.route.name}');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => CompareMapPage(
      routes: resolveComparedDirections(catalog, controller.routes),
      polylineLoader: polylineLoader,
      hasMapKeyOverride: hasMapKeyOverride,
      vehicleFetcherFor: vehicleFetcherFor,
      onOpenRoute: onOpenRoute,
      onRemove: (direction) => unawaited(_remove(context, direction)),
    ),
  );
}

/// 对比地图页。
///
/// 只依赖 `domain/`、`design_system/`、`features/shared/`（R3）：折线与车辆
/// 都由组合根注入，本页不知道它们从 sqlite 还是网络来。
class CompareMapPage extends StatefulWidget {
  const CompareMapPage({
    super.key,
    required this.routes,
    this.polylineLoader,
    this.vehicleFetcherFor,
    this.hasMapKeyOverride,
    this.trafficSource,
    this.onOpenRoute,
    this.onRemove,
  });

  /// 要对比的线路方向（已去重、按对比表顺序）。空表时页面给出空态。
  final List<RouteDirection> routes;

  final PolylineLoader? polylineLoader;

  /// 按线路方向取车辆请求器。每条可见线路各开一个轮询，见文件头。
  final VehicleFetcher Function(RouteDirection direction)? vehicleFetcherFor;

  final bool? hasMapKeyOverride;
  final TrafficTileSource? trafficSource;

  /// 点线路条上的名字 → 进那条线自己的详情页。
  final ValueChanged<RouteDirection>? onOpenRoute;

  /// 线路条上点「移除」。
  final ValueChanged<RouteDirection>? onRemove;

  /// 首帧后缩到整组线的包围盒时的缩放级别上限。
  static const double fitZoom = 15;

  @override
  State<CompareMapPage> createState() => _CompareMapPageState();
}

class _CompareMapPageState extends State<CompareMapPage> with RefreshVisibility<CompareMapPage> {
  final MapController _mapController = MapController();

  /// 折线。`null` = 还没解出来（页脚据此区分「没有走向数据」与「还不知道」）。
  Map<String, List<GeoPoint>>? _shapes;

  final RouteLayerManager _manager = RouteLayerManager();
  RouteColorAssignment _colors = RouteColorAssignment(
    colors: const <String, Color>{},
    legend: const <RouteLegendEntry>[],
  );

  /// 被线路条切掉的线路（默认全部可见）。
  final Set<String> _hidden = <String>{};

  /// 每条可见线路一个车辆轮询器，键是 `RouteDirection.key`。
  final Map<String, VehicleRefreshController> _vehicles = <String, VehicleRefreshController>{};

  /// 正在折叠/展开底部线路条（用户 2026-12-18 第 3 条：默认单行收起，
  /// 滚动时弹出展开式卡片）。
  bool _stripExpanded = false;
  int _shapeGeneration = 0;
  bool _fitDone = false;

  /// 可见的线路方向，保持对比表顺序。
  List<RouteDirection> get _visible => <RouteDirection>[
    for (final RouteDirection direction in widget.routes)
      if (!_hidden.contains(direction.key)) direction,
  ];

  @override
  void initState() {
    super.initState();
    _syncAll();
    unawaited(_loadShapes());
    _syncVehicles();
  }

  @override
  void didUpdateWidget(CompareMapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.routes, widget.routes)) {
      _hidden.removeWhere((String key) => !widget.routes.any((RouteDirection d) => d.key == key));
      if (widget.routes.isNotEmpty && _visible.isEmpty) _hidden.remove(widget.routes.first.key);
      _syncAll();
      _fitDone = false;
      unawaited(_loadShapes());
      _syncVehicles();
    }
  }

  @override
  void dispose() {
    _disposeVehicles();
    _mapController.dispose();
    super.dispose();
  }

  void _disposeVehicles() {
    for (final VehicleRefreshController controller in _vehicles.values) {
      controller.dispose();
    }
    _vehicles.clear();
  }

  /// 颜色只分一次给「全部」对比线路：显隐不该让剩下的线换颜色。
  void _syncAll() {
    _colors = _manager.assignColors(widget.routes);
  }

  Future<void> _loadShapes() async {
    final generation = ++_shapeGeneration;
    final PolylineLoader? loader = widget.polylineLoader;
    if (loader == null) {
      if (mounted) setState(() => _shapes = const <String, List<GeoPoint>>{});
      return;
    }
    final Map<String, List<GeoPoint>> shapes = await PolylineStore(load: loader)
        .shapesFor(widget.routes);
    if (!mounted || generation != _shapeGeneration) return;
    setState(() {
      _shapes = shapes;
      _fitDone = false;
    });
  }

  /// 每条可见线路各开一个轮询（见文件头）。可见集合变了就补齐/停掉。
  ///
  /// 只处理「差集」而不是先全停再全起：重新 `start()` 会让所有车回到「等第一
  /// 包」，用户只是隐藏了一条线，不该看到其余几条一起重来。
  void _syncVehicles() {
    final VehicleFetcher Function(RouteDirection)? factory = widget.vehicleFetcherFor;
    final List<RouteDirection> visible = _visible;
    final Set<String> wanted = <String>{for (final RouteDirection d in visible) d.key};

    for (final String key in _vehicles.keys.toList()) {
      if (wanted.contains(key)) continue;
      _vehicles.remove(key)?.dispose();
    }
    if (factory == null) {
      _disposeVehicles();
      return;
    }
    for (final RouteDirection direction in visible) {
      if (_vehicles.containsKey(direction.key)) continue;
      _vehicles[direction.key] = VehicleRefreshController(
        fetch: factory(direction),
        visibility: refreshVisibility,
      )..start();
    }
  }

  /// 按 `key` 找回对比表里的线路方向。找不到返回 null（渲染时跳过）。
  RouteDirection? _directionOf(String key) {
    for (final RouteDirection direction in widget.routes) {
      if (direction.key == key) return direction;
    }
    return null;
  }

  void _toggle(RouteDirection direction) {
    setState(() {
      if (!_hidden.remove(direction.key)) {
        // 全部隐藏会让地图剩下一张空白底图，用户以为坏了 —— 留最后一条。
        if (_visible.length <= 1) return;
        _hidden.add(direction.key);
      }
    });
    _syncVehicles();
  }

  void _fitToRoutes() {
    if (_fitDone || !mounted || !(widget.hasMapKeyOverride ?? hasTiandituKey)) return;
    final List<RouteDirection> visible = _visible;
    if (visible.isEmpty) return;
    final List<GeoPoint> points = <GeoPoint>[
      for (final RouteDirection direction in visible)
        if (_shapes?[direction.key] case final List<GeoPoint> shape when shape.length >= 2)
          ...shape
        else
          for (final Stop stop in direction.stops) stop.position,
    ];
    if (points.length < 2) {
      _fitDone = true;
      return;
    }
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(<LatLng>[
          for (final GeoPoint point in points) mapLatLng(point),
        ]),
        padding: const EdgeInsets.all(AppSpacing.xl),
      ),
    );
    _fitDone = true;
  }

  @override
  Widget build(BuildContext context) {
    final List<RouteDirection> visible = _visible;
    final Stop? focused = widget.routes.isEmpty ? null : widget.routes.first.stops.firstOrNull;
    if (widget.routes.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('地图对比')),
        body: const BusEmpty(
          title: '还没有对比线路',
          description: '先在线路页或站点详情里把几条线加入对比，再回来看地图。',
          icon: Icon(Icons.compare_arrows),
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _fitToRoutes());

    final shared = _manager.computeSharedStops(visible);
    final segments = _manager.computeSharedSegments(visible);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('地图对比'),
            Text('共站 ${shared.length} · 共线段 ${segments.length}', style: context.type.caption),
          ],
        ),
      ),
      body: TransitMapView(
        mapController: _mapController,
        hasKeyOverride: widget.hasMapKeyOverride,
        trafficSource: widget.trafficSource,
        initialZoom: CompareMapPage.fitZoom,
        initialCenter: focused?.position,
        overlays: <Widget>[
          // 图层顺序与 `docs/UI-DESIGN.md` §4.1 一致：通道在线路之下。
          SegmentChannelLayer(segments: segments, polylines: _shapes ?? const {}),
          RouteLineLayer(
            routes: visible,
            colors: _colors,
            polylines: _shapes ?? const <String, List<GeoPoint>>{},
          ),
          if (_vehicles.isNotEmpty)
            VehicleLayerGroup(
              layers: [
                for (final entry in _vehicles.entries)
                  if (_directionOf(entry.key) case final RouteDirection direction)
                    VehicleLayer(
                      key: ValueKey(entry.key),
                      controller: entry.value,
                      tint: _colors.colorOf(entry.key),
                      routeName: direction.route.name,
                    ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.sm,
          AppSpacing.pageHorizontal,
          AppSpacing.md,
        ),
        child: _RouteStrip(
          routes: widget.routes,
          hidden: _hidden,
          colors: _colors,
          liveKeys: _vehicles.keys.toSet(),
          expanded: _stripExpanded,
          onExpandedChanged: (bool value) => setState(() => _stripExpanded = value),
          onToggle: _toggle,
          onOpen: widget.onOpenRoute,
          onRemove: widget.onRemove,
        ),
      ),
    );
  }
}

/// 底部线路条。**竖向列表，默认收成一行**（用户 2026-12-18 第 3 条）。
///
/// 展开态是一张卡片，每行一条线：色点、线路名、方向、显隐、详情、移除。
/// 收起态只有一行「对比 N 条 + 色点 + 上滑展开」——
/// 横向排一列药丸在地图页占掉整条底边，而地图本身就是这页的主角。
///
/// 收起/展开两种入口都给了：拖动（`onVerticalDragEnd`）与点击。
/// **只做拖动是不合格的**：读屏用户拿不到拖动手势，而「看全部对比线路」
/// 不是一个可以省略的功能。
class _RouteStrip extends StatelessWidget {
  const _RouteStrip({
    required this.routes,
    required this.hidden,
    required this.colors,
    required this.liveKeys,
    required this.expanded,
    required this.onExpandedChanged,
    required this.onToggle,
    this.onOpen,
    this.onRemove,
  });

  final List<RouteDirection> routes;
  final Set<String> hidden;
  final RouteColorAssignment colors;

  /// 当前有车辆轮询的线路（每条可见线路都该在里面，见文件头）。
  final Set<String> liveKeys;

  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;

  final ValueChanged<RouteDirection> onToggle;
  final ValueChanged<RouteDirection>? onOpen;
  final ValueChanged<RouteDirection>? onRemove;

  /// 展开卡片的最大高度：约四行半。再多就在卡片里自己滚，不把地图挤没。
  static const double _listMaxHeight = 224;

  @override
  Widget build(BuildContext context) {
    return expanded ? _expanded(context) : _collapsed(context);
  }

  Widget _collapsed(BuildContext context) {
    final List<Color> dots = <Color>[
      for (final RouteDirection direction in routes)
        if (colors.colorOf(direction.key) case final Color color)
          if (!hidden.contains(direction.key)) color,
    ];
    return GestureDetector(
      // 向上拖（速度 < 0）就展开。这里不判「拖了多远」：收起态只有一行，
      // 任何一次向上的拖动都只能是想看更多。
      onVerticalDragEnd: (DragEndDetails details) {
        if ((details.primaryVelocity ?? 0) < 0) onExpandedChanged(true);
      },
      child: BusPressable(
        onTap: () => onExpandedChanged(true),
        semanticLabel: '对比 ${routes.length} 条线路，点按展开',
        borderRadius: AppRadiiShape.allMd,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: context.colors.surfaceMuted,
            borderRadius: AppRadiiShape.allMd,
          ),
          child: Row(
            children: <Widget>[
              Text('对比 ${routes.length} 条', style: context.type.bodyStrong),
              const SizedBox(width: AppSpacing.sm),
              // 色点：收起态也要能对上地图上哪根线是哪条车。
              for (final Color color in dots) ...<Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              const Spacer(),
              Text('展开', style: context.type.caption),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_up, size: 18, color: context.colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _expanded(BuildContext context) {
    return GestureDetector(
      // 在卡片上向下拖就收起（在列表内部滚动时不会触发：`ListView` 会先吃掉
      // 竖直拖动，这里只接住列表之外的拖动）。
      onVerticalDragEnd: (DragEndDetails details) {
        if ((details.primaryVelocity ?? 0) > 0) onExpandedChanged(false);
      },
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.surfaceMuted,
          borderRadius: AppRadiiShape.topMd,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: AppSpacing.md),
                Text('对比 ${routes.length} 条', style: context.type.bodyStrong),
                const Spacer(),
                BusPressable(
                  onTap: () => onExpandedChanged(false),
                  semanticLabel: '收起对比线路',
                  borderRadius: AppRadiiShape.pill,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: Icon(
                      Icons.keyboard_arrow_down,
                      size: 20,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _listMaxHeight),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                itemCount: routes.length,
                itemBuilder: (BuildContext context, int index) {
                  final RouteDirection direction = routes[index];
                  final bool off = hidden.contains(direction.key);
                  final Color? assigned = colors.colorOf(direction.key);
                  if (assigned == null) {
                    // 分色表里没有这条线：不给一个猜的颜色，这一行如实不画。
                    return const SizedBox.shrink();
                  }
                  return _RouteRow(
                    direction: direction,
                    color: assigned,
                    off: off,
                    live: liveKeys.contains(direction.key),
                    onToggle: () => onToggle(direction),
                    onOpen: onOpen == null ? null : () => onOpen!(direction),
                    onRemove: onRemove == null ? null : () => onRemove!(direction),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 展开态的一行：色点 + 线路名 + 方向 + 右侧三个动作。
class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.direction,
    required this.color,
    required this.off,
    required this.live,
    required this.onToggle,
    this.onOpen,
    this.onRemove,
  });

  final RouteDirection direction;
  final Color color;
  final bool off;

  /// 这条线当前有车辆在轮询。
  final bool live;

  final VoidCallback onToggle;
  final VoidCallback? onOpen;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final String label = '${direction.route.name} ${directionTowardShortLabel(_toward)}';
    return BusPressable(
      onTap: onToggle,
      semanticLabel: '$label，${off ? '已隐藏，点按显示' : '显示中，点按隐藏'}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: off ? context.colors.textMuted : color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                direction.route.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.bodyStrong.copyWith(
                  color: off ? context.colors.textMuted : context.colors.textPrimary,
                ),
              ),
            ),
            // 方向必须写出来：同一条线的上下行是两条独立的对比项，只写线路名
            // 会出现两个一模一样的「248路」，用户不知道自己在关哪一条
            // （用户 2026-12-13 第 4 条「同站线路为什么不写方向」同一道理）。
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                directionTowardShortLabel(_toward),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.caption.copyWith(
                  color: off ? context.colors.textMuted : context.colors.textSecondary,
                ),
              ),
            ),
            if (live)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.xs),
                child: Icon(Icons.directions_bus, size: 14, color: context.colors.ink),
              ),
            if (onOpen case final VoidCallback open)
              _MiniAction(
                onTap: open,
                semanticLabel: '打开 ${direction.route.name} 详情',
                icon: Icons.chevron_right,
              ),
            if (onRemove case final VoidCallback remove)
              _MiniAction(
                onTap: remove,
                semanticLabel: '从对比里移除 ${direction.route.name}',
                icon: Icons.close,
              ),
          ],
        ),
      ),
    );
  }

  String? get _toward {
    final List<Stop> stops = direction.stops;
    if (stops.isEmpty) return null;
    return stops.last.name;
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({required this.onTap, required this.semanticLabel, required this.icon});

  final VoidCallback onTap;
  final String semanticLabel;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return BusPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      borderRadius: AppRadiiShape.pill,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Icon(icon, size: 14, color: context.colors.textSecondary),
      ),
    );
  }
}
