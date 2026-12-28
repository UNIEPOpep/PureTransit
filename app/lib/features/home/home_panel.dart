// 首页底部面板：收藏 / 附近 / 对比 三个标签。见 `docs/UI-DESIGN.md` §4.1。
//
// 这一层只做排列与文案组装：排序在 `FavoritesController.reorder`（D2）与
// `CompareController`（D7）里，取数在各自控制器里。面板不改任何业务状态，
// 只把用户动作转成回调。
//
// 两条必须守住的展示规则（AGENTS.md R2）：
// 1. 「未关联候车站」「正在查询」「上游没给预测」是三件事，不能都写成「暂无预测」。
// 2. 没有定位能力时，附近标签必须说「暂不可用」，不能拿静态包里的站序冒充距离。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/entities/arrival_estimate.dart';
import '../../domain/entities/compare_route.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/nearby_stop.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/shared_stop.dart';
import '../../domain/entities/stop_eta.dart';
import '../../domain/policies/compare_overlap.dart';
import '../../domain/policies/stop_transfers.dart';
import '../compare/compare_controller.dart';
import '../favorites/favorite_labels.dart';
import '../favorites/favorites_controller.dart';
import '../favorites/favorites_sort_hint.dart';
import '../shared/eta/eta_formatter.dart';
import '../shared/route/direction_label.dart';
import '../shared/route/favorite_card_content.dart';
import '../shared/route/route_badge.dart';
import '../shared/nearby/nearby_controller.dart';
import '../shared/nearby/nearby_tab.dart';
import '../shared/route/terminus_index.dart';

/// 首页面板的三个标签。
enum HomeTab { favorites, nearby, compare }

/// 首页底部面板。
///
/// 高度由父级给（[MapPage] 按视口 42% 算），这里只负责在给定高度里滚动：
/// 面板自己算高度会让「地图留出多少」散落两处，正是 §4.1 吸附档要避免的事。
class HomePanel extends StatefulWidget {
  const HomePanel({
    required this.favorites,
    this.onOpenFavorite,
    this.compare,
    this.termini,
    this.initialTab = HomeTab.favorites,
    this.onOpenCompareRoute,
    this.onOpenCompareMap,
    this.onAddCompare,
    this.onOpenCompareStop,
    this.catalog = const <RouteDirection>[],
    this.onOpenSearch,
    this.nearby,
    this.onOpenNearbyStop,
    this.onOpenNearbyRoute,
    this.onOpenAppSettings,
    this.sortHint,
    this.onAddFavoriteToCompare,
    super.key,
  });

  final FavoritesController favorites;
  final CompareController? compare;

  /// 线路方向 → 终点站名的查表（`features/shared/route/terminus_index.dart`）。
  ///
  /// `null` = 这个宿主没有线路数据。此时方向收藏只写「线路方向」，不编终点站。
  final TerminusIndex? termini;

  final HomeTab initialTab;

  /// 点某条收藏。`null` 时行不可点 —— 传一个空实现会让「点了没反应」
  /// 看起来像页面坏了。
  final ValueChanged<Favorite>? onOpenFavorite;
  final ValueChanged<CompareRoute>? onOpenCompareRoute;

  /// 「在地图上对比」：把对比表里的线路叠到一张地图上（用户 2026-12-15 第 ③ 条）。
  final VoidCallback? onOpenCompareMap;

  /// 点对比标签「共站」里的某一行。参数是站点 id。
  ///
  /// `null` 时那一行不可点 —— 传一个空实现会让「点了没反应」看起来像坏了。
  final ValueChanged<String>? onOpenCompareStop;

  /// 本地静态包目录里的线路方向。
  ///
  /// 对比表只存 `(routeId, direction, …)`，站序要现查目录才能算共站
  /// （`domain/policies/compare_overlap.dart`）。**空表表示「不知道」**：
  /// 此时不显示「共站 0」，因为没数据不等于没共站（R2）。
  final List<RouteDirection> catalog;

  final VoidCallback? onAddCompare;
  final VoidCallback? onOpenSearch;

  /// 附近站点控制器。`null` = 当前构建没有接定位。
  ///
  /// 这一支要如实说「这个版本没有接入定位」，**不能**拿静态包里的站序
  /// 冒充「附近的站」（那会把 3 公里外的站说成最近的，R2）。
  final NearbyController? nearby;

  /// 点某个周边站点。
  final ValueChanged<NearbyStop>? onOpenNearbyStop;

  /// 点附近卡片上某条线的某个方向（用户 2026-12-13 第 10 条）。
  final void Function(String routeName, Direction direction, String stopName)? onOpenNearbyRoute;

  /// 打开系统应用设置（永久拒绝定位权限时唯一的出路）。
  final VoidCallback? onOpenAppSettings;

  /// 收藏排序一次性提示的状态（`docs/UI-DESIGN.md` §4.1 D2）。
  ///
  /// `null` = 提示功能未接入：**不显示**提示，也不假装用户关过。
  final FavoritesSortHintController? sortHint;

  /// 把一条收藏加入对比（长按操作表里的「加入对比」）。
  ///
  /// `null` 时那一项整条不出现 —— 一个点了没反应的菜单项比没有更糟。
  final ValueChanged<Favorite>? onAddFavoriteToCompare;

  @override
  State<HomePanel> createState() => _HomePanelState();
}

class _HomePanelState extends State<HomePanel> {
  late HomeTab _tab;

  /// 附近标签的「经停线路」查表。
  ///
  /// 建一次 O(站点总数) ≈ 1.5 万条，绝不能放在 `build` 里 —— 每次拖动面板、
  /// 每次 ETA 回来都会重建，卡的是主线程。挂在 State 上，只有目录换了才重建。
  StopTransferIndex? _transfers;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _transfers = widget.catalog.isEmpty ? null : StopTransferIndex.fromDirections(widget.catalog);
  }

  @override
  void didUpdateWidget(HomePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.catalog, widget.catalog)) {
      _transfers = widget.catalog.isEmpty ? null : StopTransferIndex.fromDirections(widget.catalog);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(AppRadii.md)),
        border: Border.all(color: context.colors.borderSubtle),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: context.colors.scrim.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadii.md)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 0),
              child: BusTabBar<HomeTab>(
                options: HomeTab.values,
                selected: _tab,
                labelOf: _tabLabel,
                badgeOf: _badgeOf,
                onChanged: (HomeTab next) => setState(() => _tab = next),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: switch (_tab) {
                HomeTab.favorites => FavoritesTab(
                  controller: widget.favorites,
                  termini: widget.termini,
                  sortHint: widget.sortHint,
                  onOpen: widget.onOpenFavorite,
                  onAddToCompare: widget.onAddFavoriteToCompare,
                ),
                HomeTab.nearby => switch (widget.nearby) {
                  final NearbyController controller => NearbyTab(
                    controller: controller,
                    transfers: _transfers,
                    onOpenStop: widget.onOpenNearbyStop,
                    onOpenNearbyRoute: widget.onOpenNearbyRoute,
                    onOpenSearch: widget.onOpenSearch,
                    onOpenAppSettings: widget.onOpenAppSettings,
                  ),
                  null => _NearbyUnavailable(onOpenSearch: widget.onOpenSearch),
                },
                HomeTab.compare => CompareTab(
                  controller: widget.compare,
                  termini: widget.termini,
                  catalog: widget.catalog,
                  transfers: _transfers,
                  onOpen: widget.onOpenCompareRoute,
                  onAdd: widget.onAddCompare,
                  onOpenSharedStop: widget.onOpenCompareStop == null
                      ? null
                      : (ids) => widget.onOpenCompareStop?.call(ids.first),
                  onOpenMap: widget.onOpenCompareMap,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _tabLabel(HomeTab tab) => switch (tab) {
    HomeTab.favorites => '收藏',
    HomeTab.nearby => '附近',
    HomeTab.compare => '对比',
  };

  String? _badgeOf(HomeTab tab) => switch (tab) {
    HomeTab.favorites =>
      widget.favorites.favorites.isEmpty ? null : '${widget.favorites.favorites.length}',
    HomeTab.nearby => null,
    HomeTab.compare => switch (widget.compare) {
      null => null,
      final CompareController controller =>
        controller.routes.isEmpty ? null : '${controller.routes.length}',
    },
  };
}

/// 由组合根注入，信息流只转交操作能力，不直接管理排序偏好。
typedef FavoriteFeedActions = ({
  FavoritesSortHintController sortHint,
  ValueChanged<Favorite> addToCompare,
});

/// 收藏标签。`docs/UI-DESIGN.md` §4.1「收藏排序（D2）」。
///
/// 这个 StatefulWidget 存在的唯一理由：长按操作表与一次性提示的显隐都是
/// 面板状态，而提示「关过一次就不再出现」的持久化在
/// [FavoritesSortHintController]（落 `app_prefs`），本层只负责按它的结论
/// 决定画不画。
class FavoritesTab extends StatefulWidget {
  const FavoritesTab({
    super.key,
    this.feedTileBuilder,
    this.feedNotice,
    required this.controller,
    required this.termini,
    this.sortHint,
    this.onOpen,
    this.onAddToCompare,
  });

  final FavoritesController controller;
  final TerminusIndex? termini;

  /// 信息流只替换行的外观，拖动、菜单与撤销共用一份实现。
  final Widget Function(Favorite favorite)? feedTileBuilder;
  final Widget Function(String text)? feedNotice;

  /// `null` = 提示功能未接入：不显示提示。
  final FavoritesSortHintController? sortHint;

  final ValueChanged<Favorite>? onOpen;

  /// 「加入对比」。`null` 时操作表里不出现这一项。
  final ValueChanged<Favorite>? onAddToCompare;

  @override
  State<FavoritesTab> createState() => _FavoritesTabState();
}

class _FavoritesTabState extends State<FavoritesTab> {
  /// 首屏显示几条。§4.1：拖动时第 2 个槽位下方标「以上显示在首屏」。
  static const int _firstScreenCount = 2;

  @override
  void initState() {
    super.initState();
    widget.sortHint?.load();
  }

  @override
  void didUpdateWidget(FavoritesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sortHint != widget.sortHint) widget.sortHint?.load();
  }

  /// 长按几乎没移动就松手 ⇒ 操作表。
  Future<void> _openActions(int index) async {
    final FavoritesController controller = widget.controller;
    final List<Favorite> items = controller.favorites;
    if (index < 0 || index >= items.length) return;
    final Favorite favorite = items[index];
    final FavoriteAction? picked = await BusSheet.show<FavoriteAction>(
      context,
      builder: (BuildContext ctx) => _FavoriteActionSheet(
        favorite: favorite,
        index: index,
        total: items.length,
        canCompare:
            widget.onAddToCompare != null &&
            favorite.key.kind == FavoriteKind.direction &&
            favorite.key.direction != null,
        onPick: (FavoriteAction action) => Navigator.of(ctx).pop(action),
      ),
    );
    if (picked == null || !mounted) return;
    switch (picked) {
      case FavoriteAction.moveToTop:
        unawaited(controller.moveToTop(index));
      case FavoriteAction.moveUp:
        unawaited(controller.reorder(index, index - 1));
      case FavoriteAction.moveDown:
        unawaited(controller.reorder(index, index + 1));
      case FavoriteAction.addToCompare:
        widget.onAddToCompare?.call(favorite);
      case FavoriteAction.remove:
        await _remove(favorite, index);
    }
  }

  /// 取消收藏。带撤销：§4.1 明确「取消收藏带撤销」。
  ///
  /// 撤销用「重新收藏 + 放回第 index 位」两步：仓储只提供 add（取
  /// max+1 追加到末尾），所以重新收藏后必须再 `reorder` 一次把位置摆回去，
  /// 否则用户撤销了却看到它跑到了最后。
  Future<void> _remove(Favorite favorite, int index) async {
    final FavoritesController controller = widget.controller;
    final bool removed = await controller.remove(favorite.key);
    if (!removed || !mounted) return;
    BusToast.show(
      context,
      '已取消收藏',
      actionLabel: '撤销',
      onAction: () async {
        // 已输入（用户在手势前就点了撤销）时不再重复添加。
        if (controller.favorites.any((Favorite f) => f.key == favorite.key)) return;
        await controller.toggle(favorite);
        final int last = controller.favorites.length - 1;
        final restoredAt = controller.favorites.indexWhere((item) => item.key == favorite.key);
        if (restoredAt >= 0 && restoredAt != index) {
          await controller.reorder(restoredAt, index.clamp(0, last));
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final FavoritesController controller = widget.controller;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable?>[controller, widget.sortHint]),
      builder: (BuildContext context, _) {
        // 首次读取期间说「正在读」：空态是结论，此刻还没有结论（R2）。
        if (controller.loading && controller.favorites.isEmpty) {
          return widget.feedNotice?.call('正在读取收藏…') ??
              const Center(child: CircularProgressIndicator());
        }
        final List<Favorite> items = controller.favorites;
        if (items.isEmpty) {
          if (widget.feedNotice case final notice?) {
            return notice(
              controller.hasLoaded ? '在线路页点 ☆，常坐的车会出现在这里，首屏直接看下一班。' : '收藏功能尚未接入本地数据库，首屏暂时无法显示下一班。',
            );
          }
          return BusEmpty(
            title: '还没有收藏',
            description: controller.hasLoaded
                ? '收藏的线路与站点会出现在这里，首屏就能看到下一班。'
                : '收藏功能还没接上本地数据库，暂时无法显示下一班。',
            icon: const Icon(Icons.star_border),
          );
        }
        // 一次性提示：≥3 条才出现（少于 3 条时「前 2 条显示在首屏」等于
        // 「全部显示在首屏」，提示没有信息量）。
        final FavoritesSortHintController? hint = widget.sortHint;
        final bool showHint =
            hint != null && hint.hasLoaded && !hint.dismissed && items.length >= 3;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (showHint)
              FavoriteSortHint(
                onDismiss: () => unawaited(hint.dismiss()),
                onLearnDrag: () => unawaited(hint.dismiss()),
              ),
            Flexible(
              child: BusReorderableList<Favorite>(
                items: items,
                physics: widget.feedTileBuilder == null
                    ? null
                    : const NeverScrollableScrollPhysics(),
                // key 只用于重排时的稳定标识，不必可读。
                itemKey: (Favorite favorite) => favorite.key.toString(),
                // 读屏标签必须显式给：`BusReorderableList` 在缺省时拿
                // `itemKey` 兜底，而上面那个 key 是 `FavoriteKey.toString()`
                // —— 真机上 TalkBack 会把 `FavoriteKey(direction:100路/upper)`
                // 整串念出来。这里复用与可见文案同一套 `favoriteSubtitle`。
                semanticLabelOf: (Favorite favorite) =>
                    '${favorite.displayName}，${favoriteSubtitle(favorite, termini: widget.termini)}',
                onReorder: controller.reorder,
                onMoveToTop: (int index) => unawaited(controller.moveToTop(index)),
                onLongPressItem: (int index) => unawaited(_openActions(index)),
                shrinkWrap: true,
                // 拖动中在第 2 槽位下方标「以上显示在首屏」。只在拖动中
                // 出现 —— 平时那行字只在一次性提示里出现，常驻会一直占一行。
                dragDivider: (int index) =>
                    index == _firstScreenCount - 1 && items.length > _firstScreenCount
                    ? const BusDashedCaptionDivider(caption: '以上显示在首屏')
                    : const BusListDivider(),
                itemBuilder: (BuildContext context, Favorite favorite, int index) {
                  if (widget.feedTileBuilder case final buildTile?) return buildTile(favorite);
                  return FavoriteTile(
                    favorite: favorite,
                    state: controller.etaStateOf(favorite.key),
                    termini: widget.termini,
                    onTap: widget.onOpen == null ? null : () => widget.onOpen?.call(favorite),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 长按操作表的选项（§4.1「置顶 / 上移 / 下移 / 加入对比 / 取消收藏」）。
enum FavoriteAction { moveToTop, moveUp, moveDown, addToCompare, remove }

/// 操作表。用 [BusSheet] 而不是 `showMenu`：§4.1 要求它是底部操作表，
/// 而 `showMenu` 是贴着触点弹的小浮层，在拇指区会被面板边缘切掉。
class _FavoriteActionSheet extends StatelessWidget {
  const _FavoriteActionSheet({
    required this.favorite,
    required this.index,
    required this.total,
    required this.canCompare,
    required this.onPick,
  });

  final Favorite favorite;
  final int index;
  final int total;
  final bool canCompare;
  final ValueChanged<FavoriteAction> onPick;

  @override
  Widget build(BuildContext context) {
    // 第一项与最后一项的「上移 / 下移」不出现：点了会什么都不做，
    // 一个没反应的菜单项比没有更糟。
    final bool canUp = index > 0;
    final bool canDown = index < total - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(favorite.displayName, style: context.type.bodyStrong),
          ),
          if (canUp)
            BusListTile(
              title: '置顶',
              leading: const Icon(Icons.vertical_align_top),
              onTap: () => onPick(FavoriteAction.moveToTop),
            ),
          if (canUp)
            BusListTile(
              title: '上移',
              leading: const Icon(Icons.arrow_upward),
              onTap: () => onPick(FavoriteAction.moveUp),
            ),
          if (canDown)
            BusListTile(
              title: '下移',
              leading: const Icon(Icons.arrow_downward),
              onTap: () => onPick(FavoriteAction.moveDown),
            ),
          if (canCompare)
            BusListTile(
              title: '加入对比',
              leading: const Icon(Icons.compare_arrows),
              onTap: () => onPick(FavoriteAction.addToCompare),
            ),
          BusListTile(
            title: '取消收藏',
            leading: const Icon(Icons.star_border),
            onTap: () => onPick(FavoriteAction.remove),
          ),
        ],
      ),
    );
  }
}

/// 一次性提示条：「前 2 条显示在首屏 · 长按拖动调整顺序」。
class FavoriteSortHint extends StatelessWidget {
  const FavoriteSortHint({required this.onDismiss, required this.onLearnDrag});

  final VoidCallback onDismiss;
  final VoidCallback onLearnDrag;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.xs, AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Icon(Icons.drag_indicator, size: 16, color: context.colors.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text('前 2 条显示在首屏 · 长按拖动调整顺序', style: context.type.caption)),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 18),
            tooltip: '不再显示',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class FavoriteTile extends StatelessWidget {
  const FavoriteTile({
    required this.favorite,
    required this.state,
    required this.termini,
    this.onTap,
  });

  final Favorite favorite;
  final FavoriteEtaState state;
  final TerminusIndex? termini;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final FavoriteCardContent content = favoriteCardContent(favorite, termini: termini);
    final FavoriteEtaLines eta = etaLines(state, favorite: favorite);
    // 读屏按「看得见的顺序」念：线路 → 起终点 → 候车站 → 下一班。
    // 空项直接不拼，不然会遇到「248路，，6 分钟」这种双逗号。
    final String semantic = <String>[
      favorite.displayName,
      if (content.endpoints case final String endpoints) endpoints,
      if (content.station case final String station) station,
      ...eta.readAloud,
    ].join('，');
    return BusCard(
      variant: Variant.text,
      // 这层自己是可点按钮，`BusCard` 的默认标签是「卡片」——读屏念出来
      // 等于没说。这里把这一行真正的内容给它，双击前的最后一句就是它。
      semanticLabel: semantic,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      onTap: onTap,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (favorite.key.kind != FavoriteKind.stop) ...<Widget>[
            RouteBadge(routeName: favorite.displayName, compact: true),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 第一行是「起点 → 终点」而不是线路名：线路名已经在左边的
                // 徽标里了，同一句话写两遍是浪费首屏最贵的那一行（§4.1）。
                Text(
                  content.endpoints ?? content.title,
                  style: context.type.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (content.station case final String station) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    station,
                    style: context.type.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (eta.primary case final String primary) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(primary, style: context.type.bodyStrong, maxLines: 1),
                ],
                if (eta.secondary case final String secondary) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(secondary, style: context.type.caption, maxLines: 1),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 卡片的 ETA 两行。
  ///
  /// `primary` 是「3 站 · 6 分钟」，`secondary` 是「再下一班 约 14 分钟」。
  /// 两行都是 `null` 时这一块整块不出现（而不是留一行空白）。
  static FavoriteEtaLines etaLines(FavoriteEtaState state, {required Favorite favorite}) {
    return switch (state) {
      // 不知道问哪一站：给动作提示，不给分钟数。
      FavoriteEtaNotLinked() => FavoriteEtaLines.hint(favoriteNotLinkedHint(favorite)),
      FavoriteEtaUnknown() => const FavoriteEtaLines(primary: '正在查询…'),
      FavoriteEtaFailed() => const FavoriteEtaLines(primary: '取不到实时数据'),
      FavoriteEtaKnown() => _knownLines(state.eta),
    };
  }

  /// 有预测时组装两行。
  ///
  /// 第一行带站数（`docs/UI-DESIGN.md` §4.1：下一班显示「站数 · 分钟数」），
  /// 第二行**只**给分钟数 —— 第二班车离得远，站数对决策没有增量信息，
  /// 而一行里塞两组站数会读成「这班车 3 站、那班车 7 站」，容易误读。
  static FavoriteEtaLines _knownLines(StopEta? eta) {
    if (eta == null) {
      // 该站不属于这个方向（`docs/ETA.md` §5.2 的 null 语义）。它仍是用户
      // 亲手收藏的一条记录，从列表里消失比说清楚更糟。
      return const FavoriteEtaLines(primary: '该站不在这个方向上');
    }
    if (!eta.hasPrediction) {
      // `emptyLabel` 已按三态给出「首班未发车」/「暂无预测」，刻意不把
      // `notDeparted` 说成「暂无实时数据」（R2）。
      return FavoriteEtaLines(primary: eta.emptyLabel);
    }
    final ArrivalEstimate first = eta.estimates.first;
    final EtaUnitDisplay unit = formatEtaUnit(first);
    final String primary = <String>[
      if (unit.stopsText case final String stops) stops,
      if (unit.rangeText case final String range) '${unit.headline}（$range）' else unit.headline,
    ].join(' · ');

    final String? secondary = eta.estimates.length > 1
        ? '再下一班 ${presentationOf(eta.estimates[1]).headline}'
        : null;
    return FavoriteEtaLines(
      primary: primary,
      secondary: secondary,
      readAloud: <String>[unit.semanticLabel, if (secondary != null) secondary],
    );
  }
}

/// 收藏卡的两行 ETA 文案。
class FavoriteEtaLines {
  const FavoriteEtaLines({this.primary, this.secondary, this.readAloud = const <String>[]});

  /// 只有一行、且这一行是个提示（未关联候车站等）时的便捷构造。
  const FavoriteEtaLines.hint(String hint) : this(primary: hint);

  final String? primary;
  final String? secondary;

  /// 读屏用的完整句子。空时由调用方用 `primary` 兜底即可 —— 这里只放
  /// 比可见文案更完整的那部分（如「车辆贵A1234，距本站 3 站」）。
  final List<String> readAloud;
}

/// 没有接定位时的说明块。
///
/// 保留一个显式分支而不是把 `_NearbyTab` 删掉：`MapPage` 与部分测试宿主
/// 不传 `nearby`，那一支必须如实说「没接入」，不能渲染一个永久转圈的列表。
class _NearbyUnavailable extends StatelessWidget {
  const _NearbyUnavailable({this.onOpenSearch});

  final VoidCallback? onOpenSearch;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        const Expanded(
          child: BusEmpty(
            title: '附近站点暂不可用',
            description: '这个版本还没有接入定位，没法按距离推荐站点。可以按站名搜索。',
            icon: Icon(Icons.near_me_outlined),
          ),
        ),
        if (onOpenSearch case final VoidCallback open)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: BusButton(
              label: '搜索站点',
              variant: Variant.outlined,
              size: Size.small,
              onPressed: open,
            ),
          ),
      ],
    );
  }
}

class CompareTab extends StatelessWidget {
  const CompareTab({
    required this.controller,
    required this.termini,
    required this.catalog,
    this.onOpen,
    this.onAdd,
    this.onOpenSharedStop,
    this.onOpenMap,
    this.transfers,
    this.shrinkWrap = false,
    this.scrollable = true,
  });

  final CompareController? controller;
  final TerminusIndex? termini;

  /// 全目录的站名/经停查表（`StopTransferIndex.fromDirections(catalog)`）。
  ///
  /// 共站行的「N 条线路经停」说的是**这个站总共**有几条线停靠，不是只数
  /// 对比里那几条 —— 对比 2 条线时共站行全都写「2 条线路经停」是 bug
  /// （用户 2026-12-18 投诉）。`null` = 宿主没建表，退化成只数对比线路。
  final StopTransferIndex? transfers;

  /// 目录线路方向。空表 = 不知道站序，此时不显示共站结论。
  final List<RouteDirection> catalog;

  final ValueChanged<CompareRoute>? onOpen;
  final VoidCallback? onAdd;
  final ValueChanged<List<String>>? onOpenSharedStop;

  /// 「在地图上对比」。
  ///
  /// 用户 2026-12-15 第 ③ 条：「我要求的地图对比呢？？？」。地图页原先只能
  /// 从站点详情页勾选后的浮层进入，而对比表的主场是这里 —— 用户在这里看着
  /// 三条线，最想做的下一件事就是把它们叠到一张地图上看重叠。`null` 表示
  /// 宿主没接这一跳（测试/壳），此时整行不画。
  final VoidCallback? onOpenMap;

  /// 由外层滚动容器（首页信息流）驱动时置 `true` + [scrollable] `false`：
  /// 两层纵向滚动会抢手势，也会撞「垂直 viewport 给了无限高度」的断言。
  final bool shrinkWrap;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final CompareController? compare = controller;
    if (compare == null) {
      return const BusEmpty(
        title: '对比功能尚未接入',
        description: '当前构建没有注入对比存储。',
        icon: Icon(Icons.compare_arrows),
      );
    }
    return AnimatedBuilder(
      animation: compare,
      builder: (BuildContext context, _) {
        final List<CompareRoute> routes = compare.routes;
        if (routes.isEmpty) {
          return const BusEmpty(
            title: '还没有对比线路',
            description: '在线路详情里把线路加入对比，这里最多放 5 条。',
            icon: Icon(Icons.compare_arrows),
          );
        }
        // 共站只算**可见**的那几条：隐藏的线路不在图上，把它算进去会多出
        // 一批点不开的站（见 `computeCompareOverlap` 的注释）。
        final CompareOverlap overlap = catalog.isEmpty
            ? CompareOverlap.none
            : computeCompareOverlap(resolveComparedDirections(catalog, routes));
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          shrinkWrap: shrinkWrap,
          physics: scrollable ? null : const NeverScrollableScrollPhysics(),
          children: <Widget>[
            _CompareSummary(
              count: routes.length,
              // 目录为空时这两个数字说不出来，就不说（R2）：隐藏它们，
              // 而不是显示「共站 0」。
              overlap: catalog.isEmpty ? null : overlap,
            ),
            for (final CompareRoute route in routes)
              _CompareRow(
                route: route,
                termini: termini,
                onTap: onOpen == null ? null : () => onOpen?.call(route),
                onToggleVisible: () => compare.toggleVisible(route.key),
                onRemove: () => _remove(context, compare, route),
              ),
            if (overlap.sharedStops.isNotEmpty)
              _SharedStopsCard(
                stops: overlap.sharedStops,
                transfers: transfers,
                onOpen: onOpenSharedStop,
              ),
            const SizedBox(height: AppSpacing.sm),
            if (onOpenMap case final VoidCallback openMap) ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: BusButton(
                  // 写「在地图上对比」而不是「地图」：这一页的动作是「把这些
                  // 线叠起来看」，与线路详情的「地图」（看这一条的线路图）
                  // 不是同一件事，同名会让人以为点错了。
                  label: '在地图上对比',
                  leading: const Icon(Icons.map_outlined, size: 18),
                  variant: Variant.outlined,
                  size: Size.small,
                  onPressed: openMap,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                if (onAdd case final VoidCallback add)
                  BusButton(
                    label: '添加线路',
                    variant: Variant.outlined,
                    size: Size.small,
                    onPressed: compare.isFull ? null : add,
                  ),
                BusButton(
                  label: '清空对比',
                  variant: Variant.text,
                  size: Size.small,
                  onPressed: compare.clear,
                ),
              ],
            ),
            // 满了要说话：按钮只是变灰，用户不知道为什么（§4.1）。
            if (compare.isFull)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Text('最多同时对比 $maxCompareRoutes 条线路', style: context.type.caption),
              ),
          ],
        );
      },
    );
  }

  /// ✕ 移除并弹撤销 Toast（§4.1：只隐藏的是 👁，✕ 才移除）。
  ///
  /// 撤销走 `CompareController.restore` 而不是再 `add` 一次：`add` 会把
  /// 槽位算成 `length`，撤回的线路会跳到末尾，用户会以为撤销没生效。
  static Future<void> _remove(
    BuildContext context,
    CompareController compare,
    CompareRoute route,
  ) async {
    // 最后一条移除后，整个对比段会卸载。提前取首页的提示宿主，而非保留行的 context。
    final messenger = ScaffoldMessenger.of(context);
    final index = compare.routes.indexOf(route);
    final removed = await compare.remove(route.key);
    if (!messenger.mounted) return;
    if (!removed) {
      BusToast.showThrough(messenger, '移除失败，请重试');
      return;
    }
    BusToast.showThrough(
      messenger,
      '已移除 ${route.routeId}',
      actionLabel: '撤销',
      onAction: () async {
        final result = await compare.restore(route, index);
        if (!messenger.mounted) return;
        if (result == CompareAddResult.full) {
          BusToast.showThrough(messenger, '对比已满，无法撤销');
        } else if (result == CompareAddResult.failed) {
          BusToast.showThrough(messenger, '撤销失败，请重新添加');
        }
      },
    );
  }
}

/// 对比表的计数行：`对比 3/5   共站 4 · 共线段 2`。
class _CompareSummary extends StatelessWidget {
  const _CompareSummary({required this.count, required this.overlap});

  final int count;

  /// `null` = 目录里没有站序，共站算不出来 —— 这一半整段不显示。
  final CompareOverlap? overlap;

  @override
  Widget build(BuildContext context) {
    final CompareOverlap? shared = overlap;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          Text('对比 $count/$maxCompareRoutes', style: context.type.label),
          if (shared != null) ...<Widget>[
            const Spacer(),
            Text(
              '共站 ${shared.sharedStops.length} · 共线段 ${shared.sharedSegmentCount}',
              style: context.type.caption,
            ),
          ],
        ],
      ),
    );
  }
}

/// 收起时不构造共站行，也无需遍历全目录统计各站经停线路。
class _SharedStopsCard extends StatefulWidget {
  const _SharedStopsCard({required this.stops, required this.transfers, required this.onOpen});

  final List<SharedStop> stops;
  final StopTransferIndex? transfers;
  final ValueChanged<List<String>>? onOpen;

  @override
  State<_SharedStopsCard> createState() => _SharedStopsCardState();
}

class _SharedStopsCardState extends State<_SharedStopsCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final label = _expanded ? '收起共站' : '展开共站';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surfaceMuted,
        borderRadius: AppRadiiShape.allMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BusPressable(
            semanticLabel: '$label，${widget.stops.length} 站',
            excludeSemantics: true,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(label, style: context.type.label.copyWith(color: context.colors.ink)),
          ),
          if (_expanded)
            for (final shared in widget.stops)
              _SharedStopRow(
                shared: shared,
                transfers: widget.transfers,
                onTap: widget.onOpen == null
                    ? null
                    : () {
                        // 与计数一样逐次取并集：只查首站会漏掉靠近另一站牌的线路。
                        final ids = <String>{
                          for (final occurrence in shared.occurrences) ...[
                            occurrence.stop.id,
                            ...?widget.transfers?.coLocatedStopIds(occurrence.stop),
                          ],
                        };
                        widget.onOpen?.call(ids.toList());
                      },
              ),
        ],
      ),
    );
  }
}

/// 共站一行：`◉ 喷水池   3 条线路经停   ›`。
class _SharedStopRow extends StatelessWidget {
  const _SharedStopRow({required this.shared, this.transfers, this.onTap});

  final SharedStop shared;

  /// 全目录查表；`null` 时退化成只数对比里的线路。
  final StopTransferIndex? transfers;
  final VoidCallback? onTap;

  /// 这一站**全目录**经停的线路名集合。
  ///
  /// 以前这里写的是 `shared.routeKeys.length` —— 那只是对比里那几条线，
  /// 对比 2 条线时每个共站都写「2 条线路经停」，这是错的（用户 2026-12-18
  /// 投诉）。共站行说的是「这个站有哪几条线停靠」，要数整个目录：对共站
  /// 的每个站点记录查 `routesAt`（规范化站名相同且 ≤ 50 m 的不同线路），
  /// 再把对比线路本身并进去兜底（`routesAt` 返回 null 时至少还数得出
  /// 对比那几条）。同一站有两个站台记录、或两条线的站写的是不同写法
  /// （`头桥②`/`头桥`），都靠集合去重只算一次。
  int _servedCount() {
    final Set<String> names = <String>{};
    for (final String key in shared.routeKeys) {
      names.add(key.split('/').first);
    }
    if (transfers case final StopTransferIndex index) {
      for (final StopOccurrence occurrence in shared.occurrences) {
        for (final String routeName in index.routesAt(occurrence.stop) ?? const <String>[]) {
          names.add(routeName);
        }
      }
    }
    return names.length;
  }

  @override
  Widget build(BuildContext context) {
    // 展示用**原始站名**，不是 `normalizedName`：`头桥②` 与 `头桥` 规范化后
    // 同名，显示规范化名会让用户以为坐错站（`shared_stop.dart` 的注释）。
    final String name = shared.occurrences.first.stop.name;
    final int count = _servedCount();
    return BusListTile(
      dense: true,
      leading: Icon(Icons.trip_origin, size: AppSizes.iconSmall, color: context.colors.textMuted),
      title: name,
      subtitle: '$count 条线路经停',
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right, size: AppSizes.iconSmall, color: context.colors.textMuted),
      onTap: onTap,
    );
  }
}

class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.route,
    required this.termini,
    required this.onToggleVisible,
    required this.onRemove,
    this.onTap,
  });

  final CompareRoute route;
  final TerminusIndex? termini;
  final VoidCallback onToggleVisible;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  /// 对比行只说终点站。查不到就说方向未知（`favoriteSubtitle` 的同一套口径）。
  String get _label {
    final String? toward = termini?.terminusOf(route.routeId, route.direction);
    return directionTowardLabel(toward);
  }

  @override
  Widget build(BuildContext context) {
    return BusCard(
      variant: Variant.text,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      onTap: onTap,
      body: Row(
        children: <Widget>[
          RouteBadge(routeName: route.routeId, compact: true),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              _label,
              style: route.visible ? context.type.body : context.type.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: route.visible ? '隐藏这条线路' : '显示这条线路',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            onPressed: onToggleVisible,
            icon: Icon(route.visible ? Icons.visibility : Icons.visibility_off),
          ),
          IconButton(
            tooltip: '从对比中移除',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            onPressed: onRemove,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// 吸附档：mini 96dp / peek 42% / full 90%（`docs/UI-DESIGN.md` §4.1）。
///
/// 父级给出可用高度，这里只负责在三个档位之间移动；拖动只挂在顶部的
/// 把手上，面板内容区的纵向手势仍然属于列表本身 —— 否则「滚动收藏列表」
/// 会变成「拖动面板」，两个动作抢同一个手势。
class HomeDock extends StatefulWidget {
  const HomeDock({
    required this.child,
    required this.maxHeight,
    this.width = 300,
    this.initialFraction = peekFraction,
    super.key,
  });

  /// mini 档的绝对高度（dp）。
  static const double miniHeight = 96;

  /// peek 档占可用高度的比例。
  static const double peekFraction = 0.42;

  /// full 档占可用高度的比例。
  static const double fullFraction = 0.90;

  final Widget child;
  final double maxHeight;
  final double width;
  final double initialFraction;

  @override
  State<HomeDock> createState() => _HomeDockState();
}

class _HomeDockState extends State<HomeDock> {
  late double _fraction = widget.initialFraction;

  double _heightFor(double fraction) =>
      (widget.maxHeight * fraction).clamp(HomeDock.miniHeight, widget.maxHeight);

  void _nudge(double direction) {
    final List<double> stops = <double>[
      HomeDock.miniHeight / widget.maxHeight,
      HomeDock.peekFraction,
      HomeDock.fullFraction,
    ]..sort();
    int index = 0;
    for (int i = 0; i < stops.length; i += 1) {
      if ((stops[i] - _fraction).abs() < (stops[index] - _fraction).abs()) {
        index = i;
      }
    }
    final int next = (index + (direction > 0 ? 1 : -1)).clamp(0, stops.length - 1);
    setState(() => _fraction = stops[next]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: _heightFor(_fraction),
          width: widget.width,
          child: Column(
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragEnd: (DragEndDetails details) {
                  final double velocity = details.primaryVelocity ?? 0;
                  if (velocity.abs() < 40) {
                    return;
                  }
                  _nudge(-velocity);
                },
                child: SizedBox(
                  height: 16,
                  width: double.infinity,
                  child: Center(
                    child: SizedBox(
                      width: 28,
                      height: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.colors.borderStrong,
                          borderRadius: const BorderRadius.all(Radius.circular(2)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: widget.child),
            ],
          ),
        ),
      ],
    );
  }
}
