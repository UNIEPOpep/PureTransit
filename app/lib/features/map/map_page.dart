// 地图页：地图 + 线路选择器 + 搜索 + 收藏面板 + 车辆层。
//
// 为什么放在 `features/map/` 而不是继续留在 `main.dart`：`main.dart` 的职责
// 只是「启动 App」（`docs/ARCHITECTURE.md` §2.4）。页面本身要持有多个控制器，
// 一旦它还住在入口文件里，入口就没法保持「只做一件事」。
//
// 三层叠加顺序对应 `docs/MAP.md` §4.1：L2 站点 → L3 线路 → L4 共站高亮 →
// L5 车辆。顺序即绘制顺序（先画在下）。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/coord/gcj02.dart';
// 只取 BusToast：整包导入会带进 design_system 的 `Size` 枚举，
// 把本文件里 Flutter 的 `Size`（第 276 行量视口用）顶掉。
import '../../design_system/primitives/bus_feedback.dart';
import '../../design_system/tokens/map_tile_filter.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../favorites/favorites_controller.dart';
import '../shared/map/polyline_store.dart';
import '../favorites/favorites_sort_hint.dart';
import '../favorites/favorites_view.dart';
import '../search/search_controller.dart';
import '../search/search_view.dart';
import 'multi_route_controller.dart';
import '../shared/map/layers/route_bounds.dart';
import '../shared/map/layers/route_line_layer.dart';
import 'route_selector.dart';
import 'selected_route_strip.dart';
import '../shared/map/layers/shared_stop_layer.dart';
import 'station_focus.dart';
import '../shared/map/layers/stop_dot_layer.dart';
import '../shared/map/bus_map.dart';
import '../shared/map/tianditu_tile_layer.dart';
import '../shared/map/layers/vehicle_layer.dart';
import '../shared/map/map_view_toggles.dart';
import '../../domain/entities/compare_route.dart';
import '../../domain/usecases/toggle_favorite.dart';
import '../compare/compare_controller.dart';
import '../home/home_panel.dart';
import '../shared/route/terminus_index.dart';
import '../home/home_search_capsule.dart';
import '../../domain/entities/nearby_stop.dart';
import '../shared/map/layers/map_overlay_layers.dart';
import '../shared/map/layers/route_traffic_layer.dart';
import '../../domain/entities/road_traffic.dart';
import '../shared/nearby/nearby_controller.dart';

/// 地图页。
///
/// 持有 `MapController` 与 `MultiRouteController` 的必须是 `StatefulWidget`：
/// 两者都是可变对象，每次 `build` 新建一个会让 `FlutterMap` 每帧重挂载地图、
/// 让选择状态每次重建都归零。
class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    this.favorites,
    this.routes = const <RouteDirection>[],
    this.search,
    this.activePackVersion,
    this.vehicleFetcherFor,
    this.hasMapKeyOverride,
    this.compare,
    this.termini,
    this.initialTab = HomeTab.favorites,
    this.onOpenFavorite,
    this.onAddCompare,
    this.onOpenCompareRoute,
    this.onOpenSearch,
    this.onOpenSettings,
    this.nearby,
    this.userPosition,
    this.onOpenCompareStop,
    this.sortHint,
    this.onAddFavoriteToCompare,
    this.onOpenNearbyStop,
    this.onOpenAppSettings,
    this.darkMapFilter,
    this.polylineLoader,
  });

  /// 收藏面板的控制器，由启动流程装配后传入。
  ///
  /// 传 `null` 表示**启动流程还没接上收藏**：这一支必须如实说「没接入」，
  /// 不能假装读了库、也不能假装「没有收藏」（AGENTS.md R2）。
  final FavoritesController? favorites;

  /// 对比表控制器。`null` 表示当前构建没接对比存储，面板如实说明。
  final CompareController? compare;

  /// 线路方向 → 终点站名（收藏/对比行用它说「往哪开」）。`null` = 没有线路数据。
  final TerminusIndex? termini;

  /// 读线路走向折线的端口（`CatalogDao.loadPolyline`）。
  ///
  /// `null` = 当前构建没有静态包，或这一版包没有 `polylines.json`：地图
  /// 退回按站点连折线，并在图例上如实标「按站点连线」（不是把直连当道路）。
  final PolylineLoader? polylineLoader;

  /// 首次展示的标签。路由的 `?tab=` 解析结果由组合根传进来。
  final HomeTab initialTab;

  /// 点某条收藏：跳线路详情或站点详情。
  ///
  /// 传 `null` 时面板不响应点击（启动流程还没接上路由）。
  final ValueChanged<Favorite>? onOpenFavorite;

  /// 「添加线路」入口，通常是打开线路选择器。
  final VoidCallback? onAddCompare;

  /// 点对比表里的一条：跳那条线路的详情。
  final ValueChanged<CompareRoute>? onOpenCompareRoute;

  /// 点首页的搜索胶囊：进 `/search`。
  ///
  /// 给了这个回调，首页就从**内联搜索面板**换成悬浮胶囊
  /// （`docs/UI-DESIGN.md` §4.1 的 48dp 胶囊）。这不是可选的装饰：
  /// 内联面板没有设置入口，也没有 `/search` 页的历史、精确徽标、
  /// 对比模式 —— 只有走路由才能拿到那些东西。
  ///
  /// 传 `null`（测试与独立宿主）时退回内联面板：那套结构由
  /// `search_view_scroll_test.dart` 守着，不因为有了胶囊就拆掉。
  final VoidCallback? onOpenSearch;

  /// 点胶囊里的齿轮：进 `/settings`。`null` 时不画齿轮。
  final VoidCallback? onOpenSettings;

  /// 附近站点控制器。`null` = 当前构建没接定位，附近标签如实说明。
  final NearbyController? nearby;

  /// 当前位置。`null` = 还没有定位或用户没授权 —— 地图上不画假点（R2）。
  ///
  /// 由组合根持有（坐标来自 `NearbyController` 的同一次定位），这里只读。
  /// 地图不自己申请定位：那会变成两处抢权限、两个坐标，谁新谁旧说不清。
  final GeoPoint? userPosition;

  /// 点对比表「共站」里的某一行（参数是站点 id）。
  final ValueChanged<String>? onOpenCompareStop;

  /// 收藏排序一次性提示的状态（`docs/UI-DESIGN.md` §4.1 D2）。
  final FavoritesSortHintController? sortHint;

  /// 深色主题下地图瓦片套哪套滤镜（设置页 D5）。`null` 时用定型默认。
  final MapTileFilter? darkMapFilter;

  /// 把一条收藏加入对比（收藏长按操作表里的「加入对比」）。
  final ValueChanged<Favorite>? onAddFavoriteToCompare;

  /// 点某个周边站点。
  final ValueChanged<NearbyStop>? onOpenNearbyStop;

  /// 打开系统应用设置（永久拒绝定位权限时的出路）。
  final VoidCallback? onOpenAppSettings;

  /// 本地静态包目录里的线路方向（含站序）。
  ///
  /// 空列表 = 这台设备上**还没有导入任何数据包**。此时不能显示「暂无线路」，
  /// 那会让人以为城市里没有公交（R2）；选择器会说明「请先导入数据包」。
  final List<RouteDirection> routes;

  /// 线路搜索控制器。`null` 时搜索面板不出现（测试与最小页面用）。
  final RouteSearchController? search;

  /// 当前生效的静态包版本，用于区分「没导包」与「包导了但目录是空的」。
  final String? activePackVersion;

  /// 给某个线路方向造一个车辆拉取函数。
  ///
  /// 由组合根注入：`features/` 不得 import `data/`（R3），所以这里只能拿到
  /// 一个回调，不能直接持有上游客户端。
  final VehicleFetcher Function(RouteDirection direction)? vehicleFetcherFor;

  /// 仅供测试：假装地图 key 已配置。
  ///
  /// 真机上 `TIANDITU_KEY` 由 `--dart-define-from-file` 注入，`flutter test`
  /// 里没有它，`TiandituMap` 会渲染 `TiandituMissingKeyNotice`（那是正确行为：
  /// 缺 key 就不能假装有地图）。但这样一来任何「在地图上点一个站」的 Widget
  /// 测试都拿不到地图控件，点哪儿都不会触发 `onTap` —— 只能靠真机点。
  ///
  /// 生产代码永远不传这个参数（默认 `null` → 走真实判断）。
  final bool? hasMapKeyOverride;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final MapController _mapController = MapController();

  /// 当前底图类型（标准 / 卫星）。用户 2026-12-11 要求能切换。
  ///
  /// 不落盘：这是「这一眼想怎么看」的临时视图状态，不是长期偏好。真的把它
  /// 记住反而会在下次打开时莫名其妙地是卫星图，用户还得再切回去。
  MapBaseLayer _baseLayer = MapBaseLayer.standard;

  /// 实时路况开关。缺省常开 —— 路况是这页存在的主要理由之一，一进来
  /// 就要看到；想清清爽爽看线路的人可以关掉。
  ///
  /// 与底图一样不落盘：关掉是「这一眼不想看」，不是「以后都不看」。
  /// 把它记住会让下次打开的人以为路况坏了。
  bool _trafficOn = true;

  /// 当前缩放级别。站点圆点 < 14 不画（`docs/UI-DESIGN.md` §4.1 图层表）。
  ///
  /// 初值取 `TiandituMap` 的 `initialZoom`（13）：首帧不画站点，与
  /// 「低缩放就该干净」一致，不会先闪一屏点再消失。
  double _zoom = 13;

  /// 当前位置。`null` = 还没有定位或用户没授权 —— 地图上不画假点（R2）。
  ///
  /// 由组合根持有（定位在 `NearbyController` 里，与「附近」标签同源），
  /// 这里只读不存：地图不自己申请定位，也不缓存一个可能过期的坐标。
  GeoPoint? get _userPosition => widget.userPosition;

  late final MultiRouteController _routes;

  /// 走向折线缓存。`null` = 没接折线端口，此时 `_polylines` 恒为空表。
  PolylineStore? _polylineStore;

  /// 当前选中方向的已解码折线，键是 `RouteDirection.key`。
  Map<String, List<GeoPoint>> _polylines = const <String, List<GeoPoint>>{};

  /// 车辆刷新控制器。只跟**当前第一条选中线路**走。
  ///
  /// 为什么只跟一条：`CMD=104` 一次只查一条线路的一个方向，5 条线路同时刷新
  /// 就是 5 个请求挤同一个令牌桶（1 req/s），用户会看到「等了 5 秒还没车」。
  /// 优先保证正在看的那条线是准的。
  VehicleRefreshController? _vehicles;
  RouteDirection? _vehiclesFor;

  /// 地图上的**焦点站**：收藏方向时会被记进收藏，作为乘车站。
  ///
  /// 为什么存在这个状态：`CMD=104` 的 ETA 必须按 0 基站序取（站名不能作主键，
  /// 环线的「火车站」出现在序号 1 与 20），所以「用户在等哪一站」必须落到
  /// 一个具体站序上。用户在图上看 3 路时，视线会停在其中一站；收藏那一刻
  /// 就把那一站记下来（产品负责人 2026-11-16 决定的交互）。
  ///
  /// `null` 表示还没点过站：此时收藏不带站序，收藏面板会如实说「没有选中站点」
  /// 而不是拿首站顶上（R2）。
  Stop? _focusedStop;

  @override
  void initState() {
    super.initState();
    _routes = MultiRouteController(available: widget.routes);
    _routes.addListener(_syncVehicleLayer);
    _routes.addListener(_dropStaleFocus);
    _routes.addListener(_syncPolylines);
    _bindPolylineStore();
    _syncPolylines();
  }

  @override
  void didUpdateWidget(MapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.routes, widget.routes)) {
      _routes.replaceAvailable(widget.routes);
    }
  }

  @override
  void dispose() {
    _routes.removeListener(_syncVehicleLayer);
    _routes.removeListener(_dropStaleFocus);
    _routes.removeListener(_syncPolylines);
    _vehicles?.dispose();
    _mapController.dispose();
    _routes.dispose();
    super.dispose();
  }

  /// 让车辆层跟随选择的第一条线路。
  ///
  /// 换线路时**先停旧的再建新的**：`VehicleRefreshController` 内部抱一个
  /// `Timer.periodic`，不停就换会让旧定时器继续打上游（而且越换越多）。
  void _syncVehicleLayer() {
    final VehicleFetcher Function(RouteDirection)? factory = widget.vehicleFetcherFor;
    final RouteDirection? first = _routes.selection.items.isEmpty
        ? null
        : _routes.selection.items.first;

    if (factory == null || first == null) {
      _vehicles?.dispose();
      _vehicles = null;
      _vehiclesFor = null;
      return;
    }
    if (_vehiclesFor != null && _vehiclesFor!.key == first.key) {
      // 同一条线换了位置（共站重算等）不需要重建。
      return;
    }
    _vehicles?.dispose();
    final VehicleRefreshController next = VehicleRefreshController(fetch: factory(first));
    _vehicles = next;
    _vehiclesFor = first;
    next.start();
  }

  /// 打开线路面板（底部弹层）。
  ///
  /// 为什么用弹层而不是常驻浮层：现网有 383 条线路（2026-11-17 实测），
  /// 常驻就必然占掉半屏以上，地图只剩一条缝。弹层只在「要挑线路」的那几秒
  /// 存在，挑完就消失，地图始终是主角。
  Future<void> _openRouteSelector() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        // 弹层高度按屏幕比例给，不写死：小屏上 420dp 会顶到状态栏。
        final Size size = MediaQuery.sizeOf(sheetContext);
        final double height = size.height * 0.62;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: RouteSelector(
            controller: _routes,
            hasPack: widget.activePackVersion != null,
            height: height,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final VehicleRefreshController? vehicles = _vehicles;
    return Scaffold(
      // 不用 AppBar：顶栏会永久吃掉 56dp 高度，而地图是这一页唯一的
      // 主要内容（用户 2026-11-17 反馈「地图跟他妈打酱油的一样」）。
      // 应用名写进 MaterialApp.title，页内不再重复一遍。
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints viewport) {
          // 上下两组各自有**确定**的高度上限，二者之和 < 视口：
          // 这是「永不可能重叠、且地图至少留出 14% 可视高度」的几何前提，
          // `map_page_layout_test.dart` 在这个前提下断言。
          //
          // 曾经的写法是 `Positioned(top: 8)` 且**不给 bottom**，于是
          // `ConstrainedBox(maxHeight: constraints.maxHeight * 0.42)` 里的
          // `constraints.maxHeight` 是 `Infinity`，42% 的上限从来没生效 ——
          // 383 条线路把上组撑满整屏，压住地图与收藏面板。
          final double topLimit = viewport.maxHeight * 0.50;
          final double bottomLimit = viewport.maxHeight * 0.36;
          return Stack(
            children: [
              TiandituMap(
                mapController: _mapController,
                onTap: _onMapTap,
                hasKeyOverride: widget.hasMapKeyOverride,
                baseLayer: _baseLayer,
                // 深色主题压暗底图。只作用在两个瓦片层上，不碰覆盖层
                // （线路色板是线路身份，见 `TiandituMap.tileFilter`）。
                tileFilter: mapTileFilterFor(context, darkPreset: widget.darkMapFilter),
                // 缩放门控要当前级别：站点圆点 < 14 不画（§4.1 图层表）。
                // 回调每帧位置变化都来，所以只存一个 double，不做重活。
                onZoomChanged: (MapCamera camera) {
                  if (!mounted) return;
                  if (camera.zoom == _zoom) return;
                  setState(() => _zoom = camera.zoom);
                },
                // 顺序即绘制顺序（先画在下），对应 `docs/UI-DESIGN.md` §4.1
                // 的图层表与 `docs/MAP.md` §4.1 的图层栈：
                // 共线段通道 → 线路 → 方向箭头 → 站点 → 共站 → 车辆 → 用户位置。
                overlays: [
                  // 通道压在每条线路折线**下面**：它是「几条线共用这一段」
                  // 的衬底，不是另一条线路。
                  SegmentChannelLayer(segments: _routes.sharedSegments),
                  RouteLineLayer(
                    routes: _routes.selection.items,
                    colors: _routes.colors,
                    polylines: _polylines,
                  ),
                  // L3.5 路况色带：压在线路之上、站点之下。
                  //
                  // 用户 2026-12-13 第 9 条：「为什么点地图按钮之后看不到实时
                  // 路况色块和车辆位置？」—— 路况数据一直有（CMD=104 的
                  // `speedlist[]`），但只画在轨线上，地图页从没接过。
                  //
                  // 没有路况的方向**不画**（`buildTrafficBands` 返回空表），
                  // 地图上就是线路本来的颜色 —— 不是默认绿（§2.4.6 规则②）。
                  //
                  // 用户关掉路况开关时整层不挂：色带是这一页最浓的一层，
                  // 留着半透明占位等于「关了但没关」。
                  if (_trafficOn)
                    RouteTrafficLayer(
                      routes: _routes.selection.items,
                      polylines: _polylines,
                      traffic: <String, RoadTrafficSegments>{
                        if (vehicles?.traffic case final RoadTrafficSegments traffic)
                          if (_routes.selection.items.isNotEmpty)
                            _routes.selection.items.first.key: traffic,
                      },
                    ),
                  DirectionArrowLayer(routes: _routes.selection.items),
                  StopDotLayer(
                    routes: _routes.selection.items,
                    colors: _routes.colors,
                    focusedStopId: _focusedStop?.id,
                    zoom: _zoom,
                  ),
                  SharedStopLayer(sharedStops: _routes.sharedStops),
                  if (vehicles != null) VehicleLayer(controller: vehicles),
                  // 用户位置在最上面：它是「我在哪」，压在任何线路下面都会
                  // 被自己的线盖住而看不见。
                  UserLocationLayer(position: _userPosition),
                ],
              ),
              // 上组：搜索框 + 已选线路条，纵向排在**同一个 Column** 里。
              //
              // 两者不再是各占一角的独立浮层：那样在 360dp 宽的真机上
              // （前两个各要 300dp，加边距 616dp）根本装不下，后画的会盖住
              // 先画的。现在它们是兄弟节点，布局上不可能重叠。
              //
              // 上组的高度上限是 [topLimit]（**确定值**，不是
              // `constraints.maxHeight`），所以内容再多也只能占半屏，
              // 剩下半屏永远留给地图。内部不再套一层可滚动的
              // `SingleChildScrollView`：搜索结果的滚动交给它自己的
              // `ListView`，两层可滚动容器会让手势归属变得不可预测
              //（`search_view_scroll_test.dart` 就是为这件事存在的）。
              Positioned(
                left: 8,
                right: 8,
                top: 8,
                child: SafeArea(
                  bottom: false,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: topLimit),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // `Flexible` 而不是固定高度：搜索面板的高度是
                        // 「输入框 + 结果列表」，两者都是内容驱动，任何写死的
                        // 估算都会在某些字体/密度下差几像素并溢出（实测
                        // 溢出 8dp）。让它在 Column 里**吃掉剩余空间**，
                        // 溢出在结构上就不可能发生；`maxResultHeight` 只是
                        // 上限，父级给的约束更紧时自动缩小。
                        // 路由模式（给了 [onOpenSearch]）：固定 48dp 胶囊。
                        // 独立模式：内联面板，高度由内容驱动。
                        if (widget.onOpenSearch case final VoidCallback openSearch)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: HomeSearchCapsule(
                              onOpenSearch: openSearch,
                              onOpenSettings: widget.onOpenSettings,
                            ),
                          )
                        else if (widget.search != null)
                          Flexible(
                            child: _SearchPanel(
                              controller: widget.search!,
                              onThemePicked: _addRoute,
                              maxResultHeight: (topLimit - 100).clamp(72.0, 260.0),
                            ),
                          ),
                        if (widget.onOpenSearch == null && widget.search != null)
                          const SizedBox(height: 8),
                        _SelectionBar(
                          controller: _routes,
                          favorites: widget.favorites,
                          isFavorite: _isRouteFavorited,
                          onToggleFavorite: (RouteDirection direction) =>
                              unawaited(_toggleFavoriteRoute(direction)),
                          onOpenSelector: _openRouteSelector,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // 底图切换（标准 / 卫星）与实时路况开关。放在「加线路」按钮
              // 正上方，同一条右侧竖轴，拇指一伸就够得到。底图切换是用户
              // 2026-12-11 的要求，路况开关是 2026-12-18 的要求（原话：
              // 「地图页喊你做的标准/卫星底图切换呢？实时路况开关呢？」）。
              //
              // 两个浮钮叠成一列而不是各占一个 `Positioned`：它们要跟着
              // 「加线路」的 40dp 往上排，各自算一遍偏移量只要改一处就漏掉
              // 另一处。
              Positioned(
                right: 8,
                bottom: bottomLimit + 8 + 40 + 8,
                child: SafeArea(
                  top: false,
                  left: false,
                  bottom: false,
                  child: MapViewToggles(
                    baseLayer: _baseLayer,
                    onBaseLayerChanged: (MapBaseLayer next) {
                      if (next == _baseLayer) return;
                      setState(() => _baseLayer = next);
                    },
                    trafficOn: _trafficOn,
                    onTrafficChanged: (bool next) {
                      if (next == _trafficOn) return;
                      setState(() => _trafficOn = next);
                    },
                  ),
                ),
              ),
              // 主操作按钮：唯一的「加线路」入口。放在右下角之上，
              // 因为大拇指够得到，而左上角是全屏最难点的位置。
              Positioned(
                right: 8,
                bottom: bottomLimit + 8,
                child: SafeArea(
                  top: false,
                  left: false,
                  bottom: false,
                  child: FloatingActionButton.small(
                    heroTag: 'route-selector-fab',
                    tooltip: '选择线路',
                    onPressed: _openRouteSelector,
                    child: const Icon(Icons.add_road),
                  ),
                ),
              ),
              // 收藏面板留在左下（`docs/PRODUCT.md:42`、`docs/ROADMAP.md:92`
              // 要求首屏直显下一班）。高度上限是确定值 [bottomLimit]：
              // 与上组的 [topLimit] 之和为 86% < 100%，中间至少留 14% 的
              // 地图可见区，任何内容组合下都不会与上组、与按钮重叠。
              Positioned(
                left: 8,
                top: 8,
                bottom: 8,
                width: 300,
                child: SafeArea(
                  top: false,
                  right: false,
                  child: switch (widget.favorites) {
                    final FavoritesController favorites => HomeDock(
                      maxHeight: (viewport.maxHeight - 16).clamp(240.0, viewport.maxHeight),
                      child: HomePanel(
                        favorites: favorites,
                        compare: widget.compare,
                        termini: widget.termini,
                        initialTab: widget.initialTab,
                        onOpenFavorite: widget.onOpenFavorite,
                        onOpenCompareRoute: widget.onOpenCompareRoute,
                        onOpenCompareStop: widget.onOpenCompareStop,
                        // 对比表的共站要现算（一条线也没选时没必要算，
                        // 但仍传目录：光标在「对比」标签上才能看共站）。
                        catalog: widget.routes,
                        onAddCompare: widget.onAddCompare ?? _openRouteSelector,
                        nearby: widget.nearby,
                        onOpenNearbyStop: widget.onOpenNearbyStop,
                        onOpenAppSettings: widget.onOpenAppSettings,
                        sortHint: widget.sortHint,
                        onAddFavoriteToCompare: widget.onAddFavoriteToCompare,
                      ),
                    ),
                    // 启动流程还没装配收藏时保留旧说明块：这一支必须如实说
                    // 「没接入」，不能假装读过库（AGENTS.md R2）。
                    null => ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: bottomLimit),
                      child: const _FavoritesPanel(controller: null, termini: null),
                    ),
                  },
                ),
              ),
              // 来源标注是使用天地图的义务（`docs/MAP.md` §1）。压在收藏
              // 面板右侧、与主按钮分列，两者在 360dp 宽屏上也不会相撞
              //（收藏面板 ≤300dp 靠左，标注与按钮都在右侧 ≥ 8dp 处）。
              const Positioned(
                right: 8,
                bottom: 8,
                child: SafeArea(top: false, left: false, child: TiandituAttribution()),
              ),
            ],
          );
        },
      ),
    );
  }

  void _addRoute(RouteDirection direction) {
    _routes.toggle(direction);
    // 选择器满 5 条时会存 `lastRejection` 并把提示显示在面板里，这里不再重复弹窗。
    _fitToSelection();
  }

  /// 把相机移到刚选中线路的范围内。
  ///
  /// 为什么必须有这一步：地图初始定在贵阳中心、zoom 13，而一条线路的站序
  /// 跨度可能只有几公里、位置又在中心之外（例如 3 路的「长坡路口 → 贵州日报社」）。
  /// 2026-11-16 真机验收时，搜到 3 路、点「上行」、选择器里确实出现了这条线，
  /// 但**地图上什么也没画出来** —— 线在视野外。当时看起来像「点击没生效」，
  /// 实际上是「生效了但看不见」，用户没有任何办法分辨这两者。
  ///
  /// 只在**新增**成功时移动，不每次 build 都移动：用户手动拖动地图后，
  /// 不该因为刷新车辆或收藏变化就被拽回去。
  void _fitToSelection() {
    final points = selectionBoundsPoints(_routes.selection.items);
    if (points.isEmpty) {
      // 没有站序就无从计算范围，保持当前视野（不猜一个中心）。
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        // 只留很小的边距，**不为浮层预留空间**。
        //
        // 一开始按面板高度留了 200/240dp，结果 640dp 高的屏上只剩 200dp
        // 给地图，相机为了把 6 km 长的线路塞进 200dp 一路缩到 11 级 ——
        // 真机截图里整个屏幕退成了城区全图，线路细到看不出在哪。
        // 浮层是半透明覆盖，压在线的两端比「缩到看不见线」好得多；
        // 用户要看清被压住的部分，自己拖一下即可。
        padding: const EdgeInsets.all(16),
        maxZoom: 15,
      ),
    );
  }

  /// 地图被点了一下。命中半径内的最近站成为焦点站；没命中就清除焦点。
  ///
  /// 清除（而不是保持）是刻意的：点空白处等于说「不选哪一站」，留着旧高亮
  /// 会让用户以为收藏还会带上它 —— 那是把一次明确的取消动作理解反了。
  void _onMapTap(LatLng point) {
    final List<Stop> stops = <Stop>[
      for (final RouteDirection route in _routes.selection.items) ...route.stops,
    ];
    if (stops.isEmpty) {
      // 没有选中线路就没有站可点，保持原状（此时一定也没有焦点站）。
      return;
    }
    final GeoPoint tapped = geoPointFromMap(point);
    final Stop? hit = nearestStopWithin(
      stops,
      latitude: tapped.latitude,
      longitude: tapped.longitude,
      radiusMeters: hitRadiusMeters(
        zoom: _mapController.camera.zoom,
        latitudeDegrees: tapped.latitude,
      ),
    );
    if (hit?.id == _focusedStop?.id) {
      // 点在同一站上不重建状态，但**要**通知：视觉上点到已选中的站时
      // 用户期望有反馈（这里靠首次点击时的变化给出，重复点不额外闪烁）。
      return;
    }
    setState(() => _focusedStop = hit);
  }

  /// 选中的线路变了以后，把不再属于任何选中线路的焦点站清掉。
  ///
  /// 不清的后果：用户在看 3 路时点了第 5 站、然后取消 3 路换成 1 路，
  /// 收藏 1 路时仍会带上「3 路的第 5 站」这个站序 —— 1 路的第 5 站完全是
  /// 另一个地方，用户没有任何办法看出这个错。
  /// 绑定折线端口。widget 换了就把旧缓存丢掉，否则切包后会留着上一版的线。
  void _bindPolylineStore() {
    final PolylineLoader? loader = widget.polylineLoader;
    _polylineStore = loader == null ? null : PolylineStore(load: loader);
    _polylines = const <String, List<GeoPoint>>{};
  }

  /// 选中方向变化时把缺的折线读回来。
  ///
  /// 异步但**不需要取消**：`_polylineStore` 内部有缓存，晚到的结果只会
  /// 补上原来缺的那几条；`mounted` 检查挡住 dispose 之后的 setState。
  void _syncPolylines() {
    final PolylineStore? store = _polylineStore;
    if (store == null) return;
    final List<RouteDirection> selected = _routes.selection.items;
    if (selected.isEmpty) {
      if (_polylines.isNotEmpty) {
        setState(() => _polylines = const <String, List<GeoPoint>>{});
      }
      return;
    }
    unawaited(
      store.shapesFor(selected).then((Map<String, List<GeoPoint>> shapes) {
        if (!mounted) return;
        // 内容没变就不 setState：每次选中变化都重建地图等于白刷一层。
        if (_sameShapes(_polylines, shapes)) return;
        setState(() => _polylines = shapes);
      }),
    );
  }

  static bool _sameShapes(Map<String, List<GeoPoint>> a, Map<String, List<GeoPoint>> b) {
    if (a.length != b.length) return false;
    for (final MapEntry<String, List<GeoPoint>> entry in a.entries) {
      final List<GeoPoint>? other = b[entry.key];
      if (other == null || !identical(other, entry.value)) return false;
    }
    return true;
  }

  void _dropStaleFocus() {
    final Stop? focused = _focusedStop;
    if (focused == null) return;
    for (final RouteDirection route in _routes.selection.items) {
      for (final Stop stop in route.stops) {
        if (stop.id == focused.id) {
          return;
        }
      }
    }
    setState(() => _focusedStop = null);
  }

  /// 收藏 / 取消收藏一条线路方向，**带上当前焦点站的站序**。
  ///
  /// 收藏的是**方向**而不是整条线路：同一条线的上行与下行是两条完全不同的
  /// 行程，合并成一条会让「下一班」指向错误的方向（DATA-CONTRACT §2.4.1）。
  ///
  /// 站序为什么要一起存：`CMD=104` 的 ETA 按 0 基站序取，站名不能作主键
  /// （环线的「火车站」出现在序号 1 与 20）。没有站序就查不出「这一站的下一班」，
  /// 收藏面板只能显示「未选择具体站点」。焦点站的产生见 [_onMapTap]。
  ///
  /// 焦点站不属于这条线路时**不写站序**（写 null）：那种情况下站序毫无意义，
  /// 编一个数字进去会让 ETA 查到一个完全不相干的位置。
  ///
  /// `targetId` 用 `Route.id`。上游不给 `routeId` 时它是线路名兜底值
  /// （`idIsFallback = true`），此时收藏仍然可存可读 —— 它只需要在本机的
  /// 收藏表里唯一，不需要与上游对得上（那个 id 只用于展示与去重）。
  Future<void> _toggleFavoriteRoute(RouteDirection direction) async {
    final FavoritesController? favorites = widget.favorites;
    if (favorites == null) return;
    final int? sequence = _focusedSequenceFor(direction);
    final Favorite favorite = Favorite(
      id: Favorite.notPersistedId,
      key: FavoriteKey(
        kind: FavoriteKind.direction,
        targetId: direction.route.id,
        direction: direction.direction,
        stationSequence: sequence,
      ),
      displayName: sequence == null
          ? direction.route.displayName
          // 面板里一眼能看出收藏的是哪一站，不用点进去猜。
          : '${direction.route.displayName} · 第 $sequence 站',
      createdAt: DateTime.now().toUtc(),
    );
    final ToggleFavoriteResult? result = await favorites.toggle(favorite);
    if (result == null || !mounted) {
      // 失败：`toggle` 已经把 `Failure` 放进控制器，`_FavoritesPanel` 会
      // 显示它。这里不再叠一条 Toast（同一个错误说两遍更吵）。
      return;
    }
    if (!result.added) {
      // 取消收藏不带撤销：星标再点一次就回来了，比 Toast 快。
      BusToast.show(context, '已取消收藏');
      return;
    }
    // 新收藏的 `sortOrder = max + 1`（`favorites_dao.dart` 的 add 里取的），
    // 所以它在末位。§4.1 要求 Toast 说清排第几，并带「置顶」——
    // 用户刚收藏完通常就想把它挪到首屏。
    //
    // 名次从列表里**实际查到的下标**算（而不是拿长度顶替）：老库里可能有
    // 缺序的记录（迁移前没有 `sortOrder`），兜底排序下新记录未必真在末位，
    // 拿长度当名次会报一个不存在的位次（R2）。
    final int index = favorites.favorites.indexWhere((Favorite f) => f.key == favorite.key);
    if (index < 0) {
      // 落盘成功但列表里查不到：不编一个名次，只说收藏成功。
      BusToast.show(context, '已收藏');
      return;
    }
    BusToast.show(
      context,
      '已收藏，排在第 ${index + 1} 位',
      actionLabel: '置顶',
      onAction: () {
        if (!mounted) return;
        unawaited(favorites.moveToTop(index));
      },
    );
  }

  /// 焦点站站序，**仅当焦点站属于 [direction] 时**返回它。
  ///
  /// 不能用「站序数字相同」来判定归属：3 路的第 5 站与 1 路的第 5 站是两个
  /// 完全不同的地方。归属判定必须比站对象本身（`Stop.id`）。
  int? _focusedSequenceFor(RouteDirection direction) {
    final Stop? focused = _focusedStop;
    if (focused == null) return null;
    for (final Stop stop in direction.stops) {
      if (stop.id == focused.id) {
        return stop.sequence;
      }
    }
    return null;
  }

  /// 这条线路方向的**当前收藏键**是否已收藏。
  ///
  /// 比的是 `(kind, targetId, direction, stationSequence)` 四项，与
  /// `Favorites` 表的唯一键逐项一致：焦点站在第 5 站时，星标反映的是
  /// 「3路上行第 5 站」有没有收藏，而不是「3路上行」有没有收藏。
  /// 两者必须分开 —— 否则用户在已收藏第 5 站的情况下把焦点移到第 7 站，
  /// 星标还是亮的，点一下反而把第 5 站那条删掉。
  bool _isRouteFavorited(RouteDirection direction) {
    final FavoritesController? favorites = widget.favorites;
    if (favorites == null) return false;
    final int? sequence = _focusedSequenceFor(direction);
    for (final Favorite favorite in favorites.favorites) {
      if (favorite.key.kind == FavoriteKind.direction &&
          favorite.key.targetId == direction.route.id &&
          favorite.key.direction == direction.direction &&
          favorite.key.stationSequence == sequence) {
        return true;
      }
    }
    return false;
  }
}

/// 首屏收藏面板（0 点击看到下一班）。
///
/// 为什么是「面板」而不是单独一页：`docs/PRODUCT.md:107` 的旅程要求
/// 「首页直接显示收藏线路的下一班 ETA（已在首屏）」，翻页过去就不算首屏了。
///
/// 控制器为 `null` 时（启动流程还没接上收藏）**不渲染任何假数据**，
/// 只留一条状态说明——见 [MapPage.favorites] 的注释。
class _FavoritesPanel extends StatelessWidget {
  const _FavoritesPanel({required this.controller, this.termini});

  final FavoritesController? controller;
  final TerminusIndex? termini;

  @override
  Widget build(BuildContext context) {
    final FavoritesController? favorites = controller;
    // 同另外两个面板：不自带 `Positioned`，由 `MapPage` 摆进 Column。
    // `maxWidth: 300` 保留 —— 收藏条目是短文本，铺满整行反而不好读。
    return Align(
      alignment: Alignment.bottomLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300, maxHeight: 280),
        child: Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(10),
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text('收藏', style: Theme.of(context).textTheme.titleSmall),
                    const Spacer(),
                    if (favorites != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.refresh, size: 18),
                        tooltip: '刷新下一班',
                        onPressed: () => unawaited(favorites.refreshEta()),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                if (favorites == null)
                  Text(
                    '收藏尚未接入（启动流程未装配本地数据库）',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  )
                else
                  Flexible(
                    child: FavoritesView(controller: favorites, termini: termini, maxItems: 3),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 搜索面板。
class _SearchPanel extends StatelessWidget {
  const _SearchPanel({
    required this.controller,
    required this.onThemePicked,
    this.maxResultHeight = 260,
  });

  final RouteSearchController controller;
  final void Function(RouteDirection direction) onThemePicked;

  /// 结果列表的最大高度。由 `MapPage` 按上组剩余空间算出后传入 ——
  /// 写死 260 会在矮屏上把已选线路条挤掉。
  final double maxResultHeight;

  @override
  Widget build(BuildContext context) {
    // 不自带 `Positioned`：由 `MapPage` 摆进上组的 Column。
    return Material(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(10),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SearchView(
          controller: controller,
          onDirectionPicked: onThemePicked,
          maxResultHeight: maxResultHeight,
        ),
      ),
    );
  }
}

/// 已选线路条（带收藏星标）。
///
/// 2026-11-17 重构：这里原来是「选择面板 + 图例」，383 条线路的 `Wrap`
/// 直接把首页撑满。现在**已选线路才出现在这里**（最多 5 条，`docs/MAP.md`
/// §4.2），全部可选线路搬到 `_openRouteSelector` 的底部弹层里。
///
/// 未选任何线路时仍然渲染一条提示（而不是什么都不显示）：地图空白 +
/// 没有任何说明，用户无法区分「没选线」与「加载失败」。提示本身是可点的，
/// 直接打开选择器。
///
/// 为什么同时监听 `favorites`：星标是「已收藏 / 未收藏」的投影，收藏在别处
/// （收藏面板里取消、或 ETA 刷新后重排）变化时这里必须跟着变，否则星标会
/// 停在旧状态、再点一下变成「重复收藏」。
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.controller,
    required this.favorites,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onOpenSelector,
  });

  final MultiRouteController controller;

  /// `null` = 收藏功能未接入：不画星标。
  final FavoritesController? favorites;

  final bool Function(RouteDirection route) isFavorite;
  final void Function(RouteDirection route) onToggleFavorite;
  final VoidCallback onOpenSelector;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      // `Listenable.merge` 里放 `null` 会抛，所以按有没有收藏控制器
      // 分别构造 —— 这一支在启动流程没接上收藏时必须还能画。
      animation: favorites == null
          ? controller
          : Listenable.merge(<Listenable>[controller, favorites!]),
      builder: (BuildContext context, _) {
        final List<RouteDirection> selected = controller.selection.items;
        if (selected.isEmpty) {
          return _EmptySelectionHint(onTap: onOpenSelector);
        }
        return SelectedRouteStrip(
          routes: selected,
          colors: controller.colors,
          isFavorite: favorites == null ? null : isFavorite,
          onToggleFavorite: favorites == null ? null : onToggleFavorite,
          onOpenSelector: onOpenSelector,
        );
      },
    );
  }
}

/// 一条线路都没选时的提示条。
///
/// 必须说清「下一步做什么」：空地图加一句「暂无数据」既不对（数据是有的）
/// 也没用（不知道点哪儿）。
class _EmptySelectionHint extends StatelessWidget {
  const _EmptySelectionHint({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(10),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(Icons.touch_app_outlined, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text('点这里选择线路，选中后地图上会画出走向', style: theme.textTheme.bodyMedium)),
              Icon(Icons.chevron_right, size: 18, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
