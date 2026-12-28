// 统计页的文案口径（纯函数层，`docs/ai/TASKS.md` T5.3）。
//
// 这一层是**红线落点**，所以单独拆出来可 100% 单测：
// - `samples < minSamples` 一律「样本不足（n=x / 需 N）」，**绝不给 0%/100%**（R2）；
// - 出勤只有「当天被观测到的不同车号数」，缺日期不补 0；中位数为 null 就说
//   「数据不足」，不是「0 辆」。
//
// 纯 Dart：不 import `flutter/*`。

import '../../domain/entities/route_insights.dart';
import '../../domain/entities/stats_overview.dart';

/// 一个准点率分桶的展示文案。
///
/// 三段式，一眼能判断这格是「有结论」还是「样本不够」：
/// - 有比率：`81%`；
/// - 有样本但不够：`样本不足（n=12 / 需 30）`；
/// - 连样本都没有：`无样本`。
///
/// 判定「够不够」用 [PunctualityBucket.hasRatio] 与 `samples >= minSamples` 双闸：
/// 包已经把不足的桶的比率写成 `null`，但客户端**再校一次**，因为「包写错了
/// 却渲染成 0%」是这个页面最不能犯的错。
String punctualityRatioLabel(PunctualityBucket bucket, {required int minSamples}) {
  if (bucket.samples < minSamples) {
    return '样本不足（n=${bucket.samples} / 需 $minSamples）';
  }
  if (!bucket.hasRatio) {
    // 样本够但没有比率：包没给结论（例如全部未判定）。如实说，不补一个数。
    return '样本 ${bucket.samples} 条，无准点结论';
  }
  final double ratio = bucket.onTimeRatio!;
  final int percent = (ratio * 100).round();
  return '$percent%';
}

/// 出勤中位数的展示文案。
///
/// [medianVehiclesPerDay] 为 `null` 时是**数据不足**，不是「0 辆」——
/// 后者会让用户以为这条线当天一辆车都没出（R2）。
String attendanceMedianLabel(int? medianVehiclesPerDay) {
  if (medianVehiclesPerDay == null) {
    return '数据不足';
  }
  return '中位 $medianVehiclesPerDay 辆/天';
}

/// 出勤一天的展示文案：`10-01 · 12 辆 · 340 条观测`。
///
/// 用「辆」而不是「配车数」「出勤率」：这是**当天被观测到的不同车号数**
/// （`docs/ai/TASKS.md` T5.3 明文要求）。
String attendanceDayLabel(AttendanceDayPoint day) {
  final String mmdd = day.date.length == 10 ? day.date.substring(5) : day.date;
  return '$mmdd · ${day.vehicles} 辆 · ${day.observations} 条观测';
}

/// 覆盖区间的展示文案。`null` 时返回 `null`（调用方走整页空态，不显示这段）。
String? coverageLabel(StatsCoverage? coverage) => coverage?.label;

/// 统计页顶部的一句话汇总：`覆盖 2026-10-01 ~ 2026-10-31 · 共 12 条线路方向`。
///
/// [entryCount] 是「线路 × 方向」的行数，不是线路数 —— 同一线路上下行是两条
/// 独立统计，说成「12 条线路」会夸大（`DATA-CONTRACT.md` §2.6 的上下行是两个实体）。
String statsSummaryLabel({required StatsCoverage coverage, required int entryCount}) {
  return '覆盖 ${coverage.label} · 共 $entryCount 条线路方向';
}
