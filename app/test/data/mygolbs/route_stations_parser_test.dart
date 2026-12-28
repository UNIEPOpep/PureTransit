/// `CMD=103` 站表解析器测试（`docs/DATA-CONTRACT.md` §2.5）。
///
/// 四条被测红线：
/// 1. `stationId` 实测全 `0`，**不可作主键** → 站点 id 必须合成，且同一条线
///    的上行下行不得共用 id。
/// 2. `stationOrder` 是 **1 基**，写进 `Stop.sequence` 时保持 1 基（下游
///    `EtaTarget.stationIndex` 才减 1）。
/// 3. 坐标字段拼法是 `station_lon` / `station_lat`；缺坐标的站**跳过不造点**
///    （造 0,0 会把车画到几内亚湾）。
/// 4. 顶层 `routeId` 缺失就是 `null`，不退回线路名（传名字给 116 会 HTTP 500）。
///
/// 用真 fixture（1 路环线 20 站，UTF-8），不碰网络（AGENTS.md R4）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/mygolbs/parsers/route_stations.dart';
import 'package:puretransit/domain/entities/route_stations.dart';
import 'package:puretransit/domain/entities/station_stop_id.dart';
import 'package:test/test.dart';

Map<String, Object?> _fixture(String name) {
  final File file = File('test/fixtures/mygolbs/$name');
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

RouteStations _parse(String name, {String direction = '1'}) =>
    parseRouteStations(_fixture(name), line: '1路', directionParam: direction);

void main() {
  group('parseRouteStations', () {
    test('环线 fixture: 20 个站全部解析出来', () {
      final RouteStations parsed = _parse('route_stations_loop.json');
      expect(parsed.stops.length, 20);
      expect(parsed.isEmpty, isFalse);
    });

    test('顶层 routeId 是数字线路 id，解析成字符串 11', () {
      // 1 路 = 11（DATA-CONTRACT §2.10）。它是调 116/207 的唯一来源。
      expect(_parse('route_stations_loop.json').routeId, '11');
    });

    test('routeId 缺失时为 null，不退回线路名', () {
      final RouteStations parsed = parseRouteStations(
        <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'stationOrder': 1,
              'stationName': '火车站',
              'station_lat': 26.55,
              'station_lon': 106.70,
            },
          ],
        },
        line: '1路',
        directionParam: '1',
      );
      expect(parsed.routeId, isNull);
    });

    test('站点 id 用线路+方向+站序合成，不含上游 stationId', () {
      final RouteStations parsed = _parse('route_stations_loop.json');
      for (final stop in parsed.stops) {
        expect(stop.id.startsWith('1路:1:'), isTrue, reason: 'id=${stop.id}');
        // 上游 stationId 全是 0：id 里出现裸 "0" 就说明用了它。
        expect(stop.id, isNot('0'));
      }
      expect(parsed.stops.first.id, '1路:1:1');
    });

    test('不同方向合成出不同的站 id（否则收藏会互相串）', () {
      final RouteStations upper = _parse('route_stations_loop.json', direction: '1');
      final RouteStations down = _parse('route_stations_loop.json', direction: '2');
      expect(upper.stops.first.id, isNot(down.stops.first.id));
    });

    test('sequence 保持 1 基且按站序升序', () {
      final RouteStations parsed = _parse('route_stations_loop.json');
      expect(parsed.stops.first.sequence, 1);
      expect(parsed.stops.last.sequence, 20);
      final List<int?> orders = <int?>[for (final stop in parsed.stops) stop.sequence];
      final List<int> sorted = <int>[for (final order in orders) order ?? -1]..sort();
      expect(<int>[for (final order in orders) order ?? -1], sorted);
    });

    test('站序 < 1 的条目被跳过，不造 id', () {
      final RouteStations parsed = parseRouteStations(
        <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'stationOrder': 0,
              'stationName': '坏站',
              'station_lat': 26.55,
              'station_lon': 106.70,
            },
            <String, Object?>{
              'stationOrder': 1,
              'stationName': '好站',
              'station_lat': 26.56,
              'station_lon': 106.71,
            },
          ],
        },
        line: '1路',
        directionParam: '1',
      );
      expect(parsed.stops.length, 1);
      expect(parsed.stops.single.name, '好站');
    });

    test('缺坐标的站被跳过（不造 0,0 点）', () {
      final RouteStations parsed = parseRouteStations(
        <String, Object?>{
          'data': <Object?>[
            <String, Object?>{'stationOrder': 1, 'stationName': '没坐标'},
            <String, Object?>{
              'stationOrder': 2,
              'stationName': '有坐标',
              'station_lat': 26.56,
              'station_lon': 106.71,
            },
          ],
        },
        line: '1路',
        directionParam: '1',
      );
      expect(parsed.stops.length, 1);
      expect(parsed.stops.single.name, '有坐标');
    });

    test('坐标越界被跳过（lat 26 / lon 106 之外的离谱值）', () {
      final RouteStations parsed = parseRouteStations(
        <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'stationOrder': 1,
              'stationName': '越界',
              'station_lat': 999.0,
              'station_lon': 106.71,
            },
          ],
        },
        line: '1路',
        directionParam: '1',
      );
      expect(parsed.stops, isEmpty);
    });

    test('读 station_lon 而不是 station_lng（贵阳坐标不得对调）', () {
      final RouteStations parsed = _parse('route_stations_loop.json');
      final first = parsed.stops.first;
      // 贵阳：纬度 26 附近、经度 106 附近。对调了会变成纬度 106（越界被拒）。
      expect(first.position.latitude, closeTo(26.5578, 0.01));
      expect(first.position.longitude, closeTo(106.7040, 0.01));
    });

    test('station_lng 拼法也能读（旧探针响应）', () {
      final RouteStations parsed = parseRouteStations(
        <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'stationOrder': 1,
              'stationName': '旧拼法',
              'station_lat': 26.56,
              'station_lng': 106.71,
            },
          ],
        },
        line: '1路',
        directionParam: '1',
      );
      expect(parsed.stops.single.position.longitude, closeTo(106.71, 0.0001));
    });

    test('站名为空时给可读占位而不是空串', () {
      final RouteStations parsed = parseRouteStations(
        <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'stationOrder': 3,
              'stationName': '   ',
              'station_lat': 26.56,
              'station_lon': 106.71,
            },
          ],
        },
        line: '1路',
        directionParam: '1',
      );
      expect(parsed.stops.single.name, contains('3'));
      expect(parsed.stops.single.name, isNot(isEmpty));
    });

    test('data 是空数组时返回空站表（合法响应）', () {
      final RouteStations empty = parseRouteStations(
        <String, Object?>{'status': 1, 'data': <Object?>[]},
        line: '1路',
        directionParam: '1',
      );
      expect(empty.stops, isEmpty);
      expect(empty.isEmpty, isTrue);
      expect(empty.routeId, isNull);
    });

    test('data 缺失说明契约变了，抛 PARSE_TYPE_MISMATCH 而不是当成空站表', () {
      // 「上游没给 data」与「这条线没有站」是两件事。把前者当后者会让用户
      // 看到一条没有站点的线路，而真实原因是契约变了（R2）。这里钉住抛错。
      expect(
        () => parseRouteStations(<String, Object?>{'status': 1}, line: '1路', directionParam: '1'),
        throwsA(isA<Failure>().having((Failure f) => f.code, 'code', 'PARSE_TYPE_MISMATCH')),
      );
    });

    test('环线同名站（火车站）保留两条不同 sequence', () {
      final RouteStations parsed = _parse('route_stations_loop.json');
      final List<int?> orders = <int?>[
        for (final stop in parsed.stops)
          if (stop.name == '火车站') stop.sequence,
      ];
      // 1 路是环线：火车站出现在站序 1 与 20（DATA-CONTRACT §2.5 红线）。
      expect(orders.length, greaterThanOrEqualTo(2));
      expect(orders.toSet().length, orders.length, reason: '同名站必须靠站序区分');
    });
  });

  group('station_stop_id', () {
    test('编码/解析往返一致', () {
      final String? encoded = encodeStationStopId(line: '1路', directionParam: '1', sequence: 7);
      expect(encoded, '1路:1:7');
      final StationStopId? parsed = parseStationStopId(encoded!);
      expect(parsed, isNotNull);
      expect(parsed!.line, '1路');
      expect(parsed.directionParam, '1');
      expect(parsed.sequence, 7);
      // ETA 用 0 基：站序 1 → index 0。
      expect(parsed.stationIndex, 6);
    });

    test('encode: sequence < 1 返回 null', () {
      expect(encodeStationStopId(line: '1路', directionParam: '1', sequence: 0), isNull);
      expect(encodeStationStopId(line: '1路', directionParam: '1', sequence: -3), isNull);
    });

    test('encode: 线路名或方向为空返回 null', () {
      expect(encodeStationStopId(line: '', directionParam: '1', sequence: 1), isNull);
      expect(encodeStationStopId(line: '1路', directionParam: '', sequence: 1), isNull);
    });

    test('parse: 各种坏输入返回 null 不抛', () {
      for (final String raw in <String>[
        '',
        '1路',
        '1路:1',
        ':1:7',
        '1路::7',
        '1路:1:0',
        '1路:1:-2',
        '1路:1:abc',
        '1路:1:7:9x',
      ]) {
        expect(parseStationStopId(raw), isNull, reason: 'raw=$raw');
      }
    });

    test('parse: 线路名含冒号时从右侧切分仍正确', () {
      final StationStopId? parsed = parseStationStopId('A:B路:2:15');
      expect(parsed, isNotNull);
      expect(parsed!.line, 'A:B路');
      expect(parsed.directionParam, '2');
      expect(parsed.sequence, 15);
    });
  });
}
