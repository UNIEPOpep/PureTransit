/// `CMD=104` 响应里 `routeOnStationRTimeInfoList[]` 的三种结局。
///
/// 与 [RealtimeResult]（`realtime_result.dart`）同构，理由也一样：
/// 「拿到了数据」「上游说没车」「出错了」是三种不同的状态，压成
/// `List` 或 `null` 必然有一路被当成另一路（`docs/DATA-CONTRACT.md:93`）。
library;

import '../../../core/error/failure.dart';
import 'station_arrival.dart';

/// 到站列表的读取结果。
sealed class StationArrivalsResult {
  const StationArrivalsResult();
}

/// 上游正常回答，且带回了一个（可能为空的）到站数组。
///
/// **空数组是合法结果**：可能是这一站今天已经没有班次，也可能上游收到了
/// `STATIONORDER` 但该站当前没有车。两者都记「无预测」
/// （`docs/ETA.md` §5.3），而不是错误。
final class StationArrivalsSuccess extends StationArrivalsResult {
  StationArrivalsSuccess(List<StationArrival> arrivals)
    : arrivals = List<StationArrival>.unmodifiable(arrivals);

  final List<StationArrival> arrivals;
}

/// 上游明确说「没有实时数据」（`hasReal == "0"`）。
///
/// 与成功但空数组分开：`hasReal == "0"` 是全线没有车在跑（收班 / 未发车），
/// 而空数组是「这条线有车，只是这一站现在没有」。当前两者的 UI 结论相同
/// （无预测），但把它们合并会让将来想区分时无从下手。
final class StationArrivalsUnavailable extends StationArrivalsResult {
  const StationArrivalsUnavailable();
}

/// 读取失败（网络、状态码、契约变化、解析失败）。
final class StationArrivalsFailure extends StationArrivalsResult {
  const StationArrivalsFailure(this.failure);

  final Failure failure;
}
