/// 轨线上的车辆标记：**小车图标**，不是车号数字串。
///
/// 真机现场（2026-12-11）：轨线上每辆车画成 `① 贵A12345` 这样一串数字加
/// 汉字，几辆车挨在一起时整行被数字占满，站名被挤到没地方，而「这辆车在哪」
/// 恰恰要靠位置（挂在哪个站上 / 哪个区间里）来读 —— 车号本身对「还要等多久」
/// 没有帮助。
///
/// 改成小车图标后：
/// - 位置仍然由「挂在站上 / 挂在区间比例处」表达（不变）；
/// - 车号进 `Tooltip` 与读屏文案（要看的人拿得到，不占版面）；
/// - ①/② 名次徽标保留 —— 那是「哪辆车先到」，与车号无关。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';
import 'package:puretransit/features/shared/route/route_rail.dart';

List<Stop> _stops(int count) => <Stop>[
  for (int i = 0; i < count; i++)
    Stop(id: 's$i', name: '站点$i', position: GeoPoint(26.5 + i * 0.001, 106.7), sequence: i + 1),
];

/// 一辆在 [stationIndex] 站的车。
Vehicle _vehicle({required int stationIndex, String busNumber = '贵A12345'}) => Vehicle(
  busNumber: busNumber,
  status: VehicleStatus.arrived,
  statusTypeRaw: '1',
  position: GeoPoint(26.5 + stationIndex * 0.001, 106.7),
  observedAt: DateTime.utc(2026, 12, 3, 12),
  stationIndex: stationIndex,
);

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

  group('车辆用小车图标表达', () {
    testWidgets('纵向轨线上车辆显示小车图标，不把车号铺成正文', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[_vehicle(stationIndex: 2)],
        etaLabels: <int, String>{2: '6 分钟'},
      );
      await _pump(tester, RouteRail(model: model, orientation: RailOrientation.vertical));

      expect(find.byIcon(Icons.directions_bus), findsWidgets, reason: '车辆要有一个能一眼认出是车的图形');
    });

    testWidgets('车号仍可拿到：进 Tooltip，不占版面', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[_vehicle(stationIndex: 2, busNumber: '贵A99999')],
        etaLabels: <int, String>{2: '6 分钟'},
      );
      await _pump(tester, RouteRail(model: model, orientation: RailOrientation.vertical));

      final Finder tooltip = find.byTooltip(RegExp('贵A99999'));
      expect(tooltip, findsWidgets, reason: '要看车号的人应该能拿到，只是不该铺在轨线正文里');
    });

    testWidgets('横向轨线上也是小车图标', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[_vehicle(stationIndex: 2)],
        etaLabels: <int, String>{2: '6 分钟'},
      );
      await _pump(tester, RouteRail(model: model, orientation: RailOrientation.horizontal));

      expect(find.byIcon(Icons.directions_bus), findsWidgets);
    });

    testWidgets('车号为空时不画空 Tooltip，也不显示「位置不可用」以外的废话', (WidgetTester tester) async {
      // 上游偶尔不给车号（`docs/DATA-CONTRACT.md` §6.1）。这时只画图标，
      // 不要出现一个提示内容为空的 Tooltip。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[_vehicle(stationIndex: 2, busNumber: '')],
        etaLabels: <int, String>{2: '6 分钟'},
      );
      await _pump(tester, RouteRail(model: model, orientation: RailOrientation.vertical));

      expect(find.byIcon(Icons.directions_bus), findsWidgets);
      expect(
        find.byWidgetPredicate((Widget w) => w is Tooltip && (w.message ?? '').trim().isEmpty),
        findsNothing,
        reason: '空 Tooltip 会在长按后弹一个白框，比没有更糟',
      );
    });
  });
}
