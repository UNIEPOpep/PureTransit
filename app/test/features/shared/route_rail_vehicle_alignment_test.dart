// 横向轨线的「车图标必须落在它所在的站上」。
//
// 2026-12-12 用户 m17337：「错位的车辆图标你觉得好看吗？？」真机实测：
// 第 2 站的站名中心在 x=96，而挂在第 2 站的车图标中心在 x=104 —— 整整偏了
// 一个 `AppSpacing.sm`。根因是站点列用 `left: -AppSpacing.sm` 抵消滚动容器的
// 水平 padding，而轨线 painter 与车辆标记用的是 Stack 局部坐标、没有抵消，
// 于是圆点、箭头、车图标三者一起比站名右移 8dp。
//
// 这里钉两件事：
// 1. 车图标中心与该站站名中心重合（用户能直接看见的那条）；
// 2. 轨线圆心坐标由**一个**公共函数给出，painter 与车辆标记都用它，
//    不再各自算一遍（否则下次改列宽又会分叉）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';
import 'package:puretransit/features/shared/route/route_rail.dart';

final DateTime now = DateTime.utc(2026, 12, 8, 12);

List<Stop> _stops(int count) => <Stop>[
  for (int i = 0; i < count; i++)
    Stop(id: 's$i', name: '站$i', position: GeoPoint(26.5 + i * 0.001, 106.7), sequence: i + 1),
];

Widget _wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('横向轨线的圆心坐标', () {
    test('圆心 = 列序号 × 列宽 + 半列宽', () {
      expect(horizontalRailCenterX(0, 64), 32);
      expect(horizontalRailCenterX(1, 64), 96);
      expect(horizontalRailCenterX(3, 64), 224);
    });
  });

  group('车辆图标与所属站点对齐', () {
    // 48 路第 5 站：看的是小车本身的位置，不能把左侧的排名一起算进中心。
    for (final bool arrived in <bool>[true, false]) {
      testWidgets(arrived ? '带①的到站车正对第 5 站' : '带②的在途车仍在第 4 至 5 站的四分之一处', (
        WidgetTester tester,
      ) async {
        final List<Stop> stops = _stops(10);
        RailModel model(int? boarding) => buildRailModel(
          stops: stops,
          boardingIndex: boarding,
          now: now,
          boardingEta: boarding == null
              ? null
              : StopEta(
                  stationIndex: boarding,
                  availability: EtaAvailability.available,
                  estimates: <ArrivalEstimate>[
                    for (final String number in <String>[if (!arrived) '007642', '007643'])
                      ArrivalEstimate(
                        p10: Duration.zero,
                        p50: const Duration(minutes: 1),
                        p90: const Duration(minutes: 2),
                        confidence: Confidence.medium,
                        basis: EtaBasis.upstreamPoint,
                        computedAt: now,
                        busNumber: number,
                      ),
                  ],
                ),
          vehicles: <Vehicle>[
            Vehicle(
              busNumber: '007643',
              status: arrived ? VehicleStatus.arrived : VehicleStatus.moving,
              statusTypeRaw: arrived ? '0' : '2',
              position: arrived ? stops[4].position : const GeoPoint(26.50325, 106.7),
              observedAt: now,
              stationIndex: 4,
            ),
          ],
        );

        // 先不选站，再像截图一样选第 5 站，等自动居中结束后量实际渲染位置。
        Future<void> show(int? boarding) async {
          await tester.pumpWidget(
            _wrap(SizedBox(width: 388, child: RouteRail(model: model(boarding)))),
          );
          await tester.pumpAndSettle();
        }

        await show(null);
        await show(4);
        final Finder rank = find.text(arrived ? '①' : '②');
        expect(rank, findsOneWidget);
        final Rect bus = tester.getRect(find.byIcon(Icons.directions_bus));
        final double from = tester.getCenter(find.byKey(railStationColumnKey(3))).dx;
        final double to = tester.getCenter(find.byKey(railStationColumnKey(4))).dx;
        expect(bus.center.dx, closeTo(arrived ? to : from + (to - from) / 4, 0.5));
        expect(tester.getRect(rank).right, lessThanOrEqualTo(bus.left));
        expect(find.byTooltip('007643'), findsOneWidget);
      });
    }

    testWidgets('第 2 站的车图标中心与该站站名中心重合', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[
          Vehicle(
            busNumber: 'A1',
            status: VehicleStatus.arrived,
            statusTypeRaw: '1',
            position: const GeoPoint(26.5001, 106.7),
            observedAt: now,
            stationIndex: 1,
          ),
        ],
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      // 站名逐字竖排后，一列里是 N 个单字 Text；整列的中心才是「这一站」。
      final double nameCenter = tester.getRect(find.byKey(railStationColumnKey(1))).center.dx;
      final double iconCenter = tester.getRect(find.byIcon(Icons.directions_bus)).center.dx;
      expect(iconCenter, closeTo(nameCenter, 0.5), reason: '车图标必须落在它所在的那一站正上方，不能偏出半列');
    });

    testWidgets('第 1 站与第 3 站的车图标各自与本站对齐', (WidgetTester tester) async {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[
          Vehicle(
            busNumber: 'A1',
            status: VehicleStatus.arrived,
            statusTypeRaw: '1',
            position: const GeoPoint(26.5000, 106.7),
            observedAt: now,
            stationIndex: 0,
          ),
          Vehicle(
            busNumber: 'B2',
            status: VehicleStatus.arrived,
            statusTypeRaw: '1',
            position: const GeoPoint(26.5002, 106.7),
            observedAt: now,
            stationIndex: 2,
          ),
        ],
      );
      await tester.pumpWidget(_wrap(RouteRail(model: model)));
      await tester.pumpAndSettle();

      final List<double> iconCenters = <double>[
        for (final Element element in find.byIcon(Icons.directions_bus).evaluate())
          tester.getRect(find.byWidget(element.widget)).center.dx,
      ]..sort();
      expect(iconCenters.length, 2);
      expect(
        iconCenters[0],
        closeTo(tester.getRect(find.byKey(railStationColumnKey(0))).center.dx, 0.5),
      );
      expect(
        iconCenters[1],
        closeTo(tester.getRect(find.byKey(railStationColumnKey(2))).center.dx, 0.5),
      );
    });
  });
}
