/// 路由表本身的测试：路径真的能走到页面，重定向真的会跳。
///
/// 上一份 `route_args_test.dart` 只证明「参数解析对了」，不证明路由表
/// 挂对了。两者是两件事 —— 解析函数写对但 `GoRoute.path` 写错一个字符，
/// 全部参数测试照样绿，真机上一个链接都打不开。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/router/router.dart';

/// 一个把所有页面都换成「页面名 + 参数摘要」的 [RouterPages] 实现。
///
/// 只有这样才能断言「哪个页面被渲染、收到的参数是什么」。真实的
/// `RouterPages` 在 `features/app/` 里，要到第 7 步才可能跑起来
/// （它需要数据库与静态包）。
final class _RecordingPages implements RouterPages {
  _RecordingPages({this.hasFavorites = true});

  @override
  final bool hasFavorites;

  @override
  Widget home(HomeArgs args) => _Probe('home', 'tab=${args.tab.name}');

  @override
  Widget search(SearchArgs args) =>
      _Probe('search', 'mode=${args.mode.name}|q=${args.initialQuery ?? '-'}');

  @override
  Widget settings() => const _Probe('settings', '');

  @override
  Widget about() => const _Probe('about', '');

  @override
  Widget stats() => const _Probe('stats', '');

  @override
  Widget routeMap(RouteDetailArgs args) => _Probe(
    'routeMap',
    'routeId=${args.routeId} dir=${args.direction.name} seq=${args.sequenceAdjustment.name}',
  );

  @override
  Widget routeDetail(RouteDetailArgs args) => _Probe(
    'route',
    'id=${args.routeId}|dir=${args.direction.name}|view=${args.view.name}'
        '|index=${args.stationIndex ?? '-'}|seqAdj=${args.sequenceAdjustment.name}',
  );

  @override
  Widget routeInsights(RouteInsightsArgs args) => _Probe(
    'insights',
    'id=${args.routeId}|dir=${args.direction.name}|tab=${args.tab.name}'
        '|index=${args.stationIndex ?? '-'}',
  );

  @override
  Widget stopDetail(StopDetailArgs args) =>
      _Probe('stop', 'id=${args.stopId}|also=${args.alsoStopIds.join(',')}');

  @override
  Widget compareMap() => const _Probe('compareMap', '');

  @override
  Widget startupLoading() => const _Probe('loading', '');

  @override
  Widget startupFailure(BootstrapStatus bootstrap) =>
      _Probe('failure', 'phase=${bootstrap.phase.name}');
}

class _Probe extends StatelessWidget {
  const _Probe(this.name, this.detail);

  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Text('PROBE:$name|$detail')));
  }
}

Widget _app(GoRouter router) => MaterialApp.router(routerConfig: router);

void main() {
  group('路径 → 页面', () {
    testWidgets('分析切标签保留线路身份、方向和站序，返回后不多压一层', (tester) async {
      final router = TransitRouter.build(
        bootstrap: BootstrapStatus()..markReady(),
        pages: _RecordingPages(),
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();
      const id = 'id-204路';
      unawaited(router.push<void>(TransitRouter.routeDetailAtStation(id, Direction.down, 7)));
      await tester.pumpAndSettle();
      unawaited(router.push<void>(TransitRouter.insightsAtStation(id, Direction.down, 7)));
      await tester.pumpAndSettle();
      for (final tab in InsightsTab.values) {
        unawaited(
          router.replace<void>(TransitRouter.insightsAtStation(id, Direction.down, 7, tab: tab)),
        );
        await tester.pumpAndSettle();
        expect(find.text('PROBE:insights|id=$id|dir=down|tab=${tab.name}|index=7'), findsOneWidget);
      }
      router.pop();
      await tester.pumpAndSettle();
      expect(
        find.text('PROBE:route|id=$id|dir=down|view=rail|index=7|seqAdj=asRequested'),
        findsOneWidget,
      );
      expect(Uri.parse(TransitRouter.insightsAtStation(id, Direction.down, null)).queryParameters, {
        'dir': 'down',
      });
    });

    testWidgets('/ 渲染首页，未给 tab 且有收藏 → 收藏标签', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pump();

      expect(find.text('PROBE:home|tab=favorites'), findsOneWidget);
    });

    testWidgets('没有收藏时 / 打开附近', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(
        bootstrap: bootstrap,
        pages: _RecordingPages(hasFavorites: false),
      );
      await tester.pumpWidget(_app(router));
      await tester.pump();

      expect(find.text('PROBE:home|tab=nearby'), findsOneWidget);
    });

    testWidgets('/search?mode=compare&q=x 走对比模式且忽略 q', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/search?mode=compare&q=248');
      await tester.pumpAndSettle();

      expect(find.text('PROBE:search|mode=compare|q=-'), findsOneWidget);
    });

    testWidgets('/route/:routeId 带上 dir 与 seq（1 基转 0 基）', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(
        bootstrap: bootstrap,
        pages: _RecordingPages(),
        stopCountOf: (String routeId, direction) => 20,
      );
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/route/3%E8%B7%AF?dir=down&seq=5');
      await tester.pumpAndSettle();

      expect(
        find.text('PROBE:route|id=3路|dir=down|view=rail|index=4|seqAdj=asRequested'),
        findsOneWidget,
      );
    });

    test('从 0 基索引构造站点详情路由时 seq 转为 1 基', () {
      expect(
        TransitRouter.routeDetailAtStation('100路', Direction.down, 21),
        '/route/100%E8%B7%AF?dir=down&seq=22',
      );
    });

    test('站点详情路由拒绝负的 0 基索引', () {
      expect(
        () => TransitRouter.routeDetailAtStation('100路', Direction.down, -1),
        throwsArgumentError,
      );
    });

    testWidgets('从站点详情选中第 22 站，跳转后仍落在第 22 站', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(
        bootstrap: bootstrap,
        pages: _RecordingPages(),
        stopCountOf: (String routeId, direction) => 22,
      );
      await tester.pumpWidget(_app(router));
      await tester.pump();

      // 站点详情的 StopDetailLine.stationIndex 是 0 基；/route 的 seq 是 1 基。
      router.go(TransitRouter.routeDetailAtStation('100路', Direction.down, 21));
      await tester.pumpAndSettle();

      expect(
        find.text('PROBE:route|id=100路|dir=down|view=rail|index=21|seqAdj=asRequested'),
        findsOneWidget,
      );
    });

    testWidgets('首站跳线路不会被当成非法站序而退回默认候车站', (WidgetTester tester) async {
      final bootstrap = BootstrapStatus()..markReady();
      final router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      router.go(TransitRouter.routeDetailAtStation('r-100', Direction.upper, 0));
      await tester.pumpAndSettle();
      expect(
        find.text('PROBE:route|id=r-100|dir=upper|view=rail|index=0|seqAdj=asRequested'),
        findsOneWidget,
      );
    });

    testWidgets('seq 越界时页面收到 null 与 outOfRange 原因', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(
        bootstrap: bootstrap,
        pages: _RecordingPages(),
        stopCountOf: (String routeId, direction) => 10,
      );
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/route/3?seq=11');
      await tester.pumpAndSettle();

      expect(
        find.text('PROBE:route|id=3|dir=upper|view=rail|index=-|seqAdj=outOfRange'),
        findsOneWidget,
      );
    });

    testWidgets('dir 缺省时用 lastDirectionOf 提供的上次方向', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(
        bootstrap: bootstrap,
        pages: _RecordingPages(),
        lastDirectionOf: (String routeId) => routeId == '3' ? Direction.down : null,
      );
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/route/3');
      await tester.pumpAndSettle();

      expect(
        find.text('PROBE:route|id=3|dir=down|view=rail|index=-|seqAdj=missing'),
        findsOneWidget,
      );
    });

    testWidgets('/route/:routeId/insights?tab=history', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/route/3/insights?tab=history');
      await tester.pumpAndSettle();

      expect(find.text('PROBE:insights|id=3|dir=upper|tab=history|index=-'), findsOneWidget);
    });

    testWidgets('/stop/:stopId?also= 拆分共站', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/stop/s1?also=s2,s2,s3');
      await tester.pumpAndSettle();

      expect(find.text('PROBE:stop|id=s1|also=s2,s3'), findsOneWidget);
    });

    testWidgets('/settings 直接渲染', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/settings');
      await tester.pumpAndSettle();

      expect(find.text('PROBE:settings|'), findsOneWidget);
    });
  });

  group('启动重定向真的会跳', () {
    testWidgets('unavailable 时直接落在失败页', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()
        ..markUnavailable(
          stage: StartupFailureStage.database,
          failure: Failure.of(ErrorCodes.dbOpenFailed),
        );
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();

      expect(find.text('PROBE:failure|phase=unavailable'), findsOneWidget);
      expect(find.text('PROBE:home|tab=favorites'), findsNothing);
    });

    testWidgets('启动恢复后 refreshListenable 把失败页带回首页', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()
        ..markUnavailable(
          stage: StartupFailureStage.database,
          failure: Failure.of(ErrorCodes.dbOpenFailed),
        );
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();
      expect(find.text('PROBE:failure|phase=unavailable'), findsOneWidget);

      bootstrap.markReady();
      await tester.pumpAndSettle();

      // 这一条是 refreshListenable 有没有接上的直接证据：不接的话
      // 状态变了路由也不动，用户会永远卡在错误页。
      expect(find.text('PROBE:home|tab=favorites'), findsOneWidget);
      expect(find.text('PROBE:failure|phase=unavailable'), findsNothing);
    });
  });

  group('启动完成要换掉启动页', () {
    // 真机复现过：装配全部成功、`markReady()` 也跑完了，界面却永远停在
    // 「正在打开本地数据…」。原因是 `refreshListenable` 只重跑 `redirect`；
    // 停在 `/` 时 redirect 返回 null，路由不重建，`/` 的 builder 里那句
    // `phase == opening` 就再也不会被重新问一次。上一组的
    // 「unavailable → ready」测不到这个，因为那一条是靠 redirect 跳路由生效的。
    testWidgets('同一路径上 opening → ready 会渲染首页', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();
      expect(find.text('PROBE:loading|'), findsOneWidget);

      bootstrap.markReady();
      await tester.pumpAndSettle();

      expect(find.text('PROBE:home|tab=favorites'), findsOneWidget);
      expect(find.text('PROBE:loading|'), findsNothing);
    });

    testWidgets('同一路径上 opening → unavailable 会进失败页', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();
      expect(find.text('PROBE:loading|'), findsOneWidget);

      bootstrap.markUnavailable(
        stage: StartupFailureStage.database,
        failure: Failure.of(ErrorCodes.dbOpenFailed),
      );
      await tester.pumpAndSettle();

      expect(find.text('PROBE:failure|phase=unavailable'), findsOneWidget);
    });
  });

  group('未知路径', () {
    testWidgets('落到 errorBuilder 后回首页并提示', (WidgetTester tester) async {
      final BootstrapStatus bootstrap = BootstrapStatus()..markReady();
      final GoRouter router = TransitRouter.build(bootstrap: bootstrap, pages: _RecordingPages());
      await tester.pumpWidget(_app(router));
      await tester.pump();

      router.go('/definitely-not-a-route');
      await tester.pumpAndSettle();

      expect(find.text('PROBE:home|tab=favorites'), findsOneWidget);
      expect(find.text('页面不存在'), findsOneWidget);
    });
  });
}
