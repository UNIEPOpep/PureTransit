/// 取一串站点的到站预测。
///
/// 这是 `docs/ETA.md` §5.2 里的 `GetEtaForStops`。它存在的理由是上游的
/// 硬限制：`STATIONORDER` 一次只能传一个值，取 N 个站的 ETA 必须发 N 次
/// 请求（`docs/DATA-CONTRACT.md:317`）。因此：
///
/// - **全部请求必须经过 `RateLimiter`**：真正决定上游压力的是令牌桶
///   （默认 1 请求/秒、突发 3），不是这里的 `await` 顺序。绕过限流器自己
///   并发打上游才是缺陷；
/// - **并发提交，放行串行**：本用例把 N 个 `estimatesFor` 一起交给
///   `Future.wait`。等待令牌的时间原本就是串行的（限流器内部队列），
///   一起提交只是让 N 个网络往返重叠，不再额外多等 (N−1) × RTT。
///   旧实现逐条 `await`，把往返也串了起来 —— 用户 2026-12-16 投诉「加载
///   非常久」正是它（`docs/ETA.md` §5.1 已记录这次修订）；
/// - **必须允许部分失败**：第 3 站超时不该让前两站的预测一起消失。
///   失败被逐个记进 [GetEtaForStopsResult.failures]，由 UI 决定怎么显示
///   （通常是「这一站未知」，而不是「全部未知」）。
library;

import '../../core/error/failure.dart';
import '../entities/route_direction_key.dart';
import '../entities/stop_eta.dart';
import '../repositories/eta_repository.dart';

/// 批量取 ETA 的结果。
///
/// 刻意不是 `Map<int, StopEta>`：那样「这一站不属于该方向」与「这一站查
/// 失败了」都会被压成「Map 里没有这个键」，UI 无法区分要不要给重试按钮，
/// 也违反「不得把未知包装成已知」（R2）。
final class GetEtaForStopsResult {
  GetEtaForStopsResult({required Map<int, StopEta> estimates, required Map<int, Failure> failures})
    : estimates = Map<int, StopEta>.unmodifiable(estimates),
      failures = Map<int, Failure>.unmodifiable(failures);

  /// 成功取到的站。键是 0 基站序，按请求顺序排列。**不含**不属于该方向的站。
  final Map<int, StopEta> estimates;

  /// 取失败的站（0 基站序 → 失败原因）。
  final Map<int, Failure> failures;

  /// 是否所有请求都失败（UI 可以据此决定整块显示错误而不是逐站显示）。
  bool get allFailed => estimates.isEmpty && failures.isNotEmpty;

  /// 是否至少有一站成功。`false` 时上面那块不该画「暂无预测」，
  /// 而该画失败原因。
  bool get hasAnyEstimate => estimates.isNotEmpty;
}

/// 批量 ETA 用例。
final class GetEtaForStops {
  const GetEtaForStops(this._repository, {EtaRepository? foreground})
    : _foreground = foreground ?? _repository;

  final EtaRepository _repository;
  final EtaRepository _foreground;

  /// 取 [stationIndexes]（**0 基**）的预测。
  ///
  /// 重复的站序只请求一次（上游没有批量接口，重复请求纯属浪费配额）。
  /// 不属于该方向的站既不出现在 [GetEtaForStopsResult.estimates]，
  /// 也不出现在 [GetEtaForStopsResult.failures] —— 那是「这里没有这一站」，
  /// 不是失败（`docs/ETA.md` §5.3）。
  Future<GetEtaForStopsResult> call({
    required RouteDirectionKey directionKey,
    required List<int> stationIndexes,
    bool foreground = false,
  }) async {
    final Map<int, StopEta> estimates = <int, StopEta>{};
    final Map<int, Failure> failures = <int, Failure>{};
    final Set<int> requested = <int>{};

    for (final int stationIndex in stationIndexes) {
      if (stationIndex < 0) {
        throw ArgumentError.value(
          stationIndex,
          'stationIndexes',
          '站点序号是 0 基，不得为负（请求参数 STATIONORDER 才用 1 基）',
        );
      }
    }

    // 去重但保序：结果按请求顺序排列，UI 依赖这个顺序做「按到站排序」的
    // 稳定同档比较。
    final List<int> unique = <int>[];
    for (final int stationIndex in stationIndexes) {
      if (requested.add(stationIndex)) unique.add(stationIndex);
    }

    // 并发提交：令牌等待由 `RateLimiter` 串行，网络往返重叠。见文件头。
    final List<Future<_StationEta>> pending = <Future<_StationEta>>[
      for (final int stationIndex in unique)
        _loadOne(foreground ? _foreground : _repository, directionKey, stationIndex),
    ];

    for (final _StationEta loaded in await Future.wait(pending)) {
      if (loaded.eta case final StopEta eta) {
        estimates[loaded.stationIndex] = eta;
      }
      if (loaded.failure case final Failure failure) {
        // 记录而不是中断：让其余站的结果照常返回。丢弃这个 `Failure`
        // 才算静默失败（R10），这里它是结果的一部分。
        failures[loaded.stationIndex] = failure;
      }
    }

    return GetEtaForStopsResult(estimates: estimates, failures: failures);
  }

  Future<_StationEta> _loadOne(
    EtaRepository repository,
    RouteDirectionKey directionKey,
    int stationIndex,
  ) async {
    try {
      final StopEta? eta = await repository.estimatesFor(
        directionKey: directionKey,
        stationIndex: stationIndex,
      );
      return _StationEta(stationIndex: stationIndex, eta: eta, failure: null);
    } on Failure catch (failure) {
      return _StationEta(stationIndex: stationIndex, eta: null, failure: failure);
    }
  }
}

/// 单站请求的结果。[η] 与 [failure] 至多一个非空。
final class _StationEta {
  const _StationEta({required this.stationIndex, required this.eta, required this.failure});

  final int stationIndex;
  final StopEta? eta;
  final Failure? failure;
}
