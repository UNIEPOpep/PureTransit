// 车辆位置的平滑补间。见 `docs/MAP.md` §4.1（L5 车辆层）。
//
// **为什么需要这一层**：上游每 15 秒给一个新坐标，直接把 Marker 移到新点
// 会让车「闪现」。掌上公交的做法是让车在两帧之间开过去 —— 用上一轮与
// 这一轮的坐标差做线性补间，`t` 从 0 走到 1。
//
// **补间窗口：`[本轮到达, 本轮到达 + 两轮间隔]`**
//
// 窗口**起于本轮数据到达本机的时刻**，而不是上一轮到达的时刻。渲染帧的
// `now` 永远晚于本轮到达（数据先到，才轮到下一帧画），窗口若起于上一轮，
// `t` 从第一帧就已经 ≥ 1 —— 车停在终点一动不动，只在下次刷新时「闪」一下。
//
// 2026-12-14 真机回归（100 路）：连拍 10 帧，前 9 帧标记逐像素不动
// （质心 `88.23,802.31` 完全一致），第 10 帧（一次轮询）才跳到 `88.20,800.74`；
// `adb logcat` 里 60 秒 1099 帧全是 `moving=0`。这正是用户报的「闪现」。
//
// 窗口长度取**实际两轮间隔**（不是写死 15 秒）：轮询被限流或网络拖长时，
// 车仍以真实速度走完这段路，而不是加速跑完再停住。
//
// **为什么 `t` 用本地到达时刻，而不是上游 `_n`**：
//
// 事实（2026-12-13 真机实测，248 路）：上游 `_n` 与本地时钟存在**数十秒级
// 的固定滞后**。设备日志 `fetchLag=3626…49656`（拉取时刻 − 本轮 `_n`），
// `SKEW=57065`（本地流逝 − 两轮 `_n` 之差）。若拿本地 `now` 去减 `_n` 求
// `t`，`t` 一生成就已经 ≫ 1，补间窗口整段落在过去 —— 同样是「车直接闪现」。
//
// 所以补间的两个端点都用**本地时钟**：起点 = 本轮结果到达本机的时刻，
// 终点 = 起点 + 两轮间隔。这样 `t` 恒在 0..1 内推进，与上游时钟
// 的偏移无关。代价是不再区分「接口慢」与「车慢」，但那点误差（秒级）远小于
// 上游 `_n` 本身的滞后（数十秒）。
//
// **不做的外推**：`t > 1` 时钳在 1，不顺着速度往前推。上游没给速度，
// 推出来的位置是编的（AGENTS.md R2）。
library;

import '../../domain/entities/vehicle.dart';

/// 一轮车辆快照，带「到达本机的时刻」，供补间使用。
final class VehicleSnapshot {
  const VehicleSnapshot({required this.vehicles, required this.observedAt});

  final List<Vehicle> vehicles;

  /// 这一轮数据**到达本机**的时刻（本地时钟）。
  ///
  /// 不是上游 `_n` —— 理由见文件头。字段名沿用 `observedAt` 是为了与
  /// `Vehicle.observedAt` 的调用点保持可读，但语义是「本地收到」。
  final DateTime observedAt;

  /// 从一批车辆建快照。[receivedAt] 是这批数据到达本机的时刻。
  static VehicleSnapshot? fromVehicles(List<Vehicle> vehicles, {required DateTime receivedAt}) {
    if (vehicles.isEmpty) {
      return null;
    }
    return VehicleSnapshot(vehicles: vehicles, observedAt: receivedAt);
  }
}

/// 一条补间结果：这辆车当前应该画在哪。
final class VehicleMotion {
  const VehicleMotion({
    required this.vehicle,
    required this.latitude,
    required this.longitude,
    required this.travelling,
  });

  /// 这一轮（较新）的那份车辆数据。
  final Vehicle vehicle;

  /// 插值后的坐标，**GCJ-02**，与 [Vehicle.position] 同一坐标系（R9）。
  final double latitude;
  final double longitude;

  /// 是否处在「上一轮 → 这一轮」的移动区间内。
  ///
  /// `true` 时 UI 可以画运动指示；`false` 表示车没动或没有上一轮可比。
  final bool travelling;
}

/// 计算两轮快照之间各车的位置。
///
/// * [previous] 为 `null`（第一轮）时，所有车停在 [current] 的观测位置。
/// * 补间窗口是 `[current.observedAt, current.observedAt + 两轮间隔]`，
///   见文件头。`now` 早于窗口起点时钳到起点，晚于终点时钳到终点，不外推。
/// * 只补**两轮都出现**的车（按 `busNumber` 匹配）：新车没有起点，旧车已经
///   不在这一轮里，都不该被画在推测出来的位置上。
/// * [maxAge] 是一轮刷新的时长。两轮到达时刻的间隔若远大于它（比如用户
///   离开页面很久），不补间，直接停在终点 —— 那段时间没有运动信息。
List<VehicleMotion> interpolateVehicles({
  required VehicleSnapshot? previous,
  required VehicleSnapshot current,
  required DateTime now,
  required Duration maxAge,
}) {
  final VehicleSnapshot? from = previous;
  final Duration gap = from == null
      ? Duration.zero
      : current.observedAt.difference(from.observedAt);

  // 没有上一轮，或两轮间隔异常（乱序 / 隔了太久）→ 不补间。
  if (from == null || gap.isNegative || gap == Duration.zero || gap > maxAge * 2) {
    return <VehicleMotion>[
      for (final Vehicle vehicle in current.vehicles)
        VehicleMotion(
          vehicle: vehicle,
          latitude: vehicle.position.latitude,
          longitude: vehicle.position.longitude,
          travelling: false,
        ),
    ];
  }

  final Map<String, Vehicle> previousByBus = <String, Vehicle>{
    for (final Vehicle vehicle in from.vehicles) vehicle.busNumber: vehicle,
  };

  return <VehicleMotion>[
    for (final Vehicle vehicle in current.vehicles)
      _motionFor(
        vehicle: vehicle,
        previousPosition: previousByBus[vehicle.busNumber],
        gap: gap,
        now: now,
        fromObservedAt: current.observedAt,
      ),
  ];
}

VehicleMotion _motionFor({
  required Vehicle vehicle,
  required Vehicle? previousPosition,
  required Duration gap,
  required DateTime now,
  required DateTime fromObservedAt,
}) {
  if (previousPosition == null) {
    return VehicleMotion(
      vehicle: vehicle,
      latitude: vehicle.position.latitude,
      longitude: vehicle.position.longitude,
      travelling: false,
    );
  }

  // 窗口起点是**本轮**到达时刻（见文件头）。`gap` 是两轮到达时刻之差，
  // 也是窗口长度。分母必须用 `gap`，不能写成 `now - 上游 _n` 那类跨时钟的差值。
  final double raw = now.difference(fromObservedAt).inMilliseconds / gap.inMilliseconds;
  // `raw` 可能远小于 0（快照乱序到达）—— `double.clamp` 遇到 NaN 会返回 NaN，
  // 而 NaN `toInt` 抛 `UnsupportedError`，所以先显式处理非有限值。
  final double t = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
  final double lat =
      previousPosition.position.latitude +
      (vehicle.position.latitude - previousPosition.position.latitude) * t;
  final double lng =
      previousPosition.position.longitude +
      (vehicle.position.longitude - previousPosition.position.longitude) * t;

  final bool moved =
      previousPosition.position.latitude != vehicle.position.latitude ||
      previousPosition.position.longitude != vehicle.position.longitude;

  return VehicleMotion(
    vehicle: vehicle,
    latitude: lat,
    longitude: lng,
    // `t == 0` 是窗口还没开始（车还停在起点），`t == 1` 是已经走完；
    // 两种都不该画运动指示，只有真正在窗口内才是「在动」。
    travelling: moved && t > 0.0 && t < 1.0,
  );
}
