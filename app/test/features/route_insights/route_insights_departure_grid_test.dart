// 历史发车时段网格（§4.3）：包内有 departurePeriods 时渲染网格，
// 没有时保持「未包含此项数据」空态。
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
import 'package:puretransit/router/route_args.dart' show InsightsTab;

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
    home: RouteInsightsPage(
      direction: direction,
      repository: repository,
      initialTab: InsightsTab.history,
    ),
  );

  testWidgets('有逐班时段数据时渲染网格与班次', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FixedInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[],
            departurePeriods: <DeparturePeriod>[
              DeparturePeriod(
                label: '06:00-07:00',
                departures: <String>['06:10', '06:40'],
                medianIntervalMinutes: 30,
              ),
              DeparturePeriod(label: '07:00-08:00', departures: <String>['07:10']),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('06:00-07:00 · 2 班 · 中位间隔 30 分钟'), findsOneWidget);
    expect(find.textContaining('07:00-08:00 · 1 班'), findsOneWidget);
    expect(find.text('06:10'), findsOneWidget);
    expect(find.text('06:40'), findsOneWidget);
    expect(find.text('07:10'), findsOneWidget);
    // 有数据时不应再显示空态兜底文案。
    expect(find.text('当前离线统计包未包含此项数据'), findsNothing);
  });

  testWidgets('没有逐班数据时历史子页保持空态', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const _FixedInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
    );
    await tester.pumpAndSettle();

    expect(find.text('当前离线统计包未包含此项数据'), findsOneWidget);
  });
}
