// 分析页「到站分析」子页的图形化：出勤逐日柱状图 + 准点率时段柱图。
//
// 重点仍是 R2：样本不足的时段在准点率柱图里必须是「无柱」（null），
// 不能画成 0% 的柱。出勤的每日车辆数是真实字段，逐日画柱。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_insights.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/repositories/insights_repository.dart';
import 'package:puretransit/features/route_insights/route_insights_page.dart';

final class _FixedInsights implements InsightsRepository {
  const _FixedInsights(this.value);
  final RouteInsights value;

  @override
  Future<RouteInsights> insightsFor(RouteDirectionKey directionKey) async => value;
}

void main() {
  final RouteDirection direction = RouteDirection(
    route: const domain.Route(id: 'r248', name: '248路', displayName: '248'),
    direction: Direction.upper,
    stops: const <Stop>[
      Stop(id: 's1', name: '明珠大道', position: GeoPoint(26.5, 106.6)),
      Stop(id: 's2', name: '贵阳北站', position: GeoPoint(26.6, 106.7)),
    ],
  );

  Widget wrap(InsightsRepository repository) => MaterialApp(
    theme: AppTheme.light(),
    home: RouteInsightsPage(direction: direction, repository: repository),
  );

  testWidgets('出勤有多日观测时画出逐日柱状图', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FixedInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[],
            attendance: AttendanceStats(
              medianVehiclesPerDay: 8,
              days: <AttendanceDayPoint>[
                AttendanceDayPoint(date: '2026-11-01', vehicles: 8, observations: 100),
                AttendanceDayPoint(date: '2026-11-02', vehicles: 6, observations: 90),
                AttendanceDayPoint(date: '2026-11-03', vehicles: 10, observations: 120),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder chart = find.byType(BusBarChart);
    expect(chart, findsOneWidget);
    final BusBarChart widget = tester.widget<BusBarChart>(chart);
    expect(widget.values, <double?>[8, 6, 10]);
    // 每日明细仍在（图表是补充，不替换文字）。
    expect(find.text('8 辆 · 100 条观测'), findsOneWidget);
  });

  testWidgets('准点率画出时段柱图，样本不足的时段是 null 而非 0', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FixedInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[
              PunctualityBucket(period: '06:00-10:00', samples: 40, onTimeRatio: 0.8),
              PunctualityBucket(period: '10:00-16:00', samples: 3),
              PunctualityBucket(period: '16:00-20:00', samples: 50, onTimeRatio: 0.65),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder chart = find.byType(BusBarChart);
    expect(chart, findsOneWidget);
    final BusBarChart widget = tester.widget<BusBarChart>(chart);
    // 中间桶样本不足 → null（不画柱），不是 0。
    expect(widget.values[0], 0.8);
    expect(widget.values[1], isNull);
    expect(widget.values[2], 0.65);
    // 仍不出现「0%」。
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('准点率全空时不画柱图（保持空态）', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const _FixedInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
    );
    await tester.pumpAndSettle();

    // 只有出勤块可能是空态；准点率空时应只有 BusEmpty，不出现柱图。
    expect(find.byType(BusBarChart), findsNothing);
    expect(find.text('当前离线统计包未包含此项数据'), findsWidgets);
  });
}
