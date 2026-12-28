/// 线路现在是否还在运营时段内。
///
/// 存在的理由：`noPrediction`（「暂无预测」）的说明文字不能说满。上游
/// 在末班收车后照样返回空车队，旧实现一律写「车辆在途但无预测数据」，
/// 等于在 23 点告诉用户「有车在路上」（`docs/ETA.md` §5.3，2026-12-13
/// 真机：末班 21:00 的 100 路）。
///
/// 判断只依赖**这一个方向的首末班时刻**，不依赖上游返回了几辆车 ——
/// 运营时段内也可能一辆车都没返回，那不是「收车」。
enum ServiceWindow {
  /// 现在落在 `[首班, 末班]` 之间。
  inService,

  /// 现在已过末班（或还没到首班）。
  ///
  /// 首班之前也归到这里：「今日还没开始运作」与「今天已经跑完」对
  /// 用户是同一件事 —— 此刻没有车会来。
  closed,

  /// 首末班时刻缺失或读不懂，**不知道**（R2：不许猜成任何一边）。
  unknown,
}

/// 解析 `HH:MM`（也接受 `H:MM`）。
///
/// 返回一天内的分钟数；格式不对或数值越界返回 `null`。
int? parseClockMinutes(String? text) {
  if (text == null) return null;
  final List<String> parts = text.trim().split(':');
  if (parts.length != 2) return null;
  final int? hour = int.tryParse(parts[0]);
  final int? minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 47 || minute < 0 || minute > 59) return null;
  // 上游末班 `24:30` 这类跨零点写法用 hour >= 24 的小时数表达，
  // 换算成「当天第几分钟」时允许超过 1440。
  return hour * Duration.minutesPerHour + minute;
}

/// 由首末班时刻与「现在」判断是否还在运营时段。
///
/// [now] 分钟数以**本地时间**取（首末班是本地时刻）；跨零点的末班
/// （`24:30` 或 `00:30`）按「次日」处理，不会因为取整到当天 00:30 而
/// 把整晚判成收车。
ServiceWindow serviceWindowOf({
  required DateTime now,
  required String? firstTime,
  required String? lastTime,
}) {
  final int? first = parseClockMinutes(firstTime);
  final int? last = parseClockMinutes(lastTime);
  if (first == null || last == null) return ServiceWindow.unknown;

  final int minuteOfDay = now.hour * Duration.minutesPerHour + now.minute;
  // 末班写成 `00:30` 时数值比首班小，说明跨零点：补一天。
  final int endMinute = last < first ? last + Duration.minutesPerDay : last;
  if (minuteOfDay >= first && minuteOfDay <= endMinute) {
    return ServiceWindow.inService;
  }
  // 跨零点线路的次日凌晨段（如首 22:00 末 01:00，现在是 00:30）。
  if (endMinute > Duration.minutesPerDay && minuteOfDay + Duration.minutesPerDay <= endMinute) {
    return ServiceWindow.inService;
  }
  return ServiceWindow.closed;
}
