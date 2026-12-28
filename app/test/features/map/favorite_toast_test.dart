/// 星标收藏之后**要说清发生了什么**的回归测试。
///
/// ## 为什么需要这个文件
///
/// 在补这段之前，`map_page.dart` 的 `_toggleFavoriteRoute` 只有
/// `await favorites.toggle(favorite);` —— 没有任何反馈。用户点星标，星标变实心，
/// 但「收在第几位」「能不能立刻挪到首屏」他一概不知道。`docs/UI-DESIGN.md`
/// §4.1 明确要求：新收藏成功时 Toast 写「已收藏，排在第 5 位」并带「置顶」操作。
///
/// 这条要求只有「点了星标」才看得见，纯控制器测试测不到（控制器不知道 Toast），
/// 所以只能走真实 `MapPage` + 真实 `FavoritesController`，只把仓储换成内存实现。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/repositories/favorite_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/usecases/toggle_favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/map/selected_route_strip.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';

/// 内存版收藏仓储。
///
/// 照 `favorites_dao.dart` 的真实语义写：`add` 把 `sortOrder` 排到末尾
/// （`COALESCE(MAX(sort_order), -1) + 1`），`updateSortOrders` 是整表重写。
/// Toast 里的名次就是从这里来的，假仓储若随手给 0，测出来的名次是假的。
class _MemoryFavoriteRepository implements FavoriteRepository {
  final List<Favorite> stored = <Favorite>[];
  Map<FavoriteKey, int>? savedOrders;
  int _nextId = 1;

  @override
  Future<List<Favorite>> listAll() async => List<Favorite>.of(stored);

  @override
  Future<bool> isFavorite(FavoriteKey key) async => stored.any((Favorite f) => f.key == key);

  @override
  Future<Favorite> add(Favorite favorite) async {
    // 照 `favorites_dao.dart` 的 `COALESCE(MAX(sort_order), -1) + 1`：
    // 缺序（null）的记录当 -1 算，新记录总在末尾。
    int maxOrder = -1;
    for (final Favorite existing in stored) {
      final int order = existing.sortOrder ?? -1;
      if (order > maxOrder) maxOrder = order;
    }
    final int nextOrder = maxOrder + 1;
    final Favorite added = Favorite(
      id: _nextId++,
      key: favorite.key,
      displayName: favorite.displayName,
      createdAt: favorite.createdAt,
      sortOrder: nextOrder,
    );
    stored.add(added);
    return added;
  }

  @override
  Future<void> remove(FavoriteKey key) async {
    stored.removeWhere((Favorite f) => f.key == key);
  }

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {
    savedOrders = orders;
    for (var i = 0; i < stored.length; i += 1) {
      final Favorite current = stored[i];
      final int? order = orders[current.key];
      if (order == null) continue;
      stored[i] = Favorite(
        id: current.id,
        key: current.key,
        displayName: current.displayName,
        createdAt: current.createdAt,
        sortOrder: order,
      );
    }
  }
}

/// 永远说「查不到这一站」的 ETA 仓储。
///
/// 本文件不测 ETA，但 `FavoritesController.load()` 每次切换后都会 `refreshEta()`。
/// 返回 null（该站不属于这个方向）比抛异常更贴近真实，也免得把测试失败原因
/// 混进「取 ETA 失败」。
class _NullEtaRepository implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async => null;
}

/// 一个方向，三个纵向排开的站。
RouteDirection _direction() {
  const double metersPerDegreeLat = 111194.93;
  Stop stop(String id, String name, double northMeters, int order) => Stop(
    id: id,
    name: name,
    position: GeoPoint(
      guiyangCenter.latitude + northMeters / metersPerDegreeLat,
      guiyangCenter.longitude,
    ),
    sequence: order,
  );

  return RouteDirection(
    route: const domain.Route(id: '3路', name: '3路', displayName: '3', idIsFallback: true),
    direction: Direction.upper,
    stops: <Stop>[
      stop('3路:1:1', '前一站', -400, 1),
      stop('3路:1:2', '中心站', 0, 2),
      stop('3路:1:3', '后一站', 400, 3),
    ],
  );
}

/// 把测试窗口设成真机那台 VM 的尺寸（720x1280 @320dpi = 360x640 dp）。
void usePhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  late _MemoryFavoriteRepository repository;
  late FavoritesController favorites;

  setUp(() {
    repository = _MemoryFavoriteRepository();
    favorites = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_NullEtaRepository()),
    );
  });

  tearDown(() => favorites.dispose());

  Widget pageWith(RouteDirection direction) => MaterialApp(
    home: MapPage(
      favorites: favorites,
      routes: <RouteDirection>[direction],
      // 测试里没有 --dart-define，缺 key 时 TiandituMap 会渲染
      // TiandituMissingKeyNotice（正确行为），但那样就没有地图与星标可点。
      hasMapKeyOverride: true,
    ),
  );

  /// 打开线路面板并选中唯一那条线路，让已选线路条（含星标）出现。
  Future<void> selectOnlyRoute(WidgetTester tester) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilterChip).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('收起'));
    await tester.pumpAndSettle();
  }

  /// 已选线路条里那颗星标。
  ///
  /// 必须限定在 `SelectedRouteStrip` 内：收藏面板的空态说明也用
  /// `Icons.star_border`，裸 `find.byIcon` 会命中两个。
  Finder legendStar(IconData icon) =>
      find.descendant(of: find.byType(SelectedRouteStrip), matching: find.byIcon(icon));

  group('星标收藏的反馈（§4.1）', () {
    testWidgets('新收藏后 Toast 说清排第几位，并给出「置顶」', (WidgetTester tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(pageWith(_direction()));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      expect(repository.stored, hasLength(1));
      // 名次是 1（第一条收藏），不是 0：给用户看的位次从 1 数起。
      expect(find.text('已收藏，排在第 1 位'), findsOneWidget);
      expect(find.text('置顶'), findsOneWidget);
    });

    testWidgets('第二条收藏报第 2 位（跟着库里的 sortOrder 数，不写死）', (WidgetTester tester) async {
      usePhoneSurface(tester);
      // 先塞一条不相干的旧收藏，再点星标 —— 新记录排在它后面。
      await repository.add(
        Favorite(
          id: Favorite.notPersistedId,
          key: const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '9路',
            direction: Direction.down,
          ),
          displayName: '9',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await favorites.load();

      await tester.pumpWidget(pageWith(_direction()));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      expect(repository.stored, hasLength(2));
      expect(find.text('已收藏，排在第 2 位'), findsOneWidget);
    });

    testWidgets('点「置顶」把刚收藏的这条挪到第一，并落盘 {0, 1}', (WidgetTester tester) async {
      usePhoneSurface(tester);
      await repository.add(
        Favorite(
          id: Favorite.notPersistedId,
          key: const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '9路',
            direction: Direction.down,
          ),
          displayName: '9',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await favorites.load();

      await tester.pumpWidget(pageWith(_direction()));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();
      await tester.tap(find.text('置顶'));
      await tester.pumpAndSettle();

      // 刚收藏的 3 路现在第 0 位，9 路退到第 1 位 —— 两条都必须重写到 0..n-1，
      // 少写一条就会出现两条同序、列表顺序变成未定义。
      //
      // 断言「谁拿到了哪个序号」而不是「仓储里列表的物理顺序」：真仓储是
      // `UPDATE ... SET sort_order = ?`，行在表里不搬家，顺序由 `sortOrder`
      // 决定（`orderedFavorites`）。拿物理顺序断言等于测了一个实现细节。
      expect(favorites.favorites.map((Favorite f) => f.key.targetId).toList(), <String>[
        '3路',
        '9路',
      ]);
      expect(repository.savedOrders, isNotNull);
      expect(
        <String, int>{
          for (final MapEntry<FavoriteKey, int> e in repository.savedOrders!.entries)
            e.key.targetId: e.value,
        },
        <String, int>{'3路': 0, '9路': 1},
      );
    });

    testWidgets('取消收藏时只说「已取消收藏」，不给撤销', (WidgetTester tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(pageWith(_direction()));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();
      // 上一条 Toast（已收藏）还在屏上；等它退场再点第二次，免得断言命中旧的。
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.tap(legendStar(Icons.star));
      await tester.pumpAndSettle();

      expect(repository.stored, isEmpty);
      expect(find.text('已取消收藏'), findsOneWidget);
      // 星标再点一次就回来了，比 Toast 快 —— §4.1 只要求移除（✕）那条带撤销。
      expect(find.text('撤销'), findsNothing);
    });
  });
}
