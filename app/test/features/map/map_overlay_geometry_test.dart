// 地图三层的纯几何/纯规则测试（`docs/UI-DESIGN.md` §4.1 图层表、
// `docs/MAP.md` §4.1 图层栈）。
//
// 三块都必须能脱离 widget 测：
// 1. **共线段通道**：把一段共线站点画成一条更宽的衬底线，压在每条线路的
//    折线下面。它是「几条线在这里走同一条马路」的唯一视觉表达。
// 2. **方向箭头**：在每段区间中点画 `›`，告诉用户这班车往哪开。没有箭头时
//    同一个共站画出来的两条线看不出方向差别。
// 3. **缩放门控**：站点圆点在缩放 < 14 时不画 —— 低缩放下一个路口能塞进
//    十几个点，画出来是一团糊，反而看不出线路走向。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/shared_segment.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/shared_routes.dart';
import 'package:puretransit/features/shared/map/layers/direction_arrows.dart';
import 'package:puretransit/features/shared/map/layers/segment_channel.dart';
import 'package:puretransit/features/shared/map/layers/stop_visibility.dart';
import 'package:test/test.dart';

RouteDirection _direction({
  required String name,
  required List<(String, double, double)> stops,
  Direction dir = Direction.upper,
}) {
  return RouteDirection(
    route: Route(id: name, name: name, displayName: name.replaceAll('路', '')),
    direction: dir,
    stops: <Stop>[
      for (int i = 0; i < stops.length; i++)
        Stop(
          id: '${name}:${dir.name}:$i',
          name: stops[i].$1,
          position: GeoPoint(stops[i].$2, stops[i].$3),
        ),
    ],
  );
}

void main() {
  group('方向箭头的位置', () {
    test('两站时在区间中点放一个箭头', () {
      final RouteDirection dir = _direction(
        name: '1路',
        stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.0, 106.01)],
      );
      final List<DirectionArrow> arrows = arrowsAlong(dir, minSegmentMeters: 0);
      expect(arrows, hasLength(1));
      // 中点。
      expect(arrows.single.position.latitude, closeTo(26.0, 1e-9));
      expect(arrows.single.position.longitude, closeTo(106.005, 1e-9));
    });

    test('箭头角度沿行进方向（正东 ⇒ 90°）', () {
      final RouteDirection dir = _direction(
        name: '1路',
        stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.0, 106.01)],
      );
      final List<DirectionArrow> arrows = arrowsAlong(dir, minSegmentMeters: 0);
      // 经度增大 = 向东。屏幕坐标系里 0° 指北、顺时针为正，所以向东是 90°。
      expect(arrows.single.angleRadians, closeTo(1.5707963, 1e-4));
    });

    test('正北向 ⇒ 0°', () {
      final RouteDirection dir = _direction(
        name: '1路',
        stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.01, 106.0)],
      );
      final List<DirectionArrow> arrows = arrowsAlong(dir, minSegmentMeters: 0);
      expect(arrows.single.angleRadians, closeTo(0, 1e-4));
    });

    test('正南向 ⇒ 180°（不是 0°）', () {
      final RouteDirection dir = _direction(
        name: '1路',
        stops: <(String, double, double)>[('A', 26.01, 106.0), ('B', 26.0, 106.0)],
      );
      final List<DirectionArrow> arrows = arrowsAlong(dir, minSegmentMeters: 0);
      expect(arrows.single.angleRadians.abs(), closeTo(3.1415926, 1e-4));
    });

    test('过短的区间不放箭头（挤在一起看不清，反而是噪点）', () {
      final RouteDirection dir = _direction(
        name: '1路',
        // 纬度差 0.00001° ≈ 1.1 米。
        stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.00001, 106.0)],
      );
      expect(arrowsAlong(dir, minSegmentMeters: 20), isEmpty);
    });

    test('只有一站时不放箭头（没有区间）', () {
      final RouteDirection dir = _direction(
        name: '1路',
        stops: <(String, double, double)>[('A', 26.0, 106.0)],
      );
      expect(arrowsAlong(dir, minSegmentMeters: 0), isEmpty);
    });

    test('空站表不崩、不产箭头', () {
      final RouteDirection dir = _direction(name: '1路', stops: <(String, double, double)>[]);
      expect(arrowsAlong(dir, minSegmentMeters: 0), isEmpty);
    });

    test('三站 ⇒ 两个箭头，各在自己的区间中点', () {
      final RouteDirection dir = _direction(
        name: '1路',
        stops: <(String, double, double)>[
          ('A', 26.0, 106.0),
          ('B', 26.0, 106.01),
          ('C', 26.0, 106.03),
        ],
      );
      final List<DirectionArrow> arrows = arrowsAlong(dir, minSegmentMeters: 0);
      expect(arrows, hasLength(2));
      expect(arrows[0].position.longitude, closeTo(106.005, 1e-9));
      expect(arrows[1].position.longitude, closeTo(106.02, 1e-9));
    });
  });

  group('共线段通道', () {
    test('选取有折线的参与线路，不延伸到非共线区间', () {
      final routes = [
        for (final name in ['1路', '2路'])
          _direction(name: name, stops: [('甲', 26.0, 106.0), ('乙', 26.0, 106.01)]),
      ];
      const shape = [
        GeoPoint(26, 105.99),
        GeoPoint(26, 106),
        GeoPoint(26.001, 106.005),
        GeoPoint(26, 106.01),
        GeoPoint(26, 106.02),
      ];
      final channels = channelsFor(
        computeSharedSegments(routes),
        polylines: {routes.last.key: shape},
      );
      expect(channels.single.points, shape.sublist(1, 4));
    });

    test('环线经过中间共站后才回到起点', () {
      const shape = [
        GeoPoint(26, 106),
        GeoPoint(26.01, 106),
        GeoPoint(26.01, 106.01),
        GeoPoint(26, 106),
      ];
      expect(
        segmentPointsFromPolyline(shape: shape, anchors: [shape.first, shape[2], shape.last]),
        shape,
      );
    });

    test('通道沿静态折线拐弯，严格截在两个共站锚点之间', () {
      const List<GeoPoint> shape = <GeoPoint>[
        GeoPoint(26.0, 106.0),
        GeoPoint(26.001, 106.003),
        GeoPoint(26.002, 106.006),
        GeoPoint(26.003, 106.0),
        GeoPoint(26.004, 106.009),
      ];
      final List<GeoPoint> section = segmentPointsFromPolyline(
        shape: shape,
        anchors: <GeoPoint>[shape[1], shape[3]],
      );
      expect(section, <GeoPoint>[shape[1], shape[2], shape[3]]);
      expect(section, isNot(equals(<GeoPoint>[shape[1], shape[3]])));
    });

    test('两条线在连续三站共线 ⇒ 出一条通道，覆盖三站', () {
      final List<RouteDirection> routes = <RouteDirection>[
        _direction(
          name: '1路',
          stops: <(String, double, double)>[
            ('A', 26.0, 106.00),
            ('B', 26.0, 106.01),
            ('C', 26.0, 106.02),
          ],
        ),
        _direction(
          name: '2路',
          stops: <(String, double, double)>[
            ('A', 26.0, 106.00),
            ('B', 26.0, 106.01),
            ('C', 26.0, 106.02),
          ],
        ),
      ];
      final List<SharedSegment> segments = computeSharedSegments(routes);
      final List<SegmentChannel> channels = channelsFor(segments);
      expect(channels, hasLength(1));
      expect(channels.single.points, hasLength(3));
      expect(channels.single.points.first.latitude, closeTo(26.0, 1e-9));
      expect(channels.single.points.last.longitude, closeTo(106.02, 1e-9));
    });

    test('没有共线段时不产通道', () {
      expect(channelsFor(const <SharedSegment>[]), isEmpty);
    });

    test('通道的线路数记录参与了几条线（决定视觉粗细，不决定颜色）', () {
      final List<RouteDirection> routes = <RouteDirection>[
        _direction(
          name: '1路',
          stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.0, 106.01)],
        ),
        _direction(
          name: '2路',
          stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.0, 106.01)],
        ),
        _direction(
          name: '3路',
          stops: <(String, double, double)>[('A', 26.0, 106.0), ('B', 26.0, 106.01)],
        ),
      ];
      final List<SegmentChannel> channels = channelsFor(computeSharedSegments(routes));
      expect(channels.single.routeCount, 3);
    });
  });

  group('站点圆点的缩放门控', () {
    test('缩放小于 14 不画站点', () {
      expect(shouldShowStopDots(13.9), isFalse);
      expect(shouldShowStopDots(12), isFalse);
    });

    test('缩放等于 14 就画（边界含等号）', () {
      expect(shouldShowStopDots(14), isTrue);
    });

    test('缩放大于 14 画', () {
      expect(shouldShowStopDots(16.5), isTrue);
    });

    test('阈值是文档钉死的 14，不是可调参数', () {
      // `docs/UI-DESIGN.md` §4.1 图层表写的是「站点（缩放 ≥ 14 才显示）」。
      // 写成常量而不是参数：这个值是「一屏能看清几个站」的经验值，
      // 每个调用点自己传一个会让两张地图的门控不一致。
      expect(stopDotVisibilityZoom, 14.0);
    });
  });
}
