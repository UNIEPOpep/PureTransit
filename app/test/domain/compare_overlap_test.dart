// 对比表「共站 / 共线段」的还原与计算（`docs/UI-DESIGN.md` §4.1「对比标签」）。
//
// 为什么必须单测：对比表只存 `(routeId, direction, slot, …)`，站序来自静态
// 包。于是「共站 4 · 共线段 2」这两个数字是**每次现算**的 —— 算错的后果是
// 用户看到一批点不开的站，或者「共站 0」把实际重合的两条线说成不重合。
//
// 这里锁四件事：
// 1. 只有 ≥ 2 条可见线路才有共站（一条线谈不上「共」）；
// 2. 隐藏（👁）的线路不进共站 —— 它不在图上，共站就不该含它；
// 3. 目录里找不到的对比条目跳过，不拿同名异向的线路顶替（R2）；
// 4. 「算过、结论是没有共站」用 0 表示，而不是 `null`（`null` 留给「不知道」）。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/compare_route.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/shared_stop.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/compare_overlap.dart';
import 'package:test/test.dart';

const double _metersPerDegreeLat = 111194.93;

GeoPoint _pointAt(double northMeters) =>
    GeoPoint(26.578 + northMeters / _metersPerDegreeLat, 106.713);

Stop _stop(String name, {double northMeters = 0}) =>
    Stop(id: '$name#${northMeters.round()}', name: name, position: _pointAt(northMeters));

RouteDirection _direction(String routeName, List<Stop> stops) => RouteDirection(
  route: Route(id: 'id-$routeName', name: routeName, displayName: routeName.replaceAll('路', '')),
  direction: Direction.upper,
  stops: stops,
);

CompareRoute _entry(String routeId, {Direction dir = Direction.upper, bool visible = true}) =>
    CompareRoute(routeId: routeId, direction: dir, slot: 0, visible: visible);

void main() {
  group('从目录还原对比条目', () {
    final RouteDirection one = _direction('1路', <Stop>[_stop('喷水池'), _stop('大十字')]);
    final RouteDirection two = _direction('2路', <Stop>[_stop('喷水池'), _stop('火车站')]);
    final List<RouteDirection> catalog = <RouteDirection>[one, two];

    test('按 routeId 与按线路名都能还原', () {
      final List<RouteDirection> byId = resolveComparedDirections(catalog, <CompareRoute>[
        _entry('id-1路'),
      ]);
      expect(byId, hasLength(1));
      expect(byId.single.key, one.key);

      final List<RouteDirection> byName = resolveComparedDirections(catalog, <CompareRoute>[
        _entry('1路'),
      ]);
      expect(byName.single.key, one.key, reason: '历史数据里 targetId 可能是带「路」的线路名');
    });

    test('同一条线被 id 与 name 各命中一次时只算一条', () {
      final List<RouteDirection> resolved = resolveComparedDirections(catalog, <CompareRoute>[
        _entry('id-1路'),
        _entry('1路'),
      ]);
      expect(resolved, hasLength(1), reason: '重复项会让「共站」把一条线算成两条');
    });

    test('目录里找不到的条目跳过，不拿同名异向顶替', () {
      final List<RouteDirection> resolved = resolveComparedDirections(catalog, <CompareRoute>[
        _entry('999路'),
        _entry('id-1路', dir: Direction.down),
      ]);
      expect(resolved, isEmpty, reason: '「id-1路」只有上行，下行不该被上行顶替（R2）');
    });

    test('隐藏的条目默认不参与，visibleOnly=false 时参与', () {
      final List<CompareRoute> entries = <CompareRoute>[
        _entry('id-1路'),
        _entry('id-2路', visible: false),
      ];
      expect(resolveComparedDirections(catalog, entries), hasLength(1));
      expect(resolveComparedDirections(catalog, entries, visibleOnly: false), hasLength(2));
    });
  });

  group('共站与共线段', () {
    test('只有一条线路 ⇒ 0 共站、0 共线段（不谈「共」）', () {
      final RouteDirection one = _direction('1路', <Stop>[_stop('喷水池'), _stop('大十字')]);
      final CompareOverlap overlap = computeCompareOverlap(<RouteDirection>[one]);
      expect(overlap.sharedStops, isEmpty);
      expect(overlap.sharedSegmentCount, 0);
    });

    test('两条线路共用一站 ⇒ 共站 1，共线段 0（一段要 ≥ 2 站）', () {
      final RouteDirection one = _direction('1路', <Stop>[_stop('喷水池'), _stop('大十字')]);
      final RouteDirection two = _direction('2路', <Stop>[
        _stop('喷水池'),
        _stop('火车站', northMeters: 400),
      ]);
      final CompareOverlap overlap = computeCompareOverlap(<RouteDirection>[one, two]);
      expect(overlap.sharedStops, hasLength(1));
      expect(overlap.sharedStops.single.normalizedName, '喷水池');
      expect(overlap.sharedStops.single.routeKeys, hasLength(2));
      expect(overlap.sharedSegmentCount, 0);
    });

    test('两条线路连续共用两站 ⇒ 共站 2、共线段 1', () {
      final RouteDirection one = _direction('1路', <Stop>[
        _stop('喷水池'),
        _stop('大十字', northMeters: 300),
        _stop('甲', northMeters: 900),
      ]);
      final RouteDirection two = _direction('2路', <Stop>[
        _stop('喷水池'),
        _stop('大十字', northMeters: 300),
        _stop('乙', northMeters: 900),
      ]);
      final CompareOverlap overlap = computeCompareOverlap(<RouteDirection>[one, two]);
      expect(overlap.sharedStops, hasLength(2));
      expect(overlap.sharedSegmentCount, 1);
    });

    test('同名但相距 > 50 m 不算共站（同名不同址）', () {
      final RouteDirection one = _direction('1路', <Stop>[_stop('头桥')]);
      final RouteDirection two = _direction('2路', <Stop>[_stop('头桥', northMeters: 500)]);
      final CompareOverlap overlap = computeCompareOverlap(<RouteDirection>[one, two]);
      expect(overlap.sharedStops, isEmpty, reason: '同名相距 500 m 是两个站，不是共站');
    });

    test('没有共站时共线段也是 0（不靠段数单独成立）', () {
      final RouteDirection one = _direction('1路', <Stop>[_stop('甲')]);
      final RouteDirection two = _direction('2路', <Stop>[_stop('乙', northMeters: 300)]);
      final CompareOverlap overlap = computeCompareOverlap(<RouteDirection>[one, two]);
      expect(overlap.sharedStops, isEmpty);
      expect(overlap.sharedSegmentCount, 0);
    });

    test('「算过、没有共站」是 0 条，不是 null', () {
      expect(CompareOverlap.none.sharedStops, isEmpty);
      expect(CompareOverlap.none.sharedSegmentCount, 0);
      // 结论型字段是 int，给不出「不知道」——与 transfersAt 的 null 语义分开。
      expect(CompareOverlap.none.sharedSegmentCount, isA<int>());
    });

    test('共站表的顺序跟随输入线路的首次出现顺序', () {
      final RouteDirection one = _direction('1路', <Stop>[_stop('甲'), _stop('乙', northMeters: 200)]);
      final RouteDirection two = _direction('2路', <Stop>[_stop('乙', northMeters: 200), _stop('甲')]);
      final CompareOverlap overlap = computeCompareOverlap(<RouteDirection>[one, two]);
      expect(overlap.sharedStops.map((SharedStop s) => s.normalizedName).toList(), <String>[
        '甲',
        '乙',
      ]);
    });
  });
}
