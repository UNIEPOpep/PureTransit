// 统计页（`docs/ai/TASKS.md` T5.3、`docs/PRODUCT.md` F6）。
//
// 只做一件事：把离线统计包里**真实存在的**「线路 × 方向」准点率与出勤列出来。
// 三条红线都落在这一页上：
// 1. 样本不足一律「样本不足（n=x / 需 N）」，不给 0%/100%（R2）；
// 2. 出勤写「当天被观测到的不同车号数」，缺的日期不补 0；
// 3. `coverage == null` 时整页「本包不含统计数据」，不画空图表、不列 0 行。
//
// 没有任何筛选/排序控件：包里的行本来就少（当前 12 条线路方向），加控件
// 只会让「这一页到底在说什么」变糊。等行数过百再谈排序。

import 'package:flutter/material.dart';

import '../../core/error/failure.dart';
import '../../design_system/design_system.dart' hide Size;
import '../../design_system/design_system.dart' as ds show Size;
import '../../domain/entities/route_insights.dart';
import '../../domain/entities/stats_overview.dart';
import '../../domain/repositories/stats_repository.dart';
import '../shared/failure/failure_presenter.dart';
import '../shared/failure/failure_view.dart';
import '../shared/route/direction_label.dart';
import '../shared/route/route_badge.dart';
import '../shared/route/terminus_index.dart';
import 'stats_controller.dart';
import 'stats_format.dart';

/// 统计页。
class StatsPage extends StatefulWidget {
  const StatsPage({required this.repository, this.terminusIndex, this.onOpenSettings, super.key});

  /// 统计读取端口。控制器由页面自建自销（路由 builder 每次导航都重建 widget）。
  final StatsRepository repository;

  /// 方向文案的终点站查表。`null` = 宿主没给目录，方向写「方向未知」。
  final TerminusIndex? terminusIndex;

  /// 「前往设置」出口：没装统计包时唯一的去处。
  final VoidCallback? onOpenSettings;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late final StatsController _controller = StatsController(repository: widget.repository);

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('统计')),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? _) => _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final StatsOverview? overview = _controller.overview;
    if (overview == null) {
      return _FirstLoad(
        loading: _controller.loading,
        failure: _controller.failure,
        onRetry: _controller.retry,
      );
    }
    final Failure? failure = _controller.failure;

    // 整页空态：包里没有统计（coverage 为 null）。这不是「加载失败」，
    // 是这份包本来就不带统计 —— 所以不给重试，给「前往设置」。
    if (!overview.hasCoverage) {
      return BusEmpty(
        title: '本包不含统计数据',
        description:
            '当前离线统计包没有准点率与出勤数据。统计由离线管道采集生成，'
            '内置包只带线路目录，不包含历史统计。',
        icon: const Icon(Icons.insert_chart_outlined),
        action: widget.onOpenSettings == null
            ? null
            : BusButton(
                label: '前往设置',
                onPressed: widget.onOpenSettings,
                variant: Variant.outlined,
                size: ds.Size.small,
              ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
      children: <Widget>[
        if (failure != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: FailureView(
              presentation: presentFailure(failure, hasCachedData: true),
              onRetry: _controller.retry,
            ),
          ),
        _SummaryBar(overview: overview),
        const SizedBox(height: AppSpacing.md),
        if (overview.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xl),
            child: BusEmpty(
              title: '本包没有线路统计',
              description: '包声明了覆盖区间，但没有任何线路方向的统计行。',
              icon: Icon(Icons.search_off_outlined),
            ),
          )
        else
          for (final RouteStatsEntry entry in overview.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _EntryCard(
                entry: entry,
                minSamples: overview.minSamples,
                terminusIndex: widget.terminusIndex,
              ),
            ),
        const SizedBox(height: AppSpacing.lg),
        _Footnote(packVersion: overview.packVersion),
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

/// 顶部汇总：覆盖区间 + 行数。
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.overview});

  final StatsOverview overview;

  @override
  Widget build(BuildContext context) {
    final StatsCoverage? coverage = overview.coverage;
    if (coverage == null) {
      return const SizedBox.shrink();
    }
    return Text(
      statsSummaryLabel(coverage: coverage, entryCount: overview.entries.length),
      style: context.type.body.copyWith(color: context.colors.textSecondary),
    );
  }
}

/// 一条线路方向的统计卡。
class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.minSamples, required this.terminusIndex});

  final RouteStatsEntry entry;
  final int minSamples;
  final TerminusIndex? terminusIndex;

  @override
  Widget build(BuildContext context) {
    final String? toward = terminusIndex?.terminusOf(entry.routeName, entry.direction);
    return BusCard(
      header: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.cardPadding,
          AppSpacing.md,
          AppSpacing.cardPadding,
          AppSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            RouteBadge(routeName: entry.routeName, compact: true),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                directionTowardLabel(toward),
                style: context.type.bodyStrong,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SectionCaption('准点率'),
          const SizedBox(height: AppSpacing.sm),
          if (entry.buckets.isEmpty)
            Text('本包没有这条方向的准点率', style: context.type.caption)
          else
            for (final PunctualityBucket bucket in entry.buckets)
              _PunctualityRow(bucket: bucket, minSamples: minSamples),
          const SizedBox(height: AppSpacing.md),
          const _SectionCaption('出勤'),
          const SizedBox(height: AppSpacing.sm),
          _AttendanceBlock(attendance: entry.attendance),
        ],
      ),
    );
  }
}

/// 一行准点率：时段 + 数值/样本不足。
class _PunctualityRow extends StatelessWidget {
  const _PunctualityRow({required this.bucket, required this.minSamples});

  final PunctualityBucket bucket;
  final int minSamples;

  @override
  Widget build(BuildContext context) {
    final bool insufficient = bucket.samples < minSamples;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          SizedBox(width: 96, child: Text(bucket.period, style: context.type.caption)),
          Expanded(
            child: Text(
              punctualityRatioLabel(bucket, minSamples: minSamples),
              // 样本不足用弱化色，让「这不是结论」在视觉上也成立。
              style: insufficient
                  ? context.type.body.copyWith(color: context.colors.textMuted)
                  : context.type.bodyStrong,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

/// 出勤区：中位数 + 逐日行。
class _AttendanceBlock extends StatelessWidget {
  const _AttendanceBlock({required this.attendance});

  final AttendanceStats? attendance;

  @override
  Widget build(BuildContext context) {
    final AttendanceStats? stats = attendance;
    if (stats == null) {
      return Text('本包没有这条方向的出勤数据', style: context.type.caption);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          // 「辆」是当天被观测到的不同车号数，不是配车数、不是出勤率。
          attendanceMedianLabel(stats.medianVehiclesPerDay),
          style: context.type.bodyStrong,
        ),
        if (stats.days.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          for (final AttendanceDayPoint day in stats.days)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(attendanceDayLabel(day), style: context.type.caption),
            ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text('没有逐日观测记录', style: context.type.caption),
          ),
      ],
    );
  }
}

/// 底部注脚：数据来源与版本。
class _Footnote extends StatelessWidget {
  const _Footnote({required this.packVersion});

  final String? packVersion;

  @override
  Widget build(BuildContext context) {
    final String version = packVersion ?? '版本未知';
    return Text('统计来自离线数据包 $version，由离线管道采集生成，仅供参考。', style: context.type.caption);
  }
}

class _SectionCaption extends StatelessWidget {
  const _SectionCaption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(text, style: context.type.label.copyWith(color: context.colors.textSecondary)),
    );
  }
}
