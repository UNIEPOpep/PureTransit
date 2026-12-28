// 收藏排序的界面行为：一次性提示、拖动中的「以上显示在首屏」、长按操作表。
//
// 规格 `docs/UI-DESIGN.md` §4.1「收藏排序（D2）」。这些都不在
// `favorite_order_test.dart`（纯排序函数）与 `favorites_reorder_test.dart`
// （控制器落盘）里，它们是「面板画了什么」。
//
// 拖拽的物理细节（400ms 长按、抬起缩放）由 Flutter 的
// `ReorderableListView` 负责，这里不重复测 SDK —— 只测我们挂在它上面的
// 两件事：拖动中出现虚线 caption、长按不动后弹操作表。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/repositories/favorite_repository.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/usecases/toggle_favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:puretransit/features/favorites/favorites_sort_hint.dart';
import 'package:puretransit/features/home/home_panel.dart';

void main() {
  late _FakeFavorites repository;
  late FavoritesController favorites;
  late _FakePreferences prefs;

  setUp(() {
    repository = _FakeFavorites();
    favorites = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_NoEta()),
    );
    prefs = _FakePreferences();
  });

  tearDown(() => favorites.dispose());

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: SizedBox(height: 420, width: 360, child: child)),
    );
  }

  Favorite favorite(String id, {int order = 0}) {
    return Favorite(
      id: order + 1,
      key: FavoriteKey(kind: FavoriteKind.direction, targetId: id, direction: Direction.upper),
      displayName: id,
      createdAt: DateTime.utc(2026, 12, 3),
      sortOrder: order,
    );
  }

  Future<void> seed(int count) async {
    repository.stored = <Favorite>[for (var i = 0; i < count; i += 1) favorite('$i 路', order: i)];
    await favorites.load();
  }

  FavoritesSortHintController hintWith(Iterable<Favorite> _) {
    return FavoritesSortHintController(preferences: prefs);
  }

  group('一次性提示（D2）', () {
    testWidgets('不足 3 条时不说「前 2 条显示在首屏」', (WidgetTester tester) async {
      await seed(2);
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, sortHint: hintWith(favorites.favorites))),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('前 2 条显示在首屏'), findsNothing);
    });

    testWidgets('达到 3 条时出现提示', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, sortHint: hintWith(favorites.favorites))),
      );
      await tester.pumpAndSettle();

      expect(find.text('前 2 条显示在首屏 · 长按拖动调整顺序'), findsOneWidget);
    });

    testWidgets('关过之后再进来不再出现（跨会话的一次）', (WidgetTester tester) async {
      await seed(3);
      prefs.stored[prefKeyFavoritesSortHint] = 'true';
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, sortHint: hintWith(favorites.favorites))),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('前 2 条显示在首屏'), findsNothing);
    });

    testWidgets('点 ✕ 立刻收起，并落盘', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, sortHint: hintWith(favorites.favorites))),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('前 2 条显示在首屏'), findsOneWidget);

      await tester.tap(find.byTooltip('不再显示'));
      await tester.pumpAndSettle();

      expect(find.textContaining('前 2 条显示在首屏'), findsNothing);
      expect(prefs.stored[prefKeyFavoritesSortHint], 'true');
    });

    testWidgets('没接提示控制器时不画提示（也不假装关过）', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();

      expect(find.textContaining('前 2 条显示在首屏'), findsNothing);
    });
  });

  group('长按操作表（D2）', () {
    Future<void> longPress(WidgetTester tester, String name) async {
      // `.first`：收藏行的 displayName 与副标题可能同文，取行内第一个即可。
      await tester.longPress(find.text(name).first);
      await tester.pumpAndSettle();
    }

    testWidgets('长按不动后松手弹操作表，含置顶/上移/下移/加入对比/取消收藏', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, onAddFavoriteToCompare: (Favorite _) {})),
      );
      await tester.pumpAndSettle();

      // 取中间那条：上下都有邻居，五项才会齐。
      await longPress(tester, '1 路');

      expect(find.text('置顶'), findsOneWidget);
      expect(find.text('上移'), findsOneWidget);
      expect(find.text('下移'), findsOneWidget);
      expect(find.text('加入对比'), findsOneWidget);
      expect(find.text('取消收藏'), findsOneWidget);
    });

    testWidgets('第一项没有「置顶 / 上移」，最后一项没有「下移」', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();

      await longPress(tester, '0 路');
      expect(find.text('置顶'), findsNothing);
      expect(find.text('上移'), findsNothing);
      expect(find.text('下移'), findsOneWidget);

      await tester.tap(find.text('下移'));
      await tester.pumpAndSettle();
      // 关掉操作表，再看最后一项。
      await longPress(tester, '2 路');
      expect(find.text('下移'), findsNothing);
      expect(find.text('上移'), findsOneWidget);
    });

    testWidgets('没接「加入对比」时那一项不出现（不画点了没反应的行）', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();

      await longPress(tester, '1 路');

      expect(find.text('加入对比'), findsNothing);
      expect(find.text('取消收藏'), findsOneWidget);
    });

    testWidgets('操作表里点「置顶」把那条移到第一', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();
      expect(favorites.favorites.first.key.targetId, '0 路');

      await longPress(tester, '2 路');
      await tester.tap(find.text('置顶'));
      await tester.pumpAndSettle();

      expect(favorites.favorites.first.key.targetId, '2 路');
      expect(repository.savedOrders, isNotNull);
      expect(
        repository.savedOrders!.values.toList(),
        unorderedEquals(<int>[0, 1, 2]),
        reason: '松手/置顶必须在一个事务里重写 0..n-1',
      );
    });

    testWidgets('点「加入对比」把这条收藏交给回调', (WidgetTester tester) async {
      await seed(3);
      Favorite? added;
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, onAddFavoriteToCompare: (Favorite f) => added = f)),
      );
      await tester.pumpAndSettle();

      await longPress(tester, '1 路');
      await tester.tap(find.text('加入对比'));
      await tester.pumpAndSettle();

      expect(added?.key.targetId, '1 路');
    });

    testWidgets('点「取消收藏」后弹撤销 Toast，撤销把这条放回原位', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();

      await longPress(tester, '1 路');
      await tester.tap(find.text('取消收藏'));
      await tester.pumpAndSettle();

      expect(favorites.favorites.map((Favorite f) => f.key.targetId), <String>['0 路', '2 路']);
      expect(find.text('已取消收藏'), findsOneWidget);
      expect(find.text('撤销'), findsOneWidget);

      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();

      expect(favorites.favorites.map((Favorite f) => f.key.targetId), <String>[
        '0 路',
        '1 路',
        '2 路',
      ], reason: '撤销要放回原来的位置，不是追加到末尾');
    });
  });

  group('拖动中的分区说明（D2）', () {
    testWidgets('平时不出现「以上显示在首屏」', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();

      expect(find.text('以上显示在首屏'), findsNothing);
    });

    testWidgets('拖动中第 2 槽位下方出现「以上显示在首屏」', (WidgetTester tester) async {
      await seed(3);
      await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
      await tester.pumpAndSettle();

      // 长按拿起第一项并轻微移动（超过 8dp 的松手阈值，但仍在原位附近）。
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.text('0 路').first),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('以上显示在首屏'), findsOneWidget);

      // 松手后收起。拖到原位附近 → onReorderItem 不触发，列表顺序不变。
      await gesture.moveBy(const Offset(0, -20));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('以上显示在首屏'), findsNothing);
    });
  });
}

final class _FakeFavorites implements FavoriteRepository {
  List<Favorite> stored = <Favorite>[];
  Map<FavoriteKey, int>? savedOrders;

  @override
  Future<List<Favorite>> listAll() async => List<Favorite>.of(stored);

  @override
  Future<bool> isFavorite(FavoriteKey key) async => stored.any((Favorite f) => f.key == key);

  @override
  Future<Favorite> add(Favorite favorite) async {
    final Favorite added = Favorite(
      id: stored.length + 1,
      key: favorite.key,
      displayName: favorite.displayName,
      createdAt: favorite.createdAt,
      sortOrder: stored.length,
    );
    this.stored = <Favorite>[...this.stored, added];
    return added;
  }

  @override
  Future<void> remove(FavoriteKey key) async {
    stored = <Favorite>[
      for (final Favorite f in stored)
        if (f.key != key) f,
    ];
  }

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {
    savedOrders = Map<FavoriteKey, int>.of(orders);
    stored = <Favorite>[
      for (final Favorite f in stored)
        Favorite(
          id: f.id,
          key: f.key,
          displayName: f.displayName,
          createdAt: f.createdAt,
          sortOrder: orders[f.key] ?? f.sortOrder,
        ),
    ]..sort((Favorite a, Favorite b) => (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0));
  }
}

final class _FakePreferences implements PreferencesRepository {
  final Map<String, String> stored = <String, String>{};
  Failure? readFailure;

  @override
  Future<String?> read(String key) async {
    final Failure? failure = readFailure;
    if (failure != null) throw failure;
    return stored[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      stored.remove(key);
    } else {
      stored[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(stored);
}

final class _NoEta implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    throw Failure.of(ErrorCodes.netTimeout);
  }
}
