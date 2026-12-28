/// 收藏拖动重排：内存顺序、`sortOrder` 重写、落盘失败回滚。
///
/// `favorite_order_test.dart` 只钉「怎么排」这个纯函数；这里钉「排完有没有
/// 写回去」。二者缺一都会让 `docs/UI-DESIGN.md` §4.1「松手在一个事务里把全部
/// `sortOrder` 重写 0..n-1」失效。
library;

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/repositories/favorite_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/usecases/toggle_favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:test/test.dart';

void main() {
  late _FakeFavoriteRepository repository;
  late FavoritesController controller;

  setUp(() {
    repository = _FakeFavoriteRepository();
    controller = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_NeverCalledEtaRepository()),
    );
  });

  tearDown(() => controller.dispose());

  Favorite favorite(String id, {int order = 0}) {
    return Favorite(
      id: order + 1,
      key: FavoriteKey(kind: FavoriteKind.direction, targetId: id, direction: Direction.upper),
      displayName: id,
      createdAt: DateTime.utc(2026, 12, 3),
      sortOrder: order,
    );
  }

  Future<void> seed(List<Favorite> items) async {
    repository.stored = <Favorite>[...items];
    await controller.load();
  }

  test('向下拖一条：内存顺序跟着变，sortOrder 重写成 0..n-1', () async {
    await seed(<Favorite>[
      favorite('a', order: 0),
      favorite('b', order: 1),
      favorite('c', order: 2),
    ]);

    await controller.reorder(0, 2);

    expect(controller.favorites.map((Favorite f) => f.key.targetId).toList(), <String>[
      'b',
      'c',
      'a',
    ]);
    expect(controller.favorites.map((Favorite f) => f.sortOrder).toList(), <int>[0, 1, 2]);
    // 仓储读回的顺序是**库里的行序**（fake 不排序），这里只验证写回去的槽位。
    final Map<String, int?> written = <String, int?>{
      for (final Favorite f in repository.saved) f.key.targetId: f.sortOrder,
    };
    expect(written, <String, int?>{'b': 0, 'c': 1, 'a': 2});
  });

  test('向上拖一条：目标位置用 clamp 后的下标', () async {
    await seed(<Favorite>[
      favorite('a', order: 0),
      favorite('b', order: 1),
      favorite('c', order: 2),
    ]);

    await controller.reorder(2, 0);

    expect(controller.favorites.map((Favorite f) => f.key.targetId).toList(), <String>[
      'c',
      'a',
      'b',
    ]);
  });

  test('落盘失败时回滚内存顺序并带回 Failure', () async {
    await seed(<Favorite>[favorite('a', order: 0), favorite('b', order: 1)]);
    repository.writeFailure = Failure.of(ErrorCodes.dbQueryFailed);

    await controller.reorder(0, 1);

    expect(controller.favorites.map((Favorite f) => f.key.targetId).toList(), <String>['a', 'b']);
    expect(controller.lastFailure, isNotNull);
  });

  test('下标越界是空操作，不写库', () async {
    await seed(<Favorite>[favorite('a', order: 0)]);
    await controller.reorder(5, 0);
    expect(repository.writeCalls, 0);
  });
}

final class _FakeFavoriteRepository implements FavoriteRepository {
  List<Favorite> stored = <Favorite>[];
  List<Favorite> saved = <Favorite>[];
  Failure? writeFailure;
  int writeCalls = 0;

  @override
  Future<List<Favorite>> listAll() async => stored;

  @override
  Future<bool> isFavorite(FavoriteKey key) async => stored.any((Favorite f) => f.key == key);

  @override
  Future<Favorite> add(Favorite favorite) async {
    stored = <Favorite>[...stored, favorite];
    return favorite;
  }

  @override
  Future<void> remove(FavoriteKey key) async {
    stored = <Favorite>[...stored.where((Favorite f) => f.key != key)];
  }

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {
    writeCalls += 1;
    final Failure? failure = writeFailure;
    if (failure != null) throw failure;
    saved = <Favorite>[
      for (final Favorite f in stored)
        Favorite(
          id: f.id,
          key: f.key,
          displayName: f.displayName,
          createdAt: f.createdAt,
          sortOrder: orders[f.key] ?? f.sortOrder,
        ),
    ];
    stored = saved;
  }
}

/// 这个文件不测 ETA：任何请求都说明用例走错了路。
final class _NeverCalledEtaRepository implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) {
    throw StateError('重排测试不应请求 ETA');
  }
}
