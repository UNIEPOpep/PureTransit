// 站点到站预测集合。
//
// 纯 Dart 值对象，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
// 契约出处：`docs/ETA.md` §5.1。

import 'arrival_estimate.dart';

/// 上游对该站的可用性判定。
///
/// 三态必须分开，否则 UI 会骗人（`docs/ETA.md` §5.3）：
/// - [available]：有在途车辆且给出预测 → 显示分钟数。
/// - [notDeparted]：全线未发车 → 显示「首班未发车」，**不是**「暂无数据」。
/// - [noPrediction]：线路在运营但该站当前无预测 → 显示「暂无预测」。
///
/// **红线（R2）**：不得把 [notDeparted] 显示成「暂无实时数据」或「暂无预测」。
/// 上游此时 `hasReal` 仍为 `1`，把它说成「没数据」是撒谎。
enum EtaAvailability {
  /// 有在途车辆且给出预测。
  available,

  /// 全线未发车（上游 `busToStationCount == -1` / `tips == "等待发车"`）。
  notDeparted,

  /// 线路在运营，但该站当前无预测。
  noPrediction,
}

/// 一个站点的一次到站预测集合。
///
/// 不变式（`docs/ETA.md` §5.1）：[estimates] 按 `p50` 升序。
/// 另有两条派生自 §5.3 的约束，都在构造器里强制而不是留给调用方：
/// ①[estimates] 里不得混进不可用估计（占位的 `Duration.zero` 会被误读成「马上到」）；
/// ②[EtaAvailability.available] 必须带至少一条估计，否则是映射层自相矛盾。
///
/// 「同一 `busNumber` 不得出现两次」这条 §5.1 不变式由 `data/` 层在装配列表时保证：
/// [ArrivalEstimate] 自 `docs/UI-DESIGN.md` D1 起带 `busNumber`（可能为 `null`，
/// 表示上游没给），但 `StopEta` 仍不按车号判重 —— 去掉哪一条都是随意选择，
/// 而判重的前提「车号唯一标识一辆车」在 `null` 存在时不成立。
final class StopEta {
  /// 构造集合。
  ///
  /// 会按 `p50` 升序重排一份副本，调用方的列表不被修改。
  factory StopEta({
    required int stationIndex,
    required List<ArrivalEstimate> estimates,
    required EtaAvailability availability,
  }) {
    if (stationIndex < 0) {
      throw ArgumentError.value(stationIndex, 'stationIndex', '站点序号是 0 基，不得为负');
    }
    final List<ArrivalEstimate> sorted = List<ArrivalEstimate>.of(estimates)
      ..sort((ArrivalEstimate a, ArrivalEstimate b) => a.p50.compareTo(b.p50));
    for (final ArrivalEstimate estimate in sorted) {
      if (!estimate.isAvailable) {
        throw ArgumentError(
          '不可用的估计不得进入 StopEta.estimates；'
          '「未发车」与「无预测」用 availability 表达（docs/ETA.md §5.3）',
        );
      }
    }
    if (availability == EtaAvailability.available && sorted.isEmpty) {
      throw ArgumentError(
        'availability 为 available 时 estimates 不得为空；'
        '该站当前没有预测应记为 noPrediction（docs/ETA.md §5.3）',
      );
    }
    return StopEta._(
      stationIndex: stationIndex,
      estimates: List<ArrivalEstimate>.unmodifiable(sorted),
      availability: availability,
    );
  }

  const StopEta._({
    required this.stationIndex,
    required this.estimates,
    required this.availability,
  });

  /// 该站在线路中的序号（0 基），与上游 `stationIndex` 一致。
  ///
  /// 用序号而不是站名/站 id：环线站名会重复（1 路「火车站」出现在 idx 0 与 19），
  /// 上游也只认 `STATIONORDER`（`docs/ETA.md` §5.1）。
  final int stationIndex;

  /// 接下来若干班车，按 `p50` 升序。空表示该站当前无可用预测。
  ///
  /// **红线**：消费方不得只取 `estimates[0]` 然后丢弃其余 —— 用户真正需要的是
  /// 「下一班赶不上，再等多久」（`docs/ETA.md` §5.1）。
  final List<ArrivalEstimate> estimates;

  /// 上游对该站的可用性判定，见 [EtaAvailability]。
  final EtaAvailability availability;

  /// 是否有可直接展示的预测。
  bool get hasPrediction => availability == EtaAvailability.available && estimates.isNotEmpty;

  /// 空态文案；有预测时返回空串，交由 `presentationOf` 逐个渲染分钟数。
  ///
  /// 两态各自对应一句，**不得互相借用**（`docs/ETA.md` §5.3）。
  String get emptyLabel => switch (availability) {
    EtaAvailability.available => '',
    EtaAvailability.notDeparted => '首班未发车',
    EtaAvailability.noPrediction => '暂无预测',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StopEta &&
          other.stationIndex == stationIndex &&
          other.availability == availability &&
          _sameEstimates(other.estimates, estimates));

  @override
  int get hashCode => Object.hash(stationIndex, availability, Object.hashAll(estimates));

  @override
  String toString() =>
      'StopEta(stationIndex: $stationIndex, availability: ${availability.name}, '
      'estimates: ${estimates.length})';

  static bool _sameEstimates(List<ArrivalEstimate> a, List<ArrivalEstimate> b) {
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}
