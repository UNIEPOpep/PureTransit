// 到站预测仓储接口。
//
// 纯 Dart，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
// 契约出处：`docs/ETA.md` §5.1；实现放 `data/repositories/`。

import '../entities/route_direction_key.dart';
import '../entities/stop_eta.dart';

/// 按站点取到站预测。
///
/// 一次只取一个站：上游 `CMD=104`（带 `STATIONORDER`）一次请求只覆盖一个站，
/// 批量由调用方（`GetEtaForStops`）同时提交，实际放行由 `data/` 层的全局
/// `RateLimiter` 串行决定（`docs/ETA.md` §5.1）。实现方不得自己并发或绕开限流。
abstract interface class EtaRepository {
  /// 取 [directionKey] 这个方向上 [stationIndex]（0 基）的到站预测。
  ///
  /// 返回 `null` 表示该站不属于该线路方向（`STATIONORDER` 越界 / 该方向不存在）。
  /// 返回非 null 时由 [StopEta.availability] 区分「首班未发车」与「暂无预测」——
  /// 调用方**不得**把两者都说成「暂无数据」（`docs/ETA.md` §5.3）。
  ///
  /// 请求失败抛 `Failure`；上游「暂无实时数据」（`hasReal == "0"`）不算失败，
  /// 应返回 `availability == EtaAvailability.noPrediction` 的 `StopEta`。
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  });
}
