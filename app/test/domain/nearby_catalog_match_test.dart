// 「附近出现的站」怎么落到静态包里的站（`docs/UI-DESIGN.md` §4.1）。
//
// 背景：CMD=106 不返回站点 id，解析层用「站名 + 坐标」合成一个临时 id。
// 那个 id 在静态包里不存在，直接拿它开 `/stop/:id` 会得到「未找到」——
// 用户点了「附近的喷水池」却进了一个空页。
//
// 所以要用与共站判定同一套规则（规范化站名相同 **且** 距离 ≤ 50 m）在目录
// 里找回真正的 `stops.id`。找不到时返回 `null`，让调用方退回按站名搜索，
// 而不是编一个 id（R2）。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/nearby_catalog_match.dart';
import 'package:test/test.dart';

RouteDirection _route({
  required String name,
  required List<(String, String, double, double)> stops,
}) {
  return RouteDirection(
    route: Route(id: 'id-$name', name: name, displayName: name.replaceAll('路', '')),
    direction: Direction.upper,
    stops: <Stop>[
      for (final (String id, String stopName, double lat, double lng) in stops)
        Stop(id: id, name: stopName, position: GeoPoint(lat, lng)),
    ],
  );
}

NearbyStop _nearby(String name, double lat, double lng) => NearbyStop(
  stop: Stop(id: '106:$name:$lat', name: name, position: GeoPoint(lat, lng)),
  distanceMeters: 180,
);

void main() {
  group('resolveCatalogStopId', () {
    test('同名同址 ⇒ 找到静态包里的真实站 id', () {
      final List<RouteDirection> catalog = <RouteDirection>[
        _route(
          name: '1路',
          stops: <(String, String, double, double)>[('st-1', '喷水池', 26.58, 106.71)],
        ),
      ];
      expect(resolveCatalogStopId(catalog, _nearby('喷水池', 26.58, 106.71)), 'st-1');
    });

    test('坐标在 50 米容差内仍然匹配（上游不同命令给的坐标有米级差异）', () {
      final List<RouteDirection> catalog = <RouteDirection>[
        _route(
          name: '1路',
          stops: <(String, String, double, double)>[('st-1', '喷水池', 26.58, 106.71)],
        ),
      ];
      // 纬度差 0.0002° ≈ 22 米。
      expect(resolveCatalogStopId(catalog, _nearby('喷水池', 26.5802, 106.71)), 'st-1');
    });

    test('同名但超过 50 米 ⇒ 不匹配（同名不同址是两站）', () {
      final List<RouteDirection> catalog = <RouteDirection>[
        _route(
          name: '1路',
          stops: <(String, String, double, double)>[('st-1', '头桥', 26.58, 106.71)],
        ),
      ];
      expect(resolveCatalogStopId(catalog, _nearby('头桥', 26.60, 106.71)), isNull);
    });

    test('站名不同 ⇒ 不匹配', () {
      final List<RouteDirection> catalog = <RouteDirection>[
        _route(
          name: '1路',
          stops: <(String, String, double, double)>[('st-1', '喷水池', 26.58, 106.71)],
        ),
      ];
      expect(resolveCatalogStopId(catalog, _nearby('大十字', 26.58, 106.71)), isNull);
    });

    test('多条候选时取最近的那一条', () {
      final List<RouteDirection> catalog = <RouteDirection>[
        _route(
          name: '1路',
          stops: <(String, String, double, double)>[('far', '喷水池', 26.5803, 106.71)],
        ),
        _route(
          name: '2路',
          stops: <(String, String, double, double)>[('near', '喷水池', 26.58001, 106.71)],
        ),
      ];
      expect(resolveCatalogStopId(catalog, _nearby('喷水池', 26.58, 106.71)), 'near');
    });

    test('目录为空 ⇒ null，不编 id', () {
      expect(resolveCatalogStopId(const <RouteDirection>[], _nearby('喷水池', 26.58, 106.71)), isNull);
    });

    test('括号内容在匹配时被忽略（与共站判定同一套规范化）', () {
      final List<RouteDirection> catalog = <RouteDirection>[
        _route(
          name: '1路',
          stops: <(String, String, double, double)>[('st-1', '北京路（地铁站）', 26.58, 106.71)],
        ),
      ];
      expect(resolveCatalogStopId(catalog, _nearby('北京路', 26.58, 106.71)), 'st-1');
    });
  });

  // 用户 2026-12-13 第 10 条：附近卡片上的「方向 X」行点下去要开那条线。
  // 106 只给站名，所以先按名字找线路 id，再在目标方向站表里数站序。
  group('resolveRouteIdByName（附近卡片 → 线路 id）', () {
    List<RouteDirection> catalog() => <RouteDirection>[
      _route(
        name: '248路',
        stops: <(String, String, double, double)>[
          ('st-a', '明珠大道', 26.58, 106.71),
          ('st-b', '洛平公交枢纽', 26.60, 106.72),
        ],
      ),
      _route(
        name: '202路',
        stops: <(String, String, double, double)>[('st-c', '明珠大道', 26.58, 106.71)],
      ),
    ];

    test('按线路名命中', () {
      expect(resolveRouteIdByName(catalog(), '248路'), 'id-248路');
    });

    test('查不到 / 空名 ⇒ null（调用方退回按名搜索，不编 id）', () {
      expect(resolveRouteIdByName(catalog(), '999路'), isNull);
      expect(resolveRouteIdByName(catalog(), '   '), isNull);
    });
  });

  group('resolveStationSequence（附近站名 → 该方向 1 基站序）', () {
    List<RouteDirection> catalog() => <RouteDirection>[
      RouteDirection(
        route: const Route(id: 'id-248路', name: '248路', displayName: '248'),
        direction: Direction.upper,
        stops: <Stop>[
          const Stop(id: 'u-1', name: '明珠大道', position: GeoPoint(26.58, 106.71)),
          const Stop(id: 'u-2', name: '洛平公交枢纽', position: GeoPoint(26.60, 106.72)),
        ],
      ),
      RouteDirection(
        route: const Route(id: 'id-248路', name: '248路', displayName: '248'),
        direction: Direction.down,
        stops: <Stop>[
          const Stop(id: 'd-1', name: '洛平公交枢纽', position: GeoPoint(26.60, 106.72)),
          const Stop(id: 'd-2', name: '明珠大道', position: GeoPoint(26.58, 106.71)),
        ],
      ),
    ];

    test('站名命中 ⇒ 1 基序号（不同方向各自数）', () {
      expect(
        resolveStationSequence(
          catalog(),
          routeId: 'id-248路',
          direction: Direction.upper,
          stopName: '洛平公交枢纽',
        ),
        2,
      );
      expect(
        resolveStationSequence(
          catalog(),
          routeId: 'id-248路',
          direction: Direction.down,
          stopName: '洛平公交枢纽',
        ),
        1,
      );
    });

    test('给了 stopId 就优先按 id 精确命中（站名带分站标记时也能对上）', () {
      expect(
        resolveStationSequence(
          catalog(),
          routeId: 'id-248路',
          direction: Direction.upper,
          stopName: '明珠大道①',
          stopId: 'u-1',
        ),
        1,
      );
    });

    test('站名对不上 / 方向对不上 ⇒ null（不带 seq，不编站序）', () {
      expect(
        resolveStationSequence(
          catalog(),
          routeId: 'id-248路',
          direction: Direction.upper,
          stopName: '花溪公园',
        ),
        isNull,
      );
      expect(
        resolveStationSequence(
          catalog(),
          routeId: '999路',
          direction: Direction.upper,
          stopName: '洛平公交枢纽',
        ),
        isNull,
      );
    });
  });
}
