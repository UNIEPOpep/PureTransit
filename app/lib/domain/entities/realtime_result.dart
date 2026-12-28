/// 实时查询的三种互斥结果。见 `docs/DATA-CONTRACT.md` §2.4.1。
///
/// 上游同一个接口会返回三种**语义完全不同**的东西，源码里的
/// `classify_realtime()` 已经把它们分开了：
///
/// ```python
/// def classify_realtime(obj):
///     if "list" in obj:                       return "success"
///     if str(obj.get("hasReal")) == "0":       return "unavailable"
///     return "ApiError"
/// ```
///
/// `docs/DATA-CONTRACT.md:93` 明确写着「**这是三种不同状态，不可合并**」。
/// 因此这里用 `sealed class` 建模，而不是 `List<Vehicle>?` 加一个 `bool`：
/// 后者允许出现「没有列表，但也不是不可用」这种表达不出来的第四种状态，
/// 调用方就被迫猜（AGENTS.md R2）。
///
/// 为什么 sealed：`docs/ai/CONVENTIONS.md` §2.5 要求互斥状态这样做 ——
/// 让 `switch` 在漏掉分支时编译不过，而不是运行到 `default` 才发现。
library;

import '../../core/error/failure.dart';
import 'road_traffic.dart';
import 'vehicle.dart';

/// 实时查询结果。三个子类型互斥且穷尽。
sealed class RealtimeResult {
  const RealtimeResult();
}

/// 成功拿到车辆列表。
///
/// **空列表仍是成功**：`classify_realtime` 只看 `list` 这个键在不在，
/// 不看它有几个元素。上游确实会给 `"list": []`（例如首班车发出前），
/// 那是「查到了，现在没车」，与 [RealtimeUnavailable]（上游说没有实时
/// 数据）不是一回事。
///
/// UI 对空列表应显示「未获取到车辆」（`PARSE_EMPTY_LIST` 的文案），
/// 对 [RealtimeUnavailable] 显示「该线路暂无实时数据」。
final class RealtimeSuccess extends RealtimeResult {
  RealtimeSuccess(List<Vehicle> vehicles, {this.traffic})
    : vehicles = List<Vehicle>.unmodifiable(vehicles);

  /// 车辆快照，按上游数组顺序（上游未承诺排序，见 §2.4.2）。
  final List<Vehicle> vehicles;

  /// 逐路段实时路况（`docs/DATA-CONTRACT.md` §2.4.6）。
  ///
  /// **`null` 表示路况未知**，UI 必须画中性灰，不得画成畅通（R2）。
  /// 拿到的是上游原样长度，**没有**对齐到站数 —— 网络层不知道站表，
  /// 对齐由 `buildRailModel` 用 `alignedTo(stops.length)` 完成。
  final RoadTrafficSegments? traffic;

  @override
  String toString() =>
      'RealtimeSuccess(${vehicles.length} vehicles, '
      'traffic: ${traffic?.segmentCount ?? 0} segs)';
}

/// 上游明确表示「这条线路现在没有实时数据」——`hasReal == "0"`。
///
/// **这不是错误。** `docs/DATA-CONTRACT.md:97` 要求 UI 显示
/// 「该线路暂无实时数据」，而不是报错条；`docs/ERRORS.md` §3.2 也把
/// `UPSTREAM_NO_DATA` 定为 `info` 级、可重试。
///
/// 所以这个类型**不携带 [Failure]**：一旦携带，调用方迟早会把它当错误
/// 弹窗展示（那正是文档禁止的合并）。
final class RealtimeUnavailable extends RealtimeResult {
  const RealtimeUnavailable();

  @override
  String toString() => 'RealtimeUnavailable()';
}

/// 真失败：网络、解析、上游业务错误码。
final class RealtimeError extends RealtimeResult {
  const RealtimeError(this.failure);

  /// 已脱敏的失败详情（构造 [Failure] 时强制过 `redact()`）。
  final Failure failure;

  @override
  String toString() => 'RealtimeError(${failure.code})';
}
