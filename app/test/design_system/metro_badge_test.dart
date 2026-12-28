// `MetroBadge` 的单测。
//
// 这个组件的唯一职责是「把官方地铁线色画准，且色值非法时不崩」。断言三件事：
// 1. 合法六位十六进制被解析成正确 RGB（3 号线的红 `f11b04`）；
// 2. 非法/空色值走中性兜底，不抛异常（数据来自上游，必须有防御）；
// 3. 深浅底色选对前景字色（`39c547` 绿偏亮要配深字，`220eb9` 紫蓝配白字）——
//    地铁标志读不清就失去意义。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/primitives/metro_badge.dart';

void main() {
  group('MetroBadge.colorOf', () {
    test('六位十六进制解析成正确 RGB', () {
      final Color? color = MetroBadge.colorOf('f11b04');
      expect(color, isNotNull);
      expect(color, const Color(0xFFF11B04));
    });

    test('非法长度 / 非十六进制 / 空串一律返回 null（不抛异常）', () {
      expect(MetroBadge.colorOf(''), isNull);
      expect(MetroBadge.colorOf('fff'), isNull);
      expect(MetroBadge.colorOf('1234567'), isNull);
      expect(MetroBadge.colorOf('gggggg'), isNull);
    });
  });

  group('MetroBadge 渲染', () {
    testWidgets('画上线名与官方底色，读屏念「换乘地铁N号线」', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: MetroBadge(metroLine: '3号线', hexColor: 'f11b04'),
            ),
          ),
        ),
      );

      expect(find.text('3号线'), findsOneWidget);
      expect(find.bySemanticsLabel('换乘地铁3号线'), findsOneWidget);

      final Container box = tester.widget<Container>(
        find.descendant(of: find.byType(MetroBadge), matching: find.byType(Container)),
      );
      final BoxDecoration decoration = box.decoration! as BoxDecoration;
      expect(decoration.color, const Color(0xFFF11B04));
    });

    testWidgets('亮绿底配深字、深蓝底配白字（对比度用亮度选）', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: <Widget>[
                MetroBadge(metroLine: '1号线', hexColor: '39c547'),
                MetroBadge(metroLine: '2号线', hexColor: '220eb9'),
              ],
            ),
          ),
        ),
      );

      Color textColor(String label) {
        final Text text = tester.widget<Text>(find.text(label));
        return text.style!.color!;
      }

      // 绿色亮度 > 0.55 → 深字（近黑）；紫蓝亮度低 → 白字。
      expect(textColor('1号线').computeLuminance(), lessThan(0.5));
      expect(textColor('2号线'), Colors.white);
    });

    testWidgets('竖排模式逐字排列，宽度远小于横排（用户 2026-12-13 要求）', (WidgetTester tester) async {
      // 横向轨线的站名是逐字竖排，徽标也竖排后两者节奏一致。
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  MetroBadge(metroLine: '3号线', hexColor: 'f11b04'),
                  MetroBadge(metroLine: '3号线', hexColor: 'f11b04', vertical: true),
                ],
              ),
            ),
          ),
        ),
      );

      // 竖排不再是一个整体 `Text('3号线')`，而是三个单字 Text。
      expect(find.text('3号线'), findsOneWidget, reason: '横排那个仍是整体文本');
      expect(find.text('号'), findsOneWidget);
      expect(find.text('线'), findsOneWidget);
      // 读屏文案不因排版方式改变：两种模式都念「换乘地铁3号线」。
      expect(find.bySemanticsLabel('换乘地铁3号线'), findsNWidgets(2));

      final List<Rect> rects = tester
          .widgetList<MetroBadge>(find.byType(MetroBadge))
          .map((MetroBadge badge) => tester.getRect(find.byWidget(badge)))
          .toList();
      final Rect horizontal = rects[0];
      final Rect vert = rects[1];
      expect(vert.width, lessThan(horizontal.width), reason: '竖排更窄');
      expect(vert.height, greaterThan(horizontal.height), reason: '竖排更高');
    });

    testWidgets('竖排模式下官方底色与前景字色规则不变', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: MetroBadge(metroLine: '1号线', hexColor: '39c547', vertical: true),
            ),
          ),
        ),
      );

      final Container box = tester.widget<Container>(
        find.descendant(of: find.byType(MetroBadge), matching: find.byType(Container)),
      );
      expect((box.decoration! as BoxDecoration).color, const Color(0xFF39C547));
      // 亮绿底上的每个字都用深字。
      final Text first = tester.widget<Text>(find.text('1'));
      expect(first.style!.color!.computeLuminance(), lessThan(0.5));
    });

    testWidgets('非法色值走中性兜底，不崩', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: MetroBadge(metroLine: 'X线', hexColor: 'nothex'),
            ),
          ),
        ),
      );

      expect(find.text('X线'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
