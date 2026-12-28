// 地图页「实时路况」开关。
//
// 用户 2026-12-18 原话：「地图页喊你做的标准/卫星底图切换呢？实时路况开关呢？」
// —— 底图切换 2026-12-11 就有了，路况一直是「画上去但关不掉」。
//
// 这里钉住三件事：
// 1. 开关存在且能点；
// 2. 关掉之后**整层不挂**（不是留一个空图层装样子）；
// 3. 关掉再打开能回来 —— 关掉不等于以后都不给。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/shared/map/layers/route_traffic_layer.dart';

void main() {
  Future<void> pumpMap(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: MapPage(hasMapKeyOverride: true)));
    await tester.pump();
  }

  testWidgets('默认开着：路况层挂在地图上', (WidgetTester tester) async {
    await pumpMap(tester);

    expect(find.text('线路路况'), findsOneWidget);
    expect(find.byType(RouteTrafficLayer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点一下关掉：整层不画，再点回来', (WidgetTester tester) async {
    await pumpMap(tester);

    await tester.tap(find.text('线路路况'));
    await tester.pump();
    expect(find.byType(RouteTrafficLayer), findsNothing, reason: '关掉后不应留空图层');
    // 按钮本身必须还在：藏起来会让人找不到重新打开的入口。
    expect(find.text('线路路况'), findsOneWidget);

    await tester.tap(find.text('线路路况'));
    await tester.pump();
    expect(find.byType(RouteTrafficLayer), findsOneWidget);
  });

  testWidgets('开关带开关语义，读屏能说出当前状态', (WidgetTester tester) async {
    await pumpMap(tester);

    // 按语义标签找，不按 Text 找：Text 自己是独立节点，没有 tap 动作，
    // 断言它会得到「missing actions: [tap]」这种与实现无关的失败。
    final Finder toggle = find.bySemanticsLabel('线路路况');
    expect(toggle, findsOneWidget);
    expect(
      tester.getSemantics(toggle),
      matchesSemantics(
        label: '线路路况',
        value: '已开启',
        isButton: true,
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
      ),
    );

    await tester.tap(find.text('线路路况'));
    await tester.pump();
    expect(tester.getSemantics(find.bySemanticsLabel('线路路况')).value, '已关闭');
  });
}
