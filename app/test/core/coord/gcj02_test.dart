import 'dart:math' as math;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:test/test.dart';

/// 球面距离（米），只用于测试断言。Haversine 公式。
double _distanceMeters(GeoPoint a, GeoPoint b) {
  const earthRadius = 6371008.8;
  final lat1 = a.latitude * math.pi / 180.0;
  final lat2 = b.latitude * math.pi / 180.0;
  final dLat = lat2 - lat1;
  final dLng = (b.longitude - a.longitude) * math.pi / 180.0;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadius * math.asin(math.sqrt(h.toDouble()));
}

void main() {
  group('isOutOfChina', () {
    test('isOutOfChina: 贵阳 在中国境内返回 false', () {
      expect(isOutOfChina(const GeoPoint(26.578, 106.713)), isFalse);
    });

    test('isOutOfChina: 东京 在中国境外返回 true', () {
      expect(isOutOfChina(const GeoPoint(35.6895, 139.6917)), isTrue);
    });

    test('isOutOfChina: 经度下边界 72.004 仍在境内（闭区间）', () {
      expect(isOutOfChina(const GeoPoint(40.0, 72.004)), isFalse);
      expect(isOutOfChina(const GeoPoint(40.0, 72.0039)), isTrue);
    });

    test('isOutOfChina: 纬度上边界 55.8271 仍在境内（闭区间）', () {
      expect(isOutOfChina(const GeoPoint(55.8271, 100.0)), isFalse);
      expect(isOutOfChina(const GeoPoint(55.8272, 100.0)), isTrue);
    });
  });

  group('wgs84ToGcj02', () {
    // 期望值由独立的 Python 实现复算得出（tools/_tmp_gcj_vectors.py），
    // 不是从本文件的被测代码抄来的 —— 否则测试只是在验证自己。
    test('wgs84ToGcj02: 天安门 与独立复算值误差 <2 m', () {
      final result = wgs84ToGcj02(const GeoPoint(39.908692, 116.397477));
      const expected = GeoPoint(39.910095494, 116.403720567);
      expect(_distanceMeters(result, expected), lessThan(2.0), reason: '实际 $result，期望 $expected');
    });

    test('wgs84ToGcj02: 贵阳北站 与独立复算值误差 <2 m', () {
      final result = wgs84ToGcj02(const GeoPoint(26.626, 106.669));
      const expected = GeoPoint(26.622396747, 106.672662491);
      expect(_distanceMeters(result, expected), lessThan(2.0), reason: '实际 $result，期望 $expected');
    });

    test('wgs84ToGcj02: 贵阳喷水池 与独立复算值误差 <2 m', () {
      final result = wgs84ToGcj02(const GeoPoint(26.578, 106.713));
      const expected = GeoPoint(26.574477226, 106.716771034);
      expect(_distanceMeters(result, expected), lessThan(2.0), reason: '实际 $result，期望 $expected');
    });

    test('wgs84ToGcj02: 贵阳的偏移方向为 纬度变小、经度变大', () {
      // 贵州位于中央经线 105°E 以东、35°N 以南，国测局偏移在此象限固定。
      // 断言方向（而非具体数值）能发现多项式抄错符号这类错误。
      const wgs = GeoPoint(26.578, 106.713);
      final gcj = wgs84ToGcj02(wgs);
      expect(gcj.latitude, lessThan(wgs.latitude));
      expect(gcj.longitude, greaterThan(wgs.longitude));
    });

    test('wgs84ToGcj02: 偏移量在 ±0.01 度以内（_maxOffsetDegrees 钳制）', () {
      const wgs = GeoPoint(26.578, 106.713);
      final gcj = wgs84ToGcj02(wgs);
      expect((gcj.latitude - wgs.latitude).abs(), lessThanOrEqualTo(0.01));
      expect((gcj.longitude - wgs.longitude).abs(), lessThanOrEqualTo(0.01));
    });

    test('wgs84ToGcj02: 境外点原样返回', () {
      const tokyo = GeoPoint(35.6895, 139.6917);
      expect(wgs84ToGcj02(tokyo), tokyo);
    });

    test('wgs84ToGcj02: 同一输入多次调用结果一致（无隐藏状态）', () {
      const wgs = GeoPoint(26.578, 106.713);
      expect(wgs84ToGcj02(wgs), wgs84ToGcj02(wgs));
    });
  });

  group('gcj02ToWgs84', () {
    test('gcj02ToWgs84: 天安门 往返误差 <0.01 m', () {
      const wgs = GeoPoint(39.908692, 116.397477);
      final back = gcj02ToWgs84(wgs84ToGcj02(wgs));
      expect(_distanceMeters(wgs, back), lessThan(0.01), reason: '实际 $back');
    });

    test('gcj02ToWgs84: 贵阳三点 往返误差均 <0.01 m', () {
      const points = <GeoPoint>[
        GeoPoint(26.626, 106.669),
        GeoPoint(26.578, 106.713),
        GeoPoint(26.557889, 106.704027),
      ];
      for (final wgs in points) {
        final back = gcj02ToWgs84(wgs84ToGcj02(wgs));
        expect(_distanceMeters(wgs, back), lessThan(0.01), reason: '$wgs → $back');
      }
    });

    test('gcj02ToWgs84: 境外点原样返回', () {
      const tokyo = GeoPoint(35.6895, 139.6917);
      expect(gcj02ToWgs84(tokyo), tokyo);
    });

    test('gcj02ToWgs84: 结果是向西南修正（GCJ 点转回 WGS 时纬度变大、经度变小）', () {
      const gcj = GeoPoint(26.574477226, 106.716771034);
      final wgs = gcj02ToWgs84(gcj);
      expect(wgs.latitude, greaterThan(gcj.latitude));
      expect(wgs.longitude, lessThan(gcj.longitude));
    });
  });

  group('GeoPoint', () {
    test('GeoPoint: 值相等语义（同经纬度即相等）', () {
      expect(const GeoPoint(26.5, 106.7), const GeoPoint(26.5, 106.7));
      expect(const GeoPoint(26.5, 106.7).hashCode, const GeoPoint(26.5, 106.7).hashCode);
      expect(const GeoPoint(26.5, 106.7), isNot(const GeoPoint(26.5, 106.8)));
    });

    test('GeoPoint: copyWith 只改指定字段', () {
      const p = GeoPoint(26.5, 106.7);
      expect(p.copyWith(latitude: 27.0), const GeoPoint(27.0, 106.7));
      expect(p.copyWith(longitude: 107.0), const GeoPoint(26.5, 107.0));
      expect(p.copyWith(), p);
    });

    test('GeoPoint: toString 固定 6 位小数', () {
      expect(const GeoPoint(26.5, 106.7).toString(), 'GeoPoint(26.500000, 106.700000)');
    });

    test('GeoPoint: 越界纬度触发 assert（不静默钳制）', () {
      expect(() => GeoPoint(91.0, 106.7), throwsA(isA<AssertionError>()));
      expect(() => GeoPoint(-91.0, 106.7), throwsA(isA<AssertionError>()));
    });

    test('GeoPoint: 越界经度触发 assert（不静默钳制）', () {
      expect(() => GeoPoint(26.5, 181.0), throwsA(isA<AssertionError>()));
      expect(() => GeoPoint(26.5, -181.0), throwsA(isA<AssertionError>()));
    });
  });
}
