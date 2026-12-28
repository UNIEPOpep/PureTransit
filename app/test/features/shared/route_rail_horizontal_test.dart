// 横向轨线的渲染测试。`docs/UI-DESIGN.md` §4.2 / D6。
//
// 横向是**默认**形态（D6），但此前实现里默认值写的是纵向，横向分支只是
// 把站名排成一行、不画圆点与轨道。这里的断言钉住设计稿要求的三件事：
// 站序、圆点轨道、候车站区分；以及「位置不可用的车必须留一行说明」。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/metro_link.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';
import 'package:puretransit/features/shared/route/route_rail.dart';

final DateTime now = DateTime.utc(2026, 12, 8, 12);

List<Stop> _stops(int count) => <Stop>[
  for (int i = 0; i < count; i++)
    Stop(id: 's$i', name: '站$i', position: GeoPoint(26.5 + i * 0.001, 106.7), sequence: i + 1),
];

/// 第 [index] 列现在渲染出来的站名（逐字竖排，读回时拼起来）。
String _renderedName(WidgetTester tester, int index) {
  final Finder glyphs = find.descendant(
    of: find.byKey(railStationNameKey(index)),
    matching: find.byType(Text),
  );
  return tester.widgetList<Text>(glyphs).map((Text t) => t.data ?? '').join();
}

Widget _wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('RouteRail 默认朝向', () {
    testWidgets('不传 orientation 时是横向（D6 的默认，不是纵向）', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: _stops(4), boardingIndex: 1, now: now);
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      // 横向轨线的可横向滚动容器存在；纵向版没有。
      expect(
        find.byWidgetPredicate(
          (Widget w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
        ),
        findsOneWidget,
      );
    });

    testWidgets('显式传纵向时不出现横向滚动容器', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: _stops(4), boardingIndex: 1, now: now);
      await tester.pumpWidget(
        _wrap(RouteRail(model: model, orientation: RailOrientation.vertical)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (Widget w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
        ),
        findsNothing,
      );
    });
  });

  group('横向轨线的站点列（§4.2 的图）', () {
    testWidgets('每站显示 1 基站序（与 STATIONORDER 同口径）', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: _stops(3), boardingIndex: 0, now: now);
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      // 站名逐字竖排后，站名里的「1」与站序「1」是两段同文案 Text，
      // 所以按列 key 取站序，不用 findByText。
      expect(tester.widget<Text>(find.byKey(railStationSequenceKey(0))).data, '1');
      expect(tester.widget<Text>(find.byKey(railStationSequenceKey(1))).data, '2');
      expect(tester.widget<Text>(find.byKey(railStationSequenceKey(2))).data, '3');
    });

    testWidgets('站名逐字竖排：每个字一行，短站名一个字都不截', (WidgetTester tester) async {
      // 用户 2026-12-12：「站名给我改成逐字竖排」。掌上公交/trackr 的横向轨线
      // 都是竖排单字 —— 横排折行会让相邻两站的站名在视觉上连成一片。
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: '喷水池', position: GeoPoint(26.5, 106.7), sequence: 1),
          const Stop(id: 'b', name: '贵阳北站', position: GeoPoint(26.51, 106.7)),
        ],
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      // 一个字一个 Text，纵向叠起来（本质是「每字一行」）。
      final Finder glyphs = find.descendant(
        of: find.byKey(railStationNameKey(1)),
        matching: find.byType(Text),
      );
      expect(tester.widgetList<Text>(glyphs).map((Text t) => t.data).toList(), <String>[
        '贵',
        '阳',
        '北',
        '站',
      ]);
      // 拼起来就是完整站名，没有省略号。
      expect(_renderedName(tester, 1), '贵阳北站');
      expect(find.textContaining('…'), findsNothing);
    });

    testWidgets('21 字站名单列到底，省略中间、保留头尾', (WidgetTester tester) async {
      // 包内最长站名 21 字（「数博大道云博路南（北京积水潭医院贵州医院）」）。
      // 用户 2026-12-13：「学掌上公交，省略中间不能省略一头一尾」——
      // 单列到底（不再分列，分列会让读者把两列交错念），超出 10 行就
      // 保留前 5 字 + 省略号 + 后 4 字。
      const String longest = '数博大道云博路南（北京积水潭医院贵州医院）';
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: '市政府', position: GeoPoint(26.5, 106.7), sequence: 1),
          const Stop(id: 'b', name: longest, position: GeoPoint(26.51, 106.7)),
        ],
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      // 单列：只有 1 个 Column 装字，且行数 = 10（上限）。
      final Finder column = find.byKey(railStationNameKey(1));
      final List<Element> verticals = find
          .descendant(of: column, matching: find.byType(Column))
          .evaluate()
          .toList();
      expect(verticals.length, 1, reason: '不再分列');

      final Finder glyphs = find.descendant(of: column, matching: find.byType(Text));
      final List<String> shown = tester
          .widgetList<Text>(glyphs)
          .map((Text t) => t.data ?? '')
          .toList();
      expect(shown.length, maxVerticalRailRows);
      expect(shown.join(), '数博大道云…州医院）');
      expect(shown.first, '数', reason: '开头保留');
      expect(shown.last, '）', reason: '结尾（括号）保留');
      expect(shown, contains('…'), reason: '截断必须留省略号，不能假装站名就这么短');
    });

    testWidgets('短站名一个字都不省，也不出省略号', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: '喷水池', position: GeoPoint(26.5, 106.7), sequence: 1),
        ],
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();
      expect(_renderedName(tester, 0), '喷水池');
      expect(find.textContaining('…'), findsNothing);
    });

    testWidgets('竖排的括号要旋转 90°（用户：「还有括号方向」）', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: '甘荫塘（广东）', position: GeoPoint(26.5, 106.7), sequence: 1),
        ],
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      final Finder column = find.byKey(railStationNameKey(0));
      // 两个括号各包在一个 RotatedBox 里；其余字直接是 Text。
      final Finder rotated = find.descendant(of: column, matching: find.byType(RotatedBox));
      expect(rotated, findsNWidgets(2), reason: '（ 与 ）都要旋转');
      for (final Element element in rotated.evaluate()) {
        expect((element.widget as RotatedBox).quarterTurns, 1);
      }
      // 站名本身仍完整。
      expect(_renderedName(tester, 0), '甘荫塘（广东）');
    });

    testWidgets('地铁换乘标志贴在站名右侧，不挂在站名下方', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: '轨道甘荫塘站', position: GeoPoint(26.5, 106.7), sequence: 1),
        ],
        boardingIndex: 0,
        now: now,
        metroLinks: <int, List<MetroLink>>{
          1: <MetroLink>[
            const MetroLink(stationSequence: 1, metroLine: '3号线', metroColor: 'f11b04'),
          ],
        },
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      // 站名那一列（只包字的 Column）与标志的矩形对比：标志必须整体在
      // 字的右边，且顶边与第一行字对齐（不垂直居中到 7 行站名的中间）。
      final Finder glyphColumn = find
          .descendant(of: find.byKey(railStationNameKey(0)), matching: find.byType(Column))
          .first;
      final Rect name = tester.getRect(glyphColumn);
      final Rect badge = tester.getRect(find.byType(MetroBadge));
      expect(badge.left, greaterThanOrEqualTo(name.right - 1), reason: '标志在站名右边');
      expect(badge.top, closeTo(name.top, 4), reason: '标志从站名第一行开始，不垂直居中');
    });

    testWidgets('按视觉顺序（自上而下、自右往左读列）拼出来就是完整站名', (WidgetTester tester) async {
      // 这条是防「花心溪②行分政站中」那类错误：控件树顺序与视觉阅读顺序
      // 必须一致地还原出站名。用 10 字站名排成 2 列（5+5）。
      const String name = '花溪行政中心②分站';
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: name, position: GeoPoint(26.5, 106.7), sequence: 1),
        ],
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      final Finder glyphs = find.descendant(
        of: find.byKey(railStationNameKey(0)),
        matching: find.byType(Text),
      );
      final List<(Rect, String)> placed = <(Rect, String)>[
        for (final Element element in glyphs.evaluate())
          (tester.getRect(find.byWidget(element.widget)), (element.widget as Text).data ?? ''),
      ];
      // 阅读顺序：先按列从右到左，列内从上到下。
      placed.sort(((Rect, String) a, (Rect, String) b) {
        final int byColumn = b.$1.left.compareTo(a.$1.left);
        return byColumn != 0 ? byColumn : a.$1.top.compareTo(b.$1.top);
      });
      expect(placed.map(((Rect, String) e) => e.$2).join(), name);
    });

    testWidgets('长站名不撑出 RenderFlex 溢出（轨线高度按竖排行数实算）', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: <Stop>[
          const Stop(id: 'a', name: '喷水池', position: GeoPoint(26.5, 106.7), sequence: 1),
          const Stop(id: 'b', name: '市一医龙洞堡院区', position: GeoPoint(26.51, 106.7)),
          const Stop(id: 'c', name: '贵阳北站①站台(BRT)', position: GeoPoint(26.52, 106.7)),
        ],
        boardingIndex: 0,
        now: now,
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();
      // pumpAndSettle 会因 RenderFlex overflow 抛异常，能 settle 完即无溢出。
      expect(tester.takeException(), isNull);
    });

    testWidgets('横向也显示 ETA 短文案（只给站名等于把结论拿掉）', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        etaLabels: <int, String>{1: '6 分钟'},
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      expect(find.text('6 分钟'), findsOneWidget);
    });

    testWidgets('位置不可用的车在横向也留一行说明', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          Vehicle(
            busNumber: 'A1',
            status: VehicleStatus.moving,
            statusTypeRaw: '2',
            position: const GeoPoint(26.5005, 106.7),
            // 9 分钟前的观测超过 5 分钟，不再是实时位置（DATA-CONTRACT §7.2）。
            observedAt: now.subtract(const Duration(minutes: 9)),
            stationIndex: 0,
          ),
        ],
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      expect(find.text('A1 · 位置不可用'), findsOneWidget);
    });

    testWidgets('点站点回调带 0 基索引', (WidgetTester tester) async {
      final List<int> taps = <int>[];
      final RailModel model = buildRailModel(stops: _stops(4), boardingIndex: 0, now: now);
      await tester.pumpWidget(
        _wrap(RouteRail(model: model, onStopTap: (int index) => taps.add(index))),
      );
      await tester.pumpAndSettle();

      // 横向轨线第 3 列（站序 3 = 索引 2）。按列的站序 key 点，不用 findByText
      // ——「站点2」逐字竖排后其中的「2」也是一段 Text。
      await tester.tap(find.byKey(railStationSequenceKey(2)));
      await tester.pumpAndSettle();

      expect(taps, contains(2));
    });

    testWidgets('空站表不画骨架，如实说没有站点数据', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: const <Stop>[], boardingIndex: null, now: now);
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      expect(find.text('没有站点数据'), findsOneWidget);
    });
  });

  // `docs/UI-DESIGN.md` §4.2「交互 — 切换候车站」：「点任意站点，给选择触感；
  // 轨线把该站滚到居中」。两件事分开测：触感是点的时候发生，滚动是候车站
  // 变了之后发生（换向带过来的站序也要居中）。
  group('切换候车站后的反馈', () {
    testWidgets('带第 42 站进详情，第一帧就显示该列，不从始发站滑过去', (tester) async {
      final model = buildRailModel(stops: _stops(50), boardingIndex: 41, now: now);
      await tester.pumpWidget(_wrap(SizedBox(width: 378, child: RouteRail(model: model))));

      final viewport = tester.getRect(find.byType(RouteRail));
      final column = tester.getRect(find.byKey(railStationColumnKey(41)));
      expect(column.center.dx, closeTo(viewport.center.dx, 0.5));
      expect(tester.getRect(find.byKey(railStationColumnKey(0))).right, lessThan(viewport.left));
    });

    testWidgets('带终点站进来时最后一列完整可见，短线和未选站不偏移', (tester) async {
      for (final (count, index) in [(44, 43), (3, 2), (44, null)]) {
        final model = buildRailModel(stops: _stops(count), boardingIndex: index, now: now);
        await tester.pumpWidget(_wrap(SizedBox(width: 360, child: RouteRail(model: model))));
        final viewport = tester.getRect(find.byType(RouteRail));
        final column = tester.getRect(find.byKey(railStationColumnKey(index ?? 0)));
        expect(column.left, greaterThanOrEqualTo(viewport.left));
        expect(column.right, lessThanOrEqualTo(viewport.right));
        if (count < 4 || index == null) {
          expect(tester.getRect(find.byKey(railStationColumnKey(0))).left, viewport.left);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('把新的候车站滚到视口中线附近', (WidgetTester tester) async {
      final RailModel first = buildRailModel(stops: _stops(30), boardingIndex: 0, now: now);
      await tester.pumpWidget(_wrap(RouteRail(model: first)));
      await tester.pumpAndSettle();

      final Finder scrollable = find.byWidgetPredicate(
        (Widget w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      );
      expect(tester.widget<SingleChildScrollView>(scrollable).controller?.offset ?? 0, 0);

      // 换到第 20 站：视口里原本只看得到前七八站。
      final RailModel second = buildRailModel(stops: _stops(30), boardingIndex: 20, now: now);
      await tester.pumpWidget(_wrap(RouteRail(model: second)));
      await tester.pumpAndSettle();

      final column = tester.getCenter(find.byKey(railStationColumnKey(20)));
      expect(column.dx, closeTo(tester.getCenter(scrollable).dx, 0.5));
    });

    testWidgets('候车站没变时不滚动，避免每次 ETA 刷新都把轨线拽走', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: _stops(30), boardingIndex: 10, now: now);
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();
      final Finder scrollable = find.byWidgetPredicate(
        (Widget w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      );
      await tester.drag(scrollable, const Offset(-180, 0));
      await tester.pumpAndSettle();
      final station = find.byKey(railStationColumnKey(10));
      final double before = tester.getCenter(station).dx;
      expect(before, lessThan(tester.getCenter(scrollable).dx - 100));

      // 同一候车站，只是时间往前走（模拟下一次轮询）。
      await tester.pumpWidget(
        _wrap(
          RouteRail(
            model: buildRailModel(stops: _stops(30), boardingIndex: 10, now: now),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(station).dx, before);
    });
  });

  group('站点列对齐', () {
    testWidgets('各列站序的顶边在同一条线上（内容长短不一时也不高低起伏）', (WidgetTester tester) async {
      // 第 2 站挂地铁换乘标志、站名也更长 —— 列内容比邻居高。
      // Row 默认 center 对齐时，高的一列会往上下两头长，站序就跟着上浮。
      const List<Stop> stops = <Stop>[
        Stop(id: 's0', name: '短', position: GeoPoint(26.5, 106.7), sequence: 1),
        Stop(id: 's1', name: '中等长度站名', position: GeoPoint(26.501, 106.7), sequence: 2),
        Stop(id: 's2', name: '特别长长长长长长长站名', position: GeoPoint(26.502, 106.7), sequence: 3),
      ];
      final RailModel model = buildRailModel(
        stops: stops,
        boardingIndex: 1,
        now: now,
        metroLinks: const <int, List<MetroLink>>{
          2: <MetroLink>[
            MetroLink(stationSequence: 2, metroLine: '3号线', metroColor: 'f11b04'),
            MetroLink(stationSequence: 2, metroLine: '1号线', metroColor: '39c547'),
          ],
        },
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      final List<double> tops = <double>[
        for (int i = 0; i < stops.length; i++)
          tester.getRect(find.byKey(railStationSequenceKey(i))).top,
      ];
      expect(tops[1], closeTo(tops[0], 0.5), reason: '站序必须在同一高度');
      expect(tops[2], closeTo(tops[0], 0.5), reason: '带地铁标志的列也不能上浮');
    });
  });

  group('横向区间箭头方向', () {
    // 修 2026-12-11（用户 m15418 第 4 条「死箭头方向不对」）：原来两条线都
    // 往上收，合起来是个朝下的「v」，在横向轨线上看不出往哪开。这条把
    // 「尖点在右侧」钉住 —— 只有方向对，箭头才有意义。
    test('尖点落在两条线尾的右侧（朝右指，不是朝下）', () {
      final List<(Offset, Offset)> segments = horizontalRailArrowSegments(100, 27);
      expect(segments, hasLength(2));
      final Offset tip = segments[0].$2;
      final Offset upperStart = segments[0].$1;
      final Offset lowerStart = segments[1].$2;
      expect(tip, segments[1].$1, reason: '两段必须共用同一个尖点');
      expect(tip.dx, greaterThan(upperStart.dx), reason: '尖点在上线段的右边');
      expect(tip.dx, greaterThan(lowerStart.dx), reason: '尖点在下线段的右边');
      // 朝下会表现为尖点的 dy 比两端都大；这里必须相反。
      expect(tip.dy, greaterThan(upperStart.dy));
      expect(tip.dy, lessThan(lowerStart.dy));
    });

    test('arm 决定开口大小，尖点始终在中心线右侧一个 arm', () {
      final List<(Offset, Offset)> segments = horizontalRailArrowSegments(50, 27, arm: 5);
      expect(segments[0].$2.dx, 55);
      expect(segments[0].$1, const Offset(45, 22));
      expect(segments[1].$2, const Offset(45, 32));
    });
  });
}
