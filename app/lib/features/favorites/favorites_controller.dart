// 收藏列表的控制器。纯 Dart + `ChangeNotifier`，不 import `flutter/material.dart`
// —— `foundation.dart` 里的 `ChangeNotifier` 是唯一需要的 Flutter 依赖，测试里
// 可以完全脱离 Widget 树驱动它（AGENTS.md R3 只禁 `features/` 反向依赖 `data/`，
// 不禁止 `features/` 用 `foundation`）。
//
// 规则出处：`docs/ai/TASKS.md` T3.2、`docs/PRODUCT.md:42`（P1「最多 1 次点击，
// 收藏线路直接显示在首页」）、`docs/ROADMAP.md:92`（首页显示收藏线路的下一班，
// 无需点击）、`docs/ETA.md` §5。
//
// 三件事，且都不碰 Widget：
// 1. 从仓储读收藏，按 `orderedFavorites` 排好（顺序权威是库里的 `sortOrder`，
//    不是收藏时间 —— 用户拖拽过的顺序必须原样保留）；
// 2. 给每条收藏取一个 `StopEta`（走 `GetEtaForStops`，它同时提交、由全局
//    `RateLimiter` 串行放行）；
// 3. 把「这条收藏没有关联线路方向」与「取 ETA 失败了」分开表达。
library;

import 'package:flutter/foundation.dart';

import '../../core/error/failure.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/stop_eta.dart';
import '../../domain/policies/favorite_order.dart';
import '../../domain/repositories/favorite_repository.dart';
import '../../domain/usecases/get_eta_for_stops.dart';
import '../../domain/usecases/toggle_favorite.dart';

/// 「一条收藏对应哪个线路方向的第几站」。
///
/// 收藏本身只存 `(kind, targetId, direction)`（`FavoriteKey`），**不含站序**：
/// 站点收藏存的是站点 id，方向收藏存的是线路 id，两者都推不出「这个方向的
/// 第几站」。而 `docs/ETA.md` §5.2 钉死了 ETA 只能按 `stationIndex` 取
/// （不用 `StopId`：环线同名站会重，1 路「火车站」在 idx 0 与 19）。
///
/// 所以这一步必须由外部提供。v0.2.0 没有任何线路数据源（静态包未产出、
/// `app/lib/data/staticpack/` 未创建），默认实现只能返回 `null` —— UI 于是
/// 如实显示「未关联线路」而不是编一个 0 分钟（AGENTS.md R2）。
typedef EtaTargetResolver = Future<EtaTarget?> Function(Favorite favorite);

/// 一条收藏的 ETA 查询目标。
final class EtaTarget {
  const EtaTarget({required this.directionKey, required this.stationIndex});

  /// 线路方向键（`'<带「路」的线路名>/<upper|down>'`）。
  final RouteDirectionKey directionKey;

  /// 站点序号，**0 基**。请求参数 `STATIONORDER` 才是 1 基。
  final int stationIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EtaTarget &&
          other.directionKey == directionKey &&
          other.stationIndex == stationIndex);

  @override
  int get hashCode => Object.hash(directionKey, stationIndex);

  @override
  String toString() => 'EtaTarget(${directionKey.value}#$stationIndex)';
}

/// 一条收藏的 ETA 显示状态。
///
/// 刻意做成三态而不是「`StopEta?` + `Failure?` 两个字段」：两字段允许出现
/// 自相矛盾的组合（两个都非空、`StopEta` 是 noPrediction 却又带一个 Failure），
/// 调用方还得自己判断优先级。三态里每一态只有一种含义（`docs/ERRORS.md` §2.3
/// 「同一语义只有一套说法」）。
sealed class FavoriteEtaState {
  const FavoriteEtaState();
}

/// 这条收藏还没有关联到「线路方向 + 站序」，因此**没有** ETA。
///
/// 注意这**不是**「暂无预测」：前者是「我们不知道问哪一站」，后者是「问了，
/// 上游说这一站现在没车」（`EtaAvailability.noPrediction`）。把两者混着显示
/// 就是在编造信息（AGENTS.md R2）。
final class FavoriteEtaNotLinked extends FavoriteEtaState {
  const FavoriteEtaNotLinked();
}

/// 这条收藏还没查过（初始态）。
final class FavoriteEtaUnknown extends FavoriteEtaState {
  const FavoriteEtaUnknown();
}

/// 查到了。`eta.availability` 负责区分 available / notDeparted / noPrediction。
///
/// `eta` 为 `null` 表示该站不属于这个线路方向（`docs/ETA.md` §5.2 的 null 语义），
/// 此时 UI **不显示这一条**而不是显示「暂无预测」。
final class FavoriteEtaKnown extends FavoriteEtaState {
  const FavoriteEtaKnown(this.eta);

  final StopEta? eta;
}

/// 查失败了。保留 `Failure` 以便 UI 决定是否给重试（`docs/ERRORS.md` §5）。
final class FavoriteEtaFailed extends FavoriteEtaState {
  const FavoriteEtaFailed(this.failure);

  final Failure failure;
}

/// 收藏列表控制器。
///
/// 为什么用 `ChangeNotifier` 而不是 Riverpod：本项目 `@riverpod` 代码生成需要
/// `build_runner`，而本机沙箱跑不了代码生成（`docs/ai/TASKS.md` T1.10）。
/// 既有 `MultiRouteController`、`VehicleRefreshController` 同为 `ChangeNotifier`。
///
/// 依赖全部构造器注入：本类不 import `data/`（AGENTS.md R3），也不自己开数据库。
final class FavoritesController extends ChangeNotifier {
  FavoritesController({
    required FavoriteRepository repository,
    required ToggleFavorite toggleFavorite,
    required GetEtaForStops getEtaForStops,
    EtaTargetResolver? resolveEtaTarget,
  }) : _repository = repository,
       _toggleFavorite = toggleFavorite,
       _getEtaForStops = getEtaForStops,
       _resolveEtaTarget = resolveEtaTarget;

  final FavoriteRepository _repository;
  final ToggleFavorite _toggleFavorite;
  final GetEtaForStops _getEtaForStops;
  final EtaTargetResolver? _resolveEtaTarget;

  List<Favorite> _favorites = const <Favorite>[];
  List<Favorite>? _refreshingList;
  Future<void>? _etaRefresh;
  Map<FavoriteKey, FavoriteEtaState> _etaStates = const <FavoriteKey, FavoriteEtaState>{};
  bool _loading = false;
  bool _disposed = false;
  bool _hasLoaded = false;
  Failure? _lastFailure;

  /// 当前收藏，已按 `orderedFavorites`（`sortOrder` 升序，即用户拖出来的顺序）排好。
  List<Favorite> get favorites => _favorites;

  /// 是否正在读库或取 ETA。
  bool get loading => _loading;

  /// 最近一次失败的读库/收藏操作。只用于内联提示，不做全局弹窗
  /// （`docs/ERRORS.md` §5：展示时机由具体页面决定）。
  Failure? get lastFailure => _lastFailure;

  /// 某条收藏的 ETA 状态。未出现过的键按 [FavoriteEtaUnknown] 处理。
  FavoriteEtaState etaStateOf(FavoriteKey key) => _etaStates[key] ?? const FavoriteEtaUnknown();

  /// 是不是空的（且不是还在读）。
  bool get isEmpty => _favorites.isEmpty;

  /// 是否已经**尝试过**读一次收藏（成功或失败都算）。
  ///
  /// 这个标志是给展示层用的：`isEmpty == true` 只在 [_hasLoaded] 之后才等于
  /// 「确实没有收藏」。还没读过就说「还没有收藏」是把「不知道」说成「没有」，
  /// 违反 AGENTS.md R2。
  bool get hasLoaded => _hasLoaded;

  /// 只从仓储读全部收藏，**不**取 ETA。
  ///
  /// 冷启动用这个：`docs/UI-DESIGN.md` §5 规定首帧先读库渲染面板、ETA 位置
  /// 显示骨架，ETA 在首帧**之后**才取。实测过不分的代价 —— release 包里
  /// `await load()` 多花 1.40 秒，全在网络上（网络不通时是超时），首页因此
  /// 晚 1.4 秒出现。分开之后调用方自己决定何时 [refreshEta]。
  ///
  /// 读库失败**不**把 [_favorites] 清空：清空会让界面看起来像「一条收藏都没有」，
  /// 而真实情况是「读不出来了」，两者的用户动作完全不同（R2）。
  Future<void> loadLocal() async {
    _loading = true;
    _lastFailure = null;
    _notify();
    try {
      _favorites = orderedFavorites(await _repository.listAll());
      _hasLoaded = true;
    } on Failure catch (failure) {
      _lastFailure = failure;
      _hasLoaded = true;
      _loading = false;
      _notify();
      return;
    }
    _loading = false;
    _notify();
  }

  /// 读库 + 取一遍 ETA。
  ///
  /// 用户主动触发的路径（下拉刷新、增删收藏后）用它；冷启动用 [loadLocal]，
  /// 否则首帧会等一个网络往返。
  Future<void> load() async {
    await loadLocal();
    await refreshEta();
  }

  /// 给当前所有收藏重取一遍 ETA。
  ///
  /// 请求全部经过 `RateLimiter`，放行速率由它决定（`docs/ETA.md` §5.1）。
  /// 先按方向分组（同一方向能合并成一次批量），组与组之间一起提交。
  Future<void> refreshEta() {
    final active = _etaRefresh;
    if (active != null && identical(_refreshingList, _favorites)) return active;
    final snapshot = _favorites;
    _refreshingList = snapshot;
    return _etaRefresh = _refreshEta(snapshot).whenComplete(() {
      if (identical(_refreshingList, snapshot)) {
        _etaRefresh = null;
        _refreshingList = null;
      }
    });
  }

  Future<void> _refreshEta(List<Favorite> snapshot) async {
    if (snapshot.isEmpty) {
      _etaStates = const <FavoriteKey, FavoriteEtaState>{};
      _notify();
      return;
    }
    final EtaTargetResolver? resolver = _resolveEtaTarget;
    final Map<FavoriteKey, EtaTarget> targets = <FavoriteKey, EtaTarget>{};
    for (final Favorite favorite in snapshot) {
      if (resolver == null) continue;
      final EtaTarget? target = await resolver(favorite);
      if (_disposed || !identical(_refreshingList, snapshot)) return;
      if (target != null) targets[favorite.key] = target;
    }

    final Map<FavoriteKey, FavoriteEtaState> next = <FavoriteKey, FavoriteEtaState>{};
    // 只对「同一条线路方向」的收藏合并成一次批量：`GetEtaForStops` 一次只收
    // 一个 directionKey（`GetEtaForStops.call` 的签名如此），分组合并是唯一
    // 能减少请求数的机会。
    //
    // 组与组之间一起提交（2026-12-16 修订）：放行速率由 `RateLimiter` 决定，
    // 逐组 `await` 只是把往返也串起来。`docs/ETA.md` §5.1 记录了这次修订。
    final Map<RouteDirectionKey, List<FavoriteKey>> grouped =
        <RouteDirectionKey, List<FavoriteKey>>{};
    for (final MapEntry<FavoriteKey, EtaTarget> entry in targets.entries) {
      grouped.putIfAbsent(entry.value.directionKey, () => <FavoriteKey>[]).add(entry.key);
    }
    await Future.wait(<Future<void>>[
      for (final MapEntry<RouteDirectionKey, List<FavoriteKey>> group in grouped.entries)
        _refreshFavoriteGroup(group: group, targets: targets, next: next),
    ]);
    if (_disposed || !identical(_refreshingList, snapshot)) return;
    // 没有目标的那几条如实标成「未关联线路」。
    for (final Favorite favorite in _favorites) {
      next.putIfAbsent(favorite.key, () => const FavoriteEtaNotLinked());
    }
    _etaStates = Map<FavoriteKey, FavoriteEtaState>.unmodifiable(next);
    _notify();
  }

  /// 给一组（同一方向）收藏取 ETA，结果写进 [next]。
  Future<void> _refreshFavoriteGroup({
    required MapEntry<RouteDirectionKey, List<FavoriteKey>> group,
    required Map<FavoriteKey, EtaTarget> targets,
    required Map<FavoriteKey, FavoriteEtaState> next,
  }) async {
    final List<int> stationIndexes = <int>[
      for (final FavoriteKey key in group.value) targets[key]!.stationIndex,
    ];
    final GetEtaForStopsResult result = await _getEtaForStops(
      directionKey: group.key,
      stationIndexes: stationIndexes,
    );
    for (final FavoriteKey key in group.value) {
      final int stationIndex = targets[key]!.stationIndex;
      final Failure? failure = result.failures[stationIndex];
      if (failure != null) {
        next[key] = FavoriteEtaFailed(failure);
        continue;
      }
      next[key] = FavoriteEtaKnown(result.estimates[stationIndex]);
    }
  }

  /// 与 `MultiRouteController.toggle` 同一策略：点击回调里抛异常没人接住会
  /// 直接崩到 `FlutterError`，而用户真正需要看到的是那条中文提示。需要自己
  /// 处理错误的调用方请直接注入的 `ToggleFavorite`（本类没有暴露它）。
  Future<ToggleFavoriteResult?> toggle(Favorite favorite) async {
    try {
      final ToggleFavoriteResult result = await _toggleFavorite(favorite);
      await load();
      return result;
    } on Failure catch (failure) {
      _lastFailure = failure;
      _notify();
      return null;
    }
  }

  /// 点「置顶」：把 [index] 那条收藏移到第 0 位。
  ///
  /// 直接复用 [reorder] 而不是自己写一遍插入 + 重写序号：§4.1 要求松手时
  /// 「在一个事务里把所有 `sortOrder` 重写 0..n-1」，两条路径各写一遍迟早
  /// 会有一次忘记重写，出现两条同序、列表变成未定义顺序。
  Future<void> moveToTop(int index) => reorder(index, 0);

  /// 取消一条收藏（不存在则什么都不做，仓储幂等）。
  /// 拖动重排：把 [oldIndex] 的卡移到 [newIndex]，并整表重写 `sortOrder`。
  ///
  /// 顺序的权威是库里的 `sortOrder`（`docs/UI-DESIGN.md` §4.1 收藏排序 D2）。
  /// 只改内存不落盘的话，下次启动会退回旧顺序；落盘失败必须回滚内存，
  /// 否则界面显示的和重启后看到的不一样。
  Future<void> reorder(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _favorites.length) return;
    final List<Favorite> next = <Favorite>[..._favorites];
    final Favorite moved = next.removeAt(oldIndex);
    final int target = newIndex.clamp(0, next.length);
    next.insert(target, moved);

    final List<Favorite> renumbered = <Favorite>[
      for (var i = 0; i < next.length; i += 1)
        Favorite(
          id: next[i].id,
          key: next[i].key,
          displayName: next[i].displayName,
          createdAt: next[i].createdAt,
          sortOrder: i,
        ),
    ];
    final List<Favorite> previous = _favorites;
    _favorites = List<Favorite>.unmodifiable(renumbered);
    _lastFailure = null;
    _notify();
    try {
      await _repository.updateSortOrders(<FavoriteKey, int>{
        for (final Favorite favorite in renumbered) favorite.key: favorite.sortOrder ?? 0,
      });
    } on Failure catch (failure) {
      _favorites = previous;
      _lastFailure = failure;
      _notify();
    }
  }

  Future<bool> remove(FavoriteKey key) async {
    try {
      await _repository.remove(key);
      await load();
      return true;
    } on Failure catch (failure) {
      _lastFailure = failure;
      _notify();
      return false;
    }
  }

  /// 消掉 [lastFailure]（提示已被用户看过或自动消失时调用）。
  void clearFailure() {
    if (_lastFailure == null) return;
    _lastFailure = null;
    _notify();
  }

  /// 先判 [_disposed] 再通知：`ChangeNotifier.notifyListeners` 在 dispose 之后
  /// 调用会抛 `FlutterError`，而 ETA 请求是异步的，回来时页面可能已经没了。
  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
