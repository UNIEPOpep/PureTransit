/// 对比地图：每条线路的车辆都要显示，并且按线路分色
/// （用户 2026-12-18「给我把所有对比路线的车辆都显示，记得做不同线路的
/// 车辆标识区分」）。
///
/// 为什么在这里测而不是在 `vehicle_layer_test.dart`：`MarkerLayer` 需要真实
/// `FlutterMap` 提供的 `MapCamera`，只有把页面整个挂起来才能量到标记真的画了。
/// 这也就顺带证明了「两个轮询器 → 两组标记 → 两种颜色」这条链路是通的，
/// 而不是只证明 `VehicleLayer` 有个字段。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
// 提防歧义：`package:flutter/material.dart` 也导出 `Route`（导航用）。
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/compare/compare_map_page.dart';
import 'package:puretransit/features/shared/map/layers/route_palette.dart';
import 'package:puretransit/features/shared/map/layers/vehicle_layer.dart'
    show VehicleFetcher, VehicleLayer;

RouteDirection _line(String name) {
  return RouteDirection(
    route: domain.Route(id: name, name: name, displayName: name.replaceAll('路', '')),
    direction: Direction.upper,
    stops: const <Stop>[],
  );
}

Vehicle _vehicle(String bus, double lat) {
  return Vehicle(
    busNumber: bus,
    status: VehicleStatus.moving,
    statusTypeRaw: '2',
    position: GeoPoint(lat, 106.63),
    observedAt: DateTime.utc(2026, 12, 19, 4),
  );
}

/// 每个方向回一包自己的车，并把问过谁记下来。
VehicleFetcher Function(RouteDirection) _fetcherFactory(List<String> asked) {
  return (RouteDirection direction) => () async {
    asked.add(direction.route.name);
    return RealtimeSuccess(<Vehicle>[
      _vehicle(direction.route.name == '202路' ? '9001' : '9002', 26.60),
    ]);
  };
}

void main() {
  group('对比地图：每条线路的车辆', () {
    testWidgets('默认视口同线、异线相邻车标避让；放大后标签归位，车图标仍在各自锚点', (tester) async {
      const point = GeoPoint(26.60, 106.63);
      final route = RouteDirection(
        route: const domain.Route(id: '248路', name: '248路', displayName: '248'),
        direction: Direction.upper,
        stops: const [Stop(id: 's', name: '本站', position: point)],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CompareMapPage(
            routes: [route, _line('202路')],
            hasMapKeyOverride: true,
            vehicleFetcherFor: (direction) =>
                () async => RealtimeSuccess(
                  direction == route
                      ? [_vehicle('00123', 26.60), _vehicle('00456', 26.6002)]
                      : [_vehicle('00789', 26.5998)],
                ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      const labels = ['248路 00123', '248路 00456', '202路 00789'];
      final icons = find.byIcon(Icons.directions_bus);
      final map = find.byType(FlutterMap);
      final controller = MapController.of(tester.element(find.text(labels.first)));
      for (final zoom in [CompareMapPage.fitZoom, 18.0]) {
        controller.move(controller.camera.center, zoom);
        await tester.pump();
        final boxes = <Rect>[];
        for (final label in labels) {
          final bubble = find.ancestor(of: find.text(label), matching: find.byType(DecoratedBox));
          final box = tester.getRect(bubble.first);
          expect(tester.getRect(map).contains(box.center), isTrue);
          for (final previous in boxes) {
            expect(box.overlaps(previous), isFalse, reason: '$label：$box 遮挡 $previous');
          }
          boxes.add(box);
        }
        expect(icons, findsNWidgets(3));
        for (final box in boxes) {
          for (var index = 0; index < 3; index++) {
            expect(box.overlaps(tester.getRect(icons.at(index))), isFalse, reason: '标签不能挡住另一辆车的位置');
          }
        }
        await tester.longPressAt(boxes[1].center);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.textContaining('00456 ·'), findsOneWidget, reason: '错开的标签本身也能长按查看状态');
        await tester.pump(const Duration(seconds: 3));
        final anchor = tester.getCenter(map) + const Offset(0, 11);
        expect(tester.getCenter(icons.first), offsetMoreOrLessEquals(anchor, epsilon: 1));
        if (zoom == 18) {
          for (var i = 0; i < labels.length; i++) {
            final icon = tester.getRect(icons.at(i));
            expect(boxes[i].bottom, closeTo(icon.top - 2, 0.1));
          }
        }
      }
      // 平移到左下角时，标签仍应避开底图署名，而不是只避开其它车辆。
      final camera = controller.camera;
      final size = camera.nonRotatedSize;
      final shift = Offset(size.width / 2 - 65, -size.height / 2 + 18);
      controller.move(
        camera.unprojectAtZoom(camera.projectAtZoom(camera.center) + shift),
        camera.zoom,
      );
      await tester.pump();
      final credit = tester.getRect(find.text('地图数据 © 天地图'));
      final bubble = find.ancestor(
        of: find.text(labels.first),
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getRect(bubble.first).overlaps(credit), isFalse, reason: '署名不能挡住车号');
    });

    testWidgets('不长按也能从地图车标读出所属线路与保留前导零的车号', (tester) async {
      const GeoPoint point = GeoPoint(26.60, 106.63);
      final RouteDirection route = RouteDirection(
        route: const domain.Route(id: '248路', name: '248路', displayName: '248'),
        direction: Direction.upper,
        stops: const <Stop>[Stop(id: 's', name: '本站', position: point)],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CompareMapPage(
            routes: <RouteDirection>[route],
            hasMapKeyOverride: true,
            vehicleFetcherFor: (_) =>
                () async => RealtimeSuccess(<Vehicle>[
                  Vehicle(
                    busNumber: '005487',
                    position: point,
                    status: VehicleStatus.moving,
                    statusTypeRaw: '2',
                    observedAt: DateTime.now(),
                  ),
                ]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('005487'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(VehicleLayer), matching: find.textContaining('248路')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('两条可见线路各自出车，颜色来自各自线路色槽', (WidgetTester tester) async {
      final List<String> asked = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CompareMapPage(
            routes: <RouteDirection>[_line('248路'), _line('202路')],
            hasMapKeyOverride: true,
            vehicleFetcherFor: _fetcherFactory(asked),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 两条线都被问过，而不是只问第一条。
      expect(asked.toSet(), <String>{'248路', '202路'});

      // 断言「每层都画了」而不是「屏幕上有几个图标」：`MarkerLayer` 只在
      // 相机的可视范围内构建标记，测试画布里地图尺寸与真机不同，数图标会
      // 变成一条脆弱的断言。这里钉的是「两条可见线路 → 两层车辆 → 各自
      // 带自己的线路色与线路名」这条链路。
      final List<VehicleLayer> layers = tester
          .widgetList<VehicleLayer>(find.byType(VehicleLayer))
          .toList();
      expect(layers.length, 2, reason: '两条可见线路各一层车辆');

      // 颜色必须不同，且都取自线路色板 —— 这就是「车辆标识区分」。
      final Set<Color> colors = <Color>{for (final VehicleLayer layer in layers) layer.tint!};
      expect(colors.length, 2);
      for (final Color color in colors) {
        expect(routeColorValues, contains(color.toARGB32()));
      }
      // 线路名进语义：撞色时它是唯一权威标识。
      expect(
        <String?>{for (final VehicleLayer layer in layers) layer.routeName},
        <String?>{'248路', '202路'},
      );
    });

    testWidgets('hide 掉一条线之后，只剩另一条线的车', (WidgetTester tester) async {
      final List<String> asked = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CompareMapPage(
            routes: <RouteDirection>[_line('248路'), _line('202路')],
            hasMapKeyOverride: true,
            vehicleFetcherFor: _fetcherFactory(asked),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 展开线路条 → 隐藏 202路。
      await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('202路 方向未知，显示中，点按隐藏'));
      await tester.pump();

      final List<VehicleLayer> layers = tester
          .widgetList<VehicleLayer>(find.byType(VehicleLayer))
          .toList();
      expect(layers.length, 1, reason: '隐藏的线路不该继续留着一层车');
      expect(layers.single.routeName, '248路');
    });
  });
}
