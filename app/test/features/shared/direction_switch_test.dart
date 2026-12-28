// 换向的候车站匹配（`docs/UI-DESIGN.md` §4.2「换向」、§8 第 8 步验收）。
//
// §8 要求至少覆盖五种情况：环线首尾同名、同名多候选、缺坐标、反向不经过本站、
// 最近候选过远。每一条都对应一种「不要猜」的行为。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/route/direction_switch.dart';

/// 贵阳北站附近，相隔 0.001 度纬度约 111 m。
const GeoPoint _base = GeoPoint(26.6, 106.7);

GeoPoint _offset(double metersNorth) =>
    GeoPoint(_base.latitude + metersNorth / 111320, _base.longitude);

Stop _stop(String id, String name, {GeoPoint? at}) =>
    Stop(id: id, name: name, position: at ?? _base);

RouteDirection _direction(List<Stop> stops) => RouteDirection(
  route: const domain.Route(id: 'r248', name: '248路', displayName: '248'),
  direction: Direction.upper,
  stops: stops,
);

void main() {
  group('环线首尾同名', () {
    test('同名站在首尾各一个时让用户选，不当作对侧', () {
      final RouteDirection loop = _direction(<Stop>[
        _stop('a', '火车站', at: _base),
        _stop('b', '大十字', at: _offset(600)),
        _stop('c', '火车站', at: _offset(1200)),
      ]);

      final DirectionSwitchDecision decision = switchStationTo(
        from: loop,
        stationIndex: 0,
        to: loop,
      );

      expect(decision, isA<SwitchNeedsChoice>());
      final SwitchNeedsChoice choice = decision as SwitchNeedsChoice;
      expect(choice.reason, SwitchChoiceReason.ambiguousName);
      expect(choice.candidates.map((SwitchCandidate c) => c.index), <int>[0, 2]);
    });
  });

  group('同名多候选', () {
    test('两个同名站并列时列出全部候选，不取第一个', () {
      final RouteDirection to = _direction(<Stop>[
        _stop('x', '头桥', at: _base),
        _stop('y', '头桥', at: _offset(80)),
      ]);

      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '头桥')]),
        stationIndex: 0,
        to: to,
      );

      expect(decision, isA<SwitchNeedsChoice>());
      expect((decision as SwitchNeedsChoice).candidates.length, 2);
    });
  });

  group('缺坐标', () {
    test('候选坐标是 (0,0) 时无法确认，要求用户选', () {
      final RouteDirection to = _direction(<Stop>[_stop('x', '大十字', at: const GeoPoint(0, 0))]);

      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '大十字')]),
        stationIndex: 0,
        to: to,
      );

      expect(decision, isA<SwitchNeedsChoice>());
      expect((decision as SwitchNeedsChoice).reason, SwitchChoiceReason.missingCoordinate);
    });

    test('当前站缺坐标时不按坐标找最近，保持无站', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '不存在站', at: const GeoPoint(0, 0))]),
        stationIndex: 0,
        to: _direction(<Stop>[_stop('x', '别的站')]),
      );

      expect(decision, isA<SwitchWithoutStation>());
    });
  });

  group('反向不经过本站', () {
    test('反向没有同名站且无坐标时不给站', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '甲站', at: const GeoPoint(0, 0))]),
        stationIndex: 0,
        to: _direction(<Stop>[_stop('x', '乙站')]),
      );

      expect(decision, isA<SwitchWithoutStation>());
    });

    test('还没选候车站时不顺手给一个', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '甲站')]),
        stationIndex: null,
        to: _direction(<Stop>[_stop('x', '甲站')]),
      );

      expect(decision, isA<SwitchWithoutStation>());
    });

    test('反向一个站都没有', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '甲站')]),
        stationIndex: 0,
        to: _direction(const <Stop>[]),
      );

      expect(decision, isA<SwitchWithoutStation>());
    });
  });

  group('最近候选过远', () {
    test('唯一同名站相隔超过 500 m 时不给直切（同名不同址）', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '大十字', at: _base)]),
        stationIndex: 0,
        to: _direction(<Stop>[_stop('x', '大十字', at: _offset(900))]),
      );

      expect(decision, isA<SwitchNeedsChoice>());
      expect((decision as SwitchNeedsChoice).reason, SwitchChoiceReason.tooFar);
    });

    test('反向无同名站、最近的也超过 500 m 时列出候选让用户挑', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '甲站', at: _base)]),
        stationIndex: 0,
        to: _direction(<Stop>[_stop('x', '乙站', at: _offset(1500))]),
      );

      expect(decision, isA<SwitchNeedsChoice>());
      expect((decision as SwitchNeedsChoice).reason, SwitchChoiceReason.tooFar);
    });
  });

  group('证据充分时直接切', () {
    test('唯一同名站且相距很近 → 直切，不标记最近站兜底', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '大十字', at: _base)]),
        stationIndex: 0,
        to: _direction(<Stop>[_stop('x', '大十字', at: _offset(30))]),
      );

      expect(decision, isA<SwitchDirect>());
      final SwitchDirect direct = decision as SwitchDirect;
      expect(direct.stationIndex, 0);
      expect(direct.usedNearestFallback, isFalse);
    });

    test('反向无同名站但在 500 m 内 → 直切并标记「已选最近站」', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '甲站', at: _base)]),
        stationIndex: 0,
        to: _direction(<Stop>[
          _stop('x', '乙站', at: _offset(400)),
          _stop('y', '丙站', at: _offset(200)),
        ]),
      );

      expect(decision, isA<SwitchDirect>());
      final SwitchDirect direct = decision as SwitchDirect;
      expect(direct.stationIndex, 1, reason: '最近的丙站在索引 1');
      expect(direct.usedNearestFallback, isTrue);
    });

    test('站名带站台序号时按同一站比较', () {
      final DirectionSwitchDecision decision = switchStationTo(
        from: _direction(<Stop>[_stop('s', '头桥②')]),
        stationIndex: 0,
        to: _direction(<Stop>[_stop('x', '头桥', at: _offset(20))]),
      );

      expect(decision, isA<SwitchDirect>());
    });
  });

  test('距离换算：同一点为 0，0.001 度纬度约 111 m', () {
    expect(distanceMeters(_base, _base), 0);
    expect(distanceMeters(_base, _offset(111.32)), closeTo(111.32, 0.5));
  });
}
