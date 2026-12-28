/// 线路索引/搜索结果里的一行。字段语义见 `docs/DATA-CONTRACT.md` §2.6。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import 'direction.dart';
import 'route.dart';

/// 「一条线路 + 上游实际返回过的方向」。
///
/// 为什么需要它，而不是直接返回 [Route] 或 [RouteDirection]：
///
/// - [Route] 按设计**不含方向**（`route.dart:6-10`），只有它会把
///   `upperOrDown` 静默丢掉 —— 而 `(lineName, upperOrDown)` 才是线路方向的
///   唯一键（`docs/DATA-CONTRACT.md` §2.6）。丢掉它，后面想拉某一路的站序
///   就只能凭猜。
/// - [RouteDirection] 需要 `stops`（站序），而搜索阶段根本没有站序；
///   为了凑一个空列表而造 `RouteDirection` 等于谎报「这条线没有站」。
///
/// [directions] 因此可能为空：上游给了线路却没给可识别的 `upperOrDown`
/// （不是 `"1"`/`"2"`）时留空，不用默认值补齐（AGENTS.md R2）。
final class LineEntry {
  const LineEntry({
    required this.route,
    this.directions = const <Direction>[],
    this.terminusNames = const <Direction, String>{},
  });

  /// 线路静态信息。`route.name` 带「路」，`route.displayName` 已去「路」。
  final Route route;

  /// 上游这条线路出现过的方向，去重后按 [Direction.upper] 在前排序。
  ///
  /// 空表示「上游没给可识别的方向」，**不表示「这条线没有方向」**。
  final List<Direction> directions;

  /// 每个方向的终点站名（上游 `buslines[].to`，见 `DATA-CONTRACT.md` §2.6.3）。
  ///
  /// 按方向分开存，因为**终点站属于方向，不属于线路**：同一条线的上下行终点
  /// 通常相反。缺失的方向不在这个 map 里 —— 不用空串占位，也不用另一方向的
  /// 终点顶替（AGENTS.md R2）。
  final Map<Direction, String> terminusNames;

  /// 某方向的终点站名；上游没给时 `null`。
  String? terminusOf(Direction direction) => terminusNames[direction];

  /// 线路原名，带「路」后缀，如 `3路`。请求参数用这个值。
  String get name => route.name;

  /// 显示名，去了「路」，如 `3`。只用于展示。
  String get displayName => route.displayName;

  /// 至少知道了一个方向，可以据此拉站序。
  bool get hasDirection => directions.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LineEntry &&
          other.route == route &&
          other.directions.length == directions.length &&
          _sameOrder(other.directions, directions) &&
          _sameTermini(other.terminusNames, terminusNames));

  @override
  int get hashCode => Object.hash(
    route,
    Object.hashAll(directions),
    Object.hashAllUnordered(
      terminusNames.entries.map((MapEntry<Direction, String> e) => Object.hash(e.key, e.value)),
    ),
  );

  @override
  String toString() =>
      'LineEntry(${route.name}, ${directions.map((d) => d.name).join("/")}'
      '${terminusNames.isEmpty ? '' : ', 终点: $terminusNames'})';

  static bool _sameTermini(Map<Direction, String> a, Map<Direction, String> b) {
    if (a.length != b.length) return false;
    for (final MapEntry<Direction, String> entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static bool _sameOrder(List<Direction> a, List<Direction> b) {
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}
