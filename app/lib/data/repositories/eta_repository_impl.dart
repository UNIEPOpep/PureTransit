// 到站预测仓储的 CMD=104 实现。
//
// 契约：docs/ETA.md 5.1（接口）、5.2（用例）、5.3（三态）。
//
// 这一层只做三件映射，不做判断：
//   1. 领域方向 -> 上游 DIRECTION 字符串（direction_param.dart）；
//   2. 0 基站序 -> 1 基 STATIONORDER；
//   3. 上游三种结局 -> StopEta? / StopEta / 抛 Failure。
//
// 关于返 null 的边界：接口 doc 说 null 表示「该站不属于这条线路方向」。
// 上游对越界 STATIONORDER 的回应不是一个稳定的空数组，而是（实测）直接
// status != "1" 或者整段缺失 —— 这两条在协议上都算请求失败，会被
// MygolbsClient.fetchStationArrivals 折成 StationArrivalsFailure。
// 所以本实现的 null 只可能来自 assembleStopEta 的站序不一致判定，
// 不会把一次网络抖动伪装成「这站不存在」，否则 UI 会安静地少显示一站。

import '../../core/net/rate_limiter.dart';
import '../../domain/entities/arrival_estimate.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/station_arrival.dart';
import '../../domain/entities/station_arrivals_result.dart';
import '../../domain/entities/stop_eta.dart';
import '../../domain/policies/station_eta_assembly.dart';
import '../../domain/repositories/eta_repository.dart';
import '../mygolbs/client.dart';
import '../mygolbs/direction_param.dart';

/// 用掌上公交的内部接口实现 [EtaRepository]。
///
/// 上游一次请求只覆盖一个站（STATIONORDER），批量由 usecase 同时提交、
/// 由全局 `RateLimiter` 串行放行（2026-12-16 修订）。
/// 这一层不得自作主张并发或缓存 —— 限流是全局的（RateLimiter 单例），
/// 在这里加并发只会绕过令牌桶（docs/ETA.md §5.1）。
final class EtaRepositoryImpl implements EtaRepository {
  const EtaRepositoryImpl(this._client, {this.priority = RateLimitPriority.background});

  final MygolbsClient _client;
  final RateLimitPriority priority;

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    // 接口本身是 0 基；负数调过来是调用方的 bug，早抛比让上游回 500 好排查。
    if (stationIndex < 0) {
      throw ArgumentError.value(
        stationIndex,
        'stationIndex',
        '站点序号是 0 基，不得为负（请求参数 STATIONORDER 才用 1 基）',
      );
    }

    final StationArrivalsResult result = await _client.fetchStationArrivals(
      lineName: directionKey.routeName,
      direction: upstreamDirection(directionKey.direction),
      stationOrder: stationIndex + 1,
      priority: priority,
    );

    switch (result) {
      case StationArrivalsSuccess(:final List<StationArrival> arrivals):
        return assembleStopEta(
          stationIndex: stationIndex,
          arrivals: arrivals,
          computedAt: _client.now(),
        );
      case StationArrivalsUnavailable():
        // 全线没有实时数据（收班 / 未发车）。这不是「这一站不存在」，
        // 所以给一个 noPrediction 的条目而不是 null：null 的含义是
        // 「这站不属于这条方向」，两者混用会让页面把整条线都藏掉。
        return StopEta(
          stationIndex: stationIndex,
          estimates: const <ArrivalEstimate>[],
          availability: EtaAvailability.noPrediction,
        );
      case StationArrivalsFailure(:final failure):
        throw failure;
    }
  }
}
