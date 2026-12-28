// ETA 文案装配。`docs/UI-DESIGN.md` §6.4 的纯函数层，要求 100% 单测。
//
// **不重复实现取整与区间规则**：那些规则（29/30/59 秒、「小于 1 分钟」、
// `low` 不出小数、区间用 en dash）的唯一来源是 domain 的
// `presentationOf()`（`docs/ETA.md` §3.2）。这里只做三件 domain 不该管的事：
// 1. 把 `stopsAway` / `busNumber` 翻成人话（D1 字段，`docs/UI-DESIGN.md` §3.2）；
// 2. 配色档位（go / neutral / muted）；
// 3. 拼读屏整句（「下一班，车辆贵A1234，距本站 3 站，预计 6 分钟，范围 4 到 8 分钟」）。
//
// 纯 Dart：不 import `flutter/*`。颜色用 [EtaTone] 枚举表达，映射到
// `AppColors` 的活由 Widget 层做 —— 纯函数层不该认识 `Color`。

import '../../../domain/entities/arrival_estimate.dart';
import '../../../domain/policies/service_window.dart';

/// 数字的配色档位（`docs/UI-DESIGN.md` §3.2「色调」）。
enum EtaTone {
  /// go 绿：置信度不是 `low`，且「快到」——`stopsAway <= 1` 或 `p50 <= 3 分钟`。
  imminent,

  /// 中性：普通预测值。
  neutral,

  /// 灰：这不是预测值，或数据陈旧。
  muted,
}

/// 单班车的显示模型。
final class EtaUnitDisplay {
  const EtaUnitDisplay({
    required this.headline,
    required this.note,
    required this.tone,
    required this.stopsText,
    required this.busNumber,
    required this.semanticLabel,
    this.rangeText,
    this.distanceText,
  });

  /// 主文案，如 `6 分钟` / `约 6 分钟` / `小于 1 分钟` / `暂无预测`。
  final String headline;

  /// 区间文案，如 `4–8`。无区间时为 `null`（不是空串：空串会被渲染成空白行）。
  final String? rangeText;

  /// 附加说明，如「估算，样本不足」。无说明时为 `null`。
  final String? note;

  /// 配色档位。
  final EtaTone tone;

  /// 站数文案：`3 站` / `已到站` / `null`（不渲染）。
  final String? stopsText;

  /// 距离文案：`590 米` / `2.1 公里` / `null`（不渲染）。
  ///
  /// 与 [stopsText] 并列画在同一行（`docs/UI-DESIGN.md` §4.2「站数与距离」）：
  /// 两个数字回答同一个问题「车还有多远」。`null` 表示上游没给距离
  /// （`docs/ETA.md` §2.4），此时只写站数，绝不反推。
  final String? distanceText;

  /// 车号，空则 `null`（不渲染）。
  final String? busNumber;

  /// 读屏整句。缺失字段整段省略。
  final String semanticLabel;

  @override
  String toString() =>
      'EtaUnitDisplay($headline${rangeText == null ? '' : '（$rangeText）'}, '
      '${tone.name}, stops: $stopsText, distance: $distanceText, bus: $busNumber)';
}

/// 把一个 [ArrivalEstimate] 翻成显示模型。
///
/// [stale] 为真表示这是保留的旧值（本次刷新失败或超过新鲜度阈值）：
/// 数字不变灰以外，仍保留真实分钟数 —— 把旧值换成「暂无预测」等于
/// 让用户以为车没了（`docs/ERRORS.md` §5）。
///
/// [service] 是这条线路此刻是否还在运营时段（`domain/policies/service_window.dart`）。
/// 只有 `unavailable` 档的说明文字会用到它 —— 收车后不得再写「车辆在途」。
EtaUnitDisplay formatEtaUnit(
  ArrivalEstimate estimate, {
  bool stale = false,
  ServiceWindow service = ServiceWindow.unknown,
}) {
  final EtaPresentation p = presentationOf(estimate, service: service);
  final int? p50Minutes = estimate.confidence == Confidence.unavailable
      ? null
      : (estimate.p50.inSeconds / Duration.secondsPerMinute).round();

  final String? range = _rangeText(estimate);
  final String? stops = _stopsText(estimate.stopsAway);

  return EtaUnitDisplay(
    headline: p.headline,
    // `presentationOf` 的 medium 档已经把区间写进 headline 了（`6 分钟（4–8）`），
    // 所以这里只在有区间且 headline 里没带时才单独给，避免同一句出现两次。
    rangeText: p.headline.contains('\u2013') ? null : range,
    note: p.hasNote ? p.note : null,
    tone: _toneOf(estimate, p50Minutes: p50Minutes, stale: stale),
    stopsText: stops,
    distanceText: _distanceText(estimate.metersAway),
    busNumber: estimate.busNumber,
    semanticLabel: _semanticLabel(
      estimate,
      presentation: p,
      range: range,
      stops: stops,
      distance: _distanceText(estimate.metersAway),
    ),
  );
}

/// 区间文案 `4–8`。
///
/// 三条规则都来自 `docs/UI-DESIGN.md` §3.2：下界 `max(1, floor(p10))`
/// （因为「0 分钟」不合法）、上界 `ceil(p90)`、上下限相等时不写区间。
/// `high` / `low` / `unavailable` 一律无区间 —— `low` 是粗粒度，给区间会
/// 反过来说自己精确。
String? _rangeText(ArrivalEstimate estimate) {
  if (estimate.confidence != Confidence.medium) return null;
  final int low = _floorMinutes(estimate.p10);
  final int high = _ceilMinutes(estimate.p90);
  if (low == high) return null;
  return '${low < 1 ? 1 : low}\u2013$high';
}

/// 站数文案。见 `docs/UI-DESIGN.md` §3.2「单班的站数与车号（D1）」。
///
/// `stopsAway == 1` **不写**「即将到站」：文档的原文是「只有在上游站名匹配
/// 且契约允许时才可写」，而 `ArrivalEstimate` 没有 `busToStationName`
/// （`docs/ETA.md` §2.3），此刻无法证明匹配 —— 写「即将到站」就是把未知
/// 包装成已知（R2）。所以退一步写「1 站」。
String? _stopsText(int? stopsAway) {
  if (stopsAway == null) return null; // 不渲染这一行，也不写「-- 站」
  if (stopsAway == 0) return '已到站'; // 文档钉死的措辞，不得改写
  if (stopsAway < 0) return null; // 脏数据：当作不知道
  return '$stopsAway 站';
}

/// 距离文案。规则钉死在 `docs/ETA.md` §2.4，**各页不得自造**：
///
/// - `< 1000` 米 → 整数 + 「米」（`590 米`）
/// - `>= 1000` 米 → 一位小数 + 「公里」（`2.1 公里`），恰好整公里写整数（`3 公里`）
/// - `null` → 整段省略，不写「— 米」
///
/// `ArrivalEstimate` 已经把 `0` 与负数归成 `null`，所以这里见不到 `0 米`。
String? _distanceText(int? meters) {
  if (meters == null || meters <= 0) return null;
  if (meters < 1000) return '$meters 米';
  final double km = meters / 1000;
  // 一位小数；`3.0` 去掉小数位写成 `3 公里`，避免「3.0 公里」这种机器的读法。
  final String fixed = km.toStringAsFixed(1);
  return fixed.endsWith('.0') ? '${fixed.substring(0, fixed.length - 2)} 公里' : '$fixed 公里';
}

EtaTone _toneOf(ArrivalEstimate estimate, {required int? p50Minutes, required bool stale}) {
  if (stale) return EtaTone.muted;
  if (estimate.confidence == Confidence.unavailable) return EtaTone.muted;
  // `low` 一律中性色：用绿色暗示「确定」是骗人的（`docs/UI-DESIGN.md` §3.2）。
  if (estimate.confidence == Confidence.low) return EtaTone.neutral;
  final bool closeEnough =
      (estimate.stopsAway != null && estimate.stopsAway! <= 1) ||
      (p50Minutes != null && p50Minutes <= 3);
  return closeEnough ? EtaTone.imminent : EtaTone.neutral;
}

/// 读屏整句。示例见 `docs/UI-DESIGN.md` §3.2「附加信息与读屏」：
/// 「下一班，车辆贵A1234，距本站 3 站，预计 6 分钟，范围 4 到 8 分钟」。
///
/// 区间要**说成一句话**而不是念括号：读屏念「6 分钟（4–8）」会变成
/// 「六分钟 左括号 四 破折号 八 右括号」。所以 headline 里的括号部分被
/// 剥掉，区间另外拼成「范围 4 到 8 分钟」。
String _semanticLabel(
  ArrivalEstimate estimate, {
  required EtaPresentation presentation,
  required String? range,
  required String? stops,
  required String? distance,
}) {
  final List<String> parts = <String>['下一班'];
  final String? bus = estimate.busNumber;
  if (bus != null) parts.add('车辆$bus');
  // 读屏把站数与距离说成一句「距本站 3 站 590 米」，而不是两个分句：
  // 它们是同一个判断（车还有多远）的两个精度。
  if (stops != null && distance != null) {
    parts.add('距本站 $stops $distance');
  } else if (stops != null) {
    parts.add('距本站 $stops');
  } else if (distance != null) {
    parts.add('距本站 $distance');
  }
  final spoken = _spokenHeadline(presentation.headline);
  parts.add(estimate.isAvailable ? '预计 $spoken' : spoken);
  if (range != null) {
    final List<String> bounds = range.split('\u2013');
    if (bounds.length == 2) parts.add('范围 ${bounds[0]} 到 ${bounds[1]} 分钟');
  }
  if (presentation.hasNote) parts.add(presentation.note);
  return parts.join('，');
}

/// 去掉 headline 尾部的「（4–8）」。区间由 [range] 单独说。
String _spokenHeadline(String headline) {
  final int open = headline.indexOf('（');
  return open < 0 ? headline : headline.substring(0, open);
}

int _floorMinutes(Duration value) {
  final double minutes = value.inSeconds / Duration.secondsPerMinute;
  return minutes.floor();
}

int _ceilMinutes(Duration value) {
  final double minutes = value.inSeconds / Duration.secondsPerMinute;
  return minutes.ceil();
}
