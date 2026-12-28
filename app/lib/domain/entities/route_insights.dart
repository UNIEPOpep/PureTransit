// 线路分析页要展示的历史统计（`docs/UI-DESIGN.md` §4.5、D9）。
//
// 设计前提：**按静态包实际字段渲染**，缺失的区块显示空态，不放占位数据。
// 所以这里的每个统计都是一块可空字段 —— 一个 `0` 和一个「包里没有这项」
// 是两件事，前者是「那天真的没车」，后者是「我们不知道」（AGENTS.md R2）。
//
// 纯 Dart：不 import drift，也不 import flutter。
library;

/// 准点率的一个时段桶（`stats/punctuality.json` 的 `routes[line][dir].periods`）。
///
/// `samples` 是比率的**分母**，不含三个排除计数：样本不足时比率是 null 而不是 0。
final class PunctualityBucket {
  const PunctualityBucket({
    required this.period,
    required this.samples,
    this.onTimeRatio,
    this.medianDeviationSeconds,
    this.p90DeviationSeconds,
    this.undecidedSamples = 0,
    this.unmatchedSamples = 0,
    this.ambiguousSamples = 0,
  });

  /// 时段标签原文，如 `06:00-10:00`。
  final String period;

  /// 已判定样本数。
  final int samples;

  /// 准点率 0.0–1.0。`null` = 样本不足，不是 0%。
  final double? onTimeRatio;

  /// 偏差中位数（秒，正数 = 晚到）。
  final int? medianDeviationSeconds;

  /// 偏差 P90（秒）。
  final int? p90DeviationSeconds;

  /// 偏差区间跨过阈值、无法判定的样本数。
  final int undecidedSamples;

  /// 配对容差内没有任何候选班次的样本数。
  final int unmatchedSamples;

  /// 容差内有多个候选班次的样本数。
  final int ambiguousSamples;

  /// 有没有可展示的准点率结论。
  bool get hasRatio => onTimeRatio != null && samples > 0;
}

/// 出勤统计的一天。
///
/// `date` 是**日历日**字符串（`yyyy-mm-dd`），不是毫秒：这一天在任何时区
/// 都是同一天（见 `tables.dart` 同名列的注释）。
final class AttendanceDayPoint {
  const AttendanceDayPoint({
    required this.date,
    required this.vehicles,
    required this.observations,
  });

  final String date;

  /// 当天被观测到的**不同车号数**，不是配车数、不是出勤率。
  final int vehicles;

  /// 当天该方向的观测条数。
  final int observations;
}

/// 出勤统计。
///
/// `days` 只含确实有观测的日期 —— 缺的日期不补 0。
final class AttendanceStats {
  const AttendanceStats({this.medianVehiclesPerDay, this.days = const <AttendanceDayPoint>[]});

  /// 有观测日期上取的中位数。`null` = 该方向没有任何有观测的日期。
  final int? medianVehiclesPerDay;

  final List<AttendanceDayPoint> days;

  bool get isEmpty => days.isEmpty && medianVehiclesPerDay == null;
}

/// 全天历史行驶耗时的一个时段点（`docs/UI-DESIGN.md` §4.3 折线面积图）。
///
/// **当前静态包不含逐班次耗时分布**，所以这张图目前恒为空态（附录 A.2）。
/// 这里先定义可空承载，等 `pipeline/aggregate/` 产出逐班次字段后自然点亮，
/// 不为占位造 0（R2）。
final class TravelDurationPoint {
  const TravelDurationPoint({required this.period, required this.samples, this.medianMinutes});

  /// 时段标签原文（与准点率同源，如 `06:00-10:00`）。
  final String period;

  /// 该时段已判定样本班次数（比率的/耗时的分母）。
  final int samples;

  /// 行驶耗时中位数（分钟）。`null` = 该时段没有可用中位数。
  final int? medianMinutes;

  /// 样本下限：低于它时画空心点 + 虚线，不当作可信点。与准点率共用 30。
  static const int minSamples = 30;

  /// 能不能作为一个可信点画（否则画空心/断线）。
  bool get hasValue => medianMinutes != null && samples >= minSamples;

  /// 有中位数但样本不足 —— 画空心点并标「样本不足（N 班）」。
  bool get isUnderSampled => medianMinutes != null && samples < minSamples;
}

/// 等待发车态棒棒糖图的一个点（近 N 日某日的首班时刻）。
final class FirstDeparturePoint {
  const FirstDeparturePoint({required this.date, this.minutesFromMidnight});

  /// 日历日字符串（`yyyy-mm-dd`）。
  final String date;

  /// 当天该方向首班发车时刻，距零点分钟数。
  /// `null` = 那天没有可判定的首班（不是 00:00，R2）。
  final int? minutesFromMidnight;

  /// `HH:mm` 标签；没有时刻时为 `null`。
  String? get clockLabel {
    final int? minutes = minutesFromMidnight;
    if (minutes == null) return null;
    final int h = (minutes ~/ 60) % 24;
    final int m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}

/// 历史发车子页的一个时段分组（`docs/UI-DESIGN.md` §4.3 时段网格）。
///
/// **当前包不含逐班时刻**，所以整子页保持空态；这里先定义承载。
final class DeparturePeriod {
  const DeparturePeriod({
    required this.label,
    this.departures = const <String>[],
    this.medianIntervalMinutes,
  });

  /// 时段名（如 `16:00-20:00`，或带高峰注解的分组名）。
  final String label;

  /// 该时段的逐班发车时刻（`HH:mm` 原文，保持上游/包的粒度，不重采样）。
  final List<String> departures;

  /// 中位发车间隔（分钟）。`null` = 计算不出（班次太少）。
  final int? medianIntervalMinutes;

  int get tripCount => departures.length;

  bool get isEmpty => departures.isEmpty;
}

/// 一条线路方向的历史统计。
final class RouteInsights {
  const RouteInsights({
    required this.punctuality,
    this.attendance,
    this.packVersion,
    this.travelDurations = const <TravelDurationPoint>[],
    this.firstDepartures = const <FirstDeparturePoint>[],
    this.departurePeriods = const <DeparturePeriod>[],
  });

  /// 空统计。各区块都会显示「当前离线统计包未包含此项数据」。
  const RouteInsights.empty()
    : punctuality = const <PunctualityBucket>[],
      attendance = null,
      packVersion = null,
      travelDurations = const <TravelDurationPoint>[],
      firstDepartures = const <FirstDeparturePoint>[],
      departurePeriods = const <DeparturePeriod>[];

  final List<PunctualityBucket> punctuality;

  /// `null` = 包里没有这条线路方向的出勤数据，与「有数据但为空」不同。
  final AttendanceStats? attendance;

  /// 静态包版本，空态文案要能注明是哪个包（§4.5）。
  final String? packVersion;

  /// 全天行驶耗时逐时段点（折线面积图）。**当前包不含，恒为空**。
  final List<TravelDurationPoint> travelDurations;

  /// 近 N 日首班时刻（等待发车态棒棒糖图）。**当前包不含，恒为空**。
  final List<FirstDeparturePoint> firstDepartures;

  /// 历史发车时段分组（时段网格）。**当前包不含，恒为空**。
  final List<DeparturePeriod> departurePeriods;

  /// 页级空态判据**只看准点率与出勤**：后三个字段当前恒空，若把它们算进来
  /// 会让「有准点率数据却因为耗时为空被判整页空」的旧语义漂移。
  bool get isEmpty => punctuality.isEmpty && (attendance?.isEmpty ?? true);
}
