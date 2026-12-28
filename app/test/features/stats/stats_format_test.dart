// 统计页文案口径（`docs/ai/TASKS.md` T5.3）。
//
// 这一层是红线落点，必须逐条锁死：
// - 样本不足 → 「样本不足（n=x / 需 N）」，**绝不**出现 0%/100%；
// - 出勤中位数 null → 「数据不足」，不是「0 辆」；
// - 逐日行写「辆」，不写「配车数 / 出勤率」。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/domain/entities/route_insights.dart';
import 'package:puretransit/domain/entities/stats_overview.dart';
import 'package:puretransit/features/stats/stats_format.dart';

void main() {
  group('punctualityRatioLabel', () {
    test('样本够且有比率 → 百分比', () {
      const PunctualityBucket bucket = PunctualityBucket(
        period: '06:00-10:00',
        samples: 42,
        onTimeRatio: 0.81,
      );
      expect(punctualityRatioLabel(bucket, minSamples: 30), '81%');
    });

    test('样本不足 → 样本不足（n=x / 需 N），且不含任何百分号', () {
      const PunctualityBucket bucket = PunctualityBucket(period: '10:00-16:00', samples: 12);
      final String label = punctualityRatioLabel(bucket, minSamples: 30);
      expect(label, '样本不足（n=12 / 需 30）');
      // 关键红线：不能被渲染成一个比率。数字 12 与「需 30」是样本量，不是结论。
      expect(label.contains('%'), isFalse);
    });

    test('样本为 0 → 样本不足（n=0 / 需 30），仍不是 0%', () {
      const PunctualityBucket bucket = PunctualityBucket(period: '20:00-24:00', samples: 0);
      final String label = punctualityRatioLabel(bucket, minSamples: 30);
      expect(label, '样本不足（n=0 / 需 30）');
      expect(label.contains('%'), isFalse);
    });

    test('样本够但包没给比率 → 如实说无结论，不补 0%', () {
      const PunctualityBucket bucket = PunctualityBucket(
        period: '16:00-20:00',
        samples: 40,
        undecidedSamples: 40,
      );
      final String label = punctualityRatioLabel(bucket, minSamples: 30);
      expect(label, '样本 40 条，无准点结论');
      expect(label.contains('%'), isFalse);
    });

    test('门槛由调用方传入：包里说 50 就按 50 判', () {
      const PunctualityBucket bucket = PunctualityBucket(
        period: '06:00-10:00',
        samples: 40,
        onTimeRatio: 0.9,
      );
      // 同一份数据，门槛抬高后由「有结论」变成「样本不足」。
      expect(punctualityRatioLabel(bucket, minSamples: 30), '90%');
      expect(punctualityRatioLabel(bucket, minSamples: 50), '样本不足（n=40 / 需 50）');
    });
  });

  group('attendanceMedianLabel', () {
    test('有中位数 → 「中位 N 辆/天」', () {
      expect(attendanceMedianLabel(12), '中位 12 辆/天');
    });

    test('null → 「数据不足」，不是「0 辆」', () {
      final String label = attendanceMedianLabel(null);
      expect(label, '数据不足');
      expect(label.contains('0'), isFalse);
      expect(label.contains('辆'), isFalse);
    });
  });

  group('attendanceDayLabel', () {
    test('yyyy-mm-dd → 「MM-DD · N 辆 · M 条观测」', () {
      const AttendanceDayPoint day = AttendanceDayPoint(
        date: '2026-10-01',
        vehicles: 12,
        observations: 340,
      );
      expect(attendanceDayLabel(day), '10-01 · 12 辆 · 340 条观测');
    });

    test('日期串异常（非 10 位）原样带出，不截断成错日期', () {
      const AttendanceDayPoint day = AttendanceDayPoint(
        date: '2026-10',
        vehicles: 3,
        observations: 20,
      );
      expect(attendanceDayLabel(day), '2026-10 · 3 辆 · 20 条观测');
    });
  });

  group('coverage / summary 文案', () {
    test('StatsCoverage.label 是 yyyy-mm-dd ~ yyyy-mm-dd', () {
      final StatsCoverage coverage = StatsCoverage(
        from: DateTime.utc(2026, 10, 1),
        to: DateTime.utc(2026, 10, 31),
      );
      expect(coverage.label, '2026-10-01 ~ 2026-10-31');
      expect(coverage.days, 31);
    });

    test('coverageLabel(null) → null（调用方走整页空态）', () {
      expect(coverageLabel(null), isNull);
    });

    test('顶部汇总说「线路方向」条数，不说「线路」条数', () {
      final StatsCoverage coverage = StatsCoverage(
        from: DateTime.utc(2026, 10, 1),
        to: DateTime.utc(2026, 10, 31),
      );
      expect(
        statsSummaryLabel(coverage: coverage, entryCount: 12),
        '覆盖 2026-10-01 ~ 2026-10-31 · 共 12 条线路方向',
      );
    });
  });

  group('stats_overview 语义', () {
    test('StatsOverview.none：coverage 为 null，hasCoverage 为 false', () {
      expect(StatsOverview.none.coverage, isNull);
      expect(StatsOverview.none.hasCoverage, isFalse);
    });

    test('有覆盖区间但无行：hasCoverage 为 true、isEmpty 为 true（两种空要能区分）', () {
      final StatsOverview overview = StatsOverview(
        coverage: StatsCoverage(from: DateTime.utc(2026, 10, 1), to: DateTime.utc(2026, 10, 2)),
        minSamples: 30,
      );
      expect(overview.hasCoverage, isTrue);
      expect(overview.isEmpty, isTrue);
    });

    test('默认样本门槛常量是契约默认值 30', () {
      expect(defaultStatsMinSamples, 30);
    });
  });
}
