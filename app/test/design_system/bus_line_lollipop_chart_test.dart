// §4.3 折线面积图与棒棒糖图的渲染契约。
//
// 二者都吃 nullable 数据：null → 断线 / 不画点，绝不是 0。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('BusLineAreaChart', () {
    testWidgets('渲染轴标签且不崩', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 320,
            height: 200,
            child: BusLineAreaChart(
              labels: <String>['06', '09', '12', '15'],
              values: <double?>[20, 35, 28, null],
              semanticLabel: '全天行驶耗时',
              valueSuffix: ' 分钟',
            ),
          ),
        ),
      );
      expect(find.text('06'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('语义把节点和「无数据」分开', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 320,
            height: 200,
            child: BusLineAreaChart(
              labels: <String>['06', '09'],
              values: <double?>[20, null],
              semanticLabel: '全天行驶耗时',
              valueSuffix: ' 分钟',
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel(RegExp(r'06.*20 分钟')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp(r'09.*无数据')), findsWidgets);
      handle.dispose();
    });

    testWidgets('全 null 仍渲染、不抛', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 320,
            height: 200,
            child: BusLineAreaChart(
              labels: <String>['a', 'b'],
              values: <double?>[null, null],
              semanticLabel: '空',
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('BusLollipopChart', () {
    testWidgets('渲染每天的点标签，点值进语义', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 320,
            height: 160,
            child: BusLollipopChart(
              labels: <String>['昨天', '周日', '周六'],
              values: <double?>[1015, 1018, 1016],
              valueFormatter: _hhmm,
              semanticLabel: '近 3 日首班',
            ),
          ),
        ),
      );
      expect(find.text('昨天'), findsOneWidget);
      // 点值画在 canvas 上，读屏走语义。
      expect(find.bySemanticsLabel(RegExp(r'昨天.*16:55')), findsWidgets);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('null 值不画点也不写时刻', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 320,
            height: 160,
            child: BusLollipopChart(
              labels: <String>['昨天', '周日'],
              values: <double?>[1015, null],
              valueFormatter: _hhmm,
              semanticLabel: '近 2 日首班',
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel(RegExp(r'昨天.*16:55')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp(r'周日.*无数据')), findsWidgets);
      handle.dispose();
    });
  });
}

String? _hhmm(double minutes) {
  final int m = minutes.round();
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}
