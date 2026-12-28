// 组合根的 toast 通道：必须在 `MaterialApp` **之下**取 messenger。
//
// 2026-12-17 真机测试：站点详情页勾两条线路点「在地图上对比
// （2）」，页面毫无反应。logcat 里是 ——
//
//   The specific widget that could not find a ScaffoldMessenger ancestor was: AppRoot
//   #3 BusToast.show (package:puretransit/design_system/primitives/bus_feedback.dart:116)
//   #4 _AppRootState.initState.<anonymous closure> (package:puretransit/features/app/app_root.dart:111)
//   #5 _LivePages._compareOnMap (package:puretransit/features/app/app_root.dart:696)
//
// `initState` 里捕获的 `context` 在 `MaterialApp` 之上，`ScaffoldMessenger.of`
// 直接抛断言；异常把 `_compareOnMap` 后面的 `_go(compareMap)` 一起吞了。
// 用户看到的就是「对比按钮点了没反应」。
//
// 这里钉住两件事：① `BusToast.showThrough` 能在真实 `MaterialApp` 下工作；
// ② `BusToast.show` 拿 `MaterialApp` 之上的 context 确实会抛 —— 前者存在的
// 理由就是后者。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart';

void main() {
  testWidgets('toast 走 scaffoldMessengerKey 时能弹出来', (WidgetTester tester) async {
    final GlobalKey<ScaffoldMessengerState> key = GlobalKey<ScaffoldMessengerState>();

    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: key,
        theme: AppTheme.light(),
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    final ScaffoldMessengerState? messenger = key.currentState;
    expect(messenger, isNotNull, reason: 'scaffoldMessengerKey 应在首帧后就有 state');

    BusToast.showThrough(messenger!, '已加入对比，第 1 条');
    await tester.pump();

    expect(find.text('已加入对比，第 1 条'), findsOneWidget);
  });

  testWidgets('拿 MaterialApp 之上的 context 取 messenger 会抛 —— 这就是要绕开它的理由', (
    WidgetTester tester,
  ) async {
    late BuildContext above;
    await tester.pumpWidget(
      Builder(
        builder: (BuildContext context) {
          above = context;
          return MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: SizedBox.shrink()),
          );
        },
      ),
    );

    expect(() => ScaffoldMessenger.of(above), throwsFlutterError);
  });
}
