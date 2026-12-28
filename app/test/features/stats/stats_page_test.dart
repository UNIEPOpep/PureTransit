// 统计页渲染与四条红线（`docs/ai/TASKS.md` T5.3）。
//
// `docs/ai/TASKS.md` 点名的四条必须覆盖：
// 1. `samples < min_samples` → 渲染「样本不足」，**不出现** `0`/`0%` 的准点率；
// 2. `punctualityBuckets` 无记录 → 空态文案，不是空列表或「0 条」；
// 3. `coverage` 为 `null` → 整页「本包不含统计数据」；
// 4. 中位数为 `null`（`days` 为空）→ 显示「数据不足」，不是「0 辆」。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route_insights.dart';
import 'package:puretransit/domain/entities/stats_overview.dart';
import 'package:puretransit/domain/repositories/stats_repository.dart';
import 'package:puretransit/features/stats/stats_page.dart';

/// 固定返回一份 [StatsOverview] 的仓储。
final class _FakeStats implements StatsRepository {
  _FakeStats(this.value);

  final StatsOverview value;

  @override
  Future<StatsOverview> overview() async => value;
}

/// 读失败。
final class _FailingStats implements StatsRepository {
  @override
  Future<StatsOverview> overview() async {
    throw Failure.of(ErrorCodes.dbQueryFailed);
  }
}

final StatsCoverage _october = StatsCoverage(
  from: DateTime.utc(2026, 10, 1),
  to: DateTime.utc(2026, 10, 31),
);

Widget _wrap(StatsRepository repository, {VoidCallback? onOpenSettings}) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: StatsPage(repository: repository, onOpenSettings: onOpenSettings),
  );
}

void main() {
  testWidgets('coverage 为 null → 整页「本包不含统计数据」，不给空图表/零行', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(_FakeStats(StatsOverview.none), onOpenSettings: () {}));
    await tester.pumpAndSettle();

    expect(find.text('本包不含统计数据'), findsOneWidget);
    // 不出现任何比率或「0 条」。
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining('0 条'), findsNothing);
    // 空态给「前往设置」出口。
    expect(find.text('前往设置'), findsOneWidget);
  });

  testWidgets('samples < min_samples → 「样本不足」，不出现 0%/任何百分比', (WidgetTester tester) async {
    final StatsOverview overview = StatsOverview(
      coverage: _october,
      minSamples: 30,
      packVersion: '2026.12.09',
      entries: <RouteStatsEntry>[
        const RouteStatsEntry(
          routeName: '248路',
          direction: Direction.upper,
          buckets: <PunctualityBucket>[PunctualityBucket(period: '06:00-10:00', samples: 12)],
        ),
      ],
    );

    await tester.pumpWidget(_wrap(_FakeStats(overview)));
    await tester.pumpAndSettle();

    expect(find.text('样本不足（n=12 / 需 30）'), findsOneWidget);
    // 红线：样本不足不得渲染成 0% 或任何比率。
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('punctualityBuckets 无记录 → 空态文案，不是空列表或「0 条」', (WidgetTester tester) async {
    final StatsOverview overview = StatsOverview(
      coverage: _october,
      minSamples: 30,
      entries: <RouteStatsEntry>[
        const RouteStatsEntry(
          routeName: '248路',
          direction: Direction.upper,
          // 只有出勤、没有准点率桶。
          attendance: AttendanceStats(medianVehiclesPerDay: 9),
        ),
      ],
    );

    await tester.pumpWidget(_wrap(_FakeStats(overview)));
    await tester.pumpAndSettle();

    expect(find.text('本包没有这条方向的准点率'), findsOneWidget);
    expect(find.textContaining('0 条'), findsNothing);
  });

  testWidgets('中位数为 null（days 空）→ 「数据不足」，不是「0 辆」', (WidgetTester tester) async {
    final StatsOverview overview = StatsOverview(
      coverage: _october,
      minSamples: 30,
      entries: <RouteStatsEntry>[
        const RouteStatsEntry(
          routeName: '248路',
          direction: Direction.down,
          attendance: AttendanceStats(),
        ),
      ],
    );

    await tester.pumpWidget(_wrap(_FakeStats(overview)));
    await tester.pumpAndSettle();

    expect(find.text('数据不足'), findsOneWidget);
    expect(find.textContaining('0 辆'), findsNothing);
    expect(find.text('没有逐日观测记录'), findsOneWidget);
  });

  testWidgets('有覆盖区间但没有任何线路统计行 → 页级空态，区别于「包不含统计」', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(_FakeStats(StatsOverview(coverage: _october, minSamples: 30))));
    await tester.pumpAndSettle();

    expect(find.text('本包没有线路统计'), findsOneWidget);
    // 不能说成「本包不含统计数据」（那是 coverage 为 null 的说法）。
    expect(find.text('本包不含统计数据'), findsNothing);
  });

  testWidgets('正常一屏：覆盖汇总、准点率 81%、出勤中位与逐日行', (WidgetTester tester) async {
    final StatsOverview overview = StatsOverview(
      coverage: _october,
      minSamples: 30,
      packVersion: '2026.12.09',
      entries: const <RouteStatsEntry>[
        RouteStatsEntry(
          routeName: '248路',
          direction: Direction.upper,
          buckets: <PunctualityBucket>[
            PunctualityBucket(period: '06:00-10:00', samples: 42, onTimeRatio: 0.81),
          ],
          attendance: AttendanceStats(
            medianVehiclesPerDay: 12,
            days: <AttendanceDayPoint>[
              AttendanceDayPoint(date: '2026-10-01', vehicles: 12, observations: 340),
            ],
          ),
        ),
      ],
    );

    await tester.pumpWidget(_wrap(_FakeStats(overview)));
    await tester.pumpAndSettle();

    expect(find.textContaining('覆盖 2026-10-01 ~ 2026-10-31'), findsOneWidget);
    expect(find.text('81%'), findsOneWidget);
    expect(find.text('中位 12 辆/天'), findsOneWidget);
    expect(find.text('10-01 · 12 辆 · 340 条观测'), findsOneWidget);
    // 底部注明版本。
    expect(find.textContaining('2026.12.09'), findsOneWidget);
  });

  testWidgets('读失败 → FailureView 且带重试', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(_FailingStats()));
    await tester.pumpAndSettle();

    expect(find.textContaining('重试'), findsWidgets);
    expect(find.text('本包不含统计数据'), findsNothing);
  });
}
