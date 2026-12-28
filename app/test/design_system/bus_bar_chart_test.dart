// `BusBarChart` 原语的渲染契约。
//
// 重点不在像素，而在「空数据/全 null 时不说谎」：柱状图不能因为所有值都是
// null 就退化成一条 0 线；每个 null 槽在语义里要被识别为「无数据」。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('给定标签与数值时渲染对应数量的轴标签', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 320,
          height: 200,
          child: BusBarChart(
            labels: <String>['一', '二', '三'],
            values: <double?>[3, 6, 9],
            semanticLabel: '每日车辆数',
          ),
        ),
      ),
    );

    expect(find.text('一'), findsOneWidget);
    expect(find.text('三'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('语义标签带上每个数据点的可读描述', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 320,
          height: 200,
          child: BusBarChart(
            labels: <String>['10-01', '10-02'],
            values: <double?>[12, null],
            semanticLabel: '每日车辆数',
            valueSuffix: ' 辆',
          ),
        ),
      ),
    );

    // 第二槽是 null，语义里必须能区分「无数据」，不能写成 0 辆。
    expect(find.bySemanticsLabel(RegExp(r'10-01.*12 辆')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp(r'10-02.*无数据')), findsWidgets);
    handle.dispose();
  });

  testWidgets('全为 null 时仍渲染，且不抛异常', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 320,
          height: 200,
          child: BusBarChart(
            labels: <String>['a', 'b'],
            values: <double?>[null, null],
            semanticLabel: '空图',
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('a'), findsOneWidget);
  });

  testWidgets('空标签列表渲染占位而不崩', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 320,
          height: 200,
          child: BusBarChart(labels: <String>[], values: <double?>[], semanticLabel: '无数据'),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  // 只有一天观测时，一根柱会占满整个绘图区宽度，看上去像加载占位。
  // 默认封顶到 [BusBarChart.defaultMaxBarWidth]，需要时仍可传 null 取消。
  testWidgets('柱宽默认封顶，传 null 可取消', (WidgetTester tester) async {
    const BusBarChart capped = BusBarChart(
      labels: <String>['12-09'],
      values: <double?>[7],
      semanticLabel: '逐日车辆数',
    );
    expect(capped.maxBarWidth, BusBarChart.defaultMaxBarWidth);

    const BusBarChart uncapped = BusBarChart(
      labels: <String>['12-09'],
      values: <double?>[7],
      semanticLabel: '逐日车辆数',
      maxBarWidth: null,
    );
    expect(uncapped.maxBarWidth, isNull);
  });
}
