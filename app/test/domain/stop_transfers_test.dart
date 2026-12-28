// 「某站能换乘几条线路」的纯函数测试（`docs/UI-DESIGN.md` §4.3「线路概况」）。
//
// 规则来自 `docs/MAP.md` §4.4 的共站判定：规范化站名相同 **且** 距离 ≤ 50 m。
// 这里只换了一个用途——共站问「哪几条选中线路共用这一站」，换乘问「这一站
// 还有哪些别的线路停靠」。判定不能放宽，否则会把同名不同址的两个站算成
// 一个换乘点（R2）。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart';
import 'package:test/test.dart';

RouteDirection _direction({
  required String name,
  required Direction dir,
  required List<(String, double, double)> stops,
}) {
  return RouteDirection(
    route: Route(id: name, name: name, displayName: name.replaceAll('路', '')),
    direction: dir,
    stops: <Stop>[
      for (int i = 0; i < stops.length; i++)
        Stop(
          id: '${name}:${dir.name}:${i + 1}',
          name: stops[i].$1,
          position: GeoPoint(stops[i].$2, stops[i].$3),
        ),
    ],
  );
}

void main() {
  group('StopTransferIndex', () {
    test('同一站上另有两条线路 ⇒ 换乘 2 条', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
        _direction(
          name: '2路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
        _direction(
          name: '3路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      // 1 路自己在「喷水池」能换到 2 路和 3 路。
      expect(index.transfersAt('1路/upper', directions[0].stops[0]), 2);
      expect(index.transfersAt('3路/upper', directions[2].stops[0]), 2);
    });

    test('同一条线路的上下行不算换乘', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
        _direction(
          name: '1路',
          dir: Direction.down,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.transfersAt('1路/upper', directions[0].stops[0]), 0);
      expect(index.transfersAt('1路/down', directions[1].stops[0]), 0);
    });

    test('同名但相距超过 50 m 的两站不算换乘', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('头桥', 26.58, 106.71)],
        ),
        _direction(
          name: '2路',
          dir: Direction.upper,
          // 纬度差 0.01° ≈ 1.1 km，远超 50 m 容差。
          stops: <(String, double, double)>[('头桥', 26.59, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.transfersAt('1路/upper', directions[0].stops[0]), 0);
    });

    test('括号内容与圈号在比较时忽略（与共站判定同一套规范化）', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('北京路②', 26.58, 106.71)],
        ),
        _direction(
          name: '2路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('北京路（地铁站）', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.transfersAt('1路/upper', directions[0].stops[0]), 1);
    });

    test('站名规范化后为空 ⇒ 返回 null（无法比较，不是 0 条）', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('（新区）', 26.58, 106.71)],
        ),
        _direction(
          name: '2路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('（新区）', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.transfersAt('1路/upper', directions[0].stops[0]), isNull);
    });

    test('空目录 ⇒ 任何站都返回 null，不返回 0', () {
      final StopTransferIndex index = StopTransferIndex.fromDirections(const <RouteDirection>[]);
      const Stop stop = Stop(id: 's1', name: '喷水池', position: GeoPoint(26.58, 106.71));
      expect(index.transfersAt('1路/upper', stop), isNull);
    });

    test('只有自己一条线 ⇒ 0 条，不是 null', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);
      expect(index.transfersAt('1路/upper', directions[0].stops[0]), 0);
    });

    // 附近标签要画「经停线路徽标（最多 5 个 + N）」(`docs/UI-DESIGN.md` §4.1)，
    // 所以除了「几条」还要能拿到「哪几条」。判定必须与 transfersAt 同一套，
    // 否则同一站会出现「3 条换乘」却只画出 2 个徽标。
    test('routesAt 给出全部经停线路名，与 transfersAt 口径一致', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
        _direction(
          name: '2路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
        _direction(
          name: '3路',
          dir: Direction.down,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      final List<String> names = index.routesAt(directions[0].stops[0])!;
      expect(names, <String>['1路', '2路', '3路']);
      // 同一线路的上下行只算一条：乘客在同一个站台上等不到「另一条 3 路」。
      expect(names.where((String n) => n == '3路').length, 1);
      expect(index.transfersAt('1路/upper', directions[0].stops[0]), 2);
    });

    test('routesAt 查不到时返回 null，不是空列表', () {
      final StopTransferIndex empty = StopTransferIndex.fromDirections(const <RouteDirection>[]);
      const Stop stop = Stop(id: 's1', name: '喷水池', position: GeoPoint(26.58, 106.71));
      // 空列表会被画成「0 条线路经停」——那是把不知道说成了确定（R2）。
      expect(empty.routesAt(stop), isNull);
    });

    test('routesAt 只收 50 m 内的同名站，远的不算', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '1路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
        ),
        // 同名但偏 200 m：那是另一个站台，不能算经停本站。
        _direction(
          name: '2路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('喷水池', 26.5818, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.routesAt(directions[0].stops[0]), <String>['1路']);
    });

    group('sameStationRoutes（详情页「同站其它线路」，用户 2026-12-13 第 5 条）', () {
      test('给出其它线路的方向与该站站序', () {
        final List<RouteDirection> directions = <RouteDirection>[
          _direction(
            name: '1路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('甲站', 26.58, 106.71), ('喷水池', 26.58, 106.72)],
          ),
          _direction(
            name: '2路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.72), ('乙站', 26.58, 106.73)],
          ),
        ];
        final StopTransferIndex index = StopTransferIndex.fromDirections(directions);
        final List<SameStationRoute>? routes = index.sameStationRoutes(
          directions[0].key,
          directions[0].stops[1],
        );

        expect(routes, isNotNull);
        expect(routes, hasLength(1));
        // 2路的方向对象 + 喷水池在 2路 站表里的 0 基站序。
        expect(identical(routes![0].direction, directions[1]), isTrue);
        expect(routes[0].stationIndex, 0);
      });

      test('同一条线的上下行只出一条', () {
        final List<RouteDirection> directions = <RouteDirection>[
          _direction(
            name: '1路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
          ),
          // 1路 的下行不算「其它线路」。
          _direction(
            name: '1路',
            dir: Direction.down,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
          ),
        ];
        final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

        expect(index.sameStationRoutes(directions[0].key, directions[0].stops[0]), isEmpty);
      });

      test('两个方向都有这一站时取离这一站更近的站台', () {
        final List<RouteDirection> directions = <RouteDirection>[
          _direction(
            name: '1路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
          ),
          // 2路上行的喷水池在 200 m 外，下行就在本站 —— 「站表里这一站
          // 靠得更近的那个方向」应取下行。
          _direction(
            name: '2路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.5818, 106.71)],
          ),
          _direction(
            name: '2路',
            dir: Direction.down,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
          ),
        ];
        final StopTransferIndex index = StopTransferIndex.fromDirections(directions);
        final List<SameStationRoute>? routes = index.sameStationRoutes(
          directions[0].key,
          directions[0].stops[0],
        );

        expect(routes, hasLength(1));
        expect(identical(routes![0].direction, directions[2]), isTrue);
      });

      test('同名但相距超过 50 m 的站不算（与 transfersAt 同口径）', () {
        final List<RouteDirection> directions = <RouteDirection>[
          _direction(
            name: '1路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
          ),
          _direction(
            name: '2路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.5818, 106.71)],
          ),
        ];
        final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

        expect(index.sameStationRoutes(directions[0].key, directions[0].stops[0]), isEmpty);
      });

      test('站名无信息量 ⇒ null（不知道，不是空列表）', () {
        final List<RouteDirection> directions = <RouteDirection>[
          _direction(
            name: '1路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('（新区）', 26.58, 106.71)],
          ),
        ];
        final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

        expect(index.sameStationRoutes(directions[0].key, directions[0].stops[0]), isNull);
      });

      test('空索引 ⇒ null，不返回空列表', () {
        final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[]);
        final List<RouteDirection> one = <RouteDirection>[
          _direction(
            name: '1路',
            dir: Direction.upper,
            stops: <(String, double, double)>[('喷水池', 26.58, 106.71)],
          ),
        ];

        expect(index.sameStationRoutes(one[0].key, one[0].stops[0]), isNull);
      });
    });
  });
  _platformServingsGroup();
}

// 用户 2026-12-13 第 10 条：一个站有本向、对向甚至更多站台，界面要能切换。
// 上游 106 的站台记录只有站名与坐标，方向只能从线路目录查 —— 这组测试钉住
// 「哪个站台上哪条线有几个方向」的判定。
void _platformServingsGroup() {
  group('platformServings（附近站台的方向切换，用户第 10 条）', () {
    // 一条 248 路：两个方向都停「明珠大道」，终点站不同。
    RouteDirection bidirectional(String routeName, Direction dir, String toward) {
      return _direction(
        name: routeName,
        dir: dir,
        stops: <(String, double, double)>[('明珠大道', 26.58, 106.71), (toward, 26.60, 106.72)],
      );
    }

    test('两个方向都停同一站台 ⇒ 一条线路带两个方向，终点站同序', () {
      final List<RouteDirection> directions = <RouteDirection>[
        bidirectional('248路', Direction.upper, '洛平公交枢纽'),
        bidirectional('248路', Direction.down, '花溪公园'),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      final List<PlatformServing> servings = index.platformServings(directions[0].stops[0]);

      expect(servings, hasLength(1));
      expect(servings.single.routeName, '248路');
      expect(servings.single.isBidirectional, isTrue);
      expect(servings.single.directions, <Direction>[Direction.upper, Direction.down]);
      expect(servings.single.terminuses, <String>['洛平公交枢纽', '花溪公园']);
    });

    test('只有一个方向停 ⇒ isBidirectional 为假（界面不画切换行）', () {
      // 248 路只有本向停这一站；202 路只有对向。两个方向式的行都不该出现。
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '248路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('明珠大道', 26.58, 106.71)],
        ),
        _direction(
          name: '202路',
          dir: Direction.down,
          stops: <(String, double, double)>[('明珠大道', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      final List<PlatformServing> servings = index.platformServings(directions[0].stops[0]);

      // 顺序按目录出现次序，不按线路名重排。
      expect(servings.map((PlatformServing s) => s.routeName), <String>['248路', '202路']);
      final PlatformServing single = servings.singleWhere(
        (PlatformServing s) => s.routeName == '202路',
      );
      expect(single.isBidirectional, isFalse);
      expect(single.directions, <Direction>[Direction.down]);
    });

    test('同一条线同一方向出现两条记录（上游奇偶站台）⇒ 只算一个方向', () {
      final RouteDirection base = bidirectional('248路', Direction.upper, '洛平公交枢纽');
      final List<RouteDirection> directions = <RouteDirection>[
        base,
        RouteDirection(
          route: base.route,
          direction: Direction.upper,
          stops: <Stop>[
            const Stop(id: '248路:upper:1b', name: '明珠大道', position: GeoPoint(26.58, 106.71)),
          ],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.platformServings(directions[0].stops[0]), hasLength(1));
      expect(index.platformServings(directions[0].stops[0]).single.directions, <Direction>[
        Direction.upper,
      ]);
    });

    test('超过 50 m 的同名站台不算同一个站台', () {
      final List<RouteDirection> directions = <RouteDirection>[
        bidirectional('248路', Direction.upper, '洛平公交枢纽'),
        _direction(
          name: '202路',
          dir: Direction.upper,
          // 约 250 m 以外（纬度差 0.0025° ≈ 278 m）。
          stops: <(String, double, double)>[('明珠大道', 26.5825, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(
        index.platformServings(directions[0].stops[0]).map((PlatformServing s) => s.routeName),
        <String>['248路'],
      );
    });

    test('对向站台隔一条马路（109 m）仍算双向：明珠大道实测场景', () {
      // 2026-12-15 用户第 3 条：明珠大道 5 条线本向/对向站台相隔 109 m，
      // 用 50 m 共站容差配对会全判成单方向（页面一条方向行都没有）。
      final RouteDirection up = _direction(
        name: '248路',
        dir: Direction.upper,
        stops: <(String, double, double)>[('明珠大道', 26.41046, 106.66136), ('洛平公交枢纽', 26.42, 106.66)],
      );
      final RouteDirection down = _direction(
        name: '248路',
        dir: Direction.down,
        stops: <(String, double, double)>[('明珠大道', 26.41032, 106.66244), ('花溪公园', 26.40, 106.66)],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[up, down]);

      final List<PlatformServing> servings = index.platformServings(up.stops[0]);
      expect(servings, hasLength(1));
      expect(servings.single.isBidirectional, isTrue);
      expect(servings.single.directions, <Direction>[Direction.upper, Direction.down]);
    });

    test('500 m 内的另一条同名线路不会被拉进来（只给本站台上的线路补方向）', () {
      final RouteDirection up = _direction(
        name: '248路',
        dir: Direction.upper,
        stops: <(String, double, double)>[('明珠大道', 26.41046, 106.66136)],
      );
      final RouteDirection down = _direction(
        name: '248路',
        dir: Direction.down,
        stops: <(String, double, double)>[('明珠大道', 26.41032, 106.66244)],
      );
      // 450 m 外的另一条同名站（真的另一个站，不在本站台 50 m 内）。
      final RouteDirection far = _direction(
        name: '202路',
        dir: Direction.down,
        stops: <(String, double, double)>[('明珠大道', 26.4145, 106.66136)],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[
        up,
        down,
        far,
      ]);

      expect(index.platformServings(up.stops[0]).map((PlatformServing s) => s.routeName), <String>[
        '248路',
      ]);
    });

    test('站名规范化后没有信息量 ⇒ 空表，不编线路', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '248路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('（临时）', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);
      expect(index.platformServings(directions[0].stops[0]), isEmpty);
    });

    test('空索引 ⇒ 空表（附近列表不画切换行）', () {
      final StopTransferIndex index = StopTransferIndex.fromDirections(const <RouteDirection>[]);
      expect(
        index.platformServings(
          const Stop(id: 'x', name: '明珠大道', position: GeoPoint(26.58, 106.71)),
        ),
        isEmpty,
      );
    });
  });

  group('stopAt（附近一行 → 静态包里的站）', () {
    test('同名且 50 m 内 ⇒ 取最近的那条站表记录', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '248路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('明珠大道', 26.5800, 106.7100)],
        ),
        _direction(
          name: '202路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('明珠大道', 26.5801, 106.7100)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      // 106 给的点落在两条记录之间、更靠近 202 路那条。
      final Stop? stop = index.stopAt('明珠大道', const GeoPoint(26.58009, 106.7100));

      expect(stop, isNotNull);
      expect(stop!.id, '202路:upper:1');
    });

    test('超容差 / 无信息量站名 ⇒ null（上层不带 seq，不编站序）', () {
      final List<RouteDirection> directions = <RouteDirection>[
        _direction(
          name: '248路',
          dir: Direction.upper,
          stops: <(String, double, double)>[('明珠大道', 26.58, 106.71)],
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(directions);

      expect(index.stopAt('明珠大道', const GeoPoint(26.60, 106.71)), isNull);
      expect(index.stopAt('（临时）', const GeoPoint(26.58, 106.71)), isNull);
    });
  });
}
