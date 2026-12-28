// 附近站按距离顺序一起提交，先返回的方向先画，不等整站或整轮。
// 预取只排在全局桶的空闲位，不抢搜索、候车站和收藏的请求。
//
// 纯 Dart：不 import `flutter/*`（AGENTS.md R3）；通知用回调列表而不是
// `ChangeNotifier`（同 `nearby_controller.dart` 的理由：纯 Dart 测试不必
// 拉起 Flutter 绑定）。

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';
import '../../../core/net/rate_limiter.dart';
import '../../../domain/entities/stop_eta.dart';
import '../../../domain/policies/nearby_eta_targets.dart';
import '../../../domain/usecases/get_eta_for_stops.dart';

/// 一条线路方向的 ETA 状态。
sealed class NearbyEtaState {
  const NearbyEtaState();
}

/// 还没查回来（或正在查）。
///
/// 界面**不画任何占位文字**：附近一张卡里可能有十几个方向，全画「查询中」
/// 会把卡片变成一片噪声。数字到了就出现。
final class NearbyEtaPending extends NearbyEtaState {
  const NearbyEtaPending();
}

/// 拿到上游答复（含「首班未发车」「暂无预测」这两种**真实答案**）。
final class NearbyEtaKnown extends NearbyEtaState {
  const NearbyEtaKnown(this.eta);

  final StopEta eta;
}

/// 这一条查询失败。
///
/// 界面同样不画（理由同 [NearbyEtaPending]）；失败原因在站点详情页说清楚。
/// 但状态必须留在这里 —— 把它当成「没有预测」就是把失败包装成事实（R2）。
final class NearbyEtaFailed extends NearbyEtaState {
  const NearbyEtaFailed(this.failure);

  final Failure failure;
}

/// 附近卡片的 ETA 控制器。
final class NearbyEtaController {
  NearbyEtaController({required GetEtaForStops getEtaForStops}) : _getEta = getEtaForStops;

  final GetEtaForStops _getEta;

  Map<String, NearbyEtaState> _states = const <String, NearbyEtaState>{};
  Map<String, NearbyEtaState> get states => _states;

  /// 这一轮是否还在填。界面据此决定要不要画一条细进度条。
  bool get isLoading => _loading;
  bool _loading = false;

  /// 本轮目标总数与已完成数（进度提示用）。
  int get total => _total;
  int _total = 0;
  int get completed => _completed;
  int _completed = 0;

  /// 每次 `load` 递增。旧的异步回来时序号对不上就丢弃 —— 用户重新定位
  /// 或换了一片区域之后，上一轮的结果不能盖到新一轮上。
  int _generation = 0;
  final _scopes = <String, RequestScope>{};
  Future<void>? _active;

  /// 仅调整仍在队列中的工作。切换展开状态不再消耗令牌，也不改变已收到的结果。
  void setExpandedStops(Set<String> ids) {
    for (final entry in _scopes.entries) {
      entry.value.priority = ids.contains(entry.key)
          ? RateLimitPriority.expanded
          : RateLimitPriority.prefetch;
    }
  }

  bool _disposed = false;

  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    // `dispose` 之后不再通知：页面已经走了，回调里可能读已释放的状态。
    if (_disposed) return;
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  /// 相同清单换序、距离变化或重入不另开一轮。新一轮等待时保留同键的旧值。
  Future<void> load(List<NearbyEtaTarget> targets, {Set<String> expanded = const {}}) {
    if (_disposed) return Future<void>.value();
    final unique = <String, NearbyEtaTarget>{};
    for (final target in targets) {
      unique.putIfAbsent(target.key, () => target);
    }
    final active = _active;
    if (active != null && unique.length == _total && unique.keys.every(_states.containsKey)) {
      setExpandedStops(expanded);
      return active;
    }
    pause();
    final generation = _generation;
    _states = Map.unmodifiable({
      for (final key in unique.keys) key: _states[key] ?? const NearbyEtaPending(),
    });
    _loading = unique.isNotEmpty;
    _total = unique.length;
    _completed = 0;
    // 桶满时前几枚令牌可立即放行；新一轮从已展开的站开始提交。
    final ordered = [
      for (final target in unique.values)
        if (expanded.contains(target.stopId)) target,
      for (final target in unique.values)
        if (!expanded.contains(target.stopId)) target,
    ];
    final future = _loadAll(generation, ordered, expanded);
    _active = future;
    _notify();
    return future;
  }

  Future<void> _loadAll(
    int generation,
    Iterable<NearbyEtaTarget> targets,
    Set<String> expanded,
  ) async {
    final pending = <Future<void>>[];
    for (final target in targets) {
      final scope = _scopes.putIfAbsent(
        target.stopId,
        () => RequestScope(
          priority: expanded.contains(target.stopId)
              ? RateLimitPriority.expanded
              : RateLimitPriority.prefetch,
        ),
      );
      pending.add(scope.run<void>(() => _loadOne(generation, target)));
    }
    await Future.wait(pending);
    if (generation != _generation || _disposed) return;
    _scopes.clear();
    _active = null;
    _loading = false;
    _notify();
  }

  /// 暂停不抹掉已有数字；不再等待的请求让出队列，已发出的旧响应不写回。
  void pause() {
    _generation++;
    for (final scope in _scopes.values) {
      scope.cancel();
    }
    _scopes.clear();
    _active = null;
    _loading = false;
  }

  Future<void> _loadOne(int generation, NearbyEtaTarget target) async {
    final GetEtaForStopsResult result;
    try {
      result = await _getEta.call(
        directionKey: target.directionKey,
        stationIndexes: <int>[target.stationIndex],
      );
    } on Failure catch (failure) {
      // 用例本身应当把失败放进 `failures`，这里是兜底（例如参数校验抛错）。
      if (generation != _generation || _disposed) return;
      _setState(generation, target.key, NearbyEtaFailed(failure));
      return;
    } catch (error) {
      // 非 `Failure` 的异常：不吞掉，但要变成一条说得出口的结论（R10）。
      if (generation != _generation || _disposed) return;
      _setState(
        generation,
        target.key,
        NearbyEtaFailed(Failure.fromException(ErrorCodes.parseTypeMismatch, error)),
      );
      return;
    }

    if (generation != _generation || _disposed) return;

    final StopEta? eta = result.estimates[target.stationIndex];
    if (eta != null) {
      _setState(generation, target.key, NearbyEtaKnown(eta));
      return;
    }
    final Failure? failure = result.failures[target.stationIndex];
    if (failure != null) {
      _setState(generation, target.key, NearbyEtaFailed(failure));
      return;
    }
    // 既不在 estimates 也不在 failures：这条线路的站表里没有这一站
    //（`GetEtaForStops` 的契约）。这是我们自己算错了站序，不是上游的答案 ——
    // 于是按失败记，界面不画（同 pending 的视觉），但状态可查。
    _setState(
      generation,
      target.key,
      NearbyEtaFailed(
        Failure.of(ErrorCodes.parseMissingField, hint: '站序 ${target.stationIndex} 不属于该线路方向'),
      ),
    );
  }

  void _setState(int generation, String key, NearbyEtaState state) {
    if (generation != _generation) return;
    final Map<String, NearbyEtaState> next = Map<String, NearbyEtaState>.of(_states);
    next[key] = state;
    _states = Map<String, NearbyEtaState>.unmodifiable(next);
    _completed += 1;
    _notify();
  }

  void dispose() {
    _disposed = true;
    pause();
    _listeners.clear();
  }
}
