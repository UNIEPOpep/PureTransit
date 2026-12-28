/// T1.6 验收测试：CMD=104 响应分类与 `Vehicle` 解析。
///
/// **全部用 fixture，不碰网络**（`CONVENTIONS.md` §6.3、`AGENTS.md` R4）。
/// fixture 里的坐标是真实量级的贵阳市坐标，但不指向任何真实车辆 ——
/// 只需要验证「原样透传、不做偏移」（`DATA-CONTRACT.md` §6.1）。
///
/// 测试命名：`'<被测函数>: <场景> <预期>'`（`CONVENTIONS.md` §6.2）。
library;

import 'dart:convert';

import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/mygolbs/classify_realtime.dart';
import 'package:puretransit/data/mygolbs/error_mapper.dart';
import 'package:puretransit/data/mygolbs/parsers/vehicles.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:test/test.dart';

/// 一台上游格式的车。字段名严格照 `DATA-CONTRACT.md` §2.4.2：
/// 坐标是**下划线**命名（§2.4.4 的驼峰写法是另一个命令，不得混用）。
Map<String, Object?> _vehicleJson({
  String busNumber = '004657',
  String statusType = '2',
  Object busLat = 26.5798,
  Object busLng = 106.7137,
  Object recTime = 1793484127997,
  Object? stationLat = 26.5802,
  Object? stationLng = 106.7141,
  String stationName = '遵义路',
  Object? distance = 118.4,
  Object? angle = 87.0,
  Object? index = 3,
  String busType = '无障碍',
}) {
  return <String, Object?>{
    'busNumber': busNumber,
    'statusType': statusType,
    'bus_lat': busLat,
    'bus_lng': busLng,
    '_recTime': recTime,
    'station_lat': stationLat,
    'station_lng': stationLng,
    'stationName': stationName,
    'busToStationNiheDistance': distance,
    'angle': angle,
    'index': index,
    'busType': busType,
  };
}

/// 构造一份完整的上游响应。
Map<String, Object?> _response({Object status = '1', Object? list, Object? hasReal}) {
  return <String, Object?>{
    'status': status,
    if (list != null) 'list': list,
    if (hasReal != null) 'hasReal': hasReal,
  };
}

void main() {
  group('classifyRealtime', () {
    test('classifyRealtime: status=="1" 且有 list → success', () {
      final response = _response(list: <Object?>[_vehicleJson()]);

      expect(classifyRealtime(response), RealtimeKind.success);
    });

    test('classifyRealtime: list 是空数组也算 success（不是「无车」错误）', () {
      final response = _response(list: <Object?>[]);

      // 红线：空列表与「上游说没车」是两种不同的东西。
      // success 交给 UI 显示「暂无车辆」，不要变成错误弹窗。
      expect(classifyRealtime(response), RealtimeKind.success);
    });

    test('classifyRealtime: hasReal=="0" 且没有 list → unavailable', () {
      final response = _response(hasReal: '0');

      expect(classifyRealtime(response), RealtimeKind.unavailable);
    });

    test('classifyRealtime: hasReal==0（数字）同样判 unavailable', () {
      // 上游数字/字符串两种写法都出现过，参考实现用 str() 包一层正是为此。
      final response = _response(hasReal: 0);

      expect(classifyRealtime(response), RealtimeKind.unavailable);
    });

    test('classifyRealtime: 既无 list 也无 hasReal → apiError（不猜成无车）', () {
      final response = _response();

      // 缺键说明契约变了，必须暴露成错误，不能默默显示「没车」。
      expect(classifyRealtime(response), RealtimeKind.apiError);
    });

    test('classifyRealtime: hasReal 是 false 不算 "0" → apiError', () {
      final response = _response(hasReal: false);

      // Python 里 str(False) == "False"，不等于 "0"。逐字对齐。
      expect(classifyRealtime(response), RealtimeKind.apiError);
    });
  });

  group('parseVehicles', () {
    test('parseVehicles: 一台车 → 一个 Vehicle，字段逐项对上', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson()]);

      expect(vehicles, hasLength(1));
      final vehicle = vehicles.single;
      expect(vehicle.busNumber, '004657');
      expect(vehicle.status, VehicleStatus.moving);
      expect(vehicle.statusTypeRaw, '2');
      expect(vehicle.focusStationName, '遵义路');
      expect(vehicle.distanceToNextStopMeters, 118.4);
      expect(vehicle.headingDegrees, 87.0);
      expect(vehicle.stationIndex, 3);
      expect(vehicle.busType, '无障碍');
    });

    test('parseVehicles: busNumber "00712" 保持字符串不丢前导零', () {
      // 红线 R2：前导零是上游给的语义，转成 int 就永久丢了。
      final vehicles = parseVehicles(<Object?>[_vehicleJson(busNumber: '00712')]);

      expect(vehicles.single.busNumber, '00712');
      expect(vehicles.single.busNumber, isA<String>());
    });

    test('parseVehicles: _recTime 毫秒时间戳 → DateTime（UTC 绝对时刻）', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson(recTime: 1793484127997)]);

      final observedAt = vehicles.single.observedAt;
      expect(observedAt.isUtc, isTrue);
      expect(observedAt.millisecondsSinceEpoch, 1793484127997);
      // 不是 DateTime.now()：时间必须来自上游，否则「数据新鲜度」是编的。
      expect(observedAt.isBefore(DateTime.utc(2026, 1, 1)), isFalse);
    });

    test('parseVehicles: _recTime 是数字字符串也能解析', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson(recTime: '1793484127997')]);

      expect(vehicles.single.observedAt.millisecondsSinceEpoch, 1793484127997);
    });

    test('parseVehicles: statusType "0" → arrived', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson(statusType: '0')]);

      expect(vehicles.single.status, VehicleStatus.arrived);
    });

    test('parseVehicles: statusType "9" → unknown 且原值保留', () {
      // 未在白名单里的状态不得猜成 arrived/moving，但也不能丢：
      // UI 要能显示「状态未知（9）」（DATA-CONTRACT.md §2.4.2）。
      final vehicles = parseVehicles(<Object?>[_vehicleJson(statusType: '9')]);

      expect(vehicles.single.status, VehicleStatus.unknown);
      expect(vehicles.single.statusTypeRaw, '9');
    });

    test('parseVehicles: 坐标原样透传，不做 GCJ-02 偏移', () {
      // §6.1 实测：上游已是 GCJ-02，误转一次中位偏移 52.96 m、
      // 最大 227 m，而站距只有 300–600 m —— 足以把车挪到隔壁站。
      final vehicles = parseVehicles(<Object?>[_vehicleJson(busLat: 26.5798, busLng: 106.7137)]);

      expect(vehicles.single.position.latitude, 26.5798);
      expect(vehicles.single.position.longitude, 106.7137);
    });

    test('parseVehicles: 缺 station_lat/lng → focusStationPosition 为 null', () {
      // R2：没有关注站坐标就是没有，不补 (0,0)。
      final vehicles = parseVehicles(<Object?>[_vehicleJson(stationLat: null, stationLng: null)]);

      expect(vehicles.single.focusStationPosition, isNull);
      expect(vehicles.single.focusStationName, '遵义路');
    });

    test('parseVehicles: 只有一半站点坐标也判 null（不拼半个点）', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson(stationLat: 26.58, stationLng: null)]);

      expect(vehicles.single.focusStationPosition, isNull);
    });

    test('parseVehicles: busToStationNiheDistance 缺失 → null 而不是 0', () {
      // R2：0 米是「就在站上」，与「不知道多远」是两件事。
      final vehicles = parseVehicles(<Object?>[_vehicleJson(distance: null)]);

      expect(vehicles.single.distanceToNextStopMeters, isNull);
    });

    test('parseVehicles: index 缺失 → stationIndex 为 null', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson(index: null)]);

      expect(vehicles.single.stationIndex, isNull);
    });

    test('parseVehicles: busType 空串归一 null', () {
      final vehicles = parseVehicles(<Object?>[_vehicleJson(busType: '')]);

      expect(vehicles.single.busType, isNull);
    });

    test('parseVehicles: 缺 busNumber → 抛 Failure(MISSING_FIELD)', () {
      final json = _vehicleJson()..remove('busNumber');

      expect(
        () => parseVehicles(<Object?>[json]),
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'PARSE_MISSING_FIELD')),
      );
    });

    test('parseVehicles: bus_lat 是文字 → 抛 Failure(TYPE_MISMATCH)', () {
      final json = _vehicleJson(busLat: '二十六度');

      expect(
        () => parseVehicles(<Object?>[json]),
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'PARSE_TYPE_MISMATCH')),
      );
    });

    test('parseVehicles: list 不是数组 → 抛 Failure(TYPE_MISMATCH)', () {
      expect(
        () => parseVehicles(<String, Object?>{'a': 1}),
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'PARSE_TYPE_MISMATCH')),
      );
    });

    test('parseVehicles: 元素不是对象 → 抛 Failure(TYPE_MISMATCH)', () {
      expect(
        () => parseVehicles(<Object?>['004657']),
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'PARSE_TYPE_MISMATCH')),
      );
    });

    test('parseVehicles: 空数组 → 空列表（不抛异常）', () {
      expect(parseVehicles(<Object?>[]), isEmpty);
    });
  });

  group('error_mapper', () {
    test('mapHttpStatus: 429 → UPSTREAM_DENIED 且 hint 记录状态码', () {
      final failure = mapHttpStatus(429);

      expect(failure.code, 'UPSTREAM_DENIED');
      // 429 不是「没车」，必须是拒绝访问（DATA-CONTRACT.md:56）。
      expect(failure.hint, contains('429'));
    });

    test('mapHttpStatus: 500 → UPSTREAM_STATUS_NOT_1（不是「无车」）', () {
      // 实测 1 路 DIRECTION=2 就返回 500（DATA-CONTRACT.md:169）。
      final failure = mapHttpStatus(500);

      expect(failure.code, 'UPSTREAM_STATUS_NOT_1');
      expect(failure.hint, contains('500'));
    });

    test('mapTransportException: 超时 → NET_TIMEOUT', () {
      final failure = mapTransportException(
        TransportException(TransportFault.timeout, 'connect timeout', StackTrace.current),
      );

      expect(failure.code, 'NET_TIMEOUT');
    });

    test('mapTransportException: TLS 故障 → NET_TLS 且不可重试', () {
      final failure = mapTransportException(
        TransportException(TransportFault.tls, 'handshake failed', StackTrace.current),
      );

      expect(failure.code, 'NET_TLS');
      // 文档明确：TLS 失败可能是中间人劫持，重试没有意义。
      expect(failure.retryable, isFalse);
    });

    test('Failure: toString() 不含原始响应体', () {
      final failure = mapStatusNot1(status: '0', raw: '{"status":"0","secretToken":"abc123"}');

      // R6：raw 一律脱敏，且 toString 刻意不打印它。
      expect(failure.toString(), isNot(contains('secretToken')));
    });
  });

  group('RealtimeResult', () {
    test('RealtimeSuccess: vehicles 不可变（外部改不动内部状态）', () {
      final result = RealtimeSuccess(<Vehicle>[parseVehicle(_vehicleJson())]);

      expect(() => result.vehicles.add(result.vehicles.first), throwsA(anything));
    });

    test('RealtimeUnavailable: 不携带 Failure（没车不是错误）', () {
      const result = RealtimeUnavailable();

      expect(result, isA<RealtimeUnavailable>());
      expect(result, isNot(isA<RealtimeError>()));
    });

    test('RealtimeError: 携带 Failure 供 UI 决定文案', () {
      final failure = mapUpstreamNoData();
      final result = RealtimeError(failure);

      expect(result.failure.code, 'UPSTREAM_NO_DATA');
    });
  });

  group('端到端（fixture 全链路，不含网络）', () {
    test('完整响应 JSON 字符串 → 分类 → 解析出车', () {
      // 用字符串走一遍 jsonDecode，确保 Map<String, Object?> 转换真实可用。
      const body = '''
{
  "status": "1",
  "list": [
    {
      "busNumber": "00712",
      "statusType": "0",
      "bus_lat": 26.579812,
      "bus_lng": 106.713744,
      "_recTime": 1793484127997,
      "station_lat": 26.580011,
      "station_lng": 106.713902,
      "stationName": "遵义路",
      "busToStationNiheDistance": 0.0,
      "angle": 12.5,
      "index": 1,
      "busType": ""
    }
  ]
}
''';
      final decoded = jsonDecode(body) as Map<String, Object?>;

      expect(classifyRealtime(decoded), RealtimeKind.success);

      final vehicles = parseVehicles(decoded['list']);
      final vehicle = vehicles.single;
      expect(vehicle.busNumber, '00712');
      expect(vehicle.status, VehicleStatus.arrived);
      expect(vehicle.position.latitude, 26.579812);
      expect(vehicle.focusStationPosition, isNotNull);
      expect(vehicle.busType, isNull);
    });
  });
}
