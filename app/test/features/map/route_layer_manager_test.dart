/// T2.1 `RouteLayerManager` 的纯 Dart 部分。规格见 `docs/MAP.md` §4.2–§4.4。
///
/// **为什么测的不是 `RouteLayerManager` 本身**：那个类要 `Color`（`dart:ui`），
/// 而本机沙箱里 `package:test` 起不来（见 `app/tool/_testshim/lib/test.dart`
/// 头注释），纯 Dart VM 加载不了 `dart:ui`。所以撞色与共站的全部逻辑都被
/// 下沉到 `route_palette.dart` 与 `domain/policies/shared_routes.dart`，
/// 本文件测的是这两个文件——`RouteLayerManager` 对它们只是转调加缓存。
///
/// 唯一没覆盖到的是 `RouteLayerManager.checkRouteCount` 超 5 条抛
/// `Failure.of(ErrorCodes.inputTooManyRoutes)`：那一行在需要 `Color` 的文件里。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/shared_routes.dart';
import 'package:puretransit/features/shared/map/layers/route_palette.dart';
import 'package:test/test.dart';

/// 一度纬度对应的米数：`π · earthMeanRadiusMeters / 180`。
///
/// 用纬度偏移而不是经度，是为了避免引入 `cos(纬度)` 这个中间变量——
/// 被测的 `distanceMeters` 已经把球面几何算进去了，测试这边只需要一个
/// 「向北 N 米」的直观构造器。
const double _metersPerDegreeLat = 111194.93;

/// 以贵阳为原点、向北 [northMeters] 米的点。
GeoPoint _pointAt(double northMeters) =>
    GeoPoint(26.578 + northMeters / _metersPerDegreeLat, 106.713);

Stop _stop(String id, String name, {double northMeters = 0}) =>
    Stop(id: id, name: name, position: _pointAt(northMeters));

Route _route(String name) =>
    Route(id: 'id-$name', name: name, displayName: name.replaceAll('路', ''));

RouteDirection _direction(String routeName, List<Stop> stops, {Direction? which}) =>
    RouteDirection(route: _route(routeName), direction: which ?? Direction.upper, stops: stops);

void main() {
  group('route_palette 配色表', () {
    test('routeColorValues: 张数与 routeMaxCount 一致，且深浅两表一一对应', () {
      // 张数不一致会让 colorIndexFor 的取模结果越界。
      expect(routeColorValues.length, routeMaxCount);
      expect(routeColorDarkValues.length, routeMaxCount);
    });

    test('colorIndexFor: 同一 routeId 反复调用返回同一个值', () {
      // 不得随机，否则每次打开颜色都变，用户无法建立记忆（docs/MAP.md §4.2）。
      expect(colorIndexFor('3路'), colorIndexFor('3路'));
      expect(colorIndexFor('3路'), colorIndexFor('3路'));
    });

    test('colorIndexFor: 结果始终落在 0..routeMaxCount-1', () {
      for (final id in <String>['1', '3', '11', '52', '', '很长很长的线路标识', '😀']) {
        final index = colorIndexFor(id);
        expect(index, greaterThanOrEqualTo(0));
        expect(index, lessThan(routeMaxCount));
      }
    });

    test('colorValueFor/darkColorValueFor: 两张表同索引但色值不同', () {
      final index = colorIndexFor('3路');
      expect(colorValueFor('3路'), routeColorValues[index]);
      expect(darkColorValueFor('3路'), routeColorDarkValues[index]);
      expect(colorValueFor('3路'), isNot(darkColorValueFor('3路')));
    });

    test('stableHashFor: 不依赖 String.hashCode，同一串在不同次运行得到同一值', () {
      // 这里只断言「同一输入两次调用相等」和「不同输入大概率不等」——
      // 不硬编码 FNV 的具体数值，否则改常量时测试只是在验证自己。
      expect(stableHashFor('3路'), stableHashFor('3路'));
      expect(stableHashFor('3路'), isNot(stableHashFor('4路')));
      expect(stableHashFor('3路'), greaterThanOrEqualTo(0));
    });
  });

  group('route_palette 撞色分派', () {
    test('assignColorSlots: 同一条线路的上下行（同 routeId）只算一次，不撞色', () {
      // 撞色判定单元是 routeId 而不是 RouteDirection.key：同线上下行本来就该同色。
      final slots = assignColorSlots(<String>['11', '11']);
      expect(slots.length, 1);
      expect(slots['11']!.usedDarkVariant, isFalse);
      expect(slots['11']!.argb, routeColorValues[colorIndexFor('11')]);
    });

    test('assignColorSlots: 鸽笼原理下必有两条不同线路撞同一索引，第 2 条改用深色', () {
      // 6 个不同 routeId 只有 5 个槽位，必然撞。不硬编码「哪两个撞」——
      // 那样会把 FNV 常量写进测试，改配色表就得重算。
      final seen = <int, String>{};
      late String first;
      late String second;
      var found = false;
      for (var n = 0; n < 200 && !found; n++) {
        final id = 'route-$n';
        final index = colorIndexFor(id);
        final owner = seen[index];
        if (owner == null) {
          seen[index] = id;
        } else {
          first = owner;
          second = id;
          found = true;
        }
      }
      expect(found, isTrue, reason: '200 个 id 落进 5 个槽位，鸽笼保证必有撞色');

      final slots = assignColorSlots(<String>[first, second]);
      expect(slots[first]!.index, slots[second]!.index);
      // 先占坑的那条保持原色。
      expect(slots[first]!.usedDarkVariant, isFalse);
      expect(slots[first]!.argb, routeColorValues[slots[first]!.index]);
      // 后到的改深色变体（docs/MAP.md §4.3「第 2 条起改用同色系的深色变体」）。
      expect(slots[second]!.usedDarkVariant, isTrue);
      expect(slots[second]!.argb, routeColorDarkValues[slots[second]!.index]);
    });

    test('assignColorSlots: 空输入返回空表，不抛错', () {
      expect(assignColorSlots(const <String>[]), isEmpty);
    });

    test('RouteColorSlot: 同 index 同变体相等，变体不同则不等', () {
      expect(const RouteColorSlot(2), const RouteColorSlot(2));
      expect(const RouteColorSlot(2), isNot(const RouteColorSlot(2, usedDarkVariant: true)));
      expect(const RouteColorSlot(2).hashCode, const RouteColorSlot(2).hashCode);
    });
  });

  group('normalizeStopName', () {
    test('normalizeStopName: 剥离圈号', () {
      expect(normalizeStopName('头桥②'), '头桥');
      expect(normalizeStopName('头桥⑩'), '头桥');
    });

    test('normalizeStopName: 剥离半角括号与全角括号的内容', () {
      expect(normalizeStopName('头桥(东)'), '头桥');
      expect(normalizeStopName('头桥（东）'), '头桥');
      expect(normalizeStopName('头桥(东)(西)'), '头桥');
    });

    test('normalizeStopName: 去掉首尾空白', () {
      expect(normalizeStopName('  头桥  '), '头桥');
    });

    test('normalizeStopName: 已规范的站名保持不变', () {
      expect(normalizeStopName('头桥'), '头桥');
      expect(normalizeStopName('喷水池'), '喷水池');
    });
  });

  group('withinSharedStopTolerance', () {
    test('withinSharedStopTolerance: 49 米内为真，51 米外为假', () {
      // 边界值 50 m 本身不测：浮点误差会让「恰好等于」时真时假，
      // 而规格的语义（≤ 50 m）在 49/51 两侧已经被完整覆盖。
      expect(withinSharedStopTolerance(_pointAt(0), _pointAt(49)), isTrue);
      expect(withinSharedStopTolerance(_pointAt(0), _pointAt(51)), isFalse);
    });

    test('withinSharedStopTolerance: 同一点为真，自反', () {
      expect(withinSharedStopTolerance(_pointAt(0), _pointAt(0)), isTrue);
    });

    test('withinSharedStopTolerance: 只看距离，不看站名', () {
      // 站名比较是 computeSharedStops 的职责，这个函数只管几何。
      expect(withinSharedStopTolerance(_pointAt(0), _pointAt(30)), isTrue);
    });
  });

  group('computeSharedStops', () {
    test('computeSharedStops: 单条线路返回空（共站至少需要两条线）', () {
      final only = _direction('1路', <Stop>[_stop('a1', '头桥')]);
      expect(computeSharedStops(<RouteDirection>[only]), isEmpty);
    });

    test('computeSharedStops: 空输入返回空', () {
      expect(computeSharedStops(const <RouteDirection>[]), isEmpty);
    });

    test('computeSharedStops: 头桥 vs 头桥② 相距 30 米 → 是共站', () {
      // 圈号是上游给同址多个站台的编号，规范化后同名。
      final a = _direction('1路', <Stop>[_stop('a1', '头桥', northMeters: 0)]);
      final b = _direction('2路', <Stop>[_stop('b1', '头桥②', northMeters: 30)]);

      final shared = computeSharedStops(<RouteDirection>[a, b]);
      expect(shared.length, 1);
      expect(shared.single.normalizedName, '头桥');
      expect(shared.single.routeCount, 2);
      expect(shared.single.routeKeys, <String>['1路/upper', '2路/upper']);
      expect(shared.single.occurrences.length, 2);
    });

    test('computeSharedStops: 头桥 vs 头桥 相距 200 米 → 不是共站（同名不同址）', () {
      // docs/MAP.md §4.4：「仅名字相同但相距 500 m 的是不同站点」。
      final a = _direction('1路', <Stop>[_stop('a1', '头桥', northMeters: 0)]);
      final b = _direction('2路', <Stop>[_stop('b1', '头桥', northMeters: 200)]);

      expect(computeSharedStops(<RouteDirection>[a, b]), isEmpty);
    });

    test('computeSharedStops: 名称不同但相距 0 米 → 不是共站', () {
      // 两条判定必须同时满足，缺一不可。
      final a = _direction('1路', <Stop>[_stop('a1', '头桥', northMeters: 0)]);
      final b = _direction('2路', <Stop>[_stop('b1', '二桥', northMeters: 0)]);

      expect(computeSharedStops(<RouteDirection>[a, b]), isEmpty);
    });

    test('computeSharedStops: 规范化后为空串的站名不参与共站', () {
      // 「②」去掉圈号后是空串。若把空串当成合法站名，两个不相干的站
      // 会因为「都叫空」被合并成共站——那是凭空造事实（AGENTS.md R2）。
      final a = _direction('1路', <Stop>[_stop('a1', '②')]);
      final b = _direction('2路', <Stop>[_stop('b1', '①')]);

      expect(computeSharedStops(<RouteDirection>[a, b]), isEmpty);
    });

    test('computeSharedStops: anchor 取第一条上游原值，不取平均', () {
      final a = _direction('1路', <Stop>[_stop('a1', '头桥', northMeters: 0)]);
      final b = _direction('2路', <Stop>[_stop('b1', '头桥', northMeters: 30)]);

      final shared = computeSharedStops(<RouteDirection>[a, b]);
      expect(shared.single.anchor.id, 'a1');
    });

    test('computeSharedStops: 三条线共用同一站 → routeCount 为 3', () {
      final routes = <RouteDirection>[
        _direction('1路', <Stop>[_stop('a1', '喷水池', northMeters: 0)]),
        _direction('2路', <Stop>[_stop('b1', '喷水池', northMeters: 10)]),
        _direction('3路', <Stop>[_stop('c1', '喷水池', northMeters: 20)]),
      ];

      final shared = computeSharedStops(routes);
      expect(shared.length, 1);
      expect(shared.single.routeCount, 3);
      expect(shared.single.occurrences.length, 3);
    });

    test('computeSharedStops: 同一线路同方向两次经过同一站（环线）只算一条线', () {
      // 若不去重 routeKey，一条环线会「自己和自己共站」。
      final loop = _direction('9路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 100),
        _stop('a3', '甲', northMeters: 0),
      ]);
      final other = _direction('8路', <Stop>[_stop('b1', '甲', northMeters: 0)]);

      final shared = computeSharedStops(<RouteDirection>[loop, other]);
      expect(shared.length, 1);
      expect(shared.single.routeCount, 2);
      expect(shared.single.occurrences.length, 3);
      // routeKeys 已去重，所以列表里 9路/upper 只出现一次。
      expect(shared.single.routeKeys, <String>['9路/upper', '8路/upper']);
    });
  });

  group('computeSharedSegments', () {
    test('computeSharedSegments: 单条线路返回空', () {
      final only = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
      ]);
      expect(computeSharedSegments(<RouteDirection>[only]), isEmpty);
    });

    test('computeSharedSegments: 两个共站不相邻 → 不成段', () {
      // 甲、丙都是共站，但中间夹着各自不同的站（乙 / 丁），
      // 所以没有任何「连续相同的站点序列」（docs/MAP.md §4.2）。
      final a = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
        _stop('a3', '丙', northMeters: 60),
      ]);
      final b = _direction('2路', <Stop>[
        _stop('b1', '甲', northMeters: 0),
        _stop('b2', '丁', northMeters: 30),
        _stop('b3', '丙', northMeters: 60),
      ]);

      // 先确认这两个站确实被判成了共站——否则「不成段」是因为根本没共站，
      // 这个测试就变成了空断言。
      expect(computeSharedStops(<RouteDirection>[a, b]).length, 2);
      expect(computeSharedSegments(<RouteDirection>[a, b]), isEmpty);
    });

    test('computeSharedSegments: 连续两个共站 → 一段，routeKeys 正确', () {
      final a = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
        _stop('a3', '丙', northMeters: 60),
      ]);
      final b = _direction('2路', <Stop>[
        _stop('b1', '甲', northMeters: 0),
        _stop('b2', '乙', northMeters: 35),
        _stop('b3', '丁', northMeters: 60),
      ]);

      final segments = computeSharedSegments(<RouteDirection>[a, b]);
      expect(segments.length, 1);
      expect(segments.single.length, 2);
      expect(segments.single.routeKeys, <String>['1路/upper', '2路/upper']);
      expect(segments.single.stops.map((stop) => stop.normalizedName).toList(), <String>['甲', '乙']);
    });

    test('computeSharedSegments: 连续三个共站 → 合成一段而不是两段', () {
      final a = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
        _stop('a3', '丙', northMeters: 60),
        _stop('a4', '戊', northMeters: 90),
      ]);
      final b = _direction('2路', <Stop>[
        _stop('b1', '甲', northMeters: 0),
        _stop('b2', '乙', northMeters: 30),
        _stop('b3', '丙', northMeters: 60),
        _stop('b4', '己', northMeters: 90),
      ]);

      final segments = computeSharedSegments(<RouteDirection>[a, b]);
      expect(segments.length, 1);
      expect(segments.single.length, 3);
      expect(segments.single.stops.map((stop) => stop.normalizedName).toList(), <String>[
        '甲',
        '乙',
        '丙',
      ]);
    });

    test('computeSharedSegments: 短段参与线路更多时两条都保留，不合并', () {
      // 1路、2路 连续共用 甲−乙−丙；3路 只从乙开始，共用 乙−丙。
      // 此时 '乙丙' 虽是 '甲乙丙' 的尾子序列，但它多收一条 3路——把它并进
      // 长段就等于宣称「3路 也连续共用 甲乙丙」，那是假的（R2）。
      final a = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
        _stop('a3', '丙', northMeters: 60),
      ]);
      final b = _direction('2路', <Stop>[
        _stop('b1', '甲', northMeters: 0),
        _stop('b2', '乙', northMeters: 30),
        _stop('b3', '丙', northMeters: 60),
      ]);
      final c = _direction('3路', <Stop>[
        _stop('c1', '乙', northMeters: 30),
        _stop('c2', '丙', northMeters: 60),
        _stop('c3', '丁', northMeters: 90),
      ]);

      final segments = computeSharedSegments(<RouteDirection>[a, b, c]);
      expect(segments.length, 2);

      final long = segments.firstWhere((s) => s.length == 3);
      expect(long.routeKeys, <String>['1路/upper', '2路/upper']);

      final short = segments.firstWhere((s) => s.length == 2);
      expect(short.routeKeys, <String>['1路/upper', '2路/upper', '3路/upper']);

      // 反向检查：没有任何一段把 3路 和 甲 一起算进去。
      for (final segment in segments) {
        if (!segment.routeKeys.contains('3路/upper')) continue;
        expect(segment.stops.map((stop) => stop.normalizedName).toList(), isNot(contains('甲')));
      }
    });

    test('computeSharedSegments: 两条线在同两个共站之间顺序相反 → 不成段', () {
      // 延伸要求「所有参与线路的下一站都相同」。若一条线是甲→乙、另一条是
      // 乙→甲，共站集合一样但序列不同向，不构成共线段。
      final a = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
      ]);
      final b = _direction('2路', <Stop>[
        _stop('b1', '乙', northMeters: 30),
        _stop('b2', '甲', northMeters: 0),
      ]);

      // 先确认这两个站在两线上都被判成共站。
      expect(computeSharedStops(<RouteDirection>[a, b]).length, 2);
      // a 的相邻共站对是 (甲,乙)，b 的是 (乙,甲)，键不同 ⇒ 没有种子。
      expect(computeSharedSegments(<RouteDirection>[a, b]), isEmpty);
    });

    test('computeSharedSegments: 共站不足两个时返回空', () {
      final a = _direction('1路', <Stop>[
        _stop('a1', '甲', northMeters: 0),
        _stop('a2', '乙', northMeters: 30),
      ]);
      final b = _direction('2路', <Stop>[
        _stop('b1', '甲', northMeters: 0),
        _stop('b2', '丁', northMeters: 30),
      ]);

      expect(computeSharedSegments(<RouteDirection>[a, b]), isEmpty);
    });
  });
}
