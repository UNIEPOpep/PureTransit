/// 返回栈：详情页压栈，返回回到来源列表。
///
/// 真机缺陷（2026-12-11）：搜索页点一条线路进详情，按返回直接回首页 ——
/// 搜索词与结果列表都没了。根因是所有跳转都走 `router.go()`（替换整个栈）。
/// `navigation_intent_test.dart` 钉了判定规则，这里钉**判定真的落到栈上**：
/// 压进去之后 pop 一次要回到来源页，而不是回到首页。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:puretransit/router/router.dart';

final class _Pages implements RouterPages {
  @override
  bool get hasFavorites => true;

  @override
  Widget home(HomeArgs args) => const _Probe('home');

  @override
  Widget search(SearchArgs args) => const _Probe('search');

  @override
  Widget settings() => const _Probe('settings');

  @override
  Widget about() => const _Probe('about');

  @override
  Widget stats() => const _Probe('stats');

  @override
  Widget routeDetail(RouteDetailArgs args) => const _Probe('route');

  @override
  Widget routeInsights(RouteInsightsArgs args) => const _Probe('insights');

  @override
  Widget routeMap(RouteDetailArgs args) => const _Probe('routeMap');

  @override
  Widget stopDetail(StopDetailArgs args) => const _Probe('stop');

  @override
  Widget compareMap() => const _Probe('compareMap');

  @override
  Widget startupLoading() => const _Probe('loading');

  @override
  Widget startupFailure(BootstrapStatus bootstrap) => const _Probe('failure');
}

class _Probe extends StatelessWidget {
  const _Probe(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Text('PROBE:$name')));
}

Future<GoRouter> _router(WidgetTester tester) async {
  final GoRouter router = TransitRouter.build(
    bootstrap: BootstrapStatus()..markReady(),
    pages: _Pages(),
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('关于页可从首页直达，也可以从设置进入后返回设置', (tester) async {
    final router = await _router(tester);
    for (final source in ['home', 'settings']) {
      if (source == 'settings') router.go('/settings');
      await tester.pumpAndSettle();
      unawaited(router.push<void>('/about'));
      await tester.pumpAndSettle();
      expect(find.text('PROBE:about'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('PROBE:$source'), findsOneWidget);
    }
  });

  testWidgets('搜索页压入线路详情，返回回到搜索页', (WidgetTester tester) async {
    final GoRouter router = await _router(tester);

    router.go('/search');
    await tester.pumpAndSettle();
    expect(find.text('PROBE:search'), findsOneWidget);

    // 详情页用 push（`navigation_intent.dart` 判定为 pushDetail）。
    unawaited(router.push<Object?>('/route/248路?dir=upper'));
    await tester.pumpAndSettle();
    expect(find.text('PROBE:route'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('PROBE:search'), findsOneWidget, reason: '返回必须回到搜索页，不能回首页');
    expect(find.text('PROBE:home'), findsNothing);
  });

  testWidgets('站点详情也压栈，返回回到来源页', (WidgetTester tester) async {
    final GoRouter router = await _router(tester);

    router.go('/search');
    await tester.pumpAndSettle();

    unawaited(router.push<Object?>('/stop/s248?also=s202'));
    await tester.pumpAndSettle();
    expect(find.text('PROBE:stop'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('PROBE:search'), findsOneWidget);
  });

  testWidgets('顶层页面之间用 go 替换栈，不堆返回层', (WidgetTester tester) async {
    final GoRouter router = await _router(tester);

    router.go('/settings');
    await tester.pumpAndSettle();
    expect(find.text('PROBE:settings'), findsOneWidget);

    router.go('/stats');
    await tester.pumpAndSettle();
    expect(find.text('PROBE:stats'), findsOneWidget);

    // 顶层替换过栈：pop 回到首页（GoRouter 的根），不是回设置页。
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('PROBE:settings'), findsNothing, reason: '顶层页面互相切换不该在栈里越堆越深');
  });
}
