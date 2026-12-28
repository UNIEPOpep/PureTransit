/// §4.4 两条纯规则：站台标题拼接、对比选择上限。
///
/// 单独测纯函数而不是靠 Widget 测试：这两条的边界（一个终点站都没有、
/// 已在对比中的线路计入上限、对比表本身已满）用 Widget 测试要 pump 整页
/// 地图与 ETA 控制器才能触达，且失败信息会指向看不懂的 render tree。
library;

import 'package:puretransit/domain/entities/compare_route.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/features/shared/route/terminus_index.dart';
import 'package:puretransit/features/shared/stop/stop_detail_rules.dart';
import 'package:test/test.dart';

Stop _stop(String name) => Stop(id: 's-$name', name: name, position: const GeoPoint(26.6, 106.7));

RouteDirection _line(String name, {List<String> toward = const <String>['终点站']}) => RouteDirection(
  route: domain.Route(id: 'r-$name', name: '$name路', displayName: name),
  direction: Direction.upper,
  stops: <Stop>[_stop('起点'), ...toward.map(_stop)],
);

void main() {
  group('platformHeaderLabel', () {
    test('一个终点站都查不到时只写站名，不编「往 方向」', () {
      // 站表为空：TerminusIndex 取不到终点站（不是「终点站叫起点」）。
      final List<RouteDirection> lines = <RouteDirection>[
        RouteDirection(
          route: const domain.Route(id: 'r-248', name: '248路', displayName: '248'),
          direction: Direction.upper,
          stops: const <Stop>[],
        ),
      ];
      final TerminusIndex termini = TerminusIndex(lines);

      final String label = platformHeaderLabel(stopName: '喷水池', lines: lines, termini: termini);

      expect(label, '喷水池');
      expect(label.contains('往'), isFalse);
    });

    test('没有索引（termini 为 null）时也只写站名', () {
      final List<RouteDirection> lines = <RouteDirection>[_line('248')];

      final String label = platformHeaderLabel(stopName: '喷水池', lines: lines, termini: null);

      expect(label, '喷水池');
    });

    test('一个终点站时写「站名 · 往 X 方向」', () {
      final List<RouteDirection> lines = <RouteDirection>[
        _line('248', toward: const <String>['贵阳北站']),
      ];
      final TerminusIndex termini = TerminusIndex(lines);

      final String label = platformHeaderLabel(stopName: '喷水池', lines: lines, termini: termini);

      expect(label, '喷水池 · 往 贵阳北站 方向');
    });

    test('多个不同终点站去重后写「A / B」', () {
      final List<RouteDirection> lines = <RouteDirection>[
        _line('248', toward: const <String>['贵阳北站']),
        _line('27', toward: const <String>['火车站']),
      ];
      final TerminusIndex termini = TerminusIndex(lines);

      final String label = platformHeaderLabel(stopName: '喷水池', lines: lines, termini: termini);

      expect(label, '喷水池 · 往 贵阳北站 / 火车站 方向');
    });

    test('多个相同终点站只写一次', () {
      final List<RouteDirection> lines = <RouteDirection>[
        _line('248', toward: const <String>['贵阳北站']),
        _line('27', toward: const <String>['贵阳北站']),
      ];
      final TerminusIndex termini = TerminusIndex(lines);

      final String label = platformHeaderLabel(stopName: '喷水池', lines: lines, termini: termini);

      expect(label, '喷水池 · 往 贵阳北站 方向');
    });
  });

  group('canSelectMore', () {
    test('总数已到 5 上限时一条都勾不了', () {
      expect(canSelectMore(selected: 0, total: 5), isFalse);
    });

    test('本次勾选到 5 上限时不能再勾', () {
      expect(canSelectMore(selected: 5, total: 0), isFalse);
    });

    test('未满时可以再勾', () {
      expect(canSelectMore(selected: 2, total: 2), isTrue);
    });
  });

  group('compareSelectionCount', () {
    test('已对比 + 新勾去重后计数', () {
      final List<CompareRoute> existing = <CompareRoute>[
        const CompareRoute(routeId: 'r-248', direction: Direction.upper, slot: 0),
      ];
      final Set<String> selected = <String>{'r-248/upper', 'r-27/upper'};

      // r-248/upper 已在 existing 里，去重后应是 2（248 + 27），不是 3。
      expect(compareSelectionCount(existing: existing, selectedKeys: selected), 2);
    });

    test('空集合为 0', () {
      expect(
        compareSelectionCount(existing: const <CompareRoute>[], selectedKeys: const <String>{}),
        0,
      );
    });
  });
}
