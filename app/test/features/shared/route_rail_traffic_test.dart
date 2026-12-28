// 轨线的**路况配色**与**逐字竖排**。用户 2026-12-12 m18722：
// 「品牌色你妈，绿色是路况，堵车的时候相应的一段就会变红；站名给我改成逐字竖排」。
//
// 两件事分开钉：
// 1. 每一段轨道画的是**那段路的**颜色，不是「离候车站远近」的颜色；
//    没有路况数据时给灰而不是绿 —— 画绿等于宣称畅通（AGENTS.md R2）。
// 2. 站名逐字竖排，一个字一行；超长站名显式留省略号，不假装站名就这么短。
//
// 这里测的是纯函数与 painter 的输入，不是像素：颜色映射错了在真机上一样
// 「看起来有颜色」，只有断言具体 token 才拦得住。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/road_traffic.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';
import 'package:puretransit/features/shared/route/route_rail.dart';

final DateTime now = DateTime.utc(2026, 12, 12, 12);

RoadTrafficSegments segments(List<String> cos) => RoadTrafficSegments.fromRaw(<Object?>[
  for (final String co in cos) <String, Object?>{'co': co, 'speed': 600.0},
])!;

List<Stop> _stops(List<String> names) => <Stop>[
  for (int i = 0; i < names.length; i++)
    Stop(id: 's$i', name: names[i], position: GeoPoint(26.5 + i * 0.001, 106.7), sequence: i + 1),
];

Widget _wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

/// 第 [index] 列现在渲染出来的站名（逐字竖排，读回时拼起来）。
String _renderedName(WidgetTester tester, int index) {
  final Finder glyphs = find.descendant(
    of: find.byKey(railStationNameKey(index)),
    matching: find.byType(Text),
  );
  return tester.widgetList<Text>(glyphs).map((Text t) => t.data ?? '').join();
}

void main() {
  const AppColors colors = AppColors.light;
  final RailTrafficColors palette = RailTrafficColors.from(colors);

  group('路况配色的 token 选择', () {
    test('畅通绿 / 缓行橙 / 拥堵红 / 未知灰，四档互不相同', () {
      expect(palette.of(RoadTraffic.smooth), colors.go);
      // 缓行用专用图形橙，不是文字用的 `warn`（那会画成棕色）。
      expect(palette.of(RoadTraffic.slow), colors.trafficSlow);
      expect(palette.of(RoadTraffic.congested), colors.danger);
      expect(palette.of(RoadTraffic.unknown), colors.railPassive);
      expect(
        <Color>{palette.smooth, palette.slow, palette.congested, palette.unknown}.length,
        4,
        reason: '四档必须是四个不同颜色，否则用户分不出缓行和拥堵',
      );
    });

    test('缓行不得用 warn：那是压暗过的文字色，画成色带会变棕', () {
      // 用户 2026-12-14 第 5 条原话：「橘色你怎么搞成棕色了？」
      expect(palette.of(RoadTraffic.slow), isNot(colors.warn));
      // 亮橙必须比文字琥珀更亮（亮度更高 = 更接近橙色而不是棕色）。
      expect(
        colors.trafficSlow.computeLuminance(),
        greaterThan(colors.warn.computeLuminance()),
        reason: '缓行色带要比文字琥珀更亮，否则就是棕色',
      );
    });

    test('未知不是绿：没有路况数据时不得画成畅通', () {
      expect(palette.of(RoadTraffic.unknown), isNot(palette.of(RoadTraffic.smooth)));
    });

    test('轨道色不得用品牌靛蓝（用户原话「品牌色你妈」）', () {
      for (final RoadTraffic traffic in RoadTraffic.values) {
        expect(palette.of(traffic), isNot(colors.ink));
        expect(palette.of(traffic), isNot(colors.inkContainer));
      }
    });
  });

  group('railSegmentColors 逐段取色', () {
    test('三段各按自己的 co 上色，不按「候车站前后」', () {
      final List<Color> got = railSegmentColors(
        stationCount: 4,
        traffic: segments(<String>['red', 'orange', 'green']),
        colors: palette,
      );

      expect(got, <Color>[colors.danger, colors.trafficSlow, colors.go]);
    });

    test('没有路况时整条都是 unknown 灰，不是绿', () {
      final List<Color> got = railSegmentColors(stationCount: 3, traffic: null, colors: palette);

      expect(got, <Color>[colors.railPassive, colors.railPassive]);
      expect(got, isNot(contains(colors.go)));
    });

    test('段数 = 站数 − 1（1 站无段，0 站无段）', () {
      expect(railSegmentColors(stationCount: 1, traffic: null, colors: palette), isEmpty);
      expect(railSegmentColors(stationCount: 0, traffic: null, colors: palette), isEmpty);
      expect(railSegmentColors(stationCount: 5, traffic: null, colors: palette).length, 4);
    });

    test('路况段数与站数对不上时整条按未知处理（不在中间断开）', () {
      // 3 站本应 2 段，给 3 段 → `alignedTo` 返回 null → 全灰。
      final List<Color> got = railSegmentColors(
        stationCount: 3,
        traffic: segments(<String>['green', 'green', 'green']).alignedTo(3),
        colors: palette,
      );
      expect(got.length, 2, reason: '段数只由站数决定');
      expect(got, everyElement(colors.railPassive), reason: '长度不符就整条不宣称路况');
    });
  });

  group('逐字竖排（单列，超长省略中间）', () {
    test('短站名按字素切成一列', () {
      expect(verticalNameGlyphs('喷水池'), <String>['喷', '水', '池']);
    });

    test('按字素簇切，不把「①」或代理对拆坏', () {
      expect(verticalNameGlyphs('北站①'), <String>['北', '站', '①']);
      expect(verticalNameGlyphs('A😀B'), <String>['A', '😀', 'B']);
    });

    test('正好 10 字仍是完整一列，不加省略号', () {
      expect(verticalNameGlyphs('一二三四五六七八九十'), <String>[
        '一',
        '二',
        '三',
        '四',
        '五',
        '六',
        '七',
        '八',
        '九',
        '十',
      ]);
    });

    test('11 字起省略**中间**：头尾都留，省略号在正中', () {
      final List<String> glyphs = verticalNameGlyphs('一二三四五六七八九十百');
      expect(glyphs.length, maxVerticalRailRows);
      expect(glyphs[5], '…', reason: '省略号在第 6 个位置（前 5 后 4）');
      expect(glyphs.first, '一', reason: '开头必须保留');
      expect(glyphs.last, '百', reason: '结尾必须保留');
      expect(glyphs.join(), '一二三四五…八九十百', reason: '前 5 字 + 省略号 + 后 4 字');
    });

    test('21 字站名：保留头 5 字与尾 4 字，中间省略', () {
      const String longest = '数博大道云博路南（北京积水潭医院贵州医院）';
      final List<String> glyphs = verticalNameGlyphs(longest);
      expect(glyphs.length, maxVerticalRailRows);
      expect(glyphs.join(), '数博大道云…州医院）');
      expect(glyphs.first, '数');
      expect(glyphs.last, '）', reason: '括号结尾不能被砍掉');
      // 不能退化成「前缀 + 省略号」：那是上一版的缺陷。
      expect(glyphs.join(), isNot('数博大道云博…'));
    });

    test('空站名不产出一行空内容', () {
      expect(verticalNameGlyphs(''), isEmpty);
    });

    test('括号类符号在竖排里要旋转 90°', () {
      for (final String glyph in <String>['(', ')', '（', '）']) {
        expect(verticalRotatedGlyphs, contains(glyph));
      }
      expect(verticalRotatedGlyphs, isNot(contains('贵')));
    });
  });

  group('横向轨线的列里真的是竖排', () {
    testWidgets('每个字独占一行，站序仍可单独取到', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(<String>['喷水池', '贵阳北站']),
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      final Finder glyphs = find.descendant(
        of: find.byKey(railStationNameKey(1)),
        matching: find.byType(Text),
      );
      final List<String> data = tester
          .widgetList<Text>(glyphs)
          .map((Text t) => t.data ?? '')
          .toList();
      expect(data, <String>['贵', '阳', '北', '站']);

      // 竖排之后一列里有多个同字深的 Text，站序必须还能按列取到。
      expect(tester.widget<Text>(find.byKey(railStationSequenceKey(1))).data, '2');
      expect(_renderedName(tester, 1), '贵阳北站');
    });

    testWidgets('竖排的字是一个叠一个（下个字在上个字下面）', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(<String>['贵阳北站', '喷水池']),
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      final Finder glyphs = find.descendant(
        of: find.byKey(railStationNameKey(0)),
        matching: find.byType(Text),
      );
      final List<Offset> centers = <Offset>[
        for (final Element element in glyphs.evaluate())
          tester.getRect(find.byWidget(element.widget)).center,
      ];
      for (int i = 1; i < centers.length; i += 1) {
        expect(centers[i].dy, greaterThan(centers[i - 1].dy), reason: '第 ${i + 1} 个字要在上一字下面');
        expect(centers[i].dx, closeTo(centers[0].dx, 0.5), reason: '竖排要同一列，不能歪');
      }
    });
  });
}
