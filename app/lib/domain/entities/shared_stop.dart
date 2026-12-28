/// 共站（多条线路共用的站点）的建模。规则见 `docs/MAP.md` §4.4。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import 'stop.dart';

/// 「某条线路方向的某个站点」——共站里的一次出现。
///
/// 存在的理由：一个共站会被 N 条线路各给一份 [Stop]，它们的 `id` 不同、
/// 坐标可能差几十米（同名不同址在贵阳存在）。把 N 份压成一份就会丢掉
/// 「这份是谁给的」，于是共站标记点该画在哪、点开该显示哪些线路就无从回答。
final class StopOccurrence {
  const StopOccurrence({required this.routeKey, required this.stop});

  /// 所属线路方向的唯一键，形如 `3路/upper`（`RouteDirection.key`）。
  final String routeKey;

  /// 该线路方向在这个站点上的原始记录，**坐标是上游原值**。
  final Stop stop;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StopOccurrence && other.routeKey == routeKey && other.stop == stop);

  @override
  int get hashCode => Object.hash(routeKey, stop);

  @override
  String toString() => 'StopOccurrence($routeKey, ${stop.name})';
}

/// 出现在至少两条选中线路中的站点。
///
/// 判定是**两条都满足**：规范化站名相同，且两点距离 ≤ 50 m
/// （`docs/MAP.md` §4.4）。只满足一条的不算——同名相距 500 m 的两个「头桥」
/// 是两个站。
final class SharedStop {
  SharedStop({required this.normalizedName, required List<StopOccurrence> occurrences})
    : occurrences = List<StopOccurrence>.unmodifiable(occurrences);

  /// 规范化后的站名（去括号内容、去圈号、trim），用于比较与分组。
  ///
  /// **不要拿它展示**：`头桥②` 与 `头桥` 规范化后都成了 `头桥`，展示规范化名
  /// 会让用户以为坐错站。展示用 [occurrences] 里各条的 `stop.name`。
  final String normalizedName;

  /// 各线路方向在这个站点上的原始记录，**按输入顺序**。
  final List<StopOccurrence> occurrences;

  /// 涉及的线路方向键集合，去重后按首次出现顺序。
  ///
  /// 去重是必需的：环线在同方向里可能两次经过同一个站（同名同址），那会出现
  /// 两条 [StopOccurrence] 指向同一个 `routeKey`。把它算成两条线路会让
  /// 「一条环线自己和自己共站」变成真，那是错的。
  List<String> get routeKeys {
    final seen = <String>{};
    return [
      for (final occurrence in occurrences)
        if (seen.add(occurrence.routeKey)) occurrence.routeKey,
    ];
  }

  /// 涉及几条线路方向（**去重后**的条数，不是 occurrence 数）。
  int get routeCount => routeKeys.length;

  /// 画标记点时用的坐标：**取第一条上游原值，不做平均**。
  ///
  /// 为什么不取各条的中点：那是一个上游从未给过的坐标，等于凭空造一个事实
  /// （AGENTS.md R2）。取第一条则至少是真实存在的一份记录；两站相差在 50 m
  /// 容差内，视觉上无所谓，但来源可追溯。
  Stop get anchor => occurrences.first.stop;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SharedStop &&
          other.normalizedName == normalizedName &&
          other.occurrences.length == occurrences.length &&
          _sameOccurrences(other.occurrences));

  bool _sameOccurrences(List<StopOccurrence> other) {
    for (var i = 0; i < occurrences.length; i++) {
      if (occurrences[i] != other[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(normalizedName, Object.hashAll(occurrences));

  @override
  String toString() =>
      'SharedStop($normalizedName, ${occurrences.length} routes: ${routeKeys.join(",")})';
}
