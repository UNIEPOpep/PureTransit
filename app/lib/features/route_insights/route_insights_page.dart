// 线路分析页（`docs/UI-DESIGN.md` §4.3）。
//
// 三个子页**始终保留**（D9）：统计包可能整包没有统计数据，但「到站分析 /
// 历史发车 / 线路概况」这三个入口是信息架构的一部分，不因为包里没数据就
// 消失。缺数据的子页显示「当前离线统计包未包含此项数据」并注明包版本，
// **不放占位数据**——一张填满 0 的准点率图会让用户以为这条线路每天都晚点，
// 而事实是我们不知道（AGENTS.md R2）。
//
// 「线路概况」不依赖统计包：它的数据全在线路静态数据里（站序、首末班），
// 所以它是空包下唯一必须有内容的子页。
//
// 这一页不轮询：统计是离线包的快照，进入页面读一次就够（§4.2 刷新节奏表）。
library;

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/route_insights.dart';
import '../../domain/entities/stop.dart';
import '../../domain/policies/stop_transfers.dart';
import '../../domain/repositories/insights_repository.dart';
import '../../features/shared/failure/failure_presenter.dart';
import '../../features/shared/failure/failure_view.dart';
import '../../features/shared/route/direction_label.dart';
import '../../features/shared/route/first_last_label.dart';
import '../../features/shared/route/route_badge.dart';
import '../../router/route_args.dart' show InsightsTab;
import 'route_insights_controller.dart';

/// 线路历史分析页。
class RouteInsightsPage extends StatefulWidget {
  const RouteInsightsPage({
    required this.direction,
    required this.repository,
    this.otherDirection,
    this.transfers,
    this.initialTab = InsightsTab.eta,
    this.onTabChanged,
    this.onOpenDetail,
    this.onOpenSettings,
    super.key,
  });

  final RouteDirection direction;

  /// 反向。`null` = 包里没有另一侧，概况子页只画一个方向，不编第二个。
  final RouteDirection? otherDirection;

  /// 「这一站还能换乘几条别的线路」的查表（`domain/policies/stop_transfers.dart`）。
  ///
  /// `null` = 宿主没有线路目录。此时概况子页**不标注换乘条数**，而不是标
  /// 「换乘 0 条」——「0 条」是结论，我们不知道（R2）。
  final StopTransferIndex? transfers;

  /// 打开时停在哪个子页（来自 URL 的 `?tab=`）。
  final InsightsTab initialTab;

  /// 切换子页。页面自己也能切，这个回调只用于把选择同步回 URL。
  final ValueChanged<InsightsTab>? onTabChanged;

  /// 由页面自己创建并销毁控制器：路由 builder 每次导航都会重建 widget，
  /// 把控制器交给外部持有就会每进一次页面泄漏一个。
  final InsightsRepository repository;

  /// 「看看这条线路的实时情况」——分析页只讲历史，回详情页才讲现在。
  final VoidCallback? onOpenDetail;

  /// 「前往设置」——没装统计包时给出口。
  final VoidCallback? onOpenSettings;

  @override
  State<RouteInsightsPage> createState() => _RouteInsightsPageState();
}

class _RouteInsightsPageState extends State<RouteInsightsPage> {
  late final RouteInsightsController _controller = RouteInsightsController(
    directionKey: RouteDirectionKey(
      routeName: widget.direction.route.name,
      direction: widget.direction.direction,
    ),
    repository: widget.repository,
  );

  late InsightsTab _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant RouteInsightsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 深链切换 `?tab=` 时同一个 State 会被复用，必须跟上外部变化，
    // 否则地址栏变了、页面还停在旧子页。
    if (widget.initialTab != oldWidget.initialTab) {
      _tab = widget.initialTab;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _selectTab(InsightsTab next) {
    if (next == _tab) return;
    setState(() => _tab = next);
    widget.onTabChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            RouteBadge(routeName: widget.direction.route.name, compact: true),
            const SizedBox(width: AppSpacing.sm),
            Text(directionTowardLabel(_terminusOf(widget.direction))),
          ],
        ),
        actions: <Widget>[
          if (widget.onOpenDetail != null)
            IconButton(
              tooltip: '查看实时到站',
              onPressed: widget.onOpenDetail,
              icon: const Icon(Icons.departure_board_outlined),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
            ),
            child: BusTabBar<InsightsTab>(
              options: InsightsTab.values,
              selected: _tab,
              labelOf: _tabLabel,
              onChanged: _selectTab,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (BuildContext context, Widget? child) {
                switch (_tab) {
                  case InsightsTab.overview:
                    // 概况不依赖统计包，所以不等 controller，也不跟着它转。
                    return _OverviewTab(
                      direction: widget.direction,
                      otherDirection: widget.otherDirection,
                      transfers: widget.transfers,
                    );
                  case InsightsTab.eta:
                  case InsightsTab.history:
                    return _StatsBody(
                      tab: _tab,
                      controller: _controller,
                      onOpenSettings: widget.onOpenSettings,
                    );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

String _tabLabel(InsightsTab tab) {
  return switch (tab) {
    InsightsTab.eta => '到站分析',
    InsightsTab.history => '历史发车',
    InsightsTab.overview => '线路概况',
  };
}

/// 需要统计包的两个子页共用「先加载、再分派」这套流程。
class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.tab, required this.controller, this.onOpenSettings});

  final InsightsTab tab;
  final RouteInsightsController controller;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final RouteInsights? insights = controller.insights;
    if (insights == null) {
      return _FirstLoad(
        loading: controller.loading,
        failure: controller.failure,
        onRetry: controller.retry,
      );
    }
    final Failure? failure = controller.failure;
    final Widget content = switch (tab) {
      InsightsTab.eta => _EtaAnalysisTab(insights: insights),
      InsightsTab.history => _HistoryTab(insights: insights, onOpenSettings: onOpenSettings),
      InsightsTab.overview => const SizedBox.shrink(),
    };
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: <Widget>[
        if (failure != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: FailureView(
              presentation: presentFailure(failure, hasCachedData: true),
              onRetry: controller.retry,
            ),
          ),
        content,
      ],
    );
  }
}

/// 第一次读还没结果：加载中或失败。
class _FirstLoad extends StatelessWidget {
  const _FirstLoad({required this.loading, required this.failure, required this.onRetry});

  final bool loading;
  final Failure? failure;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final Failure? failure = this.failure;
    if (failure != null && !loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
          child: FailureView(
            presentation: presentFailure(failure, hasCachedData: false),
            onRetry: onRetry,
          ),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

/// 「到站分析」子页：准点率 + 出勤。
class _EtaAnalysisTab extends StatelessWidget {
  const _EtaAnalysisTab({required this.insights});

  final RouteInsights insights;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (insights.travelDurations.isNotEmpty) ...<Widget>[
          _TravelDurationSection(points: insights.travelDurations),
          const SizedBox(height: AppSpacing.lg),
        ],
        _PunctualitySection(insights: insights),
        const SizedBox(height: AppSpacing.lg),
        _AttendanceSection(insights: insights),
        if (insights.firstDepartures.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          _FirstDepartureSection(points: insights.firstDepartures),
        ],
        const SizedBox(height: AppSpacing.lg),
        _PackFootnote(insights: insights),
      ],
    );
  }
}

/// 「历史发车」子页。
///
/// 内置包没有逐班次发车时刻字段（`punctuality.json` 只给分时段聚合，
/// `attendance.json` 只给每日车数），所以这一页目前只有空态。**不画
/// 示意图占位**：§4.3 的时段网格需要逐班时刻，拿聚合值反推是造假（R2）。
class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.insights, this.onOpenSettings});

  final RouteInsights insights;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onOpenSettings = this.onOpenSettings;
    // 包里有逐班时段数据时画网格（B：字段已定义，当前包恒空）；否则保持空态。
    if (insights.departurePeriods.isNotEmpty) {
      return _DepartureGridBody(periods: insights.departurePeriods);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        BusEmpty(
          title: '当前离线统计包未包含此项数据',
          description: _historyPackHint(insights.packVersion),
          icon: const Icon(Icons.schedule_outlined),
          action: onOpenSettings == null
              ? null
              : BusButton(
                  label: '前往设置',
                  variant: Variant.outlined,
                  tone: Tone.neutral,
                  onPressed: onOpenSettings,
                ),
        ),
        const SizedBox(height: AppSpacing.md),
        _PackFootnote(insights: insights),
      ],
    );
  }
}

String _historyPackHint(String? packVersion) {
  final String prefix = packVersion == null ? '当前数据包' : '$packVersion 版数据包';
  return '$prefix 里没有按班次记录的发车时刻，只有按日汇总的观测数，'
      '所以画不出时段网格。等离线管道产出逐班发车记录后这里会出现。';
}

/// 「线路概况」子页：不依赖统计包，永远可用。
class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.direction, this.otherDirection, this.transfers});

  final RouteDirection direction;
  final RouteDirection? otherDirection;
  final StopTransferIndex? transfers;

  @override
  Widget build(BuildContext context) {
    final RouteDirection? other = otherDirection;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: <Widget>[
        _DirectionOverview(direction: direction, transfers: transfers, initiallyExpanded: true),
        if (other != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          _DirectionOverview(direction: other, transfers: transfers, initiallyExpanded: false),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          '概况数据来自线路静态数据，与离线统计包无关。换乘条数按「站名相同且相距 50 米内」判定，'
          '同一条线路的两个方向不算换乘。',
          style: context.type.caption,
        ),
      ],
    );
  }
}

/// 一个方向的概况卡：起终点、站数、首末班、可折叠站表。
class _DirectionOverview extends StatelessWidget {
  const _DirectionOverview({
    required this.direction,
    required this.transfers,
    required this.initiallyExpanded,
  });

  final RouteDirection direction;
  final StopTransferIndex? transfers;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final List<Stop> stops = direction.stops;
    final String? toward = _terminusOf(direction);
    // 首末班是**方向**的属性：静态包把 `first/last` 读进 `route_directions`
    // 的方向级字段（`route.firstLast` 在该路径下恒为 NULL，见
    // `docs/ARCHITECTURE.md` §6.5）。先读方向级两端；缺任一端再回退线路级
    // 原文（实时接口路径只有线路级原文）。都读不到才写「首末班未知」（R2）。
    final String? firstLast = direction.hasFirstLast
        ? firstLastLabel('${direction.firstTime}-${direction.lastTime}')
        : firstLastLabel(direction.route.firstLast);
    final String endpoints = stops.isEmpty
        ? '站表为空'
        : '${_nameOf(stops.first)} → ${_nameOf(stops.last)}';
    final String stopCount = '${stops.length} 站';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(directionTowardLabel(toward), style: context.type.title),
        const SizedBox(height: AppSpacing.xs),
        Text('$endpoints · $stopCount', style: context.type.body),
        const SizedBox(height: AppSpacing.xs),
        Text(firstLast == null ? '首末班未知' : firstLast, style: context.type.bodyStrong),
        if (stops.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          BusAccordion(
            multiple: true,
            items: <BusAccordionItem>[
              BusAccordionItem(
                id: 'stops-${direction.key}',
                title: '全部 $stopCount',
                subtitle: '展开后每站标出可换乘的线路条数',
                initiallyExpanded: initiallyExpanded,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (int i = 0; i < stops.length; i++)
                      _StopRow(
                        index: i + 1,
                        stop: stops[i],
                        transfers: transfers?.transfersAt(direction.key, stops[i]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({required this.index, required this.stop, required this.transfers});

  final int index;
  final Stop stop;

  /// `null` = 无法判定（目录缺失或站名没有可比较内容）。此时**不显示**
  /// 换乘条数，而不是显示「换乘 0 条」——那是把未知写成结论（R2）。
  final int? transfers;

  @override
  Widget build(BuildContext context) {
    final int? transfers = this.transfers;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 32,
            child: Text('$index', style: context.type.caption, textAlign: TextAlign.right),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(stop.name, style: context.type.body)),
          if (transfers != null)
            Text(transfers == 0 ? '换乘 0 条' : '换乘 $transfers 条', style: context.type.caption),
        ],
      ),
    );
  }
}

class _PunctualitySection extends StatelessWidget {
  const _PunctualitySection({required this.insights});

  final RouteInsights insights;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionTitle(
          title: '历史准点率',
          subtitle: insights.punctuality.isEmpty ? null : '按偏差是否超过阈值判定，与当前实时数据无关',
        ),
        const SizedBox(height: AppSpacing.sm),
        if (insights.punctuality.isEmpty)
          BusEmpty(
            title: '当前离线统计包未包含此项数据',
            description: _packHint(insights.packVersion),
            icon: const Icon(Icons.insights_outlined),
          )
        else ...<Widget>[
          BusCard(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (_hasAnyRatio(insights)) ...<Widget>[
                  Text('各时段准点率', style: context.type.label),
                  const SizedBox(height: AppSpacing.sm),
                  BusBarChart(
                    labels: <String>[
                      for (final PunctualityBucket b in insights.punctuality)
                        _shortPeriod(b.period),
                    ],
                    values: <double?>[
                      for (final PunctualityBucket b in insights.punctuality)
                        b.hasRatio ? b.onTimeRatio : null,
                    ],
                    semanticLabel: '各时段准点率',
                    valueSuffix: '',
                    height: 120,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text('空槽为样本不足的时段，不画成 0%。', style: context.type.caption),
                  const Divider(height: AppSpacing.lg),
                ],
                for (final PunctualityBucket bucket in insights.punctuality)
                  _PunctualityRow(bucket: bucket),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PunctualityRow extends StatelessWidget {
  const _PunctualityRow({required this.bucket});

  final PunctualityBucket bucket;

  @override
  Widget build(BuildContext context) {
    final bool hasRatio = bucket.hasRatio;
    final String value = hasRatio ? '${(bucket.onTimeRatio! * 100).toStringAsFixed(0)}%' : '样本不足';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          SizedBox(width: 96, child: Text(bucket.period, style: context.type.caption)),
          Expanded(child: _RatioBar(ratio: hasRatio ? bucket.onTimeRatio : null)),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 64,
            child: Text(
              value,
              textAlign: TextAlign.right,
              // 「样本不足」是四个汉字，用 20dp 的行内 ETA 字号会被挤成
              // 两行（真机上就是这样）；结论性数字才配 etaInline。
              style: hasRatio ? context.type.etaInline : context.type.bodyStrong,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 72,
            child: Text(
              '${bucket.samples} 样本',
              textAlign: TextAlign.right,
              style: context.type.caption,
            ),
          ),
        ],
      ),
    );
  }
}

/// 横向比率条。`null`（样本不足）时只画底槽，不留一个空白的「0%」。
class _RatioBar extends StatelessWidget {
  const _RatioBar({required this.ratio});

  final double? ratio;

  @override
  Widget build(BuildContext context) {
    final double? ratio = this.ratio;
    return ClipRRect(
      borderRadius: AppRadiiShape.allXs,
      child: SizedBox(
        height: 8,
        child: Stack(
          children: <Widget>[
            Positioned.fill(child: ColoredBox(color: context.colors.surfaceMuted)),
            if (ratio != null)
              FractionallySizedBox(
                widthFactor: ratio.clamp(0.0, 1.0),
                child: ColoredBox(color: context.colors.go),
              ),
          ],
        ),
      ),
    );
  }
}

class _AttendanceSection extends StatelessWidget {
  const _AttendanceSection({required this.insights});

  final RouteInsights insights;

  @override
  Widget build(BuildContext context) {
    final AttendanceStats? attendance = insights.attendance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionTitle(title: '历史出勤', subtitle: attendance == null ? null : '当天被观测到的不同车号数，不是配车数'),
        const SizedBox(height: AppSpacing.sm),
        if (attendance == null || attendance.isEmpty)
          BusEmpty(
            title: '当前离线统计包未包含此项数据',
            description: _packHint(insights.packVersion),
            icon: const Icon(Icons.directions_bus_outlined),
          )
        else
          BusCard(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (attendance.medianVehiclesPerDay case final int median)
                  Text('中位 ${median.toString()} 辆车/天', style: context.type.bodyStrong)
                else
                  Text('没有足够的有观测日期，算不出中位数', style: context.type.caption),
                if (attendance.days.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Text('逐日车辆数', style: context.type.label),
                  const SizedBox(height: AppSpacing.sm),
                  BusBarChart(
                    labels: <String>[
                      for (final AttendanceDayPoint day in attendance.days) _shortDate(day.date),
                    ],
                    values: <double?>[
                      for (final AttendanceDayPoint day in attendance.days) day.vehicles.toDouble(),
                    ],
                    semanticLabel: '逐日被观测到的车辆数',
                    valueSuffix: ' 辆',
                    height: 120,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final AttendanceDayPoint day in attendance.days)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      child: Row(
                        children: <Widget>[
                          SizedBox(width: 96, child: Text(day.date, style: context.type.caption)),
                          Expanded(
                            child: Text(
                              '${day.vehicles} 辆 · ${day.observations} 条观测',
                              style: context.type.body,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Text('没有观测的日期不列出来，也不补 0。', style: context.type.caption),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// 页脚：这个统计是哪一版的包给的。§4.3 要求空态能注明包版本。
/// 全天行驶耗时折线面积图（§4.3）。
///
/// 当前静态包不含逐时段耗时（附录 A.2），此区块只在包里有数据时出现。
/// 样本不足的时段按「不可信」处理，不连线（`hasValue` 为假 → 传 null 断线），
/// 并在下方如实说明有几个时段因样本不足没画。
class _TravelDurationSection extends StatelessWidget {
  const _TravelDurationSection({required this.points});

  final List<TravelDurationPoint> points;

  @override
  Widget build(BuildContext context) {
    final int underSampled = points.where((TravelDurationPoint p) => p.isUnderSampled).length;
    return BusCard(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SectionTitle(title: '全天行驶耗时', subtitle: '按包内时段，缺失的时段画断线、不插值'),
          const SizedBox(height: AppSpacing.md),
          BusLineAreaChart(
            labels: <String>[for (final TravelDurationPoint p in points) _shortPeriod(p.period)],
            values: <double?>[
              for (final TravelDurationPoint p in points)
                p.hasValue ? p.medianMinutes?.toDouble() : null,
            ],
            semanticLabel: '全天历史行驶耗时',
            valueSuffix: ' 分钟',
          ),
          if (underSampled > 0) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text('有 $underSampled 个时段样本不足，未连线。', style: context.type.caption),
          ],
        ],
      ),
    );
  }
}

/// 近 N 日首班时刻棒棒糖图（§4.3 等待发车态）。
class _FirstDepartureSection extends StatelessWidget {
  const _FirstDepartureSection({required this.points});

  final List<FirstDeparturePoint> points;

  @override
  Widget build(BuildContext context) {
    return BusCard(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _SectionTitle(title: '近 ${points.length} 日首班时刻', subtitle: '由历史数据计算，仅供参考，请提前候车'),
          const SizedBox(height: AppSpacing.md),
          BusLollipopChart(
            labels: <String>[for (final FirstDeparturePoint p in points) _shortDate(p.date)],
            values: <double?>[
              for (final FirstDeparturePoint p in points) p.minutesFromMidnight?.toDouble(),
            ],
            valueFormatter: _minutesToClock,
            semanticLabel: '近 ${points.length} 日首班时刻',
          ),
        ],
      ),
    );
  }
}

/// 历史发车时段网格（§4.3）。当前包不含逐班时刻，此区块恒为空态分支，
/// 只有包里有 `departurePeriods` 时才渲染。
class _DepartureGridBody extends StatelessWidget {
  const _DepartureGridBody({required this.periods});

  final List<DeparturePeriod> periods;

  @override
  Widget build(BuildContext context) {
    // 父级 `_StatsBody` 已经是 ListView，这里必须是 Column——
    // 再套一个滚动容器会得到「Vertical viewport was given unbounded height」。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final DeparturePeriod period in periods) ...<Widget>[
          BusCard(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  period.medianIntervalMinutes == null
                      ? '${period.label} · ${period.tripCount} 班'
                      : '${period.label} · ${period.tripCount} 班 · 中位间隔 '
                            '${period.medianIntervalMinutes} 分钟',
                  style: context.type.label,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: <Widget>[
                    for (final String departure in period.departures) BusChip(label: departure),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }
}

/// 距零点分钟数 → `HH:mm`。
String? _minutesToClock(double minutes) {
  final int total = minutes.round();
  final int h = (total ~/ 60) % 24;
  final int m = total % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

class _PackFootnote extends StatelessWidget {
  const _PackFootnote({required this.insights});

  final RouteInsights insights;

  @override
  Widget build(BuildContext context) {
    return Text(
      insights.packVersion == null
          ? '历史统计来自离线数据包，版本未知。'
          : '历史统计来自离线数据包 ${insights.packVersion}，不包含实时车辆。',
      style: context.type.caption,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: context.type.title),
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(subtitle!, style: context.type.caption),
        ],
      ],
    );
  }
}

String _packHint(String? packVersion) {
  if (packVersion == null) {
    return '当前数据包里没有这条线路方向的统计，装上带统计的数据包后这里会出现历史曲线。';
  }
  return '$packVersion 版数据包里没有这条线路方向的统计记录，装上带统计的数据包后这里会出现历史曲线。';
}

/// 分析页用得上的方向标签（避免页面里再 import 一次共享层）。
///
/// 用该方向的**末站**命名（`docs/DATA-CONTRACT.md` §2.6.3），不用上游的
/// 「上行/下行」编号——乘客读不懂那个（见 `features/shared/route/direction_label.dart`）。
String routeInsightsDirectionLabel(RouteDirection direction) =>
    directionTowardLabel(_terminusOf(direction));

/// 该方向的终点站名；站表为空时 `null`。
String? _terminusOf(RouteDirection direction) {
  final List<Stop> stops = direction.stops;
  if (stops.isEmpty) return null;
  return _nameOf(stops.last);
}

String _nameOf(Stop stop) => stop.name.trim();

/// 只要有一个时段有可展示的准点率，就画柱图；全样本不足时不画空柱图。
bool _hasAnyRatio(RouteInsights insights) =>
    insights.punctuality.any((PunctualityBucket b) => b.hasRatio);

/// `06:00-10:00` → `06-10`（轴标签太窄，保留起止小时）。
String _shortPeriod(String period) {
  final List<String> parts = period.split('-');
  if (parts.length != 2) return period;
  String hour(String t) {
    final List<String> hm = t.split(':');
    return hm.isEmpty ? t : hm.first;
  }

  return '${hour(parts[0])}-${hour(parts[1])}';
}

/// `2026-11-01` → `11-01`（去掉年份，轴标签放得下）。
String _shortDate(String date) {
  final List<String> parts = date.split('-');
  if (parts.length == 3) return '${parts[1]}-${parts[2]}';
  return date;
}
