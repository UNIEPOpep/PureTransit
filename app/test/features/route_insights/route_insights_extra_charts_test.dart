// B 部分：三张缺字段图在「有数据」时点亮，「无数据」时保持空态。
//
// fixture 数据不是真实采集结果，只用于证明组件接线正确；真实采集见
// pipeline 那边（不在 flutter test 里联网）。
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
    route: const domain.Route(id: 'r1', name: '1路', displayName: '1'),
    direction: Direction.upper,
    stops: const <Stop>[
      Stop(id: 's1', name: '甲', position: GeoPoint(26.5, 106.6)),
      Stop(id: 's2', name: '乙', position: GeoPoint(26.6, 106.7)),
    ],
  );

  Widget wrap(InsightsRepository repository) => MaterialApp(
    theme: AppTheme.light(),
    home: RouteInsightsPage(direction: direction, repository: repository),
  );

  testWidgets('有行驶耗时段数据时画折线面积图', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FixedInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[],
            travelDurations: <TravelDurationPoint>[
              TravelDurationPoint(period: '06:00-10:00', samples: 46, medianMinutes: 28),
              TravelDurationPoint(period: '10:00-16:00', samples: 3, medianMinutes: 22),
              TravelDurationPoint(period: '16:00-20:00', samples: 50, medianMinutes: 30),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder area = find.byType(BusLineAreaChart);
    expect(area, findsOneWidget);
    final BusLineAreaChart widget = tester.widget<BusLineAreaChart>(area);
    // 第二时段样本不足（<30）→ null 断线，不是 22。
    expect(widget.values[0], 28);
    expect(widget.values[1], isNull);
    expect(widget.values[2], 30);
    // 如实写明样本不足的时段数。
    expect(find.textContaining('有 1 个时段样本不足'), findsOneWidget);
  });

  testWidgets('有首班时刻数据时画棒棒糖图', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FixedInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[],
            firstDepartures: <FirstDeparturePoint>[
              FirstDeparturePoint(date: '2026-12-06', minutesFromMidnight: 1015),
              FirstDeparturePoint(date: '2026-12-07'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder lollipop = find.byType(BusLollipopChart);
    expect(lollipop, findsOneWidget);
    final BusLollipopChart widget = tester.widget<BusLollipopChart>(lollipop);
    expect(widget.values[0], 1015);
    expect(widget.values[1], isNull); // 那天没首班记录 → 不画点
  });

  testWidgets('无这三类数据时不出现图表（保持空态）', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const _FixedInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BusLineAreaChart), findsNothing);
    expect(find.byType(BusLollipopChart), findsNothing);
    expect(find.text('当前离线统计包未包含此项数据'), findsWidgets);
  });
}
