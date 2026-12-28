// `selectionBoundsPoints` 的测试。
//
// 这条路覆盖的是「选中线路后地图该框哪里」这一步 —— 它在真机上的
// 表现是「点搜索结果 → 选择器里出现了这条线 → 地图上什么也没画出来」，
// 当时的原因就是相机没动、线在视野外（2026-11-16 截图）。
//
// 断言分成两半：坐标必须过 GCJ-02→WGS-84 换算（否则线会整体偏移几百米），
// 以及「没有站」时必须是空列表而不是某个默认中心（AGENTS.md R2）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/map/layers/route_bounds.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';

RouteDirection _route({
  required String line,
  required List<GeoPoint> points,
  Direction direction = Direction.upper,
}) => RouteDirection(
  route: Route(id: line, name: '$line路', displayName: line, idIsFallback: true),
  direction: direction,
  stops: <Stop>[
    for (int i = 0; i < points.length; i++)
      Stop(id: '$line:1:${i + 1}', name: '站$i', position: points[i], sequence: i + 1),
  ],
);

void main() {
  group('selectionBoundsPoints: 框定范围', () {
    test('没有选中任何线路时返回空列表（不猜中心）', () {
      expect(selectionBoundsPoints(const <RouteDirection>[]), isEmpty);
    });

    test('选中但站序为空时也返回空列表（缺站表与没选中不能混为一谈）', () {
      final route = RouteDirection(
        route: const Route(id: '1路', name: '1路', displayName: '1', idIsFallback: true),
        direction: Direction.upper,
        stops: const <Stop>[],
      );
      expect(selectionBoundsPoints(<RouteDirection>[route]), isEmpty);
    });

    test('一条线路的每个站都产出一个点', () {
      final route = _route(
        line: '3',
        points: const <GeoPoint>[
          GeoPoint(26.6470, 106.6302),
          GeoPoint(26.6520, 106.6402),
          GeoPoint(26.6600, 106.6500),
        ],
      );
      expect(selectionBoundsPoints(<RouteDirection>[route]).length, 3);
    });

    test('多条线路的点会合并（5 条同时选中时框住全部）', () {
      final a = _route(line: '3', points: const <GeoPoint>[GeoPoint(26.60, 106.60)]);
      final b = _route(line: '4', points: const <GeoPoint>[GeoPoint(26.70, 106.70)]);
      expect(selectionBoundsPoints(<RouteDirection>[a, b]).length, 2);
    });

    test('坐标必须过 GCJ-02→WGS-84 换算，不能原样透传', () {
      const gcj = GeoPoint(26.6470, 106.6302);
      final route = _route(line: '3', points: const <GeoPoint>[gcj]);
      final point = selectionBoundsPoints(<RouteDirection>[route]).single;

      // 直接透传会让线整体偏移几百米（GCJ-02 与 WGS-84 在贵阳差约 0.003°）。
      expect(point.latitude, isNot(equals(gcj.latitude)));
      expect(point.longitude, isNot(equals(gcj.longitude)));
      // 但必须等于统一换算入口的结果，不能是另一套公式。
      final expected = mapLatLng(gcj);
      expect(point.latitude, closeTo(expected.latitude, 1e-12));
      expect(point.longitude, closeTo(expected.longitude, 1e-12));
    });

    test('换算后的点仍落在贵阳范围内（防止经纬度对调）', () {
      final route = _route(
        line: '1',
        points: const <GeoPoint>[GeoPoint(26.6470, 106.6302), GeoPoint(26.5800, 106.7100)],
      );
      for (final point in selectionBoundsPoints(<RouteDirection>[route])) {
        expect(point.latitude, inInclusiveRange(26.0, 27.5));
        expect(point.longitude, inInclusiveRange(106.0, 107.5));
      }
    });
  });
}
