// 附近标签的界面（`docs/UI-DESIGN.md` §4.1）。
//
// 每行：站名、距离（如 `180 米`）、经停线路徽标（最多 5 个 + N）。
// 有方向行时每条方向行右侧带该方向的 ETA（用户 2026-12-19：「收藏与附近
// 全部线路显示 ETA」）。ETA 由宿主注入的 [NearbyEtaController] 渐进填充：
// 上游一次只能问一个方向一个候车站，令牌桶 1 请求/秒，所以数字是一条一条
// 亮起来的，卡片本身先出来。
//
// 五种状态各有各的下一步动作，不能混成一句「暂不可用」（R2）：
// - 没权限 → 「去开权限」/ 永久拒绝时说明只能去应用设置
// - GPS 关着 → 「去打开定位」
// - 查询失败 → 「重试」
// - 空列表 → 「附近 500 米内没有站点」
// - 有数据 → 列表

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_info.dart';
import '../../../design_system/design_system.dart';
import '../../../domain/entities/direction.dart';
import '../../../domain/entities/nearby_stop.dart';
import '../../../domain/policies/nearby_eta_targets.dart';
import '../../../domain/policies/nearby_stop_clusters.dart';
import '../../../domain/policies/stop_transfers.dart';
import 'nearby_eta_controller.dart';
import 'nearby_stop_card.dart';
import 'nearby_controller.dart';
import '../failure/failure_presenter.dart';
import '../failure/failure_view.dart';
import '../refresh/refresh_visibility.dart';

/// 附近标签。
class NearbyTab extends StatefulWidget {
  const NearbyTab({
    required this.controller,
    this.transfers,
    this.etaController,
    this.onOpenStop,
    this.onOpenNearbyRoute,
    this.onOpenSearch,
    this.onOpenAppSettings,
    this.shrinkWrap = true,
    this.scrollable = true,
    this.asSliver = false,
    super.key,
  });

  final NearbyController controller;

  /// 每站每方向的 ETA（用户 2026-12-19：「收藏与附近全部线路显示 ETA」）。
  ///
  /// `null` = 这个宿主没有 ETA 能力（例如只画附近、不联网的组合）；
  /// 此时卡片只显示方向，不显示任何数字 —— **不画占位**（R2）。
  ///
  /// 传入后本组件负责在附近列表变化时把「待查清单」喂给它
  /// （`nearbyEtaTargets`），并随它的通知重建。
  final NearbyEtaController? etaController;

  /// 列表按内容高度收缩。
  ///
  /// 嵌在别人的滚动容器里（首页 trackr 式列表）时必须为 `true` 且把
  /// [scrollable] 置 `false`：两层纵向滚动会让"拖动列表"变成"拖动外层"，
  /// 也会触发「垂直 viewport 被给了无限高度」的布局错误。
  final bool shrinkWrap;

  /// 是否自己滚。`false` = 由外层滚动容器负责。
  final bool scrollable;

  /// 首页直接使用外层视口；独立标签保留自己的滚动容器。
  final bool asSliver;

  /// 「这一站还有哪几条线路停靠」的查表（`domain/policies/stop_transfers.dart`）。
  ///
  /// `null` = 宿主没有线路目录。此时不画经停线路徽标 —— 不是画「0 条」。
  final StopTransferIndex? transfers;

  /// 点某个周边站点。`null` 时行不可点 —— 传一个空实现会让「点了没反应」
  /// 看起来像页面坏了。
  final ValueChanged<NearbyStop>? onOpenStop;

  /// 点卡片上某条线路的方向：进那条线的详情页（用户 2026-12-13 第 10 条）。
  /// `null` 时方向行只展示不可点。
  final void Function(String routeName, Direction direction, String stopName)? onOpenNearbyRoute;

  final VoidCallback? onOpenSearch;

  /// 打开系统应用设置（永久拒绝权限时唯一的出路）。
  final VoidCallback? onOpenAppSettings;

  @override
  State<NearbyTab> createState() => _NearbyTabState();
}

class _NearbyTabState extends State<NearbyTab> with RefreshVisibility<NearbyTab> {
  NearbyReady? _submitted;
  final _expanded = <String>{};
  // 同一轮附近结果内，展开或 ETA 更新不改变站台归属，不必反复测距。
  final _stationRows =
      Map<NearbyStopGroup, ({List<String>? names, List<PlatformServing> servings})>.identity();

  void _toggle(String id) {
    setState(() {
      if (!_expanded.add(id)) _expanded.remove(id);
    });
    widget.etaController?.setExpandedStops(_expanded);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    widget.etaController?.addListener(_onEtaChanged);
    refreshVisibility.addListener(_onVisibilityChanged);
    // 组合根启动时已经发起定位；独立使用标签时才由此处补上首次查询。
    if (widget.controller.state is NearbyIdle) unawaited(widget.controller.load());
  }

  @override
  void didUpdateWidget(covariant NearbyTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
      if (widget.controller.state is NearbyIdle) unawaited(widget.controller.load());
    }
    if (oldWidget.etaController != widget.etaController) {
      oldWidget.etaController?.removeListener(_onEtaChanged);
      oldWidget.etaController?.pause();
      widget.etaController?.addListener(_onEtaChanged);
    }
    if (oldWidget.etaController != widget.etaController ||
        oldWidget.controller != widget.controller ||
        oldWidget.transfers != widget.transfers) {
      _stationRows.clear();
      _submitted = null;
      _syncEtaTargets();
    }
  }

  @override
  void dispose() {
    refreshVisibility.removeListener(_onVisibilityChanged);
    widget.controller.removeListener(_onChanged);
    widget.etaController?.removeListener(_onEtaChanged);
    widget.etaController?.pause();
    super.dispose();
  }

  void _onChanged() {
    _stationRows.clear();
    if (widget.controller.state case NearbyReady(:final groups)) {
      _expanded.retainAll(groups.map((group) => group.representative.stop.id));
    }
    _syncEtaTargets();
    if (mounted) setState(() {});
  }

  void _onEtaChanged() {
    if (mounted) setState(() {});
  }

  void _onVisibilityChanged() {
    if (!refreshVisibility.isVisible) {
      if (widget.etaController?.isLoading ?? false) _submitted = null;
      widget.etaController?.pause();
      return;
    }
    if (refreshVisibility.resumed) _submitted = null;
    _syncEtaTargets();
  }

  // 只在定位结果、目录、可见性变化时提交，不在每条 ETA 引起的重建中做全表计算。
  void _syncEtaTargets() {
    final NearbyEtaController? etas = widget.etaController;
    if (etas == null || !refreshVisibility.isVisible) return;
    final state = widget.controller.state;
    if (state is! NearbyReady) {
      if (state is! NearbyLoading) etas.pause();
      return;
    }
    if (identical(_submitted, state)) return;
    _submitted = state;
    unawaited(
      etas.load(
        nearbyEtaTargets(groups: state.groups, transfers: widget.transfers),
        expanded: _expanded,
      ),
    );
  }

  /// 跑一次请求。控制器会在状态变化时回调 [_onChanged]，这里不用再 setState。
  void _run(Future<void> Function() action) => unawaited(action());

  @override
  Widget build(BuildContext context) {
    if (widget.asSliver) {
      final result = widget.controller.visibleResult;
      if (result != null && result.groups.isNotEmpty) {
        final stations = _stations(result.groups);
        if (widget.controller.state case NearbyFailed(:final failure)) {
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: FailureView(
                  presentation: presentFailure(failure, hasCachedData: true),
                  onRetry: () => _run(widget.controller.refresh),
                ),
              ),
              stations,
            ],
          );
        }
        return stations;
      }
      return SliverToBoxAdapter(child: _body(context));
    }
    return _body(context);
  }

  Widget _body(BuildContext context) {
    final NearbyState state = widget.controller.state;
    final cached = widget.controller.visibleResult;
    switch (state) {
      case NearbyIdle():
      case NearbyLoading():
        if (cached != null) return _stations(cached.groups);
        return const Center(child: CircularProgressIndicator());

      case NearbyPermissionDenied(:final bool permanentlyDenied):
        return BusEmpty(
          title: permanentlyDenied ? '定位权限已被拒绝' : '需要定位权限',
          description: permanentlyDenied
              ? '系统不会再弹授权框了。要在系统设置里给「$kAppName」打开定位权限，'
                    '也可以直接搜索站点。'
              : '打开定位权限后，这里会按距离列出最近的公交站。也可以直接搜索站点。',
          icon: const Icon(Icons.location_off_outlined),
          action: permanentlyDenied
              ? _actionRow(
                  primary: widget.onOpenAppSettings == null
                      ? null
                      : BusButton(
                          label: '去应用设置',
                          expand: true,
                          onPressed: widget.onOpenAppSettings,
                        ),
                  secondary: widget.onOpenSearch,
                )
              : _actionRow(
                  primary: BusButton(
                    label: '重新申请',
                    expand: true,
                    onPressed: () => _run(widget.controller.refresh),
                  ),
                  secondary: widget.onOpenSearch,
                ),
        );

      case NearbyLocationDisabled():
        return BusEmpty(
          title: '手机定位服务未开启',
          description:
              '系统的位置信息总开关关着，App 拿不到坐标。'
              '打开后回到这里会重新查询，也可以直接搜索站点。',
          icon: const Icon(Icons.location_disabled_outlined),
          action: _actionRow(
            primary: BusButton(
              label: '重新查询',
              expand: true,
              onPressed: () => _run(widget.controller.refresh),
            ),
            secondary: widget.onOpenSearch,
          ),
        );

      case NearbyFailed(:final failure):
        final error = FailureView(
          presentation: presentFailure(failure, hasCachedData: cached != null),
          onRetry: () => _run(widget.controller.refresh),
        );
        if (cached == null || cached.groups.isEmpty) {
          return Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: error);
        }
        final stations = _stations(cached.groups);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            error,
            if (widget.scrollable) Flexible(child: stations) else stations,
          ],
        );

      case NearbyReady(:final List<NearbyStopGroup> groups):
        return _stations(groups);
    }
  }

  Widget _stations(List<NearbyStopGroup> groups) {
    if (groups.isEmpty) {
      return BusEmpty(
        title: '附近 500 米内没有公交站',
        description: '这是上游的真实答复，不是查询失败。换个位置或手动搜索站点。',
        icon: const Icon(Icons.signpost_outlined),
        action: widget.onOpenSearch == null
            ? null
            : BusButton(
                label: '搜索站点',
                variant: Variant.outlined,
                tone: Tone.neutral,
                onPressed: widget.onOpenSearch,
              ),
      );
    }
    // 每站一张卡（trackr 式，2026-12-12 改）。原来是 `ListView.separated`
    // + 一条 `Divider`：在浅色页面底上读起来像一张长列表，扫读时找不到
    // 每站的边界。卡与卡之间用 `AppSpacing.sm` 的间隔表达分组，
    // 比分隔线更接近「一卡一站」的读法。
    Widget buildStation(BuildContext context, int index) {
      final NearbyStopGroup group = groups[index];
      final id = group.representative.stop.id;
      final row = _stationRows.putIfAbsent(
        group,
        () => (
          names: widget.transfers?.routesAt(group.representative.stop),
          servings:
              widget.transfers?.platformServings(group.representative.stop) ??
              const <PlatformServing>[],
        ),
      );
      return NearbyStopCard(
        key: ValueKey(id),
        name: group.representative.stop.name,
        expanded: _expanded.contains(id),
        onToggle: () => _toggle(id),
        distanceMeters: group.representative.distanceMeters,
        routeNames: row.names,
        platformCount: group.platformCount,
        servings: row.servings,
        etas: widget.etaController?.states ?? const <String, NearbyEtaState>{},
        onTap: widget.onOpenStop == null ? null : () => widget.onOpenStop!(group.representative),
        onOpenRoute: widget.onOpenNearbyRoute,
      );
    }

    Widget separator(BuildContext context, int index) => const SizedBox(height: AppSpacing.sm);
    if (widget.asSliver) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        sliver: SliverList.separated(
          itemCount: groups.length,
          itemBuilder: buildStation,
          separatorBuilder: separator,
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: widget.scrollable ? AppSpacing.pageHorizontal : 0,
        vertical: AppSpacing.xs,
      ),
      shrinkWrap: widget.shrinkWrap,
      physics: widget.scrollable ? null : const NeverScrollableScrollPhysics(),
      itemCount: groups.length,
      separatorBuilder: separator,
      itemBuilder: buildStation,
    );
  }

  Widget _actionRow({required Widget? primary, required VoidCallback? secondary}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (primary != null) primary,
        if (primary != null && secondary != null) const SizedBox(height: AppSpacing.sm),
        if (secondary != null)
          BusButton(
            label: '去搜索站点',
            variant: Variant.outlined,
            tone: Tone.neutral,
            expand: true,
            onPressed: secondary,
          ),
      ],
    );
  }
}
