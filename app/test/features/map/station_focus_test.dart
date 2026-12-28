// 焦点站命中判定的纯 Dart 测试。见 `app/lib/features/map/station_focus.dart`。
//
// 为什么这些用例值得写：真机上「点站点」的失败模式是**静默的** ——
// 点到 20 米外的另一站、或点空白却保留了旧焦点，界面上都只是「高亮在别处」，
// 用户说不清哪里错了。这里把几何部分钉死，widget 层只负责把坐标传进来。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/map/station_focus.dart';
import 'package:test/test.dart';

/// 贵阳某点的经纬度（GCJ-02）。用固定值而不是随机，便于手算核对。
const double _lat = 26.6470;
const double _lng = 106.6302;

Stop _stop(String id, double lat, double lng, {int sequence = 1}) =>
    Stop(id: id, name: '站$id', position: GeoPoint(lat, lng), sequence: sequence);

void main() {
  group('metersPerPixel', () {
    test('metersPerPixel: 赤道 zoom 0 时 1 像素约 156543 米', () {
      // 40075016.686 / 256 ≈ 156543.03
      expect(metersPerPixel(0, 0), closeTo(156543.0, 1.0));
    });

    test('metersPerPixel: 每放大一级减半', () {
      final double z13 = metersPerPixel(13, _lat);
      final double z14 = metersPerPixel(14, _lat);
      expect(z13 / z14, closeTo(2.0, 0.001));
    });

    test('metersPerPixel: 贵阳纬度下比赤道小约 10 倍（cos 26.6° ≈ 0.894）', () {
      final double equator = metersPerPixel(13, 0);
      final double guiyang = metersPerPixel(13, _lat);
      expect(guiyang / equator, closeTo(0.894, 0.01));
    });
  });

  group('hitRadiusMeters', () {
    test('hitRadiusMeters: zoom 13 时被上限夹到 150 米（原值 375 米会抢错站）', () {
      // 40075016.686 * cos(26.6°) / (2^13 * 256) ≈ 17.07 米/像素
      // 22 像素 ≈ 375 米 —— 超过常见站间距，必须封顶。
      expect(metersPerPixel(13, _lat), closeTo(17.07, 0.2));
      expect(hitRadiusMeters(zoom: 13, latitudeDegrees: _lat), maxHitRadiusMeters);
    });

    test('hitRadiusMeters: 放大到 16 级时约 47 米（17.07/8*22，上下限都不碰）', () {
      expect(hitRadiusMeters(zoom: 16, latitudeDegrees: _lat), closeTo(47.0, 2.0));
    });

    test('hitRadiusMeters: 放大到 18 级时原值只有 11.7 米，被下限提到 12 米', () {
      // 17.07 / 32 * 22 ≈ 11.74 —— 低于下限，说明街道级缩放已经不需要
      // 那么大的触摸容差了，但也不该缩到看不见的范围。
      expect(hitRadiusMeters(zoom: 18, latitudeDegrees: _lat), minHitRadiusMeters);
    });

    test('hitRadiusMeters: 缩小到 10 级时仍被夹在上限，不会大到几百米', () {
      expect(hitRadiusMeters(zoom: 10, latitudeDegrees: _lat), maxHitRadiusMeters);
    });

    test('hitRadiusMeters: 下限只在极端放大时才生效（20 级又 4 像素）', () {
      // 20 级：17.07/128 ≈ 0.133 米/像素，4 像素只有 0.5 米 —— 太苛刻了，
      // 手指根本点不中，所以夹到下限。
      expect(hitRadiusMeters(zoom: 20, latitudeDegrees: _lat, touchPixels: 4), minHitRadiusMeters);
    });
  });

  group('approximateMeters', () {
    test('approximateMeters: 同一点距离为 0', () {
      expect(approximateMeters(lat1: _lat, lng1: _lng, lat2: _lat, lng2: _lng), 0.0);
    });

    test('approximateMeters: 纬度差 0.001° 约 110.6 米', () {
      final double d = approximateMeters(lat1: _lat, lng1: _lng, lat2: _lat + 0.001, lng2: _lng);
      expect(d, closeTo(110.6, 1.0));
    });

    test('approximateMeters: 经度差 0.001° 在贵阳纬度约 98.9 米（乘 cos）', () {
      final double d = approximateMeters(lat1: _lat, lng1: _lng, lat2: _lat, lng2: _lng + 0.001);
      expect(d, closeTo(98.9, 1.5));
    });

    test('approximateMeters: 经纬度对称（A→B 与 B→A 相等）', () {
      final double ab = approximateMeters(
        lat1: _lat,
        lng1: _lng,
        lat2: _lat + 0.002,
        lng2: _lng + 0.003,
      );
      final double ba = approximateMeters(
        lat1: _lat + 0.002,
        lng1: _lng + 0.003,
        lat2: _lat,
        lng2: _lng,
      );
      expect(ab, closeTo(ba, 0.001));
    });
  });

  group('nearestStopWithin', () {
    test('nearestStopWithin: 半径内有唯一站时返回它', () {
      final stops = <Stop>[_stop('a', _lat, _lng)];
      final Stop? hit = nearestStopWithin(stops, latitude: _lat, longitude: _lng, radiusMeters: 50);
      expect(hit?.id, 'a');
    });

    test('nearestStopWithin: 半径内有两个站时返回更近的那个', () {
      // a 在触点北 30 米，b 在触点北 10 米。
      final stops = <Stop>[_stop('a', _lat + 0.00027, _lng), _stop('b', _lat + 0.00009, _lng)];
      final Stop? hit = nearestStopWithin(
        stops,
        latitude: _lat,
        longitude: _lng,
        radiusMeters: 100,
      );
      expect(hit?.id, 'b');
    });

    test('nearestStopWithin: 所有站都在半径外时返回 null（不是最近的站）', () {
      // 关键语义：这里**不能**退化成「返回最近的站」。用户点空白处就是要
      // 清除焦点，硬给一个 300 米外的站会让收藏带上完全错误的站序。
      final stops = <Stop>[_stop('far', _lat + 0.01, _lng)];
      final Stop? hit = nearestStopWithin(stops, latitude: _lat, longitude: _lng, radiusMeters: 50);
      expect(hit, isNull);
    });

    test('nearestStopWithin: 空站表返回 null', () {
      expect(
        nearestStopWithin(<Stop>[], latitude: _lat, longitude: _lng, radiusMeters: 100),
        isNull,
      );
    });

    test('nearestStopWithin: 距离完全相同时按 id 字典序（结果稳定）', () {
      // 触点在两站正中，距离都是 0.0001° 纬度。
      final stops = <Stop>[_stop('z', _lat + 0.0001, _lng), _stop('a', _lat - 0.0001, _lng)];
      final Stop? first = nearestStopWithin(
        stops,
        latitude: _lat,
        longitude: _lng,
        radiusMeters: 100,
      );
      final Stop? reversed = nearestStopWithin(
        stops.reversed.toList(),
        latitude: _lat,
        longitude: _lng,
        radiusMeters: 100,
      );
      expect(first?.id, 'a');
      expect(reversed?.id, 'a', reason: '换 List 顺序后仍命中同一个站');
    });

    test('nearestStopWithin: 环线同名站按 id 区分（火车站 order 1 与 20）', () {
      // 1 路环线的「火车站」在站序 1 与 20 各出现一次，坐标相近但 id 不同。
      // 命中判定比的是 id，不会因为站名一样而选错。
      final stops = <Stop>[
        _stop('1路:1:1', _lat, _lng, sequence: 1),
        _stop('1路:1:20', _lat + 0.00002, _lng, sequence: 20),
      ];
      // 触点落在站 1 上（两站相距仅 2.2 米，这里取站 1 正上方 0.00001°≈1.1 米）。
      final Stop? hit = nearestStopWithin(
        stops,
        latitude: _lat + 0.00001,
        longitude: _lng,
        radiusMeters: 100,
      );
      expect(hit?.id, '1路:1:1');
      expect(hit?.sequence, 1);
    });
  });
}
