/// 把上游 `routeOnStationRTimeInfoList[]` 的原始数值，装配成
/// [StopEta]（`domain/entities/stop_eta.dart`）。
///
/// 这一段是从 `data/` 提到 `domain/policies/` 的，因为它纯是规则：
/// 「哪几个 `busToStationCount` 组合算未发车、算有预测、算无预测」——
/// 这些判断写错了 UI 就会骗人，而它们又完全可以脱离 IO 测。
/// `data/` 只负责取数，把数组交到这里。
///
/// 三态映射按 `docs/ETA.md` §5.3（`:243-263`）逐条落实，红线两条：
/// 1. 不得把「首班未发车」（上游 `hasReal` 仍为 1）说成「暂无实时数据」；
/// 2. `busToStationCount == -1` 时不得把时间填 0 当「马上到」。
library;

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../entities/arrival_estimate.dart';
import '../entities/station_arrival.dart';
import '../entities/stop_eta.dart';

/// 上游 `busToStationCount == -1` 时给出的 `busToStationTips` 文案。
///
/// 只在**辅助判断**时用，不作为数值来源（数值一律取
/// `busToStationCount` / `busToStationTime`）。之所以还留着它：
/// 「等待发车」与「已过末班时刻」的 `count` 都是 `-1`
/// （`realtime_vehicles_moving.json` 实测），但语义不同 ——
/// 前者是「还没发车」，后者是「今天的班次跑完了」，UI 该给不同的话。
const String _waitingToDepartTips = '等待发车';

/// `busToStationCount` 的「等待发车」哨兵值。
const int waitingToDepartCount = -1;

/// 装配一站的多车到站预测。
///
/// 参数 [arrivals] 必须是**同一站**的全部元素（上游同一站会返回多条，
/// 每辆车一条，`docs/DATA-CONTRACT.md:194`），解析层不得按
/// `stationIndex` 去重。
///
/// [stationIndex] 是调用方请求的那个站（0 基）。请求 `STATIONORDER = N`
/// 时上游返回的 `stationIndex` 恒为 `N - 1`；若返回的站序与请求不符，
/// 说明上游把参数理解错了，这里按「不属于该方向」返回 `null`，
/// 不猜、不纠正（R2）。
///
/// [computedAt] 是「这份预测是何时算出来的」，由调用方给时钟
/// （`core/time/clock.dart`）。**不在这里调 `DateTime.now()`**：那样
/// 同一个输入两次调用会得到不同的对象，测试无法断言，也不符合
/// 「时间只从一个来源取」的约定（`docs/ai/CONVENTIONS.md` §2.4）。
StopEta? assembleStopEta({
  required int stationIndex,
  required List<StationArrival> arrivals,
  required DateTime computedAt,
}) {
  if (stationIndex < 0) {
    throw Failure.of(ErrorCodes.parseTypeMismatch, hint: '站点序号是 0 基，收到 $stationIndex');
  }

  // 上游可能返回别的站（参数被理解错）。整批不一致就整体放弃，
  // 不挑「最像的那条」—— 那等于替上游猜。
  for (final StationArrival arrival in arrivals) {
    if (arrival.stationIndex != stationIndex) {
      return null;
    }
  }

  // 空数组：上游给了 `STATIONORDER` 却没有任何元素。这有两种真实原因
  // （`docs/ETA.md` §5.3）：车都还没发车（全线 count=-1 时数组不会为空，
  // 会有若干 count=-1 的元素），或者这一站今天已经没有班次。
  // 空数组本身不含任何车的信息，只能记「无预测」。
  if (arrivals.isEmpty) {
    return StopEta(
      stationIndex: stationIndex,
      estimates: const <ArrivalEstimate>[],
      availability: EtaAvailability.noPrediction,
    );
  }

  // 全部都是「等待发车」→ 首班未发车。只要有一条不是 -1，就说明
  // 至少有一辆车已经在路上，那这站就是「有预测」而不是「未发车」。
  final bool allWaiting = arrivals.every(
    (StationArrival a) => a.busToStationCount == waitingToDepartCount,
  );
  if (allWaiting) {
    // 用 tips 再确认一次：`-1` 也可能是「已过末班时刻」。
    // 上游没给 tips 时按「未发车」处理 —— 这是更保守的一侧：
    // 它让 UI 说「首班未发车」，而不是假装有预测。
    final String? firstTips = arrivals.first.busToStationTips;
    if (firstTips == null || firstTips == _waitingToDepartTips) {
      return StopEta(
        stationIndex: stationIndex,
        estimates: const <ArrivalEstimate>[],
        availability: EtaAvailability.notDeparted,
      );
    }
    // tips 明说「已过末班时刻」等 —— 今天的班次跑完了，是「无预测」。
    return StopEta(
      stationIndex: stationIndex,
      estimates: const <ArrivalEstimate>[],
      availability: EtaAvailability.noPrediction,
    );
  }

  // 剩下的是「至少有一辆车在路上」。逐条转成 `ArrivalEstimate`，
  // 跳过 `count == -1` 的单条（那一辆还没发车，不能编一个分钟数给它）。
  //
  // 注意：[ArrivalEstimate] 现在带 `busNumber`（`docs/UI-DESIGN.md` D1），
  // 但「同一 busNumber 不得重复」仍由解析层保证；这里不做二次去重，
  // 因为去掉哪一条都是随意选择。
  final List<ArrivalEstimate> estimates = <ArrivalEstimate>[];
  for (final StationArrival arrival in arrivals) {
    if (arrival.busToStationCount == waitingToDepartCount) {
      continue;
    }
    estimates.add(
      ArrivalEstimate(
        p10: _minutes(arrival.busToStationMinutes),
        p50: _minutes(arrival.busToStationMinutes),
        p90: _minutes(arrival.busToStationMinutes),
        // MVP 只做上游点估计（ADR-0006）：p10 == p50 == p90，
        // 置信度一律 low，UI 必须按 `docs/ETA.md:147` 显示「约 N 分钟」
        // 且不加小数位。
        confidence: Confidence.low,
        basis: EtaBasis.upstreamPoint,
        computedAt: computedAt,
        upstreamRaw: arrival.busToStationMinutes,
        // `busToStationCount` 原样透传：`0` 是「已到站」的真实事实，
        // `-1`（等待发车）已在上面被跳过，其余负数由构造器归一成 null
        //（`docs/ETA.md` §2.3）。
        stopsAway: arrival.busToStationCount,
        // 距离原样透传，`0`/负数由 `ArrivalEstimate` 构造器归一成 null
        //（`docs/ETA.md` §2.4：等待发车的 0 与已到站的 0 都不是「0 米」）。
        metersAway: arrival.busToStationMeters,
        busNumber: arrival.busNumber,
      ),
    );
  }

  if (estimates.isEmpty) {
    // 有元素但全被跳过 —— 说明数组里只有「等待发车」，
    // 与上面的 allWaiting 分支重复，理论上到不了这里。
    // 真到了说明规则与数据不一致，宁可报「无预测」也不编数字。
    return StopEta(
      stationIndex: stationIndex,
      estimates: const <ArrivalEstimate>[],
      availability: EtaAvailability.noPrediction,
    );
  }

  return StopEta(
    stationIndex: stationIndex,
    estimates: estimates,
    availability: EtaAvailability.available,
  );
}

/// 上游分钟数 → `Duration`。
///
/// 负值钳到 0：上游偶尔给 `-1.0`（与 `count == -1` 配套），但那种条目
/// 已在上面被跳过，走到这里的负数只可能是脏数据。`Duration` 本身能装
/// 负数，但 ETA 为负会让 UI 显示「约 -1 分钟」，钳到 0 更接近事实。
/// 四舍五入到整秒：上游的 `4.0` / `4.5` 都是分钟，转毫秒会引入
/// 无法解释的精度，`round()` 到秒足够。
Duration _minutes(double value) {
  if (value <= 0) {
    return Duration.zero;
  }
  return Duration(seconds: (value * Duration.secondsPerMinute).round());
}
