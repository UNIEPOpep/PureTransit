/// `CMD=115`（站点经停线路）与 `CMD=106`（周边站点）解析器测试。
///
/// 被测红线：
/// - 115 的 `routeBean.id` 恒为 `-1`，**不能**当线路 id 用（用了会让所有线路
///   共享 `-1`）。所以线路 id 一律名字兜底且 `idIsFallback = true`。
/// - 115 无 `STATIONNAME` 时上游静默返回空数组（`DATA-CONTRACT.md` §2.9.1），
///   这是**成功**而不是失败。
/// - 106 的坐标字段是**裸 `lat` / `lon`**（第三种拼法，非 `station_lat`），
///   `dis` 是整数米；按距离升序。
/// - 缺名 / 缺坐标 / `dis < 0` 的条目跳过，不造 0,0 点。
///
/// 用真 fixture，不碰网络（AGENTS.md R4）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:puretransit/data/mygolbs/parsers/nearby_stops.dart';
import 'package:puretransit/data/mygolbs/parsers/station_routes.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:test/test.dart';

Map<String, Object?> _fixture(String name) {
  final File file = File('test/fixtures/mygolbs/$name');
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

void main() {
  group('parseStationRoutes (CMD=115)', () {
    test('stations_by_route fixture: 4 个不同站名对应的线路全部保留', () {
      final List<LineEntry> entries = parseStationRoutes(_fixture('stations_by_route.json'));
      // fixture 实测 4 行、lineName 各不相同（1路 / 264路 / 253路大站快车 / 100路），
      // 所以归并后仍是 4 条 —— 归并只在同名时发生，不合并不同线路。
      expect(entries.length, 4);
      expect(
        <String>[for (final LineEntry e in entries) e.name],
        <String>['1路', '264路', '253路大站快车', '100路'],
      );
    });

    test('线路 id 一律用名字兜底并标 idIsFallback', () {
      final List<LineEntry> entries = parseStationRoutes(_fixture('stations_by_route.json'));
      for (final LineEntry entry in entries) {
        expect(entry.route.idIsFallback, isTrue);
        // 上游 routeBean.id 恒为 -1，绝不能出现在 id 里。
        expect(entry.route.id, isNot('-1'));
        expect(entry.route.id, entry.name);
      }
    });

    test('每行一个方向，归并后按 upper 在前排序', () {
      final List<LineEntry> entries = parseStationRoutes(_fixture('stations_by_route.json'));
      // fixture 里 1路 是 upper、其余三条是 down（各一行），所以每条只带一个方向。
      expect(entries.first.directions, <Direction>[Direction.upper]);
      expect(entries[1].directions, <Direction>[Direction.down]);
    });

    test('lineName 为空的条目被跳过', () {
      final List<LineEntry> entries = parseStationRoutes(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'lineName': '', 'upperOrDown': '1'},
          <String, Object?>{'lineName': '3路', 'upperOrDown': '1'},
        ],
      });
      expect(entries.length, 1);
      expect(entries.single.name, '3路');
    });

    test('data 为空数组时返回空列表（合法响应，不是错误）', () {
      // 上游对不存在的站名静默返回空数组且 status 仍为 1（§2.9.1）。
      expect(parseStationRoutes(<String, Object?>{'status': 1, 'data': <Object?>[]}), isEmpty);
    });

    test('同一线路的两个方向不会产生两条 entry', () {
      final List<LineEntry> entries = parseStationRoutes(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'lineName': '3路', 'upperOrDown': '1'},
          <String, Object?>{'lineName': '3路', 'upperOrDown': '2'},
        ],
      });
      expect(entries.length, 1);
      expect(entries.single.directions.toSet(), <Direction>{Direction.upper, Direction.down});
    });

    test('首末站从 routeBean 读，缺失时为 null 而不是空串', () {
      final List<LineEntry> entries = parseStationRoutes(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{
            'lineName': '5路',
            'upperOrDown': '1',
            'routeBean': <String, Object?>{'suTime': '06:00', 'euTime': '23:00'},
          },
        ],
      });
      // 与 `line_entries.dart` 同一格式：`$begin-$end`，不带空格。
      expect(entries.single.route.firstLast, '06:00-23:00');
    });

    test('routeBean 缺失时 firstLast 为 null', () {
      final List<LineEntry> entries = parseStationRoutes(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'lineName': '5路', 'upperOrDown': '1'},
        ],
      });
      expect(entries.single.route.firstLast, isNull);
    });
  });

  group('parseNearbyStops (CMD=106)', () {
    test('nearby_stations fixture: 16 个站全部解析', () {
      final List<NearbyStop> stops = parseNearbyStops(_fixture('nearby_stations.json'));
      expect(stops.length, 16);
    });

    test('按距离升序排（上游不保证有序）', () {
      final List<NearbyStop> stops = parseNearbyStops(_fixture('nearby_stations.json'));
      for (int i = 1; i < stops.length; i++) {
        expect(
          stops[i].distanceMeters,
          greaterThanOrEqualTo(stops[i - 1].distanceMeters),
          reason: '第 $i 个站比前一个更近，排序没生效',
        );
      }
    });

    test('读裸 lat/lon（不是 station_lat/station_lon）', () {
      final List<NearbyStop> stops = parseNearbyStops(_fixture('nearby_stations.json'));
      for (final NearbyStop stop in stops) {
        // 贵阳：纬度 26 附近、经度 106 附近。
        expect(stop.stop.position.latitude, inInclusiveRange(25.5, 27.5));
        expect(stop.stop.position.longitude, inInclusiveRange(105.5, 107.5));
      }
    });

    test('缺坐标的条目跳过（不造 0,0）', () {
      final List<NearbyStop> stops = parseNearbyStops(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'name': '没坐标', 'dis': 10},
          <String, Object?>{'name': '有坐标', 'lat': '26.56', 'lon': '106.71', 'dis': 20},
        ],
      });
      expect(stops.length, 1);
      expect(stops.single.stop.name, '有坐标');
    });

    test('缺名的条目跳过', () {
      final List<NearbyStop> stops = parseNearbyStops(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'name': '   ', 'lat': '26.56', 'lon': '106.71', 'dis': 10},
          <String, Object?>{'name': '有名', 'lat': '26.57', 'lon': '106.72', 'dis': 20},
        ],
      });
      expect(stops.length, 1);
    });

    test('dis 为负或缺失时跳过（无法说明它有多远）', () {
      final List<NearbyStop> stops = parseNearbyStops(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'name': '负距离', 'lat': '26.56', 'lon': '106.71', 'dis': -1},
          <String, Object?>{'name': '无距离', 'lat': '26.57', 'lon': '106.72'},
          <String, Object?>{'name': '正常', 'lat': '26.58', 'lon': '106.73', 'dis': 55},
        ],
      });
      expect(stops.length, 1);
      expect(stops.single.distanceMeters, 55);
    });

    test('站点 id 带坐标，同名不同位置的站不会合并', () {
      final List<NearbyStop> stops = parseNearbyStops(<String, Object?>{
        'status': 1,
        'data': <Object?>[
          <String, Object?>{'name': '火车站', 'lat': '26.55', 'lon': '106.70', 'dis': 30},
          <String, Object?>{'name': '火车站', 'lat': '26.60', 'lon': '106.75', 'dis': 90},
        ],
      });
      expect(stops.length, 2);
      expect(stops[0].stop.id, isNot(stops[1].stop.id));
    });

    test('data 为空数组时返回空列表', () {
      expect(parseNearbyStops(<String, Object?>{'status': 1, 'data': <Object?>[]}), isEmpty);
    });
  });
}
