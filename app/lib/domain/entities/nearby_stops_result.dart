/// 周边站点查询的结果。见 `docs/DATA-CONTRACT.md` §2.9、`docs/PROTOCOL.md` §5。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../../core/error/failure.dart';
import 'nearby_stop.dart';

/// 周边站点查询结果。三个子类型互斥且穷尽。
sealed class NearbyStopsResult {
  const NearbyStopsResult();
}

/// 成功。**空列表也是成功**：500 m 内确实没有站。
///
/// 它与「查询失败」是两件事：前者是「这个位置周围没有公交站」，
/// 后者是「我们没能问出来」。合并会让人以为市中心没有公交站（R2）。
final class NearbyStopsSuccess extends NearbyStopsResult {
  const NearbyStopsSuccess(this.stops);

  /// 已按距离升序（上游 `dis` 不保证有序）。
  final List<NearbyStop> stops;

  @override
  String toString() => 'NearbyStopsSuccess(${stops.length} stops)';
}

/// 真失败：网络、解析、上游业务错误码。
final class NearbyStopsError extends NearbyStopsResult {
  const NearbyStopsError(this.failure);

  final Failure failure;

  @override
  String toString() => 'NearbyStopsError(${failure.code})';
}
