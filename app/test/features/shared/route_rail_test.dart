// `RouteRail` 的组件测试。`docs/UI-DESIGN.md` §4.2。
//
// 重点不是「画出来好不好看」（那归 golden），而是三条语义：
// 站行可读屏、候车站被标出、没匹配上的车辆不出现 ①/②。
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';
import 'package:puretransit/features/shared/route/route_rail.dart';

List<Stop> _stops(int count) => <Stop>[
  for (int i = 0; i < count; i++)
    Stop(id: 's$i', name: '站点$i', position: GeoPoint(26.5 + i * 0.001, 106.7), sequence: i + 1),
];

/// 横向轨线里第 [index] 列现在渲染出来的站名（逐字竖排，读回时拼起来）。
///
/// 逐字竖排之后完整站名不再是任何单个 `Text.data`，所以断言只能按列读字素。
/// 这条 helper 就是「用户在这列看到的那串字」，与实现细节（几个 Text）解耦。
String _renderedName(WidgetTester tester, int index) {
  final Finder glyphs = find.descendant(
    of: find.byKey(railStationNameKey(index)),
    matching: find.byType(Text),
  );
  return tester.widgetList<Text>(glyphs).map((Text t) => t.data ?? '').join();
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

void main() {
  final DateTime now = DateTime.utc(2026, 12, 3, 12);

  group('RouteRail', () {
    testWidgets('按站序渲染站名，候车站被标出', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: _stops(3), boardingIndex: 1, now: now);
      await _pump(tester, RouteRail(model: model));

      expect(_renderedName(tester, 0), '站点0');
      expect(_renderedName(tester, 1), '站点1');
      expect(_renderedName(tester, 2), '站点2');

      final SemanticsNode node = tester.getSemantics(find.byKey(railStationNameKey(1)));
      expect(node.label, '第 2 站 站点1，当前候车站');
    });

    for (final RailOrientation orientation in RailOrientation.values) {
      testWidgets('$orientation 读屏可在完整站名节点换站和长按，动作各触发一次', (WidgetTester tester) async {
        final List<int> taps = <int>[];
        final List<int> longPresses = <int>[];
        await _pump(
          tester,
          RouteRail(
            model: buildRailModel(stops: _stops(3), boardingIndex: 0, now: now),
            orientation: orientation,
            onStopTap: taps.add,
            onStopLongPress: longPresses.add,
          ),
        );
        final SemanticsNode node = tester.getSemantics(find.bySemanticsLabel('第 2 站 站点1'));
        expect(node.label, '第 2 站 站点1');
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(node.getSemanticsData().hasAction(SemanticsAction.longPress), isTrue);
        final SemanticsOwner? owner = node.owner;
        owner?.performAction(node.id, SemanticsAction.tap);
        owner?.performAction(node.id, SemanticsAction.longPress);
        await tester.pump();
        expect(taps, <int>[1]);
        expect(longPresses, <int>[1]);
      });
    }

    testWidgets('点站行回调 0 基索引', (WidgetTester tester) async {
      final List<int> taps = <int>[];
      final RailModel model = buildRailModel(stops: _stops(3), boardingIndex: null, now: now);
      await _pump(tester, RouteRail(model: model, onStopTap: (int index) => taps.add(index)));

      await tester.tap(find.byKey(railStationNameKey(2)));
      await tester.pump();

      expect(taps, <int>[2]);
    });

    testWidgets('长按站行也回调', (WidgetTester tester) async {
      final List<int> longPresses = <int>[];
      final RailModel model = buildRailModel(stops: _stops(2), boardingIndex: 0, now: now);
      await _pump(
        tester,
        RouteRail(model: model, onStopLongPress: (int index) => longPresses.add(index)),
      );

      await tester.longPress(find.byKey(railStationNameKey(0)));
      await tester.pump();

      expect(longPresses, <int>[0]);
    });

    testWidgets('站行显示 ETA 短文案', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        etaLabels: <int, String>{1: '6 分钟'},
      );
      await _pump(tester, RouteRail(model: model));

      expect(find.text('6 分钟'), findsOneWidget);
    });

    testWidgets('空站表给出空态而不是空白', (WidgetTester tester) async {
      final RailModel model = buildRailModel(stops: const <Stop>[], boardingIndex: null, now: now);
      await _pump(tester, RouteRail(model: model));

      expect(find.text('没有站点数据'), findsOneWidget);
    });

    testWidgets('车号匹配时显示 ①/②', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        boardingEta: StopEta(
          stationIndex: 2,
          availability: EtaAvailability.available,
          estimates: <ArrivalEstimate>[
            ArrivalEstimate(
              p10: const Duration(minutes: 3),
              p50: const Duration(minutes: 4),
              p90: const Duration(minutes: 6),
              confidence: Confidence.medium,
              basis: EtaBasis.upstreamPoint,
              computedAt: now,
              busNumber: 'A1',
            ),
          ],
        ),
        vehicles: <Vehicle>[_vehicle(bus: 'A1', index: 0, status: VehicleStatus.arrived)],
      );
      await _pump(tester, RouteRail(model: model));

      expect(find.text('①'), findsOneWidget);
    });

    testWidgets('车号没匹配上时不出现 ①/②', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        vehicles: <Vehicle>[_vehicle(bus: 'B9', index: 0, status: VehicleStatus.arrived)],
      );
      await _pump(tester, RouteRail(model: model));

      expect(find.text('①'), findsNothing);
      expect(find.text('②'), findsNothing);
    });

    testWidgets('过期车辆的位置说明可见', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        vehicles: <Vehicle>[
          Vehicle(
            busNumber: 'A1',
            status: VehicleStatus.moving,
            statusTypeRaw: '2',
            position: const GeoPoint(26.5005, 106.7),
            observedAt: now.subtract(const Duration(minutes: 9)),
            stationIndex: 0,
          ),
        ],
      );
      await _pump(tester, RouteRail(model: model));

      // 过期的车不画位置，但**必须**留一行说明「位置不可用」，
      // 否则用户会以为这班车不存在了（§4.2 / DATA-CONTRACT §7.2）。
      expect(find.text('A1 · 位置不可用'), findsOneWidget);
      expect(model.vehicles.single.placement, isNull);
    });
  });
}

Vehicle _vehicle({required String bus, required int index, required VehicleStatus status}) =>
    Vehicle(
      busNumber: bus,
      status: status,
      statusTypeRaw: status == VehicleStatus.arrived ? '0' : '2',
      position: const GeoPoint(26.5005, 106.7),
      observedAt: DateTime.utc(2026, 12, 3, 12),
      stationIndex: index,
    );
