/// `PolylineStore` 的顺序与缓存行为测试。
///
/// 这个类不画图，只负责「按需读、解一次、按方向给」，所以测试不需要
/// Widget 环境，纯 Dart 即可。守四件事：
///
/// 1. 没解过的方向才读库（否则滚动地图会把库读穿）；
/// 2. 解出空列表也进缓存（重复滚动不该重复读）；
/// 3. 结果里**不含**没有折线的方向（调用方据此决定退回连站）；
/// 4. 两个方向各自独立（同一条线上下行走的路不同，混用会画出错的线）。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/geo/polyline_codec.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/map/polyline_store.dart';
import 'package:test/test.dart';

RouteDirection _direction(String name, Direction direction) => RouteDirection(
  route: Route(id: name, name: name, displayName: name, firstLast: null, idIsFallback: false),
  direction: direction,
  stops: const <Stop>[],
);

void main() {
  group('PolylineStore', () {
    test('只读没解过的方向，第二次不再读库', () async {
      var reads = 0;
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async {
          reads++;
          return encodePolyline(const <GeoPoint>[GeoPoint(26.5, 106.7), GeoPoint(26.6, 106.8)]);
        },
      );
      final RouteDirection up = _direction('229路', Direction.upper);

      await store.shapesFor(<RouteDirection>[up]);
      expect(reads, 1);

      await store.shapesFor(<RouteDirection>[up]);
      expect(reads, 1, reason: '同一方向第二次必须走缓存');
    });

    test('不同方向各读一次（上下行是两条不同的路）', () async {
      final List<String> requested = <String>[];
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async {
          requested.add('$routeId/${direction}');
          return encodePolyline(const <GeoPoint>[GeoPoint(26.5, 106.7), GeoPoint(26.6, 106.8)]);
        },
      );

      await store.shapesFor(<RouteDirection>[
        _direction('229路', Direction.upper),
        _direction('229路', Direction.down),
      ]);

      expect(requested, <String>['229路/upper', '229路/down']);
    });

    test('没有折线（null）的方向不出现在结果里', () async {
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async => null,
      );

      final Map<String, List<GeoPoint>> shapes = await store.shapesFor(<RouteDirection>[
        _direction('229路', Direction.upper),
      ]);

      expect(shapes, isEmpty, reason: '缺折线不能编出一条直线冒充');
    });

    test('空串同样不出现在结果里，但仍进缓存', () async {
      var reads = 0;
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async {
          reads++;
          return '';
        },
      );
      final RouteDirection up = _direction('229路', Direction.upper);

      expect(await store.shapesFor(<RouteDirection>[up]), isEmpty);
      expect(store.cachedCount, 1, reason: '空结果也要缓存，否则每次滚动都重读');
      await store.shapesFor(<RouteDirection>[up]);
      expect(reads, 1);
    });

    test('只解出一个点的编码视为没有折线', () async {
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async =>
            encodePolyline(const <GeoPoint>[GeoPoint(26.5, 106.7)]),
      );

      final Map<String, List<GeoPoint>> shapes = await store.shapesFor(<RouteDirection>[
        _direction('229路', Direction.upper),
      ]);

      expect(shapes, isEmpty, reason: '一个点画不出线，不能当成「有走向数据」');
    });

    test('坏字节不抛异常，当作没有折线', () async {
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async => '\u0000\u0001',
      );

      final Map<String, List<GeoPoint>> shapes = await store.shapesFor(<RouteDirection>[
        _direction('229路', Direction.upper),
      ]);

      expect(shapes, isEmpty);
    });

    test('有折线时解出的点数与编码前一致，且用 routeId 读库', () async {
      const List<GeoPoint> source = <GeoPoint>[
        GeoPoint(26.557889, 106.704027),
        GeoPoint(26.558112, 106.704351),
        GeoPoint(26.558347, 106.704698),
      ];
      String? seenRouteId;
      final PolylineStore store = PolylineStore(
        load: (String routeId, String direction) async {
          seenRouteId = routeId;
          return encodePolyline(source);
        },
      );

      final Map<String, List<GeoPoint>> shapes = await store.shapesFor(<RouteDirection>[
        _direction('229路', Direction.upper),
      ]);

      expect(seenRouteId, '229路', reason: '读库的键是 route.id（可能是名字兜底值）');
      expect(shapes['229路/upper'], hasLength(3));
      expect(shapes['229路/upper']!.first.latitude, closeTo(26.557889, 1e-5));
    });
  });
}
