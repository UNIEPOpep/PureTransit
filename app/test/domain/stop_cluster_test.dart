/// 同一站簇里其他站台 id 的查询（`docs/UI-DESIGN.md` §4.1「附近」、§4.4「多站台」）。
///
/// 真机现场（2026-12-11）：首页「附近」的「明珠大道」一行画了 5 个线路徽标
/// （202/204/210/248/B267），点进去只看到 1 条线路。原因是**每条线路有自己
/// 的站点记录**：`stops.json` 里「明珠大道」有 5 个不同 `id`，各挂一条线路。
/// 首页按站名+50m 聚成一行，点击却只传了其中一个 `id`。
///
/// 这里要的是「这一簇还有哪些站台 id」，与 `transfersAt` / `routesAt` 用
/// **同一套判定**（规范化站名相同且距离 ≤ 50 m），否则同一簇会出现
/// 「首页 5 个徽标、点进去 1 条线路」这种自相矛盾。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart';

GeoPoint _at(double metersNorth, {double metersEast = 0}) =>
    GeoPoint(26.58 + metersNorth / 111320, 106.71 + metersEast / (111320 * 0.894));

RouteDirection _direction({
  required String routeName,
  required Map<String, Stop> stops,
  Direction direction = Direction.upper,
}) {
  return RouteDirection(
    route: domain.Route(id: routeName, name: routeName, displayName: routeName),
    direction: direction,
    stops: stops.values.toList(growable: false),
  );
}

Stop _stop(String id, String name, {double metersNorth = 0, double metersEast = 0}) => Stop(
  id: id,
  name: name,
  position: _at(metersNorth, metersEast: metersEast),
);

void main() {
  // 「明珠大道」真机上有 5 条线路各一条记录，坐标差在几米内。
  final List<RouteDirection> catalog = <RouteDirection>[
    _direction(routeName: '202路', stops: <String, Stop>{'s202': _stop('s202', '明珠大道')}),
    _direction(
      routeName: '204路',
      stops: <String, Stop>{'s204': _stop('s204', '明珠大道', metersNorth: 3)},
    ),
    _direction(
      routeName: '210路',
      stops: <String, Stop>{'s210': _stop('s210', '明珠大道', metersEast: 4)},
    ),
    _direction(
      routeName: '248路',
      stops: <String, Stop>{'s248': _stop('s248', '明珠大道', metersNorth: 6)},
    ),
    _direction(
      routeName: 'B267路',
      stops: <String, Stop>{'s267': _stop('s267', '明珠大道', metersEast: 8)},
    ),
  ];

  group('coLocatedStopIds', () {
    test('同一站簇返回全部站台 id，含自己且排在最前', () {
      final StopTransferIndex index = StopTransferIndex.fromDirections(catalog);
      final Stop self = _stop('s248', '明珠大道', metersNorth: 6);

      final List<String>? ids = index.coLocatedStopIds(self);

      expect(ids, isNotNull);
      expect(ids!.first, 's248', reason: '自己排最前，调用方可以直接当主站用');
      expect(ids.toSet(), <String>{'s202', 's204', 's210', 's248', 's267'});
    });

    test('距离超过 50 米的同名站不算同一簇', () {
      final StopTransferIndex index = StopTransferIndex.fromDirections(<RouteDirection>[
        _direction(routeName: '202路', stops: <String, Stop>{'near': _stop('near', '大十字')}),
        // 隔了 300 米：同名但不是一个站台，不能合并。
        _direction(
          routeName: '248路',
          stops: <String, Stop>{'far': _stop('far', '大十字', metersNorth: 300)},
        ),
      ]);

      final List<String>? ids = index.coLocatedStopIds(_stop('near', '大十字'));

      expect(ids, <String>['near']);
    });

    test('站名规范化后没有信息量时返回 null，不是空表', () {
      // 返回空表会被上层画成「这个站没有线路」，把不知道说成确定（R2）。
      final StopTransferIndex index = StopTransferIndex.fromDirections(catalog);
      final List<String>? ids = index.coLocatedStopIds(_stop('x', '（新区）'));

      expect(ids, isNull);
    });

    test('空目录返回 null', () {
      final StopTransferIndex index = StopTransferIndex.fromDirections(const <RouteDirection>[]);
      expect(index.coLocatedStopIds(_stop('x', '明珠大道')), isNull);
    });

    test('同一站台 id 在多条线路里出现只返回一次', () {
      final List<RouteDirection> shared = <RouteDirection>[
        _direction(routeName: '202路', stops: <String, Stop>{'dup': _stop('dup', '明珠大道')}),
        _direction(
          routeName: '202路',
          direction: Direction.down,
          stops: <String, Stop>{'dup': _stop('dup', '明珠大道')},
        ),
      ];
      final StopTransferIndex index = StopTransferIndex.fromDirections(shared);

      expect(index.coLocatedStopIds(_stop('dup', '明珠大道')), <String>['dup']);
    });
  });
}
