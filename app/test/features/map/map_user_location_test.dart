// 地图用户位置层（`docs/UI-DESIGN.md` §4.1 图层表最上层）。
//
// 两条必须守住的边界：
// 1. **没有坐标就不画**。`position == null` 时返回空盒子，而不是画一个
//    放在贵阳中心（或任何默认点）的假蓝点 —— AGENTS.md R2。
// 2. **有坐标就是两点**：外圈光晕在下、实心圆点上，顺序反过来时
//    光晕会盖住圆心，蓝点看起来像一个半透明的环。

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/tokens/map_overlay_colors.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/shared/map/layers/map_overlay_layers.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Stack(
      children: <Widget>[
        // 覆盖层自身依赖 `MapCamera` / 投影，必须真放进 `FlutterMap` 里建，
        // 不能裸 `pump` —— `CircleMarker` 要算像素位置。
        FlutterMap(
          options: const MapOptions(initialCenter: LatLng(26.6470, 106.6302), initialZoom: 15),
          children: <Widget>[child],
        ),
      ],
    ),
  ),
);

void main() {
  group('用户位置层', () {
    testWidgets('没有坐标时不画任何圆 —— 不放假点', (WidgetTester tester) async {
      await tester.pumpWidget(_wrap(const UserLocationLayer(position: null)));
      await tester.pump();

      expect(find.byType(CircleLayer), findsNothing, reason: 'null 坐标画出了圆点，等于编了一个位置（R2）');
      expect(tester.takeException(), isNull);
    });

    testWidgets('有坐标时画两个圆（光晕 + 圆点）', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrap(const UserLocationLayer(position: GeoPoint(26.6470, 106.6302))),
      );
      await tester.pump();

      final CircleLayer layer = tester.widget<CircleLayer>(find.byType(CircleLayer));
      expect(layer.circles, hasLength(2));
      // 先画的在下面：光晕必须排在圆点前面。
      expect(layer.circles.first.radius, UserLocationLayer.haloRadiusPx);
      expect(layer.circles.last.radius, UserLocationLayer.dotRadiusPx);
      expect(layer.circles.first.radius, greaterThan(layer.circles.last.radius));
      expect(tester.takeException(), isNull);
    });

    testWidgets('圆点用 token 色，且圆点有白描边', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrap(const UserLocationLayer(position: GeoPoint(26.6470, 106.6302))),
      );
      await tester.pump();

      final CircleLayer layer = tester.widget<CircleLayer>(find.byType(CircleLayer));
      expect(layer.circles.first.color, MapOverlayColors.userHalo);
      expect(layer.circles.last.color, MapOverlayColors.userDot);
      expect(layer.circles.last.borderColor, MapOverlayColors.userDotBorder);
    });

    testWidgets('两个圆落在同一个点上（光晕不是另一个位置）', (WidgetTester tester) async {
      const GeoPoint point = GeoPoint(26.6470, 106.6302);
      await tester.pumpWidget(_wrap(const UserLocationLayer(position: point)));
      await tester.pump();

      final CircleLayer layer = tester.widget<CircleLayer>(find.byType(CircleLayer));
      final LatLng expected = mapLatLng(point);
      expect(layer.circles.first.point, expected);
      expect(layer.circles.last.point, expected);
    });

    testWidgets('首页把组合根的坐标喂给用户位置层', (WidgetTester tester) async {
      const GeoPoint point = GeoPoint(26.6470, 106.6302);
      await tester.pumpWidget(
        const MaterialApp(home: MapPage(userPosition: point, hasMapKeyOverride: true)),
      );
      await tester.pump();

      final UserLocationLayer layer = tester.widget<UserLocationLayer>(
        find.byType(UserLocationLayer),
      );
      expect(layer.position, point, reason: 'MapPage 没把定位结果透传，蓝点永远是空的');
    });

    testWidgets('没定位时首页也不画假点', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: MapPage(hasMapKeyOverride: true)));
      await tester.pump();

      final UserLocationLayer layer = tester.widget<UserLocationLayer>(
        find.byType(UserLocationLayer),
      );
      expect(layer.position, isNull);
    });

    test('尺寸常量与设计稿一致', () {
      expect(UserLocationLayer.dotRadiusPx, 7.0);
      expect(UserLocationLayer.haloRadiusPx, 18.0);
    });
  });
}
