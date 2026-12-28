// T2.2 多线路 UI 的纯 Dart 部分测试。
//
// 覆盖 `docs/ai/TASKS.md` T2.2 的四条验收里能在纯 Dart 里验证的三条：
// 选择上限与「不静默丢弃」、共站高亮的数学、线路文案。
//
// **为什么这里不测 `RouteSelector` / `RouteLegend` / 三个图层**：它们都要
// `dart:ui`（`Color`、`Widget`），本机沙箱里 `package:test` 起不来，纯 Dart VM
// 加载不了 `dart:ui`（同 `route_layer_manager_test.dart` 头注）。所以 Widget
// 部分留给用户代跑 `cd app && flutter test test/features/map/`。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/map/route_labels.dart';
import 'package:puretransit/features/shared/map/layers/route_palette.dart';
import 'package:puretransit/features/map/route_selection.dart';
import 'package:puretransit/features/shared/map/layers/route_stop_points.dart';
import 'package:puretransit/features/shared/map/layers/shared_stop_pulse.dart';
import 'package:test/test.dart';

// 用纬度偏移造坐标，避免引入 cos(纬度)（同 route_layer_manager_test.dart）。
const double _metersPerDegreeLat = 111194.93;

GeoPoint _pointAt(double northMeters) =>
    GeoPoint(26.578 + northMeters / _metersPerDegreeLat, 106.713);

Stop _stop(String id, String name, {double northMeters = 0}) =>
    Stop(id: id, name: name, position: _pointAt(northMeters));

Route _route(String name) =>
    Route(id: 'id-$name', name: name, displayName: name.replaceAll('路', ''));

RouteDirection _direction(String routeName, List<Stop> stops, {Direction? which}) =>
    RouteDirection(route: _route(routeName), direction: which ?? Direction.upper, stops: stops);

void main() {
  group('RouteSelection 上限', () {
    test('选择上限当前与配色槽位数相等', () {
      // 两者是两回事，但此刻必须一致，否则「选满 5 条」会撞上配色表的边界。
      expect(routeSelectMaxCount, routeMaxCount);
      expect(routeSelectMaxCount, 5);
    });

    test('空选择：0 条、未满、可再选 5 条', () {
      const selection = RouteSelection.empty();
      expect(selection.length, 0);
      expect(selection.isEmpty, isTrue);
      expect(selection.isFull, isFalse);
      expect(selection.remaining, routeSelectMaxCount);
      expect(selection.keys, isEmpty);
      expect(selection, equals(const RouteSelection.empty()));
    });

    test('add 到第 5 条时满，第 6 条抛 INPUT_TOO_MANY_ROUTES 而不是被丢掉', () {
      var selection = const RouteSelection.empty();
      for (var i = 1; i <= 5; i++) {
        selection = selection.add(_direction('$i路', const <Stop>[]));
      }
      expect(selection.length, 5);
      expect(selection.isFull, isTrue);
      expect(selection.remaining, 0);

      final sixth = _direction('6路', const <Stop>[]);
      // 关键：抛错而不是静默 take(5)。见 route_selection.dart 头注。
      expect(() => selection.add(sixth), throwsA(isA<Failure>()));
      // 原实例没有被改动（不可变）。
      expect(selection.length, 5);
      expect(selection.containsKey(sixth.key), isFalse);
    });

    test('抛出的 Failure 用 inputTooManyRoutes 这条错误码', () {
      var selection = const RouteSelection.empty();
      for (var i = 1; i <= 5; i++) {
        selection = selection.add(_direction('$i路', const <Stop>[]));
      }
      try {
        selection.add(_direction('6路', const <Stop>[]));
        fail('第 6 条应当抛 Failure');
      } on Failure catch (failure) {
        expect(failure.code, ErrorCodes.inputTooManyRoutes.code);
        expect(failure.code, 'INPUT_TOO_MANY_ROUTES');
      }
    });

    test('of 超限同样抛错，不静默截断', () {
      final routes = <RouteDirection>[
        for (var i = 1; i <= 6; i++) _direction('$i路', const <Stop>[]),
      ];
      expect(() => RouteSelection.of(routes), throwsA(isA<Failure>()));
      // 恰好 5 条不抛。
      expect(RouteSelection.of(routes.take(5)).length, 5);
    });

    test('of 先按 key 去重再判上限：重复项不占名额', () {
      final a = _direction('3路', const <Stop>[]);
      final b = _direction('4路', const <Stop>[]);
      // 第 3 个是 a 的重复；若先判上限就会误抛。
      final selection = RouteSelection.of(<RouteDirection>[a, b, a], maxCount: 2);
      expect(selection.length, 2);
      expect(selection.keys, <String>[a.key, b.key]);
    });

    test('maxCount 可配，便于测边界', () {
      final selection = const RouteSelection.empty().add(_direction('3路', const <Stop>[]));
      final two = RouteSelection.of(selection.items, maxCount: 1);
      expect(two.isFull, isTrue);
      expect(() => two.add(_direction('4路', const <Stop>[])), throwsA(isA<Failure>()));
    });
  });

  group('RouteSelection 增删', () {
    test('add 幂等：重复点同一条线不报错也不重复占位', () {
      final three = _direction('3路', const <Stop>[]);
      final once = const RouteSelection.empty().add(three);
      final twice = once.add(three);
      expect(twice.length, 1);
      expect(identical(once, twice), isTrue);
    });

    test('remove 幂等：没选中的 key 返回自身', () {
      final three = _direction('3路', const <Stop>[]);
      final once = const RouteSelection.empty().add(three);
      expect(identical(once, once.remove('不存在')), isTrue);
      expect(once.remove(three.key).isEmpty, isTrue);
    });

    test('toggle：没选就加，选了就删', () {
      final three = _direction('3路', const <Stop>[]);
      final added = const RouteSelection.empty().toggle(three);
      expect(added.length, 1);
      expect(added.containsKey(three.key), isTrue);
      expect(added.toggle(three).isEmpty, isTrue);
    });

    test('toggle 在已满且要加时抛错（同 add）', () {
      var selection = const RouteSelection.empty();
      for (var i = 1; i <= 5; i++) {
        selection = selection.toggle(_direction('$i路', const <Stop>[]));
      }
      expect(selection.isFull, isTrue);
      expect(() => selection.toggle(_direction('6路', const <Stop>[])), throwsA(isA<Failure>()));
      // 已满时 toggle 一条已选中的线是「取消」，不抛。
      expect(selection.toggle(selection.items.first).length, 4);
    });

    test('clear：清空并保持 maxCount；空选择时返回自身', () {
      final selection = const RouteSelection.empty()
          .add(_direction('3路', const <Stop>[]))
          .add(_direction('4路', const <Stop>[]));
      final cleared = selection.clear();
      expect(cleared.isEmpty, isTrue);
      expect(cleared.maxCount, selection.maxCount);
      expect(identical(cleared, cleared.clear()), isTrue);
    });

    test('items 顺序即选取顺序（决定配色谁先占坑）', () {
      final three = _direction('3路', const <Stop>[]);
      final four = _direction('4路', const <Stop>[]);
      var selection = const RouteSelection.empty().add(four).add(three);
      expect(selection.keys, <String>[four.key, three.key]);
      // 删首项后剩下的顺序不动。
      selection = selection.remove(four.key);
      expect(selection.keys, <String>[three.key]);
    });

    test('keys 与 items 一一对应，key 形如 3路/upper', () {
      final upper = _direction('3路', const <Stop>[]);
      final down = _direction('3路', const <Stop>[], which: Direction.down);
      final selection = const RouteSelection.empty().add(upper).add(down);
      // 同一条线的上下行是两个独立选择项。
      expect(selection.length, 2);
      expect(selection.keys, <String>['3路/upper', '3路/down']);
    });

    test('items 是只读视图，改它会抛（不可变）', () {
      final selection = const RouteSelection.empty().add(_direction('3路', const <Stop>[]));
      expect(
        () => selection.items.add(_direction('4路', const <Stop>[])),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });

  group('RouteSelection 相等性', () {
    test('同键同序相等，hashCode 一致', () {
      final a = const RouteSelection.empty()
          .add(_direction('3路', const <Stop>[]))
          .add(_direction('4路', const <Stop>[]));
      final b = const RouteSelection.empty()
          .add(_direction('3路', const <Stop>[]))
          .add(_direction('4路', const <Stop>[]));
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });

    test('顺序不同则不等', () {
      final three = _direction('3路', const <Stop>[]);
      final four = _direction('4路', const <Stop>[]);
      final a = const RouteSelection.empty().add(three).add(four);
      final b = const RouteSelection.empty().add(four).add(three);
      expect(a == b, isFalse);
    });

    test('maxCount 不同则不等', () {
      final three = _direction('3路', const <Stop>[]);
      final a = RouteSelection.of(<RouteDirection>[three], maxCount: 5);
      final b = RouteSelection.of(<RouteDirection>[three], maxCount: 3);
      expect(a == b, isFalse);
    });

    test('toString 不含站表内容，只报键与计数', () {
      final selection = const RouteSelection.empty()
          .add(_direction('3路', <Stop>[_stop('s1', '头桥')]))
          .add(_direction('4路', const <Stop>[]));
      final text = selection.toString();
      expect(text, contains('2/5'));
      expect(text, contains('3路/upper'));
      // 站名不该出现在选择对象的 toString 里（docs/ERRORS.md §4.3）。
      expect(text.contains('头桥'), isFalse);
    });
  });

  group('stopPointsFor 站点合并', () {
    test('无共站时每条线路的站点都保留，顺序为「线路序 → 站序」', () {
      final a = _direction('3路', <Stop>[_stop('a1', '甲'), _stop('a2', '乙')]);
      final b = _direction('4路', <Stop>[_stop('b1', '丙', northMeters: 500)]);
      final points = stopPointsFor(<RouteDirection>[a, b]);
      expect(points.length, 3);
      expect(
        <String>[for (final p in points) '${p.routeKey}:${p.stop.name}'],
        <String>['3路/upper:甲', '3路/upper:乙', '4路/upper:丙'],
      );
    });

    test('同一个 id 的共站只留一个点，归属「先出现的那条线路」', () {
      final shared = _stop('s9', '共站');
      final a = _direction('3路', <Stop>[_stop('a1', '甲'), shared]);
      final b = _direction('4路', <Stop>[shared, _stop('b1', '丙', northMeters: 500)]);
      final points = stopPointsFor(<RouteDirection>[a, b]);
      expect(points.length, 3);
      // 共站归 3 路（routes 里在前），不是 4 路。
      final sharedPoint = points.where((p) => p.stop.id == 's9').single;
      expect(sharedPoint.routeKey, '3路/upper');
    });

    test('空 id 退回按坐标认身份：同坐标算同一站', () {
      final a = _direction('3路', <Stop>[_stop('', '无名站')]);
      final b = _direction('4路', <Stop>[_stop('', '无名站', northMeters: 0)]);
      final points = stopPointsFor(<RouteDirection>[a, b]);
      expect(points.length, 1);
    });

    test('空 id 且坐标不同算两站，不合并', () {
      final a = _direction('3路', <Stop>[_stop('', '无名站')]);
      final b = _direction('4路', <Stop>[_stop('', '无名站', northMeters: 500)]);
      expect(stopPointsFor(<RouteDirection>[a, b]).length, 2);
    });

    test('一空一满的两个站宁可重复也不合并（R2）', () {
      // 同一位置，一个 id 为空、一个有 id：无法证明是同一站，所以画两次。
      final a = _direction('3路', <Stop>[_stop('', '头桥')]);
      final b = _direction('4路', <Stop>[_stop('s1', '头桥')]);
      expect(stopPointsFor(<RouteDirection>[a, b]).length, 2);
    });

    test('同一条线路内的重复站也只留一个点', () {
      final dup = _stop('s1', '甲');
      final a = _direction('3路', <Stop>[dup, _stop('s2', '乙'), dup]);
      final points = stopPointsFor(<RouteDirection>[a]);
      expect(points.length, 2);
    });

    test('空线路列表得到空结果', () {
      expect(stopPointsFor(const <RouteDirection>[]), isEmpty);
      expect(stopPointsFor(<RouteDirection>[_direction('3路', const <Stop>[])]), isEmpty);
    });

    test('RouteStopPoint 的值相等性', () {
      final a = RouteStopPoint(routeKey: '3路/upper', stop: _stop('s1', '甲'));
      final b = RouteStopPoint(routeKey: '3路/upper', stop: _stop('s1', '甲'));
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('甲'));
    });

    test('站点小圆点常量按 docs/MAP.md §4.1 的 L2 描述取值', () {
      expect(stopDotRadiusPx, 4.0);
      expect(stopDotBorderWidthPx, 1.0);
      expect(stopDotOpacity, greaterThan(0.0));
      expect(stopDotOpacity, lessThan(1.0));
    });
  });

  group('sharedStopPulse 相位', () {
    test('周期为 1600ms，能被一整个周期整除回到 0', () {
      expect(sharedStopPulsePeriod, const Duration(milliseconds: 1600));
      expect(sharedStopPulsePhase(Duration.zero), 0.0);
      expect(sharedStopPulsePhase(sharedStopPulsePeriod), 0.0);
      expect(sharedStopPulsePhase(sharedStopPulsePeriod * 3), 0.0);
    });

    test('半周期是 0.5，四分之一是 0.25', () {
      expect(sharedStopPulsePhase(const Duration(milliseconds: 800)), closeTo(0.5, 1e-9));
      expect(sharedStopPulsePhase(const Duration(milliseconds: 400)), closeTo(0.25, 1e-9));
    });

    test('可按自定义周期折算', () {
      expect(
        sharedStopPulsePhase(
          const Duration(milliseconds: 500),
          period: const Duration(milliseconds: 1000),
        ),
        closeTo(0.5, 1e-9),
      );
    });

    test('负时长（时钟回跳）落在 [0,1) 而不是负数，也不用 abs 造成倒放', () {
      final phase = sharedStopPulsePhase(const Duration(milliseconds: -400));
      expect(phase, greaterThanOrEqualTo(0.0));
      expect(phase, lessThan(1.0));
      // -400ms 在 1600ms 周期上等价于 1200ms。
      expect(phase, closeTo(0.75, 1e-9));
      expect(sharedStopPulsePhase(const Duration(milliseconds: -1600)), closeTo(0.0, 1e-9));
    });

    test('周期为零或负抛 ArgumentError', () {
      expect(
        () => sharedStopPulsePhase(Duration.zero, period: Duration.zero),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sharedStopPulsePhase(
          const Duration(milliseconds: 1),
          period: const Duration(milliseconds: -1),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('sharedStopPulse 形态', () {
    test('相位 0 = 最小半径 + 最大不透明度，即 SharedStopPulse.start', () {
      expect(sharedStopPulseAtPhase(0.0), equals(SharedStopPulse.start));
      expect(sharedStopPulseAtPhase(0.0).radiusPx, sharedStopPulseMinRadiusPx);
      expect(sharedStopPulseAtPhase(0.0).opacity, sharedStopPulseMaxOpacity);
    });

    test('相位 1 = 最大半径 + 完全不透明（环消散）', () {
      final end = sharedStopPulseAtPhase(1.0);
      expect(end.radiusPx, closeTo(sharedStopPulseMaxRadiusPx, 1e-9));
      expect(end.opacity, closeTo(0.0, 1e-9));
    });

    test('半径与不透明度都是相位的线性函数（改成缓动会被这条拦住）', () {
      final mid = sharedStopPulseAtPhase(0.5);
      expect(
        mid.radiusPx,
        closeTo(
          sharedStopPulseMinRadiusPx +
              (sharedStopPulseMaxRadiusPx - sharedStopPulseMinRadiusPx) * 0.5,
          1e-9,
        ),
      );
      expect(mid.opacity, closeTo(sharedStopPulseMaxOpacity * 0.5, 1e-9));
    });

    test('相位被 clamp 到 [0,1]：超界不产生越界半径或负透明度', () {
      expect(sharedStopPulseAtPhase(2.0), equals(sharedStopPulseAtPhase(1.0)));
      expect(sharedStopPulseAtPhase(-1.0), equals(sharedStopPulseAtPhase(0.0)));
      expect(sharedStopPulseAtPhase(-1.0).opacity, sharedStopPulseMaxOpacity);
    });

    test('最大不透明度刻意不到 1，环不会压过线路颜色', () {
      expect(sharedStopPulseMaxOpacity, lessThan(1.0));
      expect(sharedStopPulseMaxOpacity, greaterThan(0.0));
      // 起始半径比站点小圆点大，脉冲一开始就能看出「圈套着点」。
      expect(sharedStopPulseMinRadiusPx, greaterThan(stopDotRadiusPx));
      expect(sharedStopPulseMaxRadiusPx, greaterThan(sharedStopPulseMinRadiusPx));
    });

    test('环心常驻标记比脉冲环更不透明，但它不闪烁', () {
      expect(sharedStopPulseCoreOpacity, greaterThan(sharedStopPulseMaxOpacity));
      expect(sharedStopPulseCoreRadiusPx, greaterThan(0.0));
      expect(sharedStopPulseStrokeWidthPx, greaterThan(0.0));
    });

    test('sharedStopPulseAfter 是 phase 与 AtPhase 的组合', () {
      expect(
        sharedStopPulseAfter(const Duration(milliseconds: 800)),
        equals(sharedStopPulseAtPhase(0.5)),
      );
      expect(
        sharedStopPulseAfter(
          const Duration(milliseconds: 250),
          period: const Duration(milliseconds: 1000),
        ),
        equals(sharedStopPulseAtPhase(0.25)),
      );
    });

    test('SharedStopPulse 的值相等性与 toString', () {
      expect(
        SharedStopPulse.start,
        equals(
          const SharedStopPulse(
            radiusPx: sharedStopPulseMinRadiusPx,
            opacity: sharedStopPulseMaxOpacity,
          ),
        ),
      );
      expect(
        SharedStopPulse.start.hashCode,
        const SharedStopPulse(
          radiusPx: sharedStopPulseMinRadiusPx,
          opacity: sharedStopPulseMaxOpacity,
        ).hashCode,
      );
      expect(SharedStopPulse.start.toString(), contains('opacity'));
    });
  });

  group('sharedStopPulse 错位', () {
    test('按索引均匀分档：0→0, 1→0.25, 2→0.5, 3→0.75, 4→回到 0', () {
      expect(sharedStopPulseStagger(0), closeTo(0.0, 1e-9));
      expect(sharedStopPulseStagger(1), closeTo(0.25, 1e-9));
      expect(sharedStopPulseStagger(2), closeTo(0.5, 1e-9));
      expect(sharedStopPulseStagger(3), closeTo(0.75, 1e-9));
      expect(sharedStopPulseStagger(4), closeTo(0.0, 1e-9));
    });

    test('分档数可配', () {
      expect(sharedStopPulseStagger(0, buckets: 2), closeTo(0.0, 1e-9));
      expect(sharedStopPulseStagger(1, buckets: 2), closeTo(0.5, 1e-9));
      expect(sharedStopPulseStagger(3, buckets: 3), closeTo(0.0, 1e-9));
    });

    test('负索引也落在 [0,1)（Dart 的 % 对负数返回非负值）', () {
      final phase = sharedStopPulseStagger(-1);
      expect(phase, greaterThanOrEqualTo(0.0));
      expect(phase, lessThan(1.0));
      expect(phase, closeTo(0.75, 1e-9));
    });

    test('结果只依赖索引，不用随机数（重启后必须错开到同一角度）', () {
      expect(sharedStopPulseStagger(7), sharedStopPulseStagger(7));
      expect(sharedStopPulseStagger(7, buckets: 4), sharedStopPulseStagger(3));
    });

    test('分档数 <=0 抛 ArgumentError', () {
      expect(() => sharedStopPulseStagger(0, buckets: 0), throwsA(isA<ArgumentError>()));
      expect(() => sharedStopPulseStagger(0, buckets: -1), throwsA(isA<ArgumentError>()));
    });
  });

  group('线路文案', () {
    test('方向文案用终点站命名，不用上游的「上行/下行」编号', () {
      // 「上行/下行」是上游 `upperOrDown` 的编号，乘客读不出「这班车往哪开」
      // （`GLOSSARY.md:16`）。用户文案必须是终点站（`DATA-CONTRACT.md` §2.6.3）。
      expect(directionTowardLabel('黄山冲'), '方向 黄山冲');
      expect(directionTowardLabel('贵阳北站'), '方向 贵阳北站');
    });

    test('终点站缺失时如实说方向未知，不回落成「上行」', () {
      // R2：不知道就说不知道，不能拿另一个事实（上游编号）冒充答案。
      expect(directionTowardLabel(null), unknownDirectionLabel);
      expect(directionTowardLabel(''), unknownDirectionLabel);
      expect(directionTowardLabel('   '), unknownDirectionLabel);
      expect(directionTowardLabel(null), isNot(contains('上行')));
    });

    test('方向文案不含地理断言（上游没给过朝向，AGENTS.md R2）', () {
      expect(directionTowardLabel('火车站').contains('北'), isFalse);
      expect(directionTowardLabel('火车站').contains('南'), isFalse);
    });

    test('行内紧凑档写「往 X」，未知时仍说「方向未知」', () {
      // 首页附近的线路方向行只有半行宽，「方向」二字会把两个方向挤成两行
      //（真机 2026-12-14）。紧凑档只缩短说法，不改变语义，也不在未知时编名。
      expect(directionTowardShortLabel('黄山冲'), '往 黄山冲');
      expect(directionTowardShortLabel(null), unknownDirectionLabel);
      expect(directionTowardShortLabel('  '), unknownDirectionLabel);
      expect(directionTowardShortLabel('黄山冲').contains('上行'), isFalse);
    });

    test('线路号重复时用终点站区分，不重复时保持原样', () {
      expect(disambiguatedRouteLabel('3', duplicated: true, toward: '黄山冲'), '3 方向 黄山冲');
      expect(disambiguatedRouteLabel('3', duplicated: true, toward: '火车站'), '3 方向 火车站');
      expect(disambiguatedRouteLabel('3', duplicated: false, toward: '黄山冲'), '3');
    });

    test('终点站未知时宁可只写线路号，也不加一个分不开的后缀', () {
      expect(disambiguatedRouteLabel('3', duplicated: true, toward: null), '3');
      expect(disambiguatedRouteLabel('3', duplicated: true, toward: ''), '3');
    });

    test('环线两向终点同名时能识别出「后缀分不开」', () {
      // 环线首末站同名（`DATA-CONTRACT.md` §2.6.3），两个方向会得到一样的后缀。
      expect(sharesTerminus(<String?>['火车站', '火车站']), isTrue);
      expect(sharesTerminus(<String?>['黄山冲', '火车站']), isFalse);
      expect(sharesTerminus(<String?>[null, null]), isFalse);
      expect(sharesTerminus(<String?>['火车站']), isFalse);
    });
  });
}
