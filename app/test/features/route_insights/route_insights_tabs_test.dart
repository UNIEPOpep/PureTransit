// 线路分析页的三个子页（`docs/UI-DESIGN.md` §4.3、D9）。
//
// 设计里最硬的一条是「**三个子页始终保留，信息架构不随数据变化**」：
// 统计包是空的（内置包 `stats/*.json` 的 `routes` 都是空数组），但用户
// 仍然应该看到三个标签、能切过去、能读到「这一项数据没有」而不是「这个
// 功能不存在」。所以这里既要测有数据的分支，也要测空态。
//
// 「线路概况」不依赖统计包 —— 它的数据全在线路静态数据里，所以它是唯一
// 在空包下也必须有内容的子页。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_insights.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart';
import 'package:puretransit/domain/repositories/insights_repository.dart';
import 'package:puretransit/features/route_insights/route_insights_page.dart';
import 'package:puretransit/features/shared/failure/failure_view.dart';
import 'package:puretransit/features/shared/route/route_badge.dart';
import 'package:puretransit/router/route_args.dart';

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

const Stop _s1 = Stop(id: 's1', name: '明珠大道', position: GeoPoint(26.5, 106.6));
const Stop _s2 = Stop(id: 's2', name: '市西路', position: GeoPoint(26.55, 106.65));
const Stop _s3 = Stop(id: 's3', name: '贵阳北站', position: GeoPoint(26.6, 106.7));

final RouteDirection _upper = RouteDirection(
  route: const domain.Route(id: 'r248', name: '248路', displayName: '248', firstLast: '06:20-21:00'),
  direction: Direction.upper,
  stops: const <Stop>[_s1, _s2, _s3],
);

final RouteDirection _down = RouteDirection(
  route: const domain.Route(id: 'r248', name: '248路', displayName: '248', firstLast: '06:30-21:30'),
  direction: Direction.down,
  stops: const <Stop>[_s3, _s1],
);

/// 目录里除了 248 的上下行，只让「市西路」这一站多出两条别的线路
/// （2 路、3 路），其余站没有换乘。
///
/// 248 自己也要进索引 —— 否则 `transfersAt` 不知道哪个线路名是「自己」，
/// 会把 2 路、3 路算进自己的换乘数里。
StopTransferIndex _transfers() {
  return StopTransferIndex.fromDirections(<RouteDirection>[
    _upper,
    _down,
    RouteDirection(
      route: const domain.Route(id: 'r2', name: '2路', displayName: '2'),
      direction: Direction.upper,
      stops: const <Stop>[Stop(id: 't1', name: '市西路', position: GeoPoint(26.55, 106.65))],
    ),
    RouteDirection(
      route: const domain.Route(id: 'r3', name: '3路', displayName: '3'),
      direction: Direction.upper,
      stops: const <Stop>[Stop(id: 't2', name: '市西路', position: GeoPoint(26.55, 106.65))],
    ),
  ]);
}

void main() {
  Widget wrap(
    InsightsRepository repository, {
    InsightsTab initialTab = InsightsTab.eta,
    ValueChanged<InsightsTab>? onTabChanged,
    VoidCallback? onOpenSettings,
  }) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: RouteInsightsPage(
        direction: _upper,
        otherDirection: _down,
        repository: repository,
        transfers: _transfers(),
        initialTab: initialTab,
        onTabChanged: onTabChanged,
        onOpenSettings: onOpenSettings,
      ),
    );
  }

  group('三个子页始终保留', () {
    testWidgets('页签栏始终有到站分析 / 历史发车 / 线路概况三项', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
      );
      await tester.pumpAndSettle();

      expect(find.text('到站分析'), findsOneWidget);
      expect(find.text('历史发车'), findsOneWidget);
      expect(find.text('线路概况'), findsOneWidget);
    });

    testWidgets('统计包完全为空时三个页签仍然都在（信息架构不随数据变化）', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const _FakeInsights(RouteInsights.empty())));
      await tester.pumpAndSettle();

      expect(find.text('到站分析'), findsOneWidget);
      expect(find.text('历史发车'), findsOneWidget);
      expect(find.text('线路概况'), findsOneWidget);
      // 空包下概况子页仍可打开（它不依赖统计包）。
      await tester.tap(find.text('线路概况'));
      await tester.pumpAndSettle();
      expect(find.textContaining('明珠大道'), findsWidgets);
    });

    testWidgets('initialTab=overview 直接打开概况子页', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights.empty()), initialTab: InsightsTab.overview),
      );
      await tester.pumpAndSettle();

      // 概况页才有的内容：两个方向的站数。
      expect(find.textContaining('3 站'), findsWidgets);
    });

    testWidgets('点页签会回报 onTabChanged（让它能同步到 URL）', (WidgetTester tester) async {
      final List<InsightsTab> reported = <InsightsTab>[];
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights.empty()), onTabChanged: reported.add),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('历史发车'));
      await tester.pumpAndSettle();
      expect(reported, <InsightsTab>[InsightsTab.history]);
    });
  });

  group('到站分析子页', () {
    testWidgets('空统计时准点率与出勤各写一次「未包含此项数据」并注明版本', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
      );
      await tester.pumpAndSettle();

      expect(find.text('当前离线统计包未包含此项数据'), findsNWidgets(2));
      expect(find.textContaining('历史统计来自离线数据包'), findsOneWidget);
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
  });

  group('历史发车子页', () {
    testWidgets('空包时说明没有发车时刻数据，并给出前往设置的入口', (WidgetTester tester) async {
      bool opened = false;
      await tester.pumpWidget(
        wrap(
          const _FakeInsights(RouteInsights.empty()),
          initialTab: InsightsTab.history,
          onOpenSettings: () => opened = true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('发车'), findsWidgets);
      expect(find.text('当前离线统计包未包含此项数据'), findsOneWidget);
      await tester.tap(find.text('前往设置'));
      expect(opened, isTrue);
    });

    testWidgets('不显示「该日无发车记录」——那是「确认那天没车」，我们没有这个数据', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights.empty()), initialTab: InsightsTab.history),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('该日无发车记录'), findsNothing);
    });
  });

  group('线路概况子页', () {
    testWidgets('两个方向的起终点与站数列出', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights.empty()), initialTab: InsightsTab.overview),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('明珠大道'), findsWidgets);
      expect(find.textContaining('贵阳北站'), findsWidgets);
      expect(find.textContaining('3 站'), findsWidgets);
      expect(find.textContaining('2 站'), findsWidgets);
    });

    testWidgets('首末班拆成「首 X · 末 Y」', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights.empty()), initialTab: InsightsTab.overview),
      );
      await tester.pumpAndSettle();

      expect(find.text('首 06:20 · 末 21:00'), findsOneWidget);
      expect(find.text('首 06:30 · 末 21:30'), findsOneWidget);
    });

    testWidgets('静态包路径：线路级 firstLast 为 null 时读方向级首末班（48 路真机回归）', (WidgetTester tester) async {
      final RouteDirection byDirection = RouteDirection(
        route: const domain.Route(id: 'r48', name: '48路', displayName: '48'),
        direction: Direction.upper,
        stops: const <Stop>[_s1, _s2, _s3],
        firstTime: '06:30',
        lastTime: '20:00',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RouteInsightsPage(
            direction: byDirection,
            repository: const _FakeInsights(RouteInsights.empty()),
            initialTab: InsightsTab.overview,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('首 06:30 · 末 20:00'), findsOneWidget);
      expect(find.text('首末班未知'), findsNothing);
    });

    testWidgets('方向级缺一端时回退线路级原文，不拼半条', (WidgetTester tester) async {
      final RouteDirection half = RouteDirection(
        route: const domain.Route(
          id: 'r248',
          name: '248路',
          displayName: '248',
          firstLast: '06:20-21:00',
        ),
        direction: Direction.upper,
        stops: const <Stop>[_s1, _s2, _s3],
        firstTime: '06:30',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RouteInsightsPage(
            direction: half,
            repository: const _FakeInsights(RouteInsights.empty()),
            initialTab: InsightsTab.overview,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('首 06:20 · 末 21:00'), findsOneWidget);
      expect(find.textContaining('06:30'), findsNothing);
    });

    testWidgets('折叠的站点列表标出每站换乘几条', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const _FakeInsights(RouteInsights.empty()), initialTab: InsightsTab.overview),
      );
      await tester.pumpAndSettle();

      // 市西路有 2 路、3 路两条别的线。
      expect(find.textContaining('换乘 2 条'), findsWidgets);
      // 明珠大道与贵阳北站只有本线停靠（下行同站不算换乘）。
      expect(find.textContaining('换乘 0 条'), findsWidgets);
    });

    testWidgets('首末班格式认不出时原样显示，不拼假结构', (WidgetTester tester) async {
      final RouteDirection odd = RouteDirection(
        route: const domain.Route(id: 'r248', name: '248路', displayName: '248', firstLast: '全天运营'),
        direction: Direction.upper,
        stops: const <Stop>[_s1, _s2, _s3],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RouteInsightsPage(
            direction: odd,
            otherDirection: _down,
            repository: const _FakeInsights(RouteInsights.empty()),
            transfers: _transfers(),
            initialTab: InsightsTab.overview,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('全天运营'), findsOneWidget);
      expect(find.textContaining('首 全'), findsNothing);
    });

    testWidgets('没有另一方向时只画一个方向，不编第二个', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RouteInsightsPage(
            direction: _upper,
            repository: const _FakeInsights(RouteInsights.empty()),
            transfers: _transfers(),
            initialTab: InsightsTab.overview,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('3 站'), findsWidgets);
      // 下行只有 2 站；没传就不该出现。
      expect(find.textContaining('方向未知'), findsNothing);
    });
  });

  testWidgets('页签标题带线路徽标与终点站方向', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const _FakeInsights(RouteInsights(punctuality: <PunctualityBucket>[]))),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RouteBadge), findsOneWidget);
    expect(find.textContaining('贵阳北站'), findsWidgets);
  });
}
