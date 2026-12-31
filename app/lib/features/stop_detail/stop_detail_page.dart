// 站点详情页（`docs/UI-DESIGN.md` §4.4）。
//
// 这一页要回答「我这一站，哪条线最快来」。所以行序就是答案的一部分：
// 默认按到站时间，用户可切成线路号；失败行排在「暂无预测」之后而不是
// 混进去 —— 前者要重试，后者要换条线路。
//
// 所有 ETA 文案都来自 `formatEtaUnit`（纯函数），这一层不自己拼分钟数。
//
// 「选择对比」是页内模式而不是另一页：勾选的对象就是本页已经画出来的这些
// 行，跳页去选会让人重看一遍同样的列表。勾选状态只活在本页内存里 ——
// 点「在地图上对比」才真正写进对比表（D7），中途返回不留半截数据。
library;

import 'package:flutter/material.dart';

import '../../core/coord/distance.dart';
import '../../core/coord/gcj02.dart';
import '../../core/error/failure.dart';
import '../../design_system/design_system.dart';

import '../../domain/entities/compare_route.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../../domain/entities/stop_eta.dart';

import '../../domain/usecases/get_eta_for_stops.dart';
import '../shared/map/bus_map.dart';
import '../shared/eta/eta_formatter.dart';
import '../shared/failure/failure_presenter.dart';
import '../shared/failure/failure_view.dart';
import '../shared/freshness/freshness_pill.dart';
import '../shared/refresh/refresh_visibility.dart';
import '../shared/route/route_badge.dart';
import '../shared/route/terminus_index.dart';
import '../shared/stop/stop_detail_rules.dart';
import '../shared/stop/stop_full_map.dart';
import '../shared/stop/stop_mini_map.dart';
import 'stop_detail_controller.dart';
import 'stop_detail_lines.dart';

/// 站点详情页。
class StopDetailPage extends StatefulWidget {
  const StopDetailPage({
    required this.target,
    this.announcements,
    required this.getEtaForStops,
    this.onOpenRoute,
    this.termini,
    this.compareEntries = const <CompareRoute>[],
    this.onCompareOnMap,
    this.userPosition,
    this.darkMapFilter,
    this.hasMapKeyOverride,
    super.key,
  });

  /// 站台与经停线路的解析结果（见 `stop_detail_lines.dart`）。
  final StopDetailTarget target;
  final Widget? announcements;

  final GetEtaForStops getEtaForStops;

  /// 点某一行：进那条线路的详情（同一个站序）。
  final void Function(StopDetailLine line)? onOpenRoute;

  /// 终点站索引。多站台时用来把分组标题写成「站台 · 往 X / Y 方向」；
  /// `null` 表示还没拿目录建索引 —— 此时标题只写站名，不猜方向（R2）。
  final TerminusIndex? termini;

  /// 对比表里已有的条目。**已在对比中的线路也计入 5 条上限**（§4.4），
  /// 所以本页要认识它们，不能只数自己勾了几条。
  final List<CompareRoute> compareEntries;

  /// 点「在地图上对比（n）」。`null` 表示对比功能没接入（例如数据层还没打开），
  /// 此时「选择对比」整块不画 —— 勾了却无处可去比不给勾更糟。
  final void Function(List<RouteDirection> picked)? onCompareOnMap;

  /// 用户位置。给了才写「距你 N 米」；没定位就整句不写，不写「距你 0 米」。
  final GeoPoint? userPosition;

  /// 用户在设置页选的深色地图方式（D5）。`null` 时用定型默认。
  ///
  /// 这里传的是**用户偏好**而不是已经解析好的滤镜：真正套不套滤镜还取决于
  /// 当前主题明暗，由 `mapTileFilterFor(context, darkPreset: …)` 在 build 里判。
  final MapTileFilter? darkMapFilter;

  /// 测试用：跳过瓦片 key 校验。
  final bool? hasMapKeyOverride;

  @override
  State<StopDetailPage> createState() => _StopDetailPageState();
}

class _StopDetailPageState extends State<StopDetailPage> with RefreshVisibility<StopDetailPage> {
  late StopDetailController _controller;
  late List<StopDetailTarget> _views;
  int _current = 0;
  StopDetailTarget get _target => _views[_current];

  /// 是否处于「选择对比」模式。
  bool _selecting = false;

  /// 已勾选的线路方向（键与 `CompareRoute.key.value` 同一套：`routeId/direction`）。
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _views = widget.target.platformViews;
    _startPlatform(0);
  }

  void _startPlatform(int index, {StopDetailSort sort = StopDetailSort.arrival}) {
    _current = index;
    _selected.clear();
    _selecting = false;
    _controller = StopDetailController(
      lines: _target.allLines,
      visibility: refreshVisibility,
      getEtaForStops: widget.getEtaForStops,
      sort: sort,
    )..start();
  }

  void _nextPlatform() {
    final sort = _controller.sort;
    _controller.dispose();
    setState(() => _startPlatform((_current + 1) % _views.length, sort: sort));
  }

  @override
  void didUpdateWidget(StopDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换站（同一个 `StopDetailPage` 实例被复用）时勾选与控制器都要重建，
    // 否则会把 A 站勾的线路带到 B 站去。
    if (!identical(oldWidget.target, widget.target)) {
      _controller.dispose();
      _views = widget.target.platformViews;
      _startPlatform(0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 隐藏的方向仍占槽位，历史数据也可能按线路原名存储。
  bool _alreadyCompared(RouteDirection direction) =>
      CompareRoute.findFor(widget.compareEntries, direction) != null;

  /// 本页可勾选的键：只有真正在对比表以外的新增项能勾。
  String _keyOf(RouteDirection direction) => '${direction.route.id}/${direction.direction.name}';

  void _toggleSelecting() {
    setState(() {
      _selecting = !_selecting;
      if (!_selecting) _selected.clear();
    });
  }

  void _toggleLine(RouteDirection direction) {
    final String key = _keyOf(direction);
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
        return;
      }
      if (!canSelectMore(selected: _selectionTotal, total: widget.compareEntries.length)) {
        return;
      }
      _selected.add(key);
    });
  }

  /// 「在地图上对比（n）」里的 n：已勾选 + 已在对比表，去重。
  int get _selectionTotal =>
      compareSelectionCount(existing: widget.compareEntries, selectedKeys: _selected);

  List<RouteDirection> get _picked => <RouteDirection>[
    for (final StopDetailLine line in _target.allLines)
      if (_selected.contains(_keyOf(line.direction))) line.direction,
  ];

  @override
  Widget build(BuildContext context) {
    final Stop? stop = _target.stop;
    final mapStops = _views.length > 1
        ? <Stop>[
            for (final view in _views)
              if (view.stop case final Stop point) point,
          ]
        : <Stop>[for (final platform in _target.platforms) platform.stop];
    return Scaffold(
      appBar: AppBar(
        title: Text(stop?.name ?? '站点详情'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新到站时间',
            onPressed: _controller.refreshNow,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, _) {
          if (_target.isEmpty) {
            return const BusEmpty(
              title: '这一站没有线路',
              description: '静态包里没有任何方向把这一站列进站序。可能是数据包还没收录。',
              icon: Icon(Icons.directions_bus_outlined),
            );
          }
          return Column(
            children: <Widget>[
              if (widget.announcements case final entry?) entry,
              if (widget.target.missingStopIds.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageHorizontal,
                    0,
                    AppSpacing.pageHorizontal,
                    AppSpacing.xs,
                  ),
                  child: BusBanner(
                    message: '有 ${widget.target.missingStopIds.length} 个站台不在当前数据包里，已跳过。',
                    tone: Tone.warn,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageHorizontal),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: BusSegmented<StopDetailSort>(
                        options: StopDetailSort.values,
                        selected: _controller.sort,
                        labelOf: _sortLabel,
                        onChanged: _controller.setSort,
                      ),
                    ),
                    if (widget.onCompareOnMap != null) ...<Widget>[
                      const SizedBox(width: AppSpacing.sm),
                      // 同一位置在「选择对比 / 完成」之间切换，而不是并排两个
                      // 按钮：并排时用户会以为「完成」是另一件事。
                      BusButton(
                        label: _selecting ? '完成' : '选择对比',
                        variant: _selecting ? Variant.outlined : Variant.text,
                        tone: Tone.neutral,
                        size: Size.small,
                        onPressed: _toggleSelecting,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Expanded(
                child: Stack(
                  children: <Widget>[
                    ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageHorizontal,
                        0,
                        AppSpacing.pageHorizontal,
                        AppSpacing.lg,
                      ),
                      children: <Widget>[
                        StopMiniMap(
                          key: ValueKey(stop?.id),
                          stops: mapStops,
                          focusedStopId: stop?.id,
                          tileFilter: mapTileFilterFor(context, darkPreset: widget.darkMapFilter),
                          hasKeyOverride: widget.hasMapKeyOverride,
                          // 缩略图只有 160dp，看不清站台怎么摆。全屏地图里
                          // 单指拖动与缩放全开（`stop_full_map.dart`）。
                          // 本页自己就有站簇，不必让组合根再穿一层回调。
                          onExpand: () => showStopFullMap(
                            context,
                            stops: mapStops,
                            focusedStopId: stop?.id,
                            tileFilter: mapTileFilterFor(context, darkPreset: widget.darkMapFilter),
                            hasKeyOverride: widget.hasMapKeyOverride,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        if (_views.length > 1)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '全站共 ${widget.target.routeCount} 条线路 · 站台 ${_current + 1}/${_views.length} · ${_subtitle(stop)}',
                                  style: context.type.caption,
                                ),
                              ),
                              BusButton(
                                label: _views.length == 2 && _views.first.hasReverseOf(_views.last)
                                    ? '反向站台'
                                    : '切换站台',
                                variant: Variant.text,
                                size: Size.small,
                                onPressed: _selecting ? null : _nextPlatform,
                              ),
                            ],
                          )
                        else if (_subtitle(stop) case final String subtitle)
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Text(subtitle, style: context.type.caption),
                          ),
                        // 站台分组只在**站名真的不同**时才画（见
                        // `StopDetailTarget.needsPlatformGrouping`）。首页「附近」
                        // 带来的 `also` 多半是同一物理站的多条记录，站名一样，
                        // 按 id 分组会把 4 条线拆成 4 组、每组一个重复标题，
                        // 并且让 `_controller.rows` 的排序被组顺序覆盖
                        // （2026-12-14 用户第 1、2 条）。
                        if (_target.needsPlatformGrouping)
                          for (final StopPlatform platform in _target.platforms) ...<Widget>[
                            _PlatformHeader(platform: platform, termini: widget.termini),
                            for (final StopDetailRow row in _controller.rows)
                              if (platform.lines.any((StopDetailLine line) => line == row.line))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                                  child: _StopLineCard(
                                    row: row,
                                    onTap: widget.onOpenRoute == null
                                        ? null
                                        : () => widget.onOpenRoute?.call(row.line),
                                    selecting: _selecting,
                                    existing: _alreadyCompared(row.line.direction),
                                    checked: _selected.contains(_keyOf(row.line.direction)),
                                    onToggle: widget.onCompareOnMap == null
                                        ? null
                                        : () => _toggleLine(row.line.direction),
                                  ),
                                ),
                          ]
                        else
                          // 单站台 / 同名多记录：**直接按 `_controller.rows` 的顺序**
                          // 铺开，排序（按到站 / 按线路号）才是屏幕上真正生效的那个。
                          for (final StopDetailRow row in _controller.rows)
                            Padding(
                              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                              child: _StopLineCard(
                                row: row,
                                onTap: widget.onOpenRoute == null
                                    ? null
                                    : () => widget.onOpenRoute?.call(row.line),
                                selecting: _selecting,
                                existing: _alreadyCompared(row.line.direction),
                                checked: _selected.contains(_keyOf(row.line.direction)),
                                onToggle: widget.onCompareOnMap == null
                                    ? null
                                    : () => _toggleLine(row.line.direction),
                              ),
                            ),
                        if (_controller.lastSuccessAt case final DateTime at)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.sm),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FreshnessPill(
                                computedAt: at,
                                now: DateTime.now(),
                                refreshFailed: _controller.isRefreshing,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_selecting)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: BusFloatingBar(
                          alignment: MainAxisAlignment.center,
                          actions: <Widget>[
                            BusButton(
                              label: '在地图上对比（$_selectionTotal）',
                              size: Size.small,
                              // 0 条时置灰而不是隐藏：按钮位置变化会让人
                              // 以为模式切错了。
                              onPressed: _selectionTotal == 0 ? null : () => _submitComparison(),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _submitComparison() {
    final void Function(List<RouteDirection> picked)? submit = widget.onCompareOnMap;
    if (submit == null) return;
    submit(_picked);
  }

  /// 副标题「距你 180 米 · 6 条线路经停」。
  ///
  /// 没定位就只写线路数。线路按名称去重，方向仍各自展示 ETA。
  String? _subtitle(Stop? stop) {
    final List<String> parts = <String>[];
    final GeoPoint? here = widget.userPosition;
    if (here != null && stop != null) {
      final int meters = distanceMeters(here, stop.position).round();
      parts.add('距你 $meters 米');
    }
    final int lines = _target.routeCount;
    if (lines > 0) parts.add('$lines 条线路经停');
    return parts.isEmpty ? null : parts.join(' · ');
  }

  static String _sortLabel(StopDetailSort sort) => switch (sort) {
    StopDetailSort.arrival => '按到站',
    StopDetailSort.routeNumber => '按线路号',
  };
}

class _PlatformHeader extends StatelessWidget {
  const _PlatformHeader({required this.platform, this.termini});

  final StopPlatform platform;
  final TerminusIndex? termini;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
      child: Semantics(
        header: true,
        child: Text(
          platformHeaderLabel(
            stopName: platform.stop.name,
            lines: <RouteDirection>[
              for (final StopDetailLine line in platform.lines) line.direction,
            ],
            termini: termini,
          ),
          style: context.type.title,
        ),
      ),
    );
  }
}

class _StopLineCard extends StatelessWidget {
  const _StopLineCard({
    required this.row,
    this.onTap,
    this.selecting = false,
    this.existing = false,
    this.checked = false,
    this.onToggle,
  });

  final StopDetailRow row;
  final VoidCallback? onTap;

  /// 是否处于「选择对比」模式。
  final bool selecting;

  /// 已在对比表里。勾着且不可动 —— 取消要在对比页做，这里改会让人
  /// 以为自己只是勾错了。
  final bool existing;

  /// 本页勾选态。
  final bool checked;

  final VoidCallback? onToggle;

  /// 「往 X」。终点站未知时不编一个，明说方向未知（AGENTS.md R2）。
  static String _towardText(String toward) {
    final String trimmed = toward.trim();
    return trimmed.isEmpty ? '方向未知' : '往 $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final String routeName = row.line.routeName;
    return BusCard(
      onTap: onTap,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (selecting) ...<Widget>[
            BusCheckbox(
              value: existing || checked,
              enabled: !existing,
              semanticLabel: existing ? '$routeName 已在对比中' : '把 $routeName 加入对比',
              onChanged: onToggle == null ? null : (bool _) => onToggle?.call(),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          RouteBadge(routeName: routeName, compact: true),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 只写「往 X」。设计稿 §4.4 的行样式就是 `▌248 往 贵阳北站 3 站·6 分钟`，
                // 不再另起一行写方向：终点站已经把「往哪开」说完了，多一行
                // 「上行/下行」（上游编号，不是地理方向）只是噪音。
                Text(
                  _towardText(row.line.towardName),
                  style: context.type.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(child: _Trailing(row: row)),
        ],
      ),
    );
  }
}

class _Trailing extends StatelessWidget {
  const _Trailing({required this.row});

  final StopDetailRow row;

  @override
  Widget build(BuildContext context) {
    if (row.loading && !row.hasLoaded) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final StopEta? eta = row.eta;
    if (eta == null) {
      final Failure? failure = row.failure;
      if (failure == null) {
        return Text('等待中', style: context.type.caption);
      }
      // 没有旧值才整块换成可重试说明；有旧值走下面的「保留旧值 + 胶囊」。
      // 走到这里说明这一行还没有任何旧值（有旧值会走下面的分支）。
      return FailureView(presentation: presentFailure(failure, hasCachedData: false));
    }
    return switch (eta.availability) {
      EtaAvailability.notDeparted => Text('等待发车', style: context.type.etaInline),
      EtaAvailability.noPrediction => Text('暂无预测', style: context.type.caption),
      EtaAvailability.available => _AvailableText(eta: eta, failed: row.failure != null),
    };
  }
}

class _AvailableText extends StatelessWidget {
  const _AvailableText({required this.eta, required this.failed});

  final StopEta eta;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    if (eta.estimates.isEmpty) {
      return Text('暂无预测', style: context.type.caption);
    }
    final EtaUnitDisplay unit = formatEtaUnit(eta.estimates.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(unit.headline, style: context.type.etaInline),
        if (unit.stopsText case final String stops) Text(stops, style: context.type.caption),
        if (failed) Text('刷新失败', style: context.type.caption.copyWith(color: context.colors.warn)),
      ],
    );
  }
}
