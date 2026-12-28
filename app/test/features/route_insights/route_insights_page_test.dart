// 线路分析页：三块统计的渲染与空态（`docs/UI-DESIGN.md` §4.5、D9）。
//
// 最重要的一条是「没有数据 ≠ 全是 0」：内置包目前两个统计文件的 `routes`
// 都是空的，所以空态才是真实会遇到的状态。
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_insights.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/repositories/insights_repository.dart';
import 'package:puretransit/features/route_insights/route_insights_page.dart';
import 'package:puretransit/features/shared/failure/failure_view.dart';
import 'package:puretransit/features/shared/route/route_badge.dart';

void main() {
  final RouteDirection direction = RouteDirection(
    route: const domain.Route(id: 'r248', name: '248路', displayName: '248'),
    direction: Direction.upper,
    stops: const <Stop>[
      Stop(id: 's1', name: '明珠大道', position: GeoPoint(26.5, 106.6)),
      Stop(id: 's2', name: '贵阳北站', position: GeoPoint(26.6, 106.7)),
    ],
  );

  Widget wrap(InsightsRepository repository) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: RouteInsightsPage(direction: direction, repository: repository),
    );
  }

  testWidgets('包里没有统计时两块都写「未包含此项数据」，并注明版本', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const _FakeInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
    );
    await tester.pumpAndSettle();

    expect(find.text('当前离线统计包未包含此项数据'), findsNWidgets(2));
    expect(find.textContaining('历史统计来自离线数据包'), findsOneWidget);
    // 不能出现一个填满 0 的结论。
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('准点率按时段列出，样本不足写「样本不足」而不是 0%', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FakeInsights(
          RouteInsights(
            packVersion: 'v1',
            punctuality: <PunctualityBucket>[
              PunctualityBucket(
                period: '06:00-10:00',
                samples: 40,
                onTimeRatio: 0.8,
                medianDeviationSeconds: 90,
              ),
              PunctualityBucket(period: '10:00-16:00', samples: 3),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('06:00-10:00'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('样本不足'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

  // 真机上「样本不足」被挤成「样本不 / 足」两行：结论列只有 64dp，而
  // 20dp 的行内 ETA 字号放不下四个汉字。行高超过一行就说明又被折了。
  testWidgets('「样本不足」保持单行，不被窄列折成两行', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FakeInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[PunctualityBucket(period: '06:00-10:00', samples: 0)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final ui.Size size = tester.getSize(find.text('样本不足'));
    // 15/22 的 bodyStrong 单行高 22dp；折成两行是 44dp 以上。
    expect(size.height, lessThan(30));
  });

  testWidgets('出勤区列出中位数与每日观测，并说明不补 0', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const _FakeInsights(
          RouteInsights(
            punctuality: <PunctualityBucket>[],
            attendance: AttendanceStats(
              medianVehiclesPerDay: 8,
              days: <AttendanceDayPoint>[
                AttendanceDayPoint(date: '2026-11-01', vehicles: 8, observations: 100),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('中位 8 辆车/天'), findsOneWidget);
    expect(find.text('8 辆 · 100 条观测'), findsOneWidget);
    expect(find.text('没有观测的日期不列出来，也不补 0。'), findsOneWidget);
  });

  testWidgets('读失败时给出可重试的错误，不显示成空统计', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(_FailingInsights()));
    await tester.pumpAndSettle();

    expect(find.byType(FailureView), findsOneWidget);
    expect(find.text('当前离线统计包未包含此项数据'), findsNothing);
  });

  testWidgets('页签标题带线路徽标与终点站方向', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const _FakeInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RouteBadge), findsOneWidget);
    // 标题说「方向 贵阳北站」（该方向的末站），不是上游编号「上行」：
    // 用户要看的是「这一侧往哪开」（`DATA-CONTRACT.md` §2.6.3）。
    expect(find.textContaining('贵阳北站'), findsWidgets);
    expect(find.textContaining('上行'), findsNothing);
    expect(find.textContaining('下行'), findsNothing);
  });
}

final class _FakeInsights implements InsightsRepository {
  const _FakeInsights(this.value);

  final RouteInsights value;

  @override
  Future<RouteInsights> insightsFor(RouteDirectionKey directionKey) async => value;
}

final class _FailingInsights implements InsightsRepository {
  @override
  Future<RouteInsights> insightsFor(RouteDirectionKey directionKey) async {
    throw Failure.of(ErrorCodes.dbQueryFailed);
  }
}
