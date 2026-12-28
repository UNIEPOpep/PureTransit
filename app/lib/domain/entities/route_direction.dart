/// 线路方向的建模。字段语义见 `docs/DATA-CONTRACT.md` §5.2。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import 'direction.dart';
import 'route.dart';
import 'stop.dart';

/// 一条线路的一个方向，含该方向的有序站点序列。
///
/// **唯一键是 `(route.name, direction)`，不是 `route.id`**（`docs/DATA-CONTRACT.md`
/// §5.2）。理由：`routeId` 可能缺失（§5.1），此时 [Route.id] 是线路名兜底值；
/// 而上下行是两个独立实体，只用线路 id 会把它们合并成一个。
///
/// 为什么把 [stops] 放在这里而不是 `Route` 上：一条线路的上下行站序不同、
/// 站数不同（实测 1 路上行与下行差 2 站），合在 `Route` 里必然要写
/// 「哪一半是哪一方向」的额外判断，那是把状态藏进标志位。
final class RouteDirection {
  RouteDirection({
    required this.route,
    required this.direction,
    required List<Stop> stops,
    this.firstTime,
    this.lastTime,
    this.segmentCount = 0,
    this.fareYuan,
    this.fareRaw = '',
  }) : stops = List<Stop>.unmodifiable(stops);

  /// 所属线路。
  final Route route;

  /// 方向。**不代表地理朝向**（`docs/GLOSSARY.md:125`）。
  final Direction direction;

  /// 该方向的站点序列，**按上游给出的顺序**（即站序）。
  ///
  /// 顺序即语义：共线段判定依赖它（`docs/MAP.md` §4.4 的「连续相同的站点
  /// 序列」）。因此这里不做任何排序——上游给的顺序就是线路走向。
  final List<Stop> stops;

  /// 该方向的首班运营时间，`HH:MM`。没有就是 `null`。
  ///
  /// **为什么在 [RouteDirection] 上而不是 [Route] 上**：首末班是「这条线路
  /// 这个方向」的属性。实测 308 条双方向线路里 175 条两方向不同（B272 上行
  /// 07:40-20:00、下行 08:00-19:00）。挂在线路级就只能存一个值，另一方向
  /// 必然显示错的班次，用户照着走到不了车（R2）。
  final String? firstTime;

  /// 该方向的末班运营时间，`HH:MM`。语义同 [firstTime]。
  final String? lastTime;

  /// 运营段数。`0` = 这一行没带分段信息（旧包或没有首末班），
  /// `1` = 全天一段，`2` = 早晚两段（实测 12 条方向）。
  ///
  /// `0` 与 `1` 必须分开：[firstTime] / [lastTime] 都有值时，`0` 说明
  /// 「只有首末班、不知道是否分段」，界面不得据此断言「全天运营」。
  final int segmentCount;

  /// 该方向票价（元）。`null` = 不知道。
  ///
  /// 数据来自 CMD=103 的 `commonts` 第 0 段（`docs/PROTOCOL.md` §3.5），
  /// 上游没有独立字段，只有一句自然语言，金额由打包侧认出。
  ///
  /// **`null` 是「认不出」的唯一表达**（R2）：填 0 会被读成「查到了且免费」，
  /// 填 2 会被读成「全城统一两块」。界面必须显示「票价未知」或原话
  /// [fareRaw]，不得显示一个编出来的数字。
  final double? fareYuan;

  /// 票价原话（上游段 0 去掉 ☆ 的原文）。
  ///
  /// 为什么留着它：[fareYuan] 为 `null` 时，原话比「未知」信息量大 ——
  /// 「☆本线路票价待定」与「☆免费乘车」对用户是两件事。空串 = 上游没给
  /// 这段说明（与「给了但认不出」不同）。
  final String fareRaw;

  /// 是否知道这个方向的票价金额。
  bool get hasFare => fareYuan != null;

  /// 是否知道这个方向的运营首末班。
  bool get hasFirstLast => firstTime != null && lastTime != null;

  /// 唯一键，形如 `3路/upper`。用于去重，不用于展示。
  String get key => '${route.name}/${direction.name}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteDirection &&
          other.route == route &&
          other.direction == direction &&
          other.firstTime == firstTime &&
          other.fareYuan == fareYuan &&
          other.fareRaw == fareRaw &&
          other.lastTime == lastTime &&
          other.segmentCount == segmentCount &&
          other.stops.length == stops.length &&
          _sameStops(other.stops));

  bool _sameStops(List<Stop> other) {
    for (var i = 0; i < stops.length; i++) {
      if (stops[i] != other[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    route,
    direction,
    firstTime,
    lastTime,
    segmentCount,
    fareYuan,
    fareRaw,
    Object.hashAll(stops),
  );

  @override
  String toString() => 'RouteDirection($key, ${stops.length} stops)';
}
