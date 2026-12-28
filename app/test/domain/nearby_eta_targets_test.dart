// 附近待查 ETA 清单的规则（`docs/UI-DESIGN.md` §4.1）。
//
// 这张清单直接决定「附近要打多少次上游」：令牌桶默认 1 请求/秒，清单长度
// 就是用户要等多少秒才能看全所有 ETA。所以规则必须逐条钉住 —— 排错顺序
// 会让最近的一站晚亮，站序 -1 混进去会让上游答非所问，不去重会让同一站
// 被查两遍。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/nearby_eta_targets.dart';
import 'package:puretransit/domain/policies/nearby_stop_clusters.dart';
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
      for (int i = 0; i < stops.length; i += 1)
        Stop(
          id: '$name:${dir.name}:$i',
          name: stops[i].$1,
          position: GeoPoint(stops[i].$2, stops[i].$3),
        ),
    ],
  );
}

/// 造一个「附近一行」：单站台簇，距离按传入值。
NearbyStopGroup _group(String id, String name, double lat, {int meters = 80}) {
  return groupNearbyStops(<NearbyStop>[
    NearbyStop(
      stop: Stop(id: id, name: name, position: GeoPoint(lat, 106.71)),
      distanceMeters: meters,
    ),
  ]).single;
}

void main() {
  group('nearbyEtaTargets', () {
    test('每条线路方向各一条目标，站序来自该方向的站表', () {
      final RouteDirection down = _direction(
        name: '248路',
        dir: Direction.down,
        stops: <(String, double, double)>[('本站', 26.58, 106.71), ('乙站', 26.59, 106.71)],
      );
      final RouteDirection upper = _direction(
        name: '248路',
        dir: Direction.upper,
        stops: <(String, double, double)>[('本站', 26.58, 106.71), ('丁站', 26.57, 106.71)],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[
        down,
        upper,
      ]);

      final List<NearbyEtaTarget> targets = nearbyEtaTargets(
        groups: <NearbyStopGroup>[_group('248路:down:0', '本站', 26.58)],
        transfers: index,
      );

      expect(targets.length, 2, reason: '上下行各一条，两个 ETA 不一样');
      expect(
        <String, int>{for (final NearbyEtaTarget t in targets) t.direction.name: t.stationIndex},
        <String, int>{'down': 0, 'upper': 0},
      );
      expect(
        targets.map((NearbyEtaTarget t) => t.directionKey.routeName),
        everyElement('248路'),
        reason: '线路名带「路」，与上游 LINENAME 同字面',
      );
    });

    test('站序为 -1 的方向不进清单（经停本站但站表对不上）', () {
      // 索引里只有「乙站」「丙站」，没有「甲站」：站名查不到 → 没有方向。
      final RouteDirection line = _direction(
        name: '248路',
        dir: Direction.down,
        stops: <(String, double, double)>[('乙站', 26.58, 106.71), ('丙站', 26.59, 106.71)],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[line]);

      final List<NearbyEtaTarget> targets = nearbyEtaTargets(
        groups: <NearbyStopGroup>[_group('248路:down:9', '甲站', 26.58)],
        transfers: index,
      );

      expect(targets, isEmpty, reason: '站表里没有这一站，不许编站序');
    });

    test('按站簇顺序产出：离用户最近的站排在前面', () {
      final RouteDirection line = _direction(
        name: '202路',
        dir: Direction.down,
        stops: <(String, double, double)>[
          ('近站', 26.58, 106.71),
          ('中站', 26.59, 106.71),
          ('远站', 26.6, 106.71),
        ],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[line]);
      final List<NearbyStopGroup> groups = <NearbyStopGroup>[
        _group('202路:down:0', '近站', 26.58, meters: 80),
        _group('202路:down:1', '中站', 26.59, meters: 300),
        _group('202路:down:2', '远站', 26.6, meters: 480),
      ];

      final List<NearbyEtaTarget> targets = nearbyEtaTargets(groups: groups, transfers: index);

      expect(targets.map((NearbyEtaTarget t) => t.stopName), <String>[
        '近站',
        '中站',
        '远站',
      ], reason: '令牌桶 1 请求/秒，最近的一站必须先亮');
    });

    test('同一线路方向经停两个站时各一条（站不同，ETA 不同）', () {
      // 真实存在：一条线路绕回来两次经过同名站（「招呼站」同线最多 5 处）。
      final RouteDirection line = _direction(
        name: 'B267路',
        dir: Direction.down,
        stops: <(String, double, double)>[
          ('招呼站', 26.58, 106.71),
          ('丙站', 26.59, 106.71),
          ('招呼站', 26.6, 106.71),
        ],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[line]);

      final List<NearbyEtaTarget> targets = nearbyEtaTargets(
        groups: <NearbyStopGroup>[
          _group('B267路:down:0', '招呼站', 26.58, meters: 90),
          _group('B267路:down:2', '招呼站', 26.6, meters: 480),
        ],
        transfers: index,
      );

      expect(targets.length, 2, reason: '两个站台各要一次请求');
      expect(targets.map((NearbyEtaTarget t) => t.stationIndex), <int>[0, 2]);
      expect(targets.map((NearbyEtaTarget t) => t.key), <String>[
        'B267路/down#0',
        'B267路/down#2',
      ], reason: '去重键必须带站序，否则第二个站台会被吃掉');
    });

    test('没有线路目录时返回空表（不知道，不是没有）', () {
      expect(
        nearbyEtaTargets(
          groups: <NearbyStopGroup>[_group('202路:down:0', '近站', 26.58)],
          transfers: null,
        ),
        isEmpty,
      );
    });

    test('附近没有站时返回空表', () {
      final RouteDirection line = _direction(
        name: '202路',
        dir: Direction.down,
        stops: <(String, double, double)>[('近站', 26.58, 106.71)],
      );
      expect(
        nearbyEtaTargets(
          groups: const <NearbyStopGroup>[],
          transfers: StopTransferIndex.fromDirections(<RouteDirection>[line]),
        ),
        isEmpty,
      );
    });

    test('同一站台上的同一条线路只查一次（上下行都停也只各一次）', () {
      final RouteDirection down = _direction(
        name: '248路',
        dir: Direction.down,
        stops: <(String, double, double)>[('本站', 26.58, 106.71)],
      );
      final RouteDirection upper = _direction(
        name: '248路',
        dir: Direction.upper,
        stops: <(String, double, double)>[('本站', 26.5799, 106.71)],
      );
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[
        down,
        upper,
      ]);

      final List<NearbyEtaTarget> targets = nearbyEtaTargets(
        groups: <NearbyStopGroup>[_group('248路:down:0', '本站', 26.58)],
        transfers: index,
      );

      expect(targets.length, 2, reason: '上下行是两个 ETA，都要查');
      expect(targets.map((NearbyEtaTarget t) => t.key).toSet().length, 2);
    });
  });
}
