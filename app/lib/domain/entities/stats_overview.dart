// 统计页的读模型（`docs/ai/TASKS.md` T5.3）。
//
// 这里刻意不叫 `Stats`：`RouteInsights` 已经在讲单条线路方向的历史统计，
// 这一份讲的是「整包」——覆盖区间、样本门槛、有统计的全部线路方向。
// 两者是不同粒度，混用会让调用方以为能互相替代。

import 'direction.dart';
import 'route_insights.dart';

/// 包没有给出 `min_samples` 时退回的下限（`docs/ARCHITECTURE.md` §6.2：默认 30）。
///
/// 这是**契约给的默认值**，不是我们自己拍的：包里写了就以包为准，只有包里
/// 完全没有这个字段时才用它。
const int defaultStatsMinSamples = 30;

/// 包的统计覆盖区间（日历日）。`from`/`to` 都是本地日历日，不含时刻。
final class StatsCoverage {
  const StatsCoverage({required this.from, required this.to});

  /// 起始日（含）。
  final DateTime from;

  /// 结束日（含）。
  final DateTime to;

  /// 覆盖天数。同一天也算 1 天。
  int get days => to.difference(from).inDays + 1;

  /// 展示用区间：`2026-10-01 ~ 2026-10-31`。
  String get label => '${_isoDate(from)} ~ ${_isoDate(to)}';

  static String _isoDate(DateTime value) {
    final String month = value.month.toString().padLeft(2, '0');
    final String day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }

  @override
  bool operator ==(Object other) => other is StatsCoverage && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'StatsCoverage(${from.toIso8601String()}, ${to.toIso8601String()})';
}

/// 一条「线路 × 方向」的统计。
final class RouteStatsEntry {
  const RouteStatsEntry({
    required this.routeName,
    required this.direction,
    this.buckets = const <PunctualityBucket>[],
    this.attendance,
  });

  /// 线路名（带「路」），与 `PunctualityBuckets.line` 同源。
  ///
  /// 原样保留后缀：`RouteBadge` 的注释明确说不能剥——剥掉会让用户在下车时
  /// 认错车（`1` 与 `K1`、`B258` 与 `258` 都是不同线路）。
  final String routeName;

  final Direction direction;

  /// 按 `period` 字典序排好的桶。**不做插值、不补缺失时段**。
  final List<PunctualityBucket> buckets;

  /// `null` = 这条方向没有出勤数据（不是「0 辆」）。
  final AttendanceStats? attendance;

  /// 这条方向有没有任何可展示的东西。
  bool get isEmpty => buckets.isEmpty && (attendance?.isEmpty ?? true);
}

/// 统计页整页的读模型。
final class StatsOverview {
  const StatsOverview({
    required this.coverage,
    required this.minSamples,
    this.entries = const <RouteStatsEntry>[],
    this.packVersion,
  });

  /// 包里没有统计时的空态。`coverage == null`，因此 [hasCoverage] 为 false。
  static const StatsOverview none = StatsOverview(coverage: null, minSamples: 30);

  /// `null` = 包里没有统计（`punctuality.json` 的 `coverage` 是 null）。
  ///
  /// 这与「有覆盖区间但一条线路都没统计」是两种不同的空：前者整页说
  /// 「本包不含统计数据」，后者说「包声明了区间但没有线路统计行」。
  final StatsCoverage? coverage;

  /// 包给出的样本门槛（`meta.json` 的 `min_samples`，默认 30）。
  final int minSamples;

  final List<RouteStatsEntry> entries;

  /// 当前生效包的版本号。`null` = 没读出来（不编一个）。
  final String? packVersion;

  /// 包声明了覆盖区间。`false` 时整页不画图表（T5.3 红线）。
  bool get hasCoverage => coverage != null;

  /// 有覆盖区间但没有任何线路统计行。
  bool get isEmpty => entries.isEmpty;
}
