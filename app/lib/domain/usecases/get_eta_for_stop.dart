/// 取单站的到站预测。
///
/// 这是 `docs/ETA.md` §5.2 里的 `GetEtaForStop`，也是所有 ETA 显示的
/// 唯一入口 —— UI 与 `features/` 不得直接碰 [EtaRepository]，否则
/// 「同一站多处显示」迟早出现两套不同的空态文案（`docs/ERRORS.md` §2.3
/// 要求同一语义只有一套说法）。
library;

import '../entities/route_direction_key.dart';
import '../entities/stop_eta.dart';
import '../repositories/eta_repository.dart';

/// 单站 ETA 用例。
final class GetEtaForStop {
  const GetEtaForStop(this._repository);

  final EtaRepository _repository;

  /// 返回该站在 [directionKey] 方向上的预测。
  ///
  /// 返回 `null` 表示**该站不属于这个线路方向**（`STATIONORDER` 越界，
  /// 或方向的站数少于请求的序号）。这不是错误，UI 应当不显示这一站，
  /// 而不是显示「暂无预测」（`docs/ETA.md` §5.3）。
  ///
  /// [stationIndex] 是 **0 基**的站序，与上游 `routeOnStationRTimeInfoList[].stationIndex`
  /// 一致。注意请求参数 `STATIONORDER` 是 1 基 —— 这个换算在 `data/`
  /// 层完成，本用例只认 0 基。
  Future<StopEta?> call({required RouteDirectionKey directionKey, required int stationIndex}) {
    if (stationIndex < 0) {
      // 0 基的序号不可能是负数。传负数说明调用方把 1 基的参数直接丢进来了，
      // 静默改成 0 会去查一场不存在的站（`stop_eta.dart` 的 factory 也会拒）。
      throw ArgumentError.value(
        stationIndex,
        'stationIndex',
        '站点序号是 0 基，不得为负（请求参数 STATIONORDER 才用 1 基）',
      );
    }
    return _repository.estimatesFor(directionKey: directionKey, stationIndex: stationIndex);
  }
}
