/// 冷启动时「读收藏」不能等 ETA。
///
/// `docs/UI-DESIGN.md` §5「冷启动顺序（目标 < 1.5s）」写死了顺序：首帧先从
/// Drift 读出收藏并渲染面板，ETA 位置显示骨架，**首帧之后**才取 ETA。
/// 真机实测过违反后的代价：release 包里 `composeApp()` 的
/// `await favorites.controller.load()` 一次等 1.40 秒，全花在网络 ETA 上，
/// 首页因此比应有的时间晚 1.4 秒才出现（模拟器网络不通时，等的是超时）。
library;

import 'dart:async';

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
  Favorite favorite(String id) {
    return Favorite(
      id: 1,
      key: FavoriteKey(kind: FavoriteKind.direction, targetId: id, direction: Direction.upper),
      displayName: id,
      createdAt: DateTime.utc(2026, 12, 3),
    );
  }

  test('下拉与首屏收藏刷新重叠时只提交一次，结束后可重取', () async {
    final repo = _FakeFavoriteRepository([favorite('a')]);
    final eta = _BlockingEtaRepository();
    final controller = FavoritesController(
      repository: repo,
      toggleFavorite: ToggleFavorite(repo),
      getEtaForStops: GetEtaForStops(eta),
      resolveEtaTarget: (_) async => const EtaTarget(
        directionKey: RouteDirectionKey(routeName: '3路', direction: Direction.upper),
        stationIndex: 0,
      ),
    );
    addTearDown(controller.dispose);
    await controller.loadLocal();
    final first = controller.refreshEta();
    final next = controller.refreshEta();
    eta.release();
    await Future.wait([first, next]);
    expect(eta.calls, 1);
    await controller.refreshEta();
    expect(eta.calls, 2);
  });

  test('loadLocal() 只等读库，ETA 没回来也能返回', () async {
    final _FakeFavoriteRepository repository = _FakeFavoriteRepository(<Favorite>[favorite('a')]);
    final _BlockingEtaRepository eta = _BlockingEtaRepository();
    final FavoritesController controller = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(eta),
      resolveEtaTarget: (Favorite favorite) async => const EtaTarget(
        directionKey: RouteDirectionKey(routeName: '3路', direction: Direction.upper),
        stationIndex: 0,
      ),
    );
    addTearDown(controller.dispose);
    addTearDown(eta.release);

    // 这一句就是全部的要求：ETA 永远不回来，`load()` 也必须能返回。
    // 它内部 `await refreshEta()` 的话这里会超时 —— 冷启动就多等一个网络往返。
    await controller.loadLocal().timeout(const Duration(seconds: 1));

    // 读库已完成、收藏已就位 —— 界面可以画首屏了。
    expect(controller.hasLoaded, isTrue);
    expect(controller.favorites, hasLength(1));

    // ETA 还没回来，所以是「正在查询」而不是「知道了」。
    expect(controller.etaStateOf(controller.favorites.single.key), isA<FavoriteEtaUnknown>());
  });
}

final class _FakeFavoriteRepository implements FavoriteRepository {
  _FakeFavoriteRepository(this.stored);

  List<Favorite> stored;
  final Completer<void> _read = Completer<void>();
  Future<void> get read => _read.future;

  @override
  Future<List<Favorite>> listAll() async {
    if (!_read.isCompleted) _read.complete();
    return stored;
  }

  @override
  Future<bool> isFavorite(FavoriteKey key) async => stored.any((Favorite f) => f.key == key);

  @override
  Future<Favorite> add(Favorite favorite) async {
    stored = <Favorite>[...stored, favorite];
    return favorite;
  }

  @override
  Future<void> remove(FavoriteKey key) async {
    stored = stored.where((Favorite f) => f.key != key).toList();
  }

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {}
}

/// 一个不会自己返回的 ETA 仓储：必须显式 [release] 才放行。
final class _BlockingEtaRepository implements EtaRepository {
  final Completer<void> _gate = Completer<void>();
  int calls = 0;

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    calls++;
    await _gate.future;
    return null;
  }
}
