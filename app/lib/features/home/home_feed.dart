// trackr 式首页：一条纵向信息流，而不是「一张覆盖全屏的地图 + 一个小面板」。
//
// 为什么会变成这样（用户 2026-12-10 的反馈，原文：「首页给我改成 trackr 式
// 首页，不要再一进来就是雷霆大地图和奇小无比的窗口了」）：
//
// 首屏（`/`）过去是 `MapPage` —— 地图铺满整屏，收藏/附近/对比挤在左下角
// 300×面板里。地图占地最大，却答不了用户打开 App 时最想问的那一个问题
// （「下一班还有多久」）：线路得先选、站点得先点，ETA 才出来。反过来，
// 收藏已经记下的那一班车被压在半屏高的列表里。
//
// 这一页把主次调过来：顶部城市名 + 搜索框，下面是「收藏」和「附近」两段
// **通栏列表**。地图退回它该在的位置 —— 某个线路或站点详情里的一个按钮。
//
// 依赖方向（AGENTS.md R3）：只 import `domain/`、`design_system/` 与
// `features/shared/`，不 import `data/`。所有取数与导航都由路由层注入。
//
// 红线（R2）：没定位、没收藏、没接数据库是三件事，各有各的说法。这一页
// 不拿一份数据去顶另一份的缺。
library;

import 'package:flutter/material.dart';

import '../../core/time/clock.dart';
import '../../design_system/design_system.dart';
import '../../domain/entities/compare_route.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/nearby_stop.dart';
import '../../domain/entities/route_direction.dart';
import '../compare/compare_controller.dart';
import '../favorites/favorites_controller.dart';
import '../shared/announcement_controller.dart';
import '../shared/announcement_views.dart';
import '../shared/nearby/nearby_controller.dart';
import '../shared/nearby/nearby_eta_controller.dart';
import '../shared/nearby/nearby_tab.dart';
import '../shared/refresh/refresh_policy.dart';
import '../../domain/policies/stop_transfers.dart';
import '../../domain/usecases/get_eta_for_stops.dart';
import '../shared/route/terminus_index.dart';
import 'favorite_feed_tile.dart';
// `CompareTab` 与首页同属 `home` feature（`home_panel.dart`），不是跨 feature 依赖。
import 'home_panel.dart' show CompareTab, FavoritesTab, FavoriteFeedActions;

/// 首页信息流。
///
/// 为什么不再是 `HomePanel`（带 tab 的浮动面板）：trackr 的首页没有"标签"，
/// 它把两类内容直接按顺序铺开 —— 收藏在上（用户主动登记过的），附近在下
/// （系统按距离给的）。标签把两者做成互斥的，用户想对照就得来回点。
class HomeFeed extends StatelessWidget {
  const HomeFeed({
    required this.favorites,
    this.announcements,
    this.clock = const SystemClock(),
    this.termini,
    this.transfers,
    this.favoriteActions,
    this.onOpenFavorite,
    this.onOpenSearch,
    this.onOpenSettings,
    this.onOpenAbout,
    this.nearby,
    this.onOpenNearbyStop,
    this.onOpenNearbyRoute,
    this.onOpenAppSettings,
    this.catalog = const <RouteDirection>[],
    this.etaForStops,
    this.activePackVersion,
    this.compare,
    this.onOpenCompareRoute,
    this.onAddCompare,
    this.onOpenCompareMap,
    this.onOpenCompareStop,
    super.key,
  });

  final FavoritesController favorites;
  final Clock clock;

  /// 线路方向 → 终点站名。`null` = 没有线路目录，方向收藏只写「线路方向」。
  final TerminusIndex? termini;

  final ValueChanged<Favorite>? onOpenFavorite;
  final FavoriteFeedActions? favoriteActions;
  final StopTransferIndex? transfers;

  /// 点顶部的搜索框。`null` 时搜索框整块不出现（点了没反应比没有更糟）。
  final VoidCallback? onOpenSearch;

  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenAbout;
  final AnnouncementController? announcements;

  /// 附近站点控制器。`null` = 这个构建没有接定位。
  final NearbyController? nearby;

  final ValueChanged<NearbyStop>? onOpenNearbyStop;

  /// 点附近卡片上某条线的某个方向（用户 2026-12-13 第 10 条）。
  final void Function(String routeName, Direction direction, String stopName)? onOpenNearbyRoute;
  final VoidCallback? onOpenAppSettings;

  /// 目录线路方向。附近行的「还有哪几条线经停」要它才查得到。
  final List<RouteDirection> catalog;

  /// 附近每站每方向的 ETA 用例（用户 2026-12-19：「收藏与附近全部线路显示 ETA」）。
  ///
  /// `null` = 没有注入（测试或未接线）：附近卡片只显示方向，**不画占位数字**。
  final GetEtaForStops? etaForStops;

  /// 生效静态包版本，写在页脚。
  final String? activePackVersion;

  /// 对比列表控制器。`null` = 当前构建没有注入对比存储。
  final CompareController? compare;

  /// 点对比里的一行 → 进那条线路详情。
  final ValueChanged<CompareRoute>? onOpenCompareRoute;

  /// 「在地图上对比」：把对比表里的线路叠到一张地图上（用户 2026-12-15 第 ③ 条）。
  final VoidCallback? onOpenCompareMap;

  /// 对比段「添加线路」：开一次 `mode=compare` 的搜索。
  final VoidCallback? onAddCompare;

  /// 主站在前，后接参与经停计数的其它目录站点。
  final ValueChanged<List<String>>? onOpenCompareStop;

  @override
  Widget build(BuildContext context) {
    // 这一层就是首页整屏，所以自己带 `Scaffold`：不给 `Material` 祖先，
    // 每一行文字都会渲染成带黄色下划线的调试样式（Flutter 的既定行为，
    // 不是我们的主题问题）。背景色取 `colors.bg`，与地图页同一底色。
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        bottom: false,
        child: _HomeRefresh(
          clock: clock,
          favorites: favorites,
          nearby: nearby,
          announcements: announcements,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.md,
                  AppSpacing.pageHorizontal,
                  AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverList.list(
                      children: <Widget>[
                        _CityHeader(
                          onOpenSettings: onOpenSettings,
                          onOpenAbout: onOpenAbout,
                          announcements: announcements,
                        ),
                        if (onOpenSearch case final VoidCallback openSearch) ...<Widget>[
                          const SizedBox(height: AppSpacing.md),
                          _SearchField(onTap: openSearch),
                        ],
                        if (announcements case final c?)
                          AnnouncementSummary(
                            controller: c,
                            favorites: favorites,
                            keys: () => favorites.favorites.map((f) => f.key),
                            catalog: catalog,
                          ),
                        const SizedBox(height: AppSpacing.lg),
                        const _SectionHeader(title: '收藏'),
                        const SizedBox(height: AppSpacing.xs),
                        FavoritesTab(
                          controller: favorites,
                          termini: termini,
                          sortHint: favoriteActions?.sortHint,
                          onAddToCompare: favoriteActions?.addToCompare,
                          feedNotice: (text) => _FeedNotice(text: text),
                          feedTileBuilder: (favorite) => FavoriteFeedTile(
                            favorite: favorite,
                            state: favorites.etaStateOf(favorite.key),
                            termini: termini,
                            onTap: onOpenFavorite == null
                                ? null
                                : () => onOpenFavorite?.call(favorite),
                          ),
                        ),
                        // 对比段（用户 2026-12-14 第 3、6 条）：站点详情勾完「在地图上对比（n）」
                        // 会 `go('/?tab=compare')`，而首页必须有对应的段落接住 —— 否则点了
                        // 只是回到一个看不出变化的首页。只有真的有条目时才出现：空对比段
                        // 是纯噪声（添加入口在「添加线路」按钮里）。
                        if (compare case final CompareController controller)
                          _CompareSection(
                            controller: controller,
                            transfers: transfers,
                            termini: termini,
                            catalog: catalog,
                            onOpen: onOpenCompareRoute,
                            onAdd: onAddCompare,
                            onOpenMap: onOpenCompareMap,
                            onOpenSharedStop: onOpenCompareStop,
                          ),
                        const SizedBox(height: AppSpacing.lg),
                        const _SectionHeader(title: '附近'),
                        const SizedBox(height: AppSpacing.xs),
                      ],
                    ),
                    _NearbySection(
                      controller: nearby,
                      transfers: transfers,
                      catalog: catalog,
                      etaForStops: etaForStops,
                      onOpenStop: onOpenNearbyStop,
                      onOpenRoute: onOpenNearbyRoute,
                      onOpenSearch: onOpenSearch,
                      onOpenAppSettings: onOpenAppSettings,
                    ),
                    if (activePackVersion case final String version)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.lg),
                          child: Text('线路与站点来自离线数据包 $version', style: context.type.caption),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeRefresh extends StatefulWidget {
  const _HomeRefresh({
    required this.clock,
    required this.favorites,
    required this.nearby,
    required this.announcements,
    required this.child,
  });

  final Clock clock;
  final FavoritesController favorites;
  final NearbyController? nearby;
  final AnnouncementController? announcements;
  final Widget child;

  @override
  State<_HomeRefresh> createState() => _HomeRefreshState();
}

class _HomeRefreshState extends State<_HomeRefresh> {
  DateTime? _lastPull;

  Future<void> _refresh() async {
    final now = widget.clock.now();
    final last = _lastPull;
    if (last != null && now.difference(last) < RefreshPolicy.manualDedupWindow) return;
    _lastPull = now;
    // 不重读对比表覆盖本地操作。附近方向随站点结果渐进更新，不等全城预取结束。
    await Future.wait([
      widget.favorites.refreshEta(),
      if (widget.nearby case final nearby?) nearby.refresh(),
      if (widget.announcements case final notices?) notices.refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _refresh,
    semanticsLabel: widget.announcements?.port.configured == true ? '刷新收藏、附近站点和出行公告' : '刷新收藏和附近站点',
    color: context.colors.ink,
    child: widget.child,
  );
}

/// 顶部：城市名靠左，出行公告、关于和设置靠右。
///
/// 城市标题是 trackr 的标志性元素之一，也是这一页唯一能一眼说明「数据属于
/// 哪座城市」的地方 —— 静态包只覆盖贵阳，用户不该猜。
///
/// **字号不用 `etaHero`**（2026-12-11 修）：那套字阶是 40/44 Bold 且带
/// `FontFeature.tabularFigures()`，注释写明给「首页 ETA 主数字」用 ——
/// 等宽数字是为了倒计时跳秒时不左右抖。套在中文城市名上，一来不需要等宽，
/// 二来 40pt 的中文是下面小节标题（20pt）的两倍，一进 App 就是两个字压满屏宽。
/// 这里用 `title` 字阶（20/28 SemiBold），与小节标题同量级、靠字重区分。
class _CityHeader extends StatelessWidget {
  const _CityHeader({this.onOpenSettings, this.onOpenAbout, this.announcements});
  final AnnouncementController? announcements;

  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenAbout;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Text('贵阳', style: context.type.cityTitle),
        // 公告占用剩余宽度并贴右；未读数消失时留白在城市名一侧，不移动图标。
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: switch (announcements) {
              final c? => AnnouncementEntry(controller: c),
              null => null,
            },
          ),
        ),
        if (onOpenAbout case final VoidCallback about)
          IconButton(
            tooltip: '关于',
            onPressed: about,
            constraints: const BoxConstraints(
              minWidth: AppSizes.minTouchTarget,
              minHeight: AppSizes.minTouchTarget,
            ),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.info_outline),
          ),
        if (onOpenSettings case final VoidCallback open)
          IconButton(
            tooltip: '设置',
            onPressed: open,
            constraints: const BoxConstraints(
              minWidth: AppSizes.minTouchTarget,
              minHeight: AppSizes.minTouchTarget,
            ),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.settings_outlined),
          ),
      ],
    );
  }
}

/// 顶部搜索框（trackr 式）：一个通栏的浅色圆角块，左侧放大镜。
///
/// 不用 `TextField`：这一块不是输入框，是「进入搜索页」的按钮。用真的
/// 输入框会让用户在这一页打字，然后发现结果根本不出现在这里。
class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});

  static const double height = 48;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BusPressable(
      onTap: onTap,
      semanticLabel: '搜索线路或站点',
      borderRadius: AppRadiiShape.pill,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        decoration: BoxDecoration(
          color: context.colors.surfaceMuted,
          borderRadius: AppRadiiShape.pill,
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.search, size: 20, color: context.colors.textMuted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                '搜线路、车站',
                style: context.type.body.copyWith(color: context.colors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 段落标题（`收藏`、`附近`）。trackr 用加粗小节名，不用卡片头。
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(title, style: context.type.title),
    );
  }
}

/// 附近段：交给 [NearbyTab] 自己管五种状态，这里只管把它铺平。
///
/// 附近站直接参与首页的滚动布局，避免为计算内层列表高度一次性构建所有站点。
class _NearbySection extends StatefulWidget {
  const _NearbySection({
    this.controller,
    this.transfers,
    required this.catalog,
    this.etaForStops,
    this.onOpenStop,
    this.onOpenRoute,
    this.onOpenSearch,
    this.onOpenAppSettings,
  });

  final NearbyController? controller;
  final StopTransferIndex? transfers;
  final List<RouteDirection> catalog;

  /// 附近每站每方向的 ETA 用例（用户 2026-12-19）。
  ///
  /// `null` = 这个宿主没有 ETA 能力：卡片只显示方向，不显示数字。
  final GetEtaForStops? etaForStops;
  final ValueChanged<NearbyStop>? onOpenStop;
  final void Function(String routeName, Direction direction, String stopName)? onOpenRoute;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenAppSettings;

  @override
  State<_NearbySection> createState() => _NearbySectionState();
}

class _NearbySectionState extends State<_NearbySection> {
  /// 「这一站还有哪几条线路停靠」的查表。
  ///
  /// 建一次 O(站点总数) ≈ 1.5 万条，绝不能放在 `build` 里：每次 ETA 回来、
  /// 每次滚动都会重建，卡的是主线程。挂在 State 上，只有目录换了才重建。
  StopTransferIndex? _transfers;

  /// 附近每站每方向的 ETA（用户 2026-12-19）。
  ///
  /// 挂在 State 上而不是 `build` 里新建：控制器持有「本轮已填到哪」与
  /// 新旧轮次序号，每帧重建一个会让正在飞的请求全部作废，数字永远填不满。
  NearbyEtaController? _etas;

  @override
  void initState() {
    super.initState();
    _transfers =
        widget.transfers ??
        (widget.catalog.isEmpty ? null : StopTransferIndex.fromDirections(widget.catalog));
    _etas = widget.etaForStops == null
        ? null
        : NearbyEtaController(getEtaForStops: widget.etaForStops!);
  }

  @override
  void didUpdateWidget(_NearbySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.catalog, widget.catalog) || oldWidget.transfers != widget.transfers) {
      _transfers =
          widget.transfers ??
          (widget.catalog.isEmpty ? null : StopTransferIndex.fromDirections(widget.catalog));
    }
    if (oldWidget.etaForStops != widget.etaForStops) {
      _etas?.dispose();
      _etas = widget.etaForStops == null
          ? null
          : NearbyEtaController(getEtaForStops: widget.etaForStops!);
    }
  }

  @override
  void dispose() {
    _etas?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NearbyController? nearby = widget.controller;
    if (nearby == null) {
      return const SliverToBoxAdapter(child: _FeedNotice(text: '这个版本还没有接入定位，没法按距离推荐站点。可以按站名搜索。'));
    }
    return NearbyTab(
      controller: nearby,
      transfers: _transfers,
      etaController: _etas,
      onOpenStop: widget.onOpenStop,
      onOpenNearbyRoute: widget.onOpenRoute,
      onOpenSearch: widget.onOpenSearch,
      onOpenAppSettings: widget.onOpenAppSettings,
      asSliver: true,
      scrollable: false,
    );
  }
}

/// 对比段：把 `CompareTab` 的完整能力（共站、显隐、移除、清空）铺进信息流。
///
/// **为什么复用它而不是重写一份**：`CompareTab` 已经带了共站计算
/// （`computeCompareOverlap` + `resolveComparedDirections`）、撤销 Toast、
/// 满了的说明文案。首页重写一遍会让两处规则各自漂移 —— 正是
/// `docs/UI-DESIGN.md` §4.1「对比标签」里那些细则要避免的。
///
/// 对比只有最多五条，交由首页的 `CustomScrollView` 统一滚动。
class _CompareSection extends StatefulWidget {
  const _CompareSection({
    required this.controller,
    this.transfers,
    required this.termini,
    required this.catalog,
    this.onOpen,
    this.onAdd,
    this.onOpenSharedStop,
    this.onOpenMap,
  });

  final CompareController controller;
  final StopTransferIndex? transfers;
  final TerminusIndex? termini;
  final List<RouteDirection> catalog;
  final ValueChanged<CompareRoute>? onOpen;
  final VoidCallback? onAdd;
  final ValueChanged<List<String>>? onOpenSharedStop;

  /// 「在地图上对比」（用户 2026-12-15 第 ③ 条）。
  final VoidCallback? onOpenMap;

  @override
  State<_CompareSection> createState() => _CompareSectionState();
}

class _CompareSectionState extends State<_CompareSection> {
  /// 「这一站还有哪几条线路停靠」的全目录查表。
  ///
  /// 与附近段同一理由：建一次 O(站点总数)，不能放进 build（每次 ETA 回来、
  /// 每次滚动都会重建）。挂在 State 上，只有目录换了才重建。
  StopTransferIndex? _transfers;

  @override
  void initState() {
    super.initState();
    _transfers = _buildTransfers();
  }

  @override
  void didUpdateWidget(_CompareSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.catalog, widget.catalog) || oldWidget.transfers != widget.transfers) {
      _transfers = _buildTransfers();
    }
  }

  StopTransferIndex? _buildTransfers() =>
      widget.transfers ??
      (widget.catalog.isEmpty ? null : StopTransferIndex.fromDirections(widget.catalog));

  @override
  Widget build(BuildContext context) {
    final CompareController controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, _) {
        // 没加载完就什么都不说：空表并不等于「没有对比」（R2）。
        if (!controller.hasLoaded || controller.routes.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SizedBox(height: AppSpacing.lg),
            // 不另加小节标题：`CompareTab` 自己的 `_CompareSummary` 已经写了
            // 「对比 3/5」，再加一行就是重复（2026-12-14 真机截图）。
            CompareTab(
              controller: controller,
              termini: widget.termini,
              catalog: widget.catalog,
              transfers: _transfers,
              onOpen: widget.onOpen,
              onAdd: widget.onAdd,
              onOpenSharedStop: widget.onOpenSharedStop,
              onOpenMap: widget.onOpenMap,
              shrinkWrap: true,
              scrollable: false,
            ),
          ],
        );
      },
    );
  }
}

/// 一行灰色说明。空态与「正在读」都用它 —— 它们都只是这一段的现状，
/// 不该像 `BusEmpty` 那样占满整屏、把下面的段落推出去。
class _FeedNotice extends StatelessWidget {
  const _FeedNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Text(text, style: context.type.body.copyWith(color: context.colors.textMuted)),
    );
  }
}
