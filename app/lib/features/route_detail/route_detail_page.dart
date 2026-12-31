// 线路详情页（`docs/UI-DESIGN.md` §4.2）。
//
// 这一页只做「把状态画出来」：站序、车辆落位、①/② 序号都在
// `RailModel` 里算好，ETA 文案在 `formatEtaUnit` 里生成，本文件不自己
// 拼分钟数、不自己算站数 —— 否则首页与详情页迟早出现两套阈值
// （`docs/ERRORS.md` §2.3「同一语义只有一套说法」）。
//
// 依赖方向：只 import `domain/`、`design_system/` 与 `features/shared/`，
// 不 import `data/`（R3）。ETA 用例与车辆拉取函数都由路由层注入。

import 'dart:async';

import 'package:flutter/material.dart';

// `design_system` 的 `Size` 是**按钮尺寸枚举**（`Size.small`），与 `dart:ui`
// 的几何 `Size` 同名。这里把枚举改名为 `BusSize` 使用，既保住
// `PreferredSizeWidget.preferredSize` 的几何 `Size`，又不必给整个
// design_system 加前缀。
import '../../design_system/design_system.dart' hide Size;
import '../../design_system/design_system.dart' as ds show Size;
import '../../domain/entities/arrival_estimate.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/metro_link.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../../domain/entities/stop_eta.dart';
import '../../domain/usecases/get_eta_for_stops.dart';
import '../../core/error/failure.dart';
import '../shared/eta/eta_formatter.dart';
import '../../core/time/clock.dart';
import '../../domain/policies/service_window.dart';
import '../../domain/policies/stop_transfers.dart' show SameStationRoute;
import '../shared/eta/eta_pair_card.dart';
import '../shared/failure/failure_presenter.dart';
import '../shared/failure/failure_view.dart';
import '../shared/freshness/freshness_pill.dart';
import '../shared/map/layers/vehicle_layer.dart' show VehicleFetcher;
import '../shared/project_actions.dart';
import '../shared/refresh/refresh_visibility.dart';
import '../shared/route/direction_label.dart';
import '../shared/route/direction_switch.dart';
import '../shared/route/fare_label.dart';
import '../shared/route/rail_model.dart';
import '../shared/route/rail_orientation.dart';
import '../shared/route/route_rail.dart';
import 'route_detail_controller.dart';
import 'route_direction_title.dart';

/// 线路详情页。
///
/// [otherDirection] 是同一线路的另一方向（没有时为 `null`，换向按钮置灰）。
/// 换向前后是两个不同的页面实例：站序语义随方向变化，原地复用控制器会把
/// 上行第 12 站的 ETA 显示成下行第 12 站（`docs/ETA.md` §5.1）。
class RouteDetailPage extends StatefulWidget {
  const RouteDetailPage({
    required this.direction,
    required this.getEtaForStops,
    required this.vehicleFetcher,
    this.initialStationIndex,
    this.metroLinks = const <int, List<MetroLink>>{},
    this.clock = const SystemClock(),
    this.otherDirection,
    this.railOrientation,
    this.onSwitchDirection,
    this.onOpenMap,
    this.onOpenInsights,
    this.onOpenFeedback,
    this.onAddToCompare,
    this.isInCompare,
    this.onToggleFavorite,
    this.isFavorite,
    this.compareCount,
    this.onOpenCompare,
    this.refreshListenable,
    this.sameStationResolver,
    this.onOpenSameStationRoute,
    this.onOpenStop,
    this.notice,
    this.announcements,
    super.key,
  });

  /// 本页的线路方向。
  final RouteDirection direction;

  /// ETA 用例（组合根注入）。
  final GetEtaForStops getEtaForStops;

  /// 本方向的车辆拉取函数（组合根注入，内部共享同一个限流器）。
  final VehicleFetcher vehicleFetcher;

  /// 轨线朝向偏好（D6）。`null` = 这个宿主不持久化朝向，页面按默认横向画，
  /// ⋯ 菜单里的切换仍生效但只在本次会话内有效。
  final RailOrientationController? railOrientation;

  /// 进入时的候车站（0 基）。`null` 表示还没选。
  final int? initialStationIndex;

  /// 本方向各地铁接驳，按 1 基站序分组（组合根从 `metro_links` 表读出）。
  /// 空表 = 这一版包没有接驳数据或该方向不接地铁，轨线不画换乘标志（R2）。
  final Map<int, List<MetroLink>> metroLinks;

  /// 同一线路的另一方向。
  final RouteDirection? otherDirection;

  /// 点「换向」。参数是目标方向。
  final void Function(Direction direction, int? stationIndex)? onSwitchDirection;

  /// 点「地图」。参数是**当前**候车站（0 基，`null` = 还没选）。
  ///
  /// 必须是回调而不是无参 `VoidCallback`：组合根在首次构建时就把当时的
  /// 时钟。用「现在」判断是否还在运营时段（`noPrediction` 的说明文字随
  /// 收车而变，`docs/ETA.md` §5.3），测试要能把时间钉死。
  final Clock clock;

  /// 站序闭包进去了，用户换过候车站后点地图，地图页拿到的还是旧站序
  /// （真机 2026-12-13 复现：换成第 41 站，地图页仍按原来的站定位）。
  final void Function(int? stationIndex)? onOpenMap;

  /// 点「分析」。参数同 [onOpenMap]。
  final void Function(int? stationIndex)? onOpenInsights;

  /// 只在二次确认后执行。未指定时用系统浏览器打开项目仓库。
  final VoidCallback? onOpenFeedback;

  /// 点「对比」：把当前线路方向加入对比表（用户 2026-12-14 第 6 条）。
  ///
  /// `null` 时按钮置灰但可见。
  final VoidCallback? onAddToCompare;

  /// 当前这条线路方向是否已经在对比表里。
  ///
  /// 已在表里时按钮文案改「已在对比」并置灰：再点一次只会得到「已经在对比里了」，
  /// 那不叫反馈，叫噪音。
  final bool Function()? isInCompare;

  /// 点右上角收藏星标：收藏 / 取消收藏这条线路方向。
  ///
  /// 用户 2026-12-15 第 1 条「收藏功能你没做」：此前收藏的唯一入口在地图页，
  /// 而线路页 —— 用户真正在看一条车的那一页 —— 没有星标，首屏收藏段的空态
  /// 却写着「在线路页点 ☆」，等于指着一个不存在的按钮。
  ///
  /// `null` 时星标不渲染（宿主没有收藏能力时不摆一个点不动的图标）。
  final VoidCallback? onToggleFavorite;

  /// 这条线路方向是否已收藏（决定星标实心/空心与语义标签）。
  ///
  /// **必须是回调而不是布尔快照**：收藏状态由组合根持有的控制器维护，页面
  /// 重建时 `widget` 上的布尔值不会跟着变（`setState` 只重建 State，不会
  /// 重新构造 widget）。传快照的话点了星标、库里已经写进去了，图标却还是
  /// 空心 —— 用户会以为点了没反应（2026-12-16 真机实测）。
  final bool Function()? isFavorite;

  /// 对比表里**已可见**的条数。0 时不显示「去看对比」入口。
  ///
  /// 用户 2026-12-15 第 2 条「对比按钮点了没反应，要做好用户指引」：原来只弹
  /// 一句 Toast，用户不知道下一步该去哪。详情页常驻显示条数，并在加过之后给
  /// 一个能直接过去的入口。
  /// 同 [isFavorite]：现读而不是快照。
  final int Function()? compareCount;

  /// 点「看对比（N 条）」。`null` 时该入口不渲染。
  final VoidCallback? onOpenCompare;

  /// 外部状态变化（收藏表、对比表）时让本页重建。
  ///
  /// 重新读取星标、可见对比条数和成员状态，让写入与失败回滚都反映到按钮。
  /// `null` 时页面只在父级重建时刷新（测试里的默认路径）。
  final Listenable? refreshListenable;

  /// 按当前候车站解析同站其它线路（组合根注入，`null` = 无换乘索引）。
  final SameStationRoutesResolver? sameStationResolver;

  /// 点「同站其它线路」里的一条：进那条线的详情页并选中这一站。
  /// `stationIndex` 为 `-1` 时调用方不得发起跳转（那是对不上的站表）。
  final void Function(RouteDirection direction, int stationIndex)? onOpenSameStationRoute;

  /// 点站点行时是否顺便进入站点详情（长按走这个入口）。
  final ValueChanged<String>? onOpenStop;

  /// 页首提示。用于两件**不能沉默**的事：URL 要的方向包里没有（已退回另一侧）、
  /// `view=map` 还没接上。不传就不显示 —— 正常路径下不该有横幅。
  final String? notice;
  final Widget? announcements;

  @override
  State<RouteDetailPage> createState() => _RouteDetailPageState();
}

class _RouteDetailPageState extends State<RouteDetailPage> with RefreshVisibility<RouteDetailPage> {
  late RouteDetailController _controller;

  /// 本次控制器是为哪个方向建的。
  ///
  /// `_controller` 不能是 `late final`：换向只是改 URL 的 `dir`，go_router
  /// 复用同一个 State（同一个 key、同一棵子树），`initState` 不会再跑。
  /// 于是页头读 `widget.direction` 变了、站表读 `_controller.direction` 没变
  /// —— 真机现场就是「页头写着新添大道南段 → 洛平公交枢纽、首班 06:30，
  /// 下面还是洛平公交枢纽开头的 44 站」（2026-12-11 缺陷）。
  RouteDirection? _builtFor;

  @override
  void initState() {
    super.initState();
    _buildController();
    widget.refreshListenable?.addListener(_onExternalChange);
    // 进入页面就请求一次，然后按 15s 周期轮询（§3.1）。
    _controller.start();
  }

  void _onExternalChange() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant RouteDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.refreshListenable, widget.refreshListenable)) {
      oldWidget.refreshListenable?.removeListener(_onExternalChange);
      widget.refreshListenable?.addListener(_onExternalChange);
    }
    // 方向真变了才重建：同一个方向的父级重建（主题、字号、媒体查询）不该
    // 把轮询和候车站选择清掉。
    if (identical(widget.direction, _builtFor) ||
        (widget.direction.direction == _builtFor?.direction &&
            identical(widget.direction.route.id, _builtFor?.route.id))) {
      return;
    }
    _controller.dispose();
    _buildController();
    _controller.start();
  }

  void _buildController() {
    _builtFor = widget.direction;
    _controller = RouteDetailController(
      direction: widget.direction,
      visibility: refreshVisibility,
      getEtaForStops: widget.getEtaForStops,
      fetchVehicles: widget.vehicleFetcher,
      initialStationIndex: widget.initialStationIndex,
      metroLinks: widget.metroLinks,
      sameStationResolver: widget.sameStationResolver,
      clock: widget.clock,
    );
  }

  /// 打开地图 / 分析时带上**当前**候车站。
  ///
  /// 组合根拿到的是「此刻的站序」，不再是首次构建时闭进去的那个：
  /// 换站之后点地图，地图页与详情页指的是同一站。
  void _openMap() => widget.onOpenMap?.call(_controller.boardingIndex);

  void _openInsights() => widget.onOpenInsights?.call(_controller.boardingIndex);

  @override
  void dispose() {
    widget.refreshListenable?.removeListener(_onExternalChange);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    // 现读（不是快照）：收藏与对比都由组合根的控制器维护，本页 setState 不会
    // 重新构造 widget，读 `widget.compareCount` 那种布尔/整数快照只会拿到旧值。
    final int compareCount = widget.compareCount?.call() ?? 0;
    final bool isInCompare = widget.isInCompare?.call() ?? false;
    // D6 的朝向决策：读屏开启或系统字号 ≥ 1.3× 时强制纵向，其余按用户选择
    // （没选过就横向）。判断全在 `rail_orientation.dart` 的纯函数里，这里只喂事实。
    final bool screenReaderOn = MediaQuery.accessibleNavigationOf(context);
    final double textScale = MediaQuery.textScalerOf(context).scale(1);
    final RailOrientation orientation = resolveRailOrientation(
      textScale: textScale,
      screenReaderOn: screenReaderOn,
      userChoice: widget.railOrientation?.userChoice,
    );
    final bool horizontalAllowed = railHorizontalAllowed(
      textScale: textScale,
      screenReaderOn: screenReaderOn,
    );
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: _AppBar(
        direction: widget.direction,
        onSwitchDirection: _switchDirection,
        onOpenMap: _openMap,
        onRefresh: _controller.refreshNow,
        railOrientation: orientation,
        horizontalAllowed: horizontalAllowed,
        forcedReason: railForcedVerticalReason(
          textScale: textScale,
          screenReaderOn: screenReaderOn,
        ),
        onSelectOrientation: _selectRailOrientation,
        onToggleFavorite: widget.onToggleFavorite,
        isFavorite: widget.isFavorite?.call() ?? false,
      ),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? _) {
          return Column(
            children: <Widget>[
              if (widget.announcements case final entry?) entry,
              if (widget.notice case final String notice)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageHorizontal,
                    AppSpacing.sm,
                    AppSpacing.pageHorizontal,
                    0,
                  ),
                  child: BusBanner(message: notice, tone: Tone.warn),
                ),
              _InfoBar(direction: widget.direction, onOpenInsights: _openInsights),
              // 对比指引（用户 2026-12-15 第 2 条）：加过之后常驻一条可点的
              // 「对比 N 条 · 查看对比 ›」，而不是只弹一句 Toast 就没了下文。
              // 0 条时不摆 —— 没有对比可看时这一行只会占地方。
              if (compareCount > 0)
                if (widget.onOpenCompare case final VoidCallback go)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.sm,
                      AppSpacing.pageHorizontal,
                      0,
                    ),
                    child: BusPressable(
                      onTap: go,
                      semanticLabel: '对比 $compareCount 条，点按查看对比',
                      borderRadius: AppRadiiShape.allSm,
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.compare_arrows, size: 18, color: context.colors.ink),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              '对比 $compareCount 条',
                              style: context.type.caption.copyWith(
                                color: context.colors.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            '查看对比',
                            style: context.type.caption.copyWith(color: context.colors.ink),
                          ),
                          Icon(Icons.chevron_right, size: 16, color: context.colors.ink),
                        ],
                      ),
                    ),
                  ),
              _BoardingRow(controller: _controller, onPickStation: _controller.selectStation),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _controller.refreshNow,
                  semanticsLabel: '刷新到站时间',
                  color: colors.ink,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    // 横向轨线自己横向滚动，页面不能再给左右 padding：给了会让
                    // 轨线左右各缩进 16dp，且滚动区的右边界与页面不一致。
                    padding: EdgeInsets.fromLTRB(
                      orientation == RailOrientation.horizontal ? 0 : AppSpacing.pageHorizontal,
                      0,
                      orientation == RailOrientation.horizontal ? 0 : AppSpacing.pageHorizontal,
                      AppSpacing.xl,
                    ),
                    children: <Widget>[
                      _EtaSection(controller: _controller),
                      const SizedBox(height: AppSpacing.md),
                      RouteRail(
                        // 换向后即使站序数字相同，也不能沿用上一方向的滚动位置。
                        key: ValueKey(widget.direction.key),
                        model: _controller.railModel,
                        orientation: orientation,
                        onStopTap: _controller.selectStation,
                        onStopLongPress: _openStopByIndex,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // 横向轨线时 ListView 的左右 padding 被清零（轨线要贴边
                      // 横向滚动），这一块不是轨线，必须自己补回页面内边距，
                      // 否则站名会贴着屏幕左边缘（2026-12-10 真机发现）。
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: orientation == RailOrientation.horizontal
                              ? AppSpacing.pageHorizontal
                              : 0,
                        ),
                        child: _SameStationRoutes(
                          controller: _controller,
                          onOpenRoute: widget.onOpenSameStationRoute,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.sm,
          AppSpacing.pageHorizontal,
          AppSpacing.md,
        ),
        child: _Actions(
          hasOtherDirection: widget.otherDirection != null,
          onSwitchDirection: _switchDirection,
          onOpenMap: _openMap,
          onOpenFeedback: _confirmFeedback,
          onAddToCompare: isInCompare ? null : widget.onAddToCompare,
          compareLabel: isInCompare ? '已在对比' : '对比',
        ),
      ),
    );
  }

  // 底部栏为换向、地图、对比、反馈；分析统一走首末班右侧的「线路详情 ›」。
  // 换轨线朝向、刷新到站时间这些低频动作仍在标题栏 ⋯ 菜单里（`_AppBar`），
  // 不另做一份底部面板 —— 两处入口各抄一份菜单，迟早会分叉
  // （`docs/ERRORS.md` §2.3「同一语义只有一套说法」）。

  /// ⋯ 菜单里切换轨线朝向（D6）。
  ///
  /// 强制纵向时**不写库**：那不是用户的选择，写进去会在用户关掉读屏后留下
  /// 一个他没做过的决定。菜单里也已经把横向置灰并说明原因。
  Future<void> _selectRailOrientation(RailOrientation next) async {
    final RailOrientationController? controller = widget.railOrientation;
    if (controller == null) return;
    final bool allowed = railHorizontalAllowed(
      textScale: MediaQuery.textScalerOf(context).scale(1),
      screenReaderOn: MediaQuery.accessibleNavigationOf(context),
    );
    if (next == RailOrientation.horizontal && !allowed) return;
    await controller.select(next);
  }

  /// 换向。**不直接把当前站序带过去**（`docs/UI-DESIGN.md` §4.2）：站序在
  /// 上下行之间没有等价关系，先按站点身份在反方向里找对侧站。证据充分才带
  /// `seq`；同名多候选 / 缺坐标 / 太远时列出来让用户点；找不到就只换方向，
  /// 候车站留空由用户重新选。
  Future<void> _switchDirection(Direction? target) async {
    final RouteDirection? other = widget.otherDirection;
    final Direction? direction = target ?? other?.direction;
    if (direction == null) return;
    final void Function(Direction, int?)? open = widget.onSwitchDirection;

    if (other == null || other.direction != direction) {
      // 不知道反方向的站表（例如从菜单选了一个既非本方向也非 other 的方向），
      // 就只换方向，不猜站。
      open?.call(direction, null);
      return;
    }

    final DirectionSwitchDecision decision = switchStationTo(
      from: widget.direction,
      stationIndex: _controller.boardingIndex,
      to: other,
    );
    switch (decision) {
      case SwitchDirect(:final int stationIndex, :final bool usedNearestFallback):
        if (usedNearestFallback && mounted) {
          BusToast.show(context, '已选最近站');
        }
        open?.call(direction, stationIndex);
      case SwitchNeedsChoice(
        :final SwitchChoiceReason reason,
        :final List<SwitchCandidate> candidates,
      ):
        await _pickSwitchCandidate(reason: reason, candidates: candidates, direction: direction);
      case SwitchWithoutStation():
        open?.call(direction, null);
    }
  }

  Future<void> _confirmFeedback() async {
    final bool? confirmed = await BusSheet.show<bool>(
      context,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.sm,
          AppSpacing.xl,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('前往 GitHub 反馈？', style: ctx.type.title),
            const SizedBox(height: AppSpacing.md),
            Text('将在浏览器中打开项目仓库', style: ctx.type.body),
            Text(GitHubPage.repository.path, style: ctx.type.bodyStrong),
            const SizedBox(height: AppSpacing.sm),
            Text('不会自动提交。公开反馈时请隐去位置和个人信息。', style: ctx.type.caption),
            const SizedBox(height: AppSpacing.xl),
            BusButton(label: '打开 GitHub', expand: true, onPressed: () => Navigator.pop(ctx, true)),
            const SizedBox(height: AppSpacing.xs),
            BusButton(
              label: '取消',
              expand: true,
              variant: Variant.text,
              tone: Tone.neutral,
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    if (widget.onOpenFeedback case final VoidCallback open) {
      open();
    } else {
      await openGitHub(context, GitHubPage.repository);
    }
  }

  /// 证据不足时列候选。选中的是**反方向里的 0 基索引**。
  Future<void> _pickSwitchCandidate({
    required SwitchChoiceReason reason,
    required List<SwitchCandidate> candidates,
    required Direction direction,
  }) async {
    if (!mounted) return;
    final SwitchCandidate? picked = await BusSheet.show<SwitchCandidate>(
      context,
      builder: (BuildContext ctx) => _SwitchCandidateList(
        reason: reason,
        candidates: candidates,
        onPick: (SwitchCandidate candidate) => Navigator.of(ctx).pop(candidate),
      ),
    );
    if (picked == null || !mounted) return;
    widget.onSwitchDirection?.call(direction, picked.index);
  }

  void _openStopByIndex(int index) {
    final ValueChanged<String>? open = widget.onOpenStop;
    if (open == null) return;
    if (index < 0 || index >= widget.direction.stops.length) return;
    open(widget.direction.stops[index].id);
  }
}

/// 顶栏：返回、线路名与起终点、收藏、更多菜单。
///
/// 不用 `AppBar.actions` 塞满图标：⋯ 里只放底部栏放不下的低频动作
/// （换轨线朝向、刷新到站时间），拇指可达的常用动作在底部栏。
class _AppBar extends StatelessWidget implements PreferredSizeWidget {
  const _AppBar({
    required this.direction,
    required this.onSwitchDirection,
    required this.onOpenMap,
    required this.onRefresh,
    required this.railOrientation,
    required this.horizontalAllowed,
    required this.onSelectOrientation,
    this.onToggleFavorite,
    this.isFavorite = false,
    this.forcedReason,
  });

  final RouteDirection direction;
  final ValueChanged<Direction?> onSwitchDirection;
  final VoidCallback? onOpenMap;

  /// 收藏星标（`null` = 宿主没有收藏能力，不渲染）。
  final VoidCallback? onToggleFavorite;
  final bool isFavorite;
  final VoidCallback onRefresh;

  /// 当前实际生效的朝向（受字号/读屏强制条件影响）。
  final RailOrientation railOrientation;

  /// 横向此刻是否可选。`false` 时菜单里的「横向」置灰。
  final bool horizontalAllowed;

  /// 强制纵向的原因；`null` = 没被强制。
  final String? forcedReason;

  final ValueChanged<RailOrientation> onSelectOrientation;

  @override
  Size get preferredSize => const Size.fromHeight(RouteDirectionTitle.toolbarHeight);

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return AppBar(
      toolbarHeight: RouteDirectionTitle.toolbarHeight,
      backgroundColor: colors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        tooltip: '返回',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      titleSpacing: 0,
      title: RouteDirectionTitle(direction: direction),
      actions: <Widget>[
        // 收藏星标放在右上角最外侧（掌上公交同一位置）。只画图标不带文字：
        // 顶栏宽度要留给线路名与首末班，而 ☆/★ 是这个动作的通用记号。
        if (onToggleFavorite case final VoidCallback toggle)
          IconButton(
            onPressed: toggle,
            tooltip: isFavorite ? '取消收藏' : '收藏',
            icon: Icon(
              isFavorite ? Icons.star : Icons.star_border,
              // 实心星用主题色，空心星用次级文字色：收藏与否要一眼能分，
              // 但未收藏也不必抢走标题的注意力。
              color: isFavorite ? context.colors.ink : context.colors.textSecondary,
            ),
          ),
        PopupMenuButton<String>(
          tooltip: '更多',
          icon: const Icon(Icons.more_horiz),
          onSelected: (String value) {
            switch (value) {
              case 'switch':
                onSwitchDirection(null);
              case 'map':
                onOpenMap?.call();
              case 'refresh':
                onRefresh();
              case 'railHorizontal':
                onSelectOrientation(RailOrientation.horizontal);
              case 'railVertical':
                onSelectOrientation(RailOrientation.vertical);
            }
          },
          itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
            const PopupMenuItem<String>(value: 'switch', child: Text('换向')),
            const PopupMenuItem<String>(value: 'map', child: Text('地图')),
            const PopupMenuItem<String>(value: 'refresh', child: Text('刷新')),
            const PopupMenuDivider(),
            // D6：轨线朝向。强制纵向时横向置灰并说明原因，而不是把选项藏起来
            // —— 藏起来用户会以为「这个 App 没有横向」。
            PopupMenuItem<String>(
              value: 'railHorizontal',
              enabled: horizontalAllowed,
              child: Row(
                children: <Widget>[
                  Icon(
                    railOrientation == RailOrientation.horizontal
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Text('轨线横向'),
                ],
              ),
            ),
            PopupMenuItem<String>(
              value: 'railVertical',
              child: Row(
                children: <Widget>[
                  Icon(
                    railOrientation == RailOrientation.vertical
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Text('轨线纵向'),
                ],
              ),
            ),
            if (forcedReason case final String reason)
              PopupMenuItem<String>(
                enabled: false,
                child: Text(reason, style: context.type.caption),
              ),
          ],
        ),
      ],
    );
  }
}

/// 顶部信息条：首末班 + 「线路详情」入口。
///
/// 掌上公交把「06:00 □21:00 [线路详情] ✧票价2元」放在线路名下面一行，
/// 「线路详情」是这一行里的按钮而不是底部栏的第三个格子 —— 因为它是**这条
/// 线路的静态信息**，和首页那种「去别处」的导航不是一类。
///
/// 票价来自静态包的 `route_fares.json`（CMD=103 的 `commonts` 第 0 段，
/// `docs/PROTOCOL.md` §3.5），由 `fareLabel` 统一档成文案。认不出金额时显示
/// 「票价未知」而不是编一个数字；连说明都没有（旧包）时这行不出现（R2）。
class _InfoBar extends StatelessWidget {
  const _InfoBar({required this.direction, required this.onOpenInsights});

  final RouteDirection direction;
  final VoidCallback? onOpenInsights;

  @override
  Widget build(BuildContext context) {
    // 读**方向级**首末班，不读 `route.firstLast`：同一条线上下行可以不同
    // （实测 308 条双方向线路里 175 条不同，B272 上行 07:40-20:00、
    // 下行 08:00-19:00）。拿线路级的值会让一半方向显示错的班次。
    final String? first = direction.firstTime;
    final String? last = direction.lastTime;
    final String? fare = fareLabel(direction);
    // 首末班两端都读不到时，这一行可能只剩票价与「线路详情」。两者都没有就
    // 退化成单独一个入口按钮 —— 一行只有一个按钮会让人以为这行加载失败。
    if (first == null || last == null) {
      if (fare == null) {
        return _InsightsEntry(onOpenInsights: onOpenInsights);
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.xs,
          AppSpacing.pageHorizontal,
          AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.chevron_right, size: 16, color: context.colors.textMuted),
            const SizedBox(width: AppSpacing.xs),
            Text(fare, style: context.type.label),
            const SizedBox(width: AppSpacing.md),
            _InsightsEntry(onOpenInsights: onOpenInsights, inline: true),
          ],
        ),
      );
    }
    // 分段的线路必须说出来：`首 06:40 · 末 16:50` 会让人以为全天都在跑，
    // 而它实际只跑早晚两段（实测 12 条方向是两段）。
    final bool split = direction.segmentCount > 1;
    // 用 `Wrap` 而不是 `Row`：`首 08:00 末 19:00 分 2 段 ✧票价3元 线路详情 ›`
    // 在 411dp 宽的手机上会超出（2026-12-15 真机「花溪26度定制专线」出现
    // `RIGHT OVERFLOWED`）。`Wrap` 放不下时换行，不截断任何一项 —— 这几项都是
    // 用户会去读的事实，省略号会把它们变成猜谜。
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.xs,
        AppSpacing.pageHorizontal,
        AppSpacing.xs,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.schedule, size: 16, color: context.colors.textMuted),
              const SizedBox(width: AppSpacing.xs),
              Text('首 $first', style: context.type.label),
              const SizedBox(width: AppSpacing.sm),
              Text('末 $last', style: context.type.label),
            ],
          ),
          if (split) Text('分 ${direction.segmentCount} 段', style: context.type.label),
          if (fare != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 票价与首末班同级但不是同一件事：用 `local_offer` 图标区分
                // （掌上公交也是这个位置放「✧票价2元」）。
                Icon(Icons.local_offer_outlined, size: 16, color: context.colors.textMuted),
                const SizedBox(width: AppSpacing.xs),
                Text(fare, style: context.type.label),
              ],
            ),
          _InsightsEntry(onOpenInsights: onOpenInsights, inline: true),
        ],
      ),
    );
  }
}

/// 「线路详情 ›」入口。首末班缺失时它单独占一行，否则嵌在信息条里。
class _InsightsEntry extends StatelessWidget {
  const _InsightsEntry({required this.onOpenInsights, this.inline = false});

  final VoidCallback? onOpenInsights;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final Widget entry = BusPressable(
      semanticLabel: '线路详情，发车时间、到站预测与历史图表',
      onTap: onOpenInsights,
      minSize: 0,
      borderRadius: AppRadiiShape.allSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '线路详情',
              style: context.type.label.copyWith(
                color: onOpenInsights == null
                    ? context.colors.textMuted
                    : context.colors.textPrimary,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: onOpenInsights == null
                  ? context.colors.textMuted
                  : context.colors.textSecondary,
            ),
          ],
        ),
      ),
    );
    if (inline) return entry;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal - AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.pageHorizontal,
          AppSpacing.xs,
        ),
        child: entry,
      ),
    );
  }
}

/// 候车站行：站名 + 第 N 站，整行可点开选站弹层。
///
/// 学掌上公交（真机 290 路）：它把候车站做成同站线路面板顶部的下拉，
/// 点开是**全站表**，选中项打勾。这里同样给全站表 —— 站少的线低头就能
/// 点到，站多的线（200+ 站）也该能直接跳到末站，不必先横向滚轨线找。
class _BoardingRow extends StatelessWidget {
  const _BoardingRow({required this.controller, required this.onPickStation});

  final RouteDetailController controller;
  final ValueChanged<int> onPickStation;

  @override
  Widget build(BuildContext context) {
    final int? index = controller.boardingIndex;
    final String label = index == null
        ? '未选择候车站'
        : '${controller.boardingStop?.name ?? ''} · 第 ${index + 1} 站';
    final bool canPick = controller.direction.stops.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        // 命中区外扩 8dp：`BusPressable` 的最小 48 高会把整行撑开，而这里
        // 的视觉节奏要求上下各 8dp，多出来的部分由负 padding 抵掉。
        AppSpacing.pageHorizontal - AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.pageHorizontal - AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: BusPressable(
        semanticLabel: canPick ? '候车站 $label，点按选择其它站' : '候车站 $label',
        onTap: canPick ? () => _pickStation(context) : null,
        focusRing: canPick,
        borderRadius: AppRadiiShape.allSm,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
          child: Row(
            children: <Widget>[
              Text('候车站', style: context.type.caption),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: context.type.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (canPick) Icon(Icons.expand_more, size: 18, color: context.colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickStation(BuildContext context) async {
    final int? picked = await BusSheet.show<int>(
      context,
      builder: (BuildContext ctx) => _StationPicker(
        stops: controller.direction.stops,
        selectedIndex: controller.boardingIndex,
        onPick: (int stationIndex) => Navigator.of(ctx).pop(stationIndex),
      ),
    );
    if (picked == null) return;
    onPickStation(picked);
  }
}

/// 全站表选站弹层。站序从 1 开始显示（与页面其它地方一致）。
class _StationPicker extends StatelessWidget {
  const _StationPicker({required this.stops, required this.selectedIndex, required this.onPick});

  final List<Stop> stops;
  final int? selectedIndex;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: stops.length + 1,
        itemBuilder: (BuildContext ctx, int row) {
          if (row == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
                AppSpacing.pageHorizontal,
                AppSpacing.xs,
              ),
              child: Text('选择候车站', style: context.type.title),
            );
          }
          final int index = row - 1;
          final Stop stop = stops[index];
          final bool selected = index == selectedIndex;
          // `ListTile` 自己画水波纹，外层必须有 Material 才能看见
          // （`SheetShell` 提供的是 DecoratedBox）。不加会在 debug 下报
          // 「ListTile background color or ink splashes may be invisible」。
          return Material(
            type: MaterialType.transparency,
            child: ListTile(
              title: Text(stop.name, style: context.type.body),
              leading: Text('${index + 1}', style: context.type.caption),
              trailing: selected ? Icon(Icons.check, size: 20, color: context.colors.ink) : null,
              selected: selected,
              onTap: () => onPick(index),
            ),
          );
        },
      ),
    );
  }
}

/// ETA 区域：按 `StopEta.availability` 分派，不自己判空。
class _EtaSection extends StatelessWidget {
  const _EtaSection({required this.controller});

  final RouteDetailController controller;

  @override
  Widget build(BuildContext context) {
    final String? configProblem = controller.configProblem;
    if (configProblem != null) {
      return BusBanner(message: configProblem, tone: Tone.warn);
    }
    if (controller.boardingIndex == null) {
      // 文案取自 `docs/UI-DESIGN.md` §4.2「默认候车站」第 3 条：没定位、
      // 也没有收藏带来的站序时，不猜一个站，而是让用户点。
      //
      // 用卡片而不是 `BusEmpty`：真机上 BusEmpty 会撑满整屏，一个巨大的
      // 灰色手掌 + 半屏空白，和车来了/掌上公交的详情页比像没做完。这里
      // 只占卡片高度，下面的轨线紧跟着上来，用户的下一步动作（点站）就在
      // 眼前。
      return _BoardingPrompt(controller: controller);
    }
    if (controller.boardingUnavailable) {
      return const BusEmpty(
        title: '候车站已变更，请重新选择',
        description: '线路调整后站序变了。重新点一个站即可。',
        icon: Icon(Icons.wrong_location_outlined),
      );
    }

    final StopEta? eta = controller.eta;
    if (eta == null) {
      final Failure? failure = controller.failure;
      if (failure != null) {
        // 没有缓存可保留：整块换成可重试的错误卡（`docs/ERRORS.md` §5）。
        return FailureView(
          presentation: presentFailure(failure, hasCachedData: false),
          onRetry: controller.refreshNow,
        );
      }
      return const _EtaPlaceholder();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _etaBody(context, eta),
        if (eta.estimates.length > 2) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          _MoreArrivals(estimates: eta.estimates, stale: controller.failure != null),
        ],
        const SizedBox(height: AppSpacing.xs),
        Align(
          alignment: Alignment.centerRight,
          child: FreshnessPill(
            computedAt: eta.estimates.isEmpty ? controller.now : eta.estimates.first.computedAt,
            now: controller.now,
            refreshFailed: controller.failure != null,
          ),
        ),
      ],
    );
  }

  Widget _etaBody(BuildContext context, StopEta eta) {
    final bool stale = controller.failure != null;
    final ServiceWindow service = controller.serviceWindow;
    return switch (eta.availability) {
      EtaAvailability.available => EtaPairCard(
        model: EtaPairColumns(
          first: formatEtaUnit(eta.estimates.first, stale: stale, service: service),
          second: eta.estimates.length > 1
              ? formatEtaUnit(eta.estimates[1], stale: stale, service: service)
              : null,
        ),
      ),
      // 两态文案不得互换（`docs/ETA.md` §5.3）：未发车是「等首班」，
      // 无预测是「车在途但算不出」。
      EtaAvailability.notDeparted => BusCard(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('等待发车', style: context.type.title),
            const SizedBox(height: AppSpacing.xs),
            Text('车辆尚未从首站发出', style: context.type.caption),
          ],
        ),
      ),
      // 照抄掌上公交：这一块只有一个居中的橙色短句（真机 248 路 23:48
      // 截图「非运营时间」）。运营时段内上游给了空车队时照旧写「暂无预测」
      // —— 那时猜「非运营时间」同样是在编（R2）。
      EtaAvailability.noPrediction => BusCard(
        body: SizedBox(
          height: 120,
          child: Center(
            child: Text(
              service == ServiceWindow.closed ? '非运营时间' : '暂无预测',
              style: context.type.title.copyWith(color: context.colors.warn),
            ),
          ),
        ),
      ),
    };
  }
}

/// 全站一览。
///
/// **为什么要有这一块**：设计稿 §4.2 只画了轨线，但真机上轨线以下到屏幕
/// 底部是半屏空白（横向轨线只有一行高）。空白本身不是问题，问题是用户往下
/// 划什么也没有 —— 而「第 3 站叫什么、我该在哪站下」正是这一屏的第二个问题。
///
/// 不另算一份站序：直接用轨线的 [RailModel]，站名、站序、候车站、ETA 短文案
/// 全部同源。两处各自读 `direction.stops` 迟早会有一处忘了处理 `sequence`
/// 缺失（R2：那个兜底只在 `buildRailModel` 里做过一次）。
///
/// 与「线路概况」里的可折叠站表**不重复**：那个按 50 米判定换乘条数、是静态
/// 包维度的信息；这里只回答「车到哪了、这站叫什么」。
class _SameStationRoutes extends StatelessWidget {
  const _SameStationRoutes({required this.controller, this.onOpenRoute});

  final RouteDetailController controller;
  final void Function(RouteDirection direction, int stationIndex)? onOpenRoute;

  @override
  Widget build(BuildContext context) {
    final List<SameStationRoute>? routes = controller.sameStationRoutes;
    // `null` = 没解析过（宿主没给换乘索引 / 还没选候车站）：整块不画。
    // 空列表 = 确认这一站没有其它线路：画标题 + 一行「无其它线路」。
    if (routes == null) return const SizedBox.shrink();
    final Stop? boarding = controller.boardingStop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          // 候车站名随主控制器状态走：没选站时不说「XX 站的其它线路」，
          // 因为那一块本来就不显示（空表直接 shrink）。
          boarding == null ? '同站其它线路' : '${boarding.name} · 其它线路',
          style: context.type.bodyStrong,
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final SameStationRoute route in routes)
          _SameStationRow(
            route: route,
            eta: controller.sameStationEtas[route.direction.key],
            onOpenRoute: onOpenRoute,
          ),
        if (routes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text('无其它线路', style: context.type.body),
          ),
      ],
    );
  }
}

/// 一条其它线路：徽标 + 往哪开 + 实时分钟数。点击进那条线的详情页（带站序）。
///
/// **为什么行内必须写方向**（用户 2026-12-14 第 4 条：「同站线路为什么不写方向？」）：
/// 同一个站台上，202 路的上下行都在这里停，只写徽标的话用户看到两行「202路」，
/// 分不清哪一行才是自己要坐的那边。方向用紧凑档「往 X」（终点站名，站表末站）；
/// 上游没给终点站时写「方向未知」，不猜（R2）。
class _SameStationRow extends StatelessWidget {
  const _SameStationRow({required this.route, required this.eta, this.onOpenRoute});

  final SameStationRoute route;
  final StopEta? eta;
  final void Function(RouteDirection direction, int stationIndex)? onOpenRoute;

  @override
  Widget build(BuildContext context) {
    final ArrivalEstimate? first = eta?.estimates.isEmpty ?? true ? null : eta!.estimates.first;
    final EtaUnitDisplay? display = first == null ? null : formatEtaUnit(first);
    final void Function(RouteDirection, int)? open = onOpenRoute;
    final bool canOpen = open != null && route.stationIndex >= 0;
    final String toward = directionTowardShortLabel(
      route.direction.stops.isEmpty ? null : route.direction.stops.last.name,
    );
    return BusPressable(
      onTap: canOpen ? () => open(route.direction, route.stationIndex) : null,
      semanticLabel: '${route.direction.route.name} $toward，${display?.headline ?? '暂无预测'}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            BusBadge(label: route.direction.route.name),
            const SizedBox(width: AppSpacing.sm),
            // 方向优先于分钟数：先确认「是不是我要坐的那边」，再看车还有多远。
            Flexible(
              child: Text(
                toward,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.caption.copyWith(color: context.colors.textSecondary),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                // 没拉到实时（本周期失败 / 上游没给）就写「暂无预测」，
                // 不写 0 分钟（R2）。
                display?.headline ?? '暂无预测',
                style: context.type.body.copyWith(
                  color: display == null || display.tone == EtaTone.muted
                      ? context.colors.textMuted
                      : context.colors.textPrimary,
                ),
              ),
            ),
            if (display?.stopsText case final String stops)
              Text(stops, style: context.type.caption),
          ],
        ),
      ),
    );
  }
}

/// 「更多 N 班 ›」——前两班在双栏里，其余按需展开。
///
/// 每行按 `docs/UI-DESIGN.md` §4.2 的原文写：`9 站 · 约 25 分钟 · 车号 xxxx`。
/// 三段都用 `formatEtaUnit` 的产物，不在这里另算站数与分钟 —— 页面上同一辆车
/// 出现两个数字，是这类页面最容易被用户抓到的那种错。
///
/// 折叠是默认态：把十班车全铺开会把轨线挤出首屏，而用户第一眼只要最近两班。
class _MoreArrivals extends StatefulWidget {
  const _MoreArrivals({required this.estimates, required this.stale});

  final List<ArrivalEstimate> estimates;

  /// 数据陈旧时整行弱化（`docs/ETA.md` §5.3）。
  final bool stale;

  @override
  State<_MoreArrivals> createState() => _MoreArrivalsState();
}

class _MoreArrivalsState extends State<_MoreArrivals> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final List<ArrivalEstimate> rest = widget.estimates.skip(2).toList(growable: false);
    final int count = rest.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: BusButton(
            label: _expanded ? '收起' : '更多 $count 班',
            trailing: Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 18),
            variant: Variant.text,
            size: ds.Size.small,
            expand: false,
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
        ),
        if (_expanded)
          BusCard(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final ArrivalEstimate estimate in rest)
                  _MoreArrivalRow(estimate: estimate, stale: widget.stale),
              ],
            ),
          ),
      ],
    );
  }
}

/// 展开后的一行。
class _MoreArrivalRow extends StatelessWidget {
  const _MoreArrivalRow({required this.estimate, required this.stale});

  final ArrivalEstimate estimate;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final EtaUnitDisplay display = formatEtaUnit(estimate, stale: stale);
    // 三段各自可能缺失（上游没给站数/车号）。缺哪段省哪段，**不补 0 也不补
    // 「未知」**：一行里塞三个占位符比只给两个真数字更难读（R2）。
    final List<String> parts = <String>[
      if (display.stopsText case final String stops) stops,
      if (display.headline.isNotEmpty) display.headline,
      if (display.busNumber case final String number) '车号 $number',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Text(parts.join(' · '), style: context.type.body),
    );
  }
}

/// 未选候车站时的引导卡。
///
/// 为什么不是 `BusEmpty`：那会把整屏撑满，一块巨大的灰色图标加半屏空白
/// （真机实测与车来了/掌上公交的详情页差距最明显的一处）。这里只占一张卡
/// 的高度，并把三种「为什么还没选站」分开说 —— 用户点进去要补什么，取决于是
/// 哪一条。
class _BoardingPrompt extends StatelessWidget {
  const _BoardingPrompt({required this.controller});

  final RouteDetailController controller;

  @override
  Widget build(BuildContext context) {
    final int count = controller.direction.stops.length;
    return BusCard(
      variant: Variant.outlined,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.touch_app_outlined, size: 20, color: context.colors.textSecondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text('点选下方站点查看到站预测', style: context.type.bodyStrong)),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            // 不说「没有定位，也没有收藏过的候车站」那种实现视角的话：
            // 用户只知道自己在哪、要点什么，不知道我们内部为什么猜不出。
            count > 0 ? '共 $count 站，点任意一站设为候车站' : '这条线路的站表暂时没取到',
            style: context.type.caption,
          ),
        ],
      ),
    );
  }
}

/// 首次加载占位。用与最终布局同形的卡片，避免出现「先小后大」的跳动。
class _EtaPlaceholder extends StatelessWidget {
  const _EtaPlaceholder();

  @override
  Widget build(BuildContext context) {
    return BusCard(
      body: Row(
        children: <Widget>[
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: AppSpacing.md),
          Text('正在获取到站时间…', style: context.type.caption),
        ],
      ),
    );
  }
}

/// 底部四个入口：换向 / 地图 / 对比 / 反馈。
///
/// 「分析」不在这里：`docs/UI-DESIGN.md` §4.2 的首末班右侧有一个「线路详情 ›」，
/// 那才是到站分析、历史发车、线路概况的唯一入口。同一个目的地摆两个按钮，
/// 迟早会有一处忘了跟着改。
class _Actions extends StatelessWidget {
  const _Actions({
    required this.hasOtherDirection,
    required this.onSwitchDirection,
    required this.onOpenMap,
    this.onOpenFeedback,
    this.onAddToCompare,
    this.compareLabel = '对比',
  });

  final bool hasOtherDirection;
  final ValueChanged<Direction?> onSwitchDirection;
  final VoidCallback? onOpenMap;
  final VoidCallback? onOpenFeedback;

  /// 点「对比」加入对比表（用户 2026-12-14 第 6 条）。
  final VoidCallback? onAddToCompare;

  /// 对比按钮文案。已在对比表里时写「已在对比」并置灰。
  final String compareLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: BusRowAction(
            label: '换向',
            icon: const Icon(Icons.swap_vert, size: 20),
            onPressed: hasOtherDirection ? () => onSwitchDirection(null) : null,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: BusRowAction(
            label: '地图',
            icon: const Icon(Icons.map_outlined, size: 20),
            // 主操作：掌上公交把地图做成底部栏里唯一高亮的那一个。
            emphasized: true,
            onPressed: onOpenMap,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: BusRowAction(
            label: compareLabel,
            icon: const Icon(Icons.compare_arrows, size: 20),
            onPressed: onAddToCompare,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: BusRowAction(
            label: '反馈',
            icon: const Icon(Icons.feedback_outlined, size: 20),
            onPressed: onOpenFeedback,
          ),
        ),
      ],
    );
  }
}

/// 方向的用户文案（终点站），供 AppBar 与无障碍文案复用。
///
/// 传 [RouteDirection] 而不只是 [Direction]：终点站在站表里，只拿枚举推不出
/// 「往哪开」。站表为空时返回「方向未知」，不猜（AGENTS.md R2）。
String routeDetailDirectionLabel(RouteDirection direction) {
  final List<Stop> stops = direction.stops;
  if (stops.isEmpty) return directionTowardLabel(null);
  return directionTowardLabel(stops.last.name);
}

/// 线路不在当前静态包里。
///
/// 单独一页而不是在详情页里塞一个空态：详情页的骨架假设 `direction` 存在
/// （轨线、换向、收藏都要读它）。用一个假方向去建详情页，就等于给用户看
/// 一条不存在线路的站序（R2）。这一页明确说「没有这条线路」，并且**不发
/// 任何请求**（§2.2 的 URL 表）。
class RouteNotFoundPage extends StatelessWidget {
  const RouteNotFoundPage({required this.routeId, super.key});

  /// URL 里的 routeId 原文。只为让用户/客服能复述是哪条链接坏了。
  final String routeId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      appBar: AppBar(title: const Text('线路详情')),
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
        child: BusEmpty(
          title: '未找到线路',
          description: routeId.isEmpty ? '链接里没有线路编号。' : '当前数据包里没有「$routeId」。可能还没收录，或者静态包需要更新。',
          icon: const Icon(Icons.search_off),
        ),
      ),
    );
  }
}

/// 换向时候车站的证据不足，把候选列出来让用户点（`docs/UI-DESIGN.md` §4.2）。
///
/// 三种理由各写一句：用户看到的不是「请选择」这种空话，而是**为什么需要他来选**。
class _SwitchCandidateList extends StatelessWidget {
  const _SwitchCandidateList({
    required this.reason,
    required this.candidates,
    required this.onPick,
  });

  final SwitchChoiceReason reason;
  final List<SwitchCandidate> candidates;
  final ValueChanged<SwitchCandidate> onPick;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
              AppSpacing.pageHorizontal,
              AppSpacing.xs,
            ),
            child: Text('反方向要停哪一站？', style: context.type.title),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              0,
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
            ),
            child: Text(switch (reason) {
              SwitchChoiceReason.ambiguousName => '这条线有不止一个同名站，直接切换可能换错站。',
              SwitchChoiceReason.missingCoordinate => '这一站缺坐标，没法确认反方向里哪个是同一个站。',
              SwitchChoiceReason.tooFar => '反方向里的同名站离得较远，可能不是同一个站。',
            }, style: context.type.caption),
          ),
          for (final SwitchCandidate candidate in candidates)
            // ListTile 自己画水波纹，外层必须有 Material 才能看见（`SheetShell`
            // 提供的是 DecoratedBox）。不加就会在 debug 下报
            // 「ListTile background color or ink splashes may be invisible」。
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                title: Text(candidate.stop.name, style: context.type.body),
                subtitle: Text('第 ${candidate.index + 1} 站', style: context.type.caption),
                onTap: () => onPick(candidate),
              ),
            ),
        ],
      ),
    );
  }
}
