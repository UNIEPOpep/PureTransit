// T3.2 收藏的纯 Dart 部分测试。
//
// 覆盖 `docs/ai/TASKS.md` T3.2（「收藏表 DAO、收藏/取消、排序、首页直显 ETA」）
// 里能在纯 Dart 里验证的两块：**排序规则**与**标签文案**。
//
// **为什么这里不测 `FavoritesController` / `FavoritesView`**：控制器继承
// `ChangeNotifier`、视图 import `material.dart`，两者都要 `dart:ui`。本机沙箱
// 里 `package:test` 起不来，纯 Dart VM 加载不了 `dart:ui`（同
// `route_layer_manager_test.dart` 头注）。Widget 与控制器部分留给用户代跑
// `cd app; flutter test test/features/favorites/`（见 `docs/ai/TASKS.md` T3.2
// 的「实际验证」小节）。
//
// 排序与文案之所以单独拆成 `favorite_order.dart` / `favorite_labels.dart`，
// 正是为了让它们能在这里被钉住（两个文件的头注都写了这一条）。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/favorite_order.dart';
import 'package:puretransit/features/favorites/favorite_labels.dart';
import 'package:puretransit/features/shared/route/terminus_index.dart';
import 'package:test/test.dart';

Favorite _favorite({
  required int id,
  FavoriteKind kind = FavoriteKind.stop,
  String targetId = 'station-1',
  Direction? direction,
  String displayName = '头桥',
  required DateTime createdAt,
  int? sortOrder,
}) => Favorite(
  id: id,
  key: FavoriteKey(kind: kind, targetId: targetId, direction: direction),
  displayName: displayName,
  createdAt: createdAt,
  sortOrder: sortOrder,
);

DateTime _at(int minute) => DateTime.utc(2026, 11, 9, 12, minute);

/// 造一个只关心终点的线路方向（站表只要有首末两站）。
RouteDirection _direction({
  required String name,
  required Direction direction,
  required String terminus,
}) => RouteDirection(
  route: Route(id: name, name: name, displayName: name.replaceAll('路', '')),
  direction: direction,
  stops: <Stop>[
    const Stop(id: 'start', name: '起点', position: GeoPoint(26.56, 106.70)),
    Stop(id: 'end', name: terminus, position: const GeoPoint(26.57, 106.71)),
  ],
);

void main() {
  group('orderedFavorites：持久化顺序优先，缺序时最近收藏在最上面', () {
    test('空列表返回空列表（不抛）', () {
      expect(orderedFavorites(const <Favorite>[]), isEmpty);
    });

    test('按 createdAt 倒序', () {
      final List<Favorite> input = <Favorite>[
        _favorite(id: 1, targetId: 'a', createdAt: _at(1)),
        _favorite(id: 2, targetId: 'b', createdAt: _at(3)),
        _favorite(id: 3, targetId: 'c', createdAt: _at(2)),
      ];

      final List<Favorite> ordered = orderedFavorites(input);

      expect(ordered.map((Favorite f) => f.key.targetId).toList(), <String>['b', 'c', 'a']);
    });

    test('同一毫秒时按 id 升序打破平局（设计规定的稳定顺序）', () {
      // 同一毫秒的两条在库里顺序不定；不指定第二关键字的话，ListView 的
      // 位置会在两次刷新之间跳动。
      //
      // **这里曾经断言 id 倒序（[9, 8, 7]），现按 `docs/UI-DESIGN.md`
      // §8 第 2 步改成升序**：迁移回填 `sort_order` 用的就是
      // `created_at_ms DESC, id ASC`，内存兜底排序必须与它一致，否则
      // 「刚升级完的列表」和「缺序兜底」会给同毫秒的两条两种顺序，
      // 第一次刷新就会看到它们交换位置。
      final DateTime same = _at(5);
      final List<Favorite> input = <Favorite>[
        _favorite(id: 7, targetId: 'a', createdAt: same),
        _favorite(id: 9, targetId: 'b', createdAt: same),
        _favorite(id: 8, targetId: 'c', createdAt: same),
      ];

      final List<Favorite> ordered = orderedFavorites(input);

      expect(ordered.map((Favorite f) => f.id).toList(), <int>[7, 8, 9]);
    });

    test('有 sortOrder 时按它升序，与收藏时间无关', () {
      // 用户把最早收藏的那条拖到了最前面。若排序仍看 createdAt，
      // 这次拖动会被静默撤销（`docs/UI-DESIGN.md` D2）。
      final List<Favorite> input = <Favorite>[
        _favorite(id: 1, targetId: 'old', createdAt: _at(1), sortOrder: 0),
        _favorite(id: 2, targetId: 'mid', createdAt: _at(2), sortOrder: 1),
        _favorite(id: 3, targetId: 'new', createdAt: _at(3), sortOrder: 2),
      ];

      final List<Favorite> ordered = orderedFavorites(input);

      expect(ordered.map((Favorite f) => f.key.targetId).toList(), <String>['old', 'mid', 'new']);
    });

    test('有 sortOrder 的整体排在无 sortOrder 的前面', () {
      // 无 sortOrder = 还没落库的新收藏。把它插进用户排好的中间，
      // 会让人以为排序失效。
      final List<Favorite> input = <Favorite>[
        _favorite(id: 5, targetId: 'pending', createdAt: _at(9)),
        _favorite(id: 2, targetId: 'ordered-b', createdAt: _at(2), sortOrder: 1),
        _favorite(id: 1, targetId: 'ordered-a', createdAt: _at(1), sortOrder: 0),
      ];

      final List<Favorite> ordered = orderedFavorites(input);

      expect(ordered.map((Favorite f) => f.key.targetId).toList(), <String>[
        'ordered-a',
        'ordered-b',
        'pending',
      ]);
    });

    test('迁移现场：同毫秒的 C/B/A 回填后列表不再反转', () {
      // 迁移把 created_at_ms DESC, id ASC 算成 0..n-1 之后，控制器再调
      // 这里必须得到同一个顺序 —— 这是「迁移成功又被旧排序覆盖」的回归点。
      final DateTime same = _at(7);
      final List<Favorite> input = <Favorite>[
        _favorite(id: 1, targetId: 'c', createdAt: same, sortOrder: 0),
        _favorite(id: 2, targetId: 'b', createdAt: same, sortOrder: 1),
        _favorite(id: 3, targetId: 'a', createdAt: same, sortOrder: 2),
      ];

      final List<Favorite> ordered = orderedFavorites(input);

      expect(ordered.map((Favorite f) => f.key.targetId).toList(), <String>['c', 'b', 'a']);
    });

    test('不改动调用方传入的列表', () {
      final List<Favorite> input = <Favorite>[
        _favorite(id: 1, targetId: 'a', createdAt: _at(1)),
        _favorite(id: 2, targetId: 'b', createdAt: _at(2)),
      ];
      final List<Favorite> before = List<Favorite>.of(input);

      orderedFavorites(input);

      expect(input, equals(before));
    });

    test('返回值不可变（防止 UI 就地排序打乱规则）', () {
      final List<Favorite> ordered = orderedFavorites(<Favorite>[
        _favorite(id: 1, createdAt: _at(1)),
        _favorite(id: 2, targetId: 'station-2', createdAt: _at(2)),
      ]);

      // shim 里没有 `throwsUnsupportedError`，也不复刻 `throwsA` 的
      // Matcher 语义，所以自己接住异常再判断类型。
      Object? thrown;
      try {
        ordered.clear();
      } catch (error) {
        thrown = error;
      }

      expect(thrown, isA<UnsupportedError>());
    });
  });

  group('favoriteSubtitle：方向说终点站，不说上游的「上行/下行」', () {
    test('有终点站索引时写「线路方向 · 方向 X」', () {
      final TerminusIndex termini = TerminusIndex(<RouteDirection>[
        _direction(name: '3路', direction: Direction.upper, terminus: '黄山冲'),
        _direction(name: '3路', direction: Direction.down, terminus: '火车站'),
      ]);
      final Favorite upper = _favorite(
        id: 1,
        kind: FavoriteKind.direction,
        direction: Direction.upper,
        createdAt: _at(0),
        targetId: '3路',
      );
      final Favorite down = _favorite(
        id: 2,
        kind: FavoriteKind.direction,
        direction: Direction.down,
        createdAt: _at(1),
        targetId: '3路',
      );

      expect(favoriteSubtitle(upper, termini: termini), '线路方向 · 方向 黄山冲');
      expect(favoriteSubtitle(down, termini: termini), '线路方向 · 方向 火车站');
      // 同一线路的两个方向必须能区分开 —— 这是这条文案存在的唯一理由。
      expect(
        favoriteSubtitle(upper, termini: termini),
        isNot(favoriteSubtitle(down, termini: termini)),
      );
    });

    test('索引里没有这条方向时说方向未知，不编一个终点站', () {
      final TerminusIndex termini = TerminusIndex(<RouteDirection>[
        _direction(name: '3路', direction: Direction.upper, terminus: '黄山冲'),
      ]);
      final Favorite down = _favorite(
        id: 1,
        kind: FavoriteKind.direction,
        direction: Direction.down,
        createdAt: _at(0),
        targetId: '3路',
      );

      expect(favoriteSubtitle(down, termini: termini), '线路方向 · 方向未知');
      expect(favoriteSubtitle(down, termini: termini), isNot(contains('黄山冲')));
    });

    test('宿主没有线路数据时只写种类，不说「方向未知」', () {
      // 两种「不知道」要分开：没得查 vs 查过没查到（R2）。
      final Favorite favorite = _favorite(
        id: 1,
        kind: FavoriteKind.direction,
        direction: Direction.upper,
        createdAt: _at(0),
      );

      expect(favoriteSubtitle(favorite), '线路方向');
    });
  });

  group('favoriteKindLabel', () {
    test('三种收藏种类各有中文名', () {
      expect(favoriteKindLabel(FavoriteKind.route), '线路');
      expect(favoriteKindLabel(FavoriteKind.direction), '线路方向');
      expect(favoriteKindLabel(FavoriteKind.stop), '站点');
    });
  });

  group('favoriteSubtitle', () {
    test('没有方向时只有种类', () {
      final Favorite favorite = _favorite(id: 1, kind: FavoriteKind.stop, createdAt: _at(0));

      expect(favoriteSubtitle(favorite), '站点');
    });
  });
}
