// `buslines[].to` → 每个方向的终点站。`docs/DATA-CONTRACT.md` §2.6.3。
//
// 为什么这一层要单独测：终点站是用户看到的方向名（「方向 黄山冲」），而这个
// 值来自上游两行数据（同一条线的上下行各一行）。归并逻辑错了会表现为
// 「两个方向显示同一个终点」，用户点哪个都不知道通向哪里。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/route/terminus_index.dart';
import 'package:test/test.dart';

Route _route(String name) => Route(id: name, name: name, displayName: name.replaceAll('路', ''));

LineEntry _routeOnly() => LineEntry(route: _route('3路'));

/// 造一个线路方向。`terminus == null` 表示站表为空（上游没给站序）。
RouteDirection _direction({
  required String id,
  required String name,
  required Direction direction,
  required String? terminus,
}) => RouteDirection(
  route: Route(id: id, name: name, displayName: name.replaceAll('路', '')),
  direction: direction,
  stops: terminus == null
      ? const <Stop>[]
      : <Stop>[
          const Stop(id: 'start', name: '起点', position: GeoPoint(26.56, 106.70)),
          Stop(id: 'end', name: terminus, position: const GeoPoint(26.57, 106.71)),
        ],
);

void main() {
  group('LineEntry.terminusOf', () {
    test('两个方向各记自己的终点，不互相顶替', () {
      final LineEntry entry = LineEntry(
        route: _route('修文1路'),
        directions: const <Direction>[Direction.upper, Direction.down],
        terminusNames: const <Direction, String>{
          Direction.upper: '新世纪实验学校',
          Direction.down: '阳明牌坊',
        },
      );

      expect(entry.terminusOf(Direction.upper), '新世纪实验学校');
      expect(entry.terminusOf(Direction.down), '阳明牌坊');
    });

    test('没给终点的方向返回 null，不回落成另一方向的值', () {
      final LineEntry entry = LineEntry(
        route: _route('修文1路'),
        directions: const <Direction>[Direction.upper, Direction.down],
        terminusNames: const <Direction, String>{Direction.upper: '新世纪实验学校'},
      );

      expect(entry.terminusOf(Direction.down), isNull);
    });

    test('终点站参与相等比较（换版后终点变了要算新数据）', () {
      final LineEntry a = LineEntry(
        route: _route('3路'),
        directions: const <Direction>[Direction.upper],
        terminusNames: const <Direction, String>{Direction.upper: '黄山冲'},
      );
      final LineEntry b = LineEntry(
        route: _route('3路'),
        directions: const <Direction>[Direction.upper],
        terminusNames: const <Direction, String>{Direction.upper: '火车站'},
      );

      expect(a == b, isFalse);
    });

    test('空 terminusNames 与不传等价（老构造点不用改）', () {
      final LineEntry a = _routeOnly();
      final LineEntry b = LineEntry(route: _route('3路'));
      expect(a, b);
    });
  });

  group('TerminusIndex', () {
    test('按 Route.id 与按线路名都能查到（收藏可能存任一形态）', () {
      final TerminusIndex index = TerminusIndex(<RouteDirection>[
        _direction(id: 'r11', name: '3路', direction: Direction.upper, terminus: '黄山冲'),
      ]);

      expect(index.terminusOf('r11', Direction.upper), '黄山冲');
      expect(index.terminusOf('3路', Direction.upper), '黄山冲');
    });

    test('查不到时返回 null，不猜最近的一条', () {
      final TerminusIndex index = TerminusIndex(<RouteDirection>[
        _direction(id: 'r11', name: '3路', direction: Direction.upper, terminus: '黄山冲'),
      ]);

      expect(index.terminusOf('r11', Direction.down), isNull);
      expect(index.terminusOf('999路', Direction.upper), isNull);
    });

    test('站表为空的线路不入索引（没有终点就不假装有）', () {
      final TerminusIndex index = TerminusIndex(<RouteDirection>[
        _direction(id: 'r11', name: '3路', direction: Direction.upper, terminus: null),
      ]);

      expect(index.entries, isEmpty);
      expect(index.terminusOf('3路', Direction.upper), isNull);
    });

    // 收藏卡与线路详情要写「起点 → 终点」和「第 N 站」，所以索引同时得能给
    // 起点与站序。站表为空时全部返回 null —— 不是「第 0 站」。
    test('给出起点站名与站数', () {
      final TerminusIndex index = TerminusIndex(<RouteDirection>[
        _direction(id: 'r11', name: '3路', direction: Direction.upper, terminus: '黄山冲'),
      ]);

      expect(index.originOf('3路', Direction.upper), '起点');
      expect(index.stopCountOf('3路', Direction.upper), 2);
      expect(index.originOf('999路', Direction.upper), isNull);
      expect(index.stopCountOf('999路', Direction.upper), isNull);
    });

    test('按 1 基站序查站名，越界或站表为空时返回 null', () {
      final TerminusIndex index = TerminusIndex(<RouteDirection>[
        _direction(id: 'r11', name: '3路', direction: Direction.upper, terminus: '黄山冲'),
      ]);

      expect(index.stopNameAt('3路', Direction.upper, 1), '起点');
      expect(index.stopNameAt('3路', Direction.upper, 2), '黄山冲');
      // 0 / 负数 / 越界都不是「首站」：站序是 1 基，拿 1 顶替就是编数据（R2）。
      expect(index.stopNameAt('3路', Direction.upper, 0), isNull);
      expect(index.stopNameAt('3路', Direction.upper, 3), isNull);
      expect(index.stopNameAt('3路', Direction.down, 1), isNull);
    });

    test('空站表的线路查起点、站数、站序都返回 null', () {
      final TerminusIndex index = TerminusIndex(<RouteDirection>[
        _direction(id: 'r11', name: '3路', direction: Direction.upper, terminus: null),
      ]);

      expect(index.originOf('3路', Direction.upper), isNull);
      expect(index.stopCountOf('3路', Direction.upper), isNull);
      expect(index.stopNameAt('3路', Direction.upper, 1), isNull);
    });
  });
}
