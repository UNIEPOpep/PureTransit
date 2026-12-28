// 解析层读 `busToStationDistance`（`docs/DATA-CONTRACT.md:231`，int 米）。
//
// 为什么单独一份测试：这个字段是**可选**的，坏掉时不能让整条到站信息抛
// （那会把「这一站有 3 辆车」变成「这一站取数失败」）。三条路径都要钉：
// 正常 int、缺失、类型不对。
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/mygolbs/parsers/station_arrivals.dart';
import 'package:puretransit/domain/entities/station_arrival.dart';

Map<String, Object?> _raw({Object? meters = 590}) => <String, Object?>{
  'stationIndex': '5',
  'busNumber': '贵A1234',
  'busToStationCount': 2,
  'busToStationTime': 2.0,
  'busToStationDistance': meters,
};

void main() {
  test('读 int 距离', () {
    final StationArrival arrival = parseStationArrival(_raw());
    expect(arrival.busToStationMeters, 590);
  });

  test('距离缺失是 null，不影响其余字段', () {
    final StationArrival arrival = parseStationArrival(_raw(meters: null));
    expect(arrival.busToStationMeters, isNull);
    expect(arrival.busToStationCount, 2);
    expect(arrival.busNumber, '贵A1234');
  });

  test('距离是字符串也能读（上游部分字段实测是字符串）', () {
    expect(parseStationArrival(_raw(meters: '590')).busToStationMeters, 590);
  });

  test('距离类型不对是 null，不抛', () {
    expect(parseStationArrival(_raw(meters: 'abc')).busToStationMeters, isNull);
    expect(parseStationArrival(_raw(meters: <int>[1])).busToStationMeters, isNull);
  });

  test('距离是浮点时取整（契约写 int，但不因此让整条记录作废）', () {
    expect(parseStationArrival(_raw(meters: 590.4)).busToStationMeters, 590);
  });

  test('busNumber 缺失是 null（未知），不是空串', () {
    final Map<String, Object?> raw = _raw()..remove('busNumber');
    expect(parseStationArrival(raw).busNumber, isNull);
  });

  test('busNumber 是空串时保留空串（上游给了字段但值为空）', () {
    expect(parseStationArrival(_raw()..['busNumber'] = '').busNumber, '');
  });

  test('busNumber 类型不对是 Failure（不是静默 null/空串）', () {
    expect(
      () => parseStationArrival(_raw()..['busNumber'] = 123),
      throwsA(isA<Failure>().having((Failure f) => f.code, 'code', 'PARSE_TYPE_MISMATCH')),
    );
  });
}
