/// 车辆实体。字段语义见 `docs/DATA-CONTRACT.md` §2.4.2，术语见
/// `docs/GLOSSARY.md` 的车辆与预测一节。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../../core/coord/gcj02.dart';

/// 车辆相对「当前关注站」的状态，由上游 `statusType` 映射。
/// 见 `docs/DATA-CONTRACT.md` §2.4.3。
///
/// 只有 [arrived] 与 [moving] 是上游明确给过语义的；其余一律 [unknown]，
/// **不得猜测**（AGENTS.md R2）。上游原始值保留在
/// [Vehicle.statusTypeRaw]，供 UI 显示「状态未知」与日志排查。
enum VehicleStatus {
  /// `statusType == "0"`：已到站，`busToStationNiheDistance == 0`。
  arrived,

  /// `statusType == "2"`：行驶中，`busToStationNiheDistance > 0`。
  moving,

  /// 上游给了未记录过的值。**语义未知，不得套用到站/行驶中逻辑。**
  unknown,
}

/// 一次观测到的车辆。
///
/// 「一次观测」而不是「一辆车」是刻意的：上游给的是离散快照，同一辆车在
/// 两次请求里是两个 [Vehicle]。不得据此计算速度或里程
/// （`docs/GLOSSARY.md` 的易混对一节）。
final class Vehicle {
  const Vehicle({
    required this.busNumber,
    required this.status,
    required this.statusTypeRaw,
    required this.position,
    required this.observedAt,
    this.focusStationName,
    this.focusStationPosition,
    this.distanceToNextStopMeters,
    this.headingDegrees,
    this.stationIndex,
    this.busType,
  });

  /// 车辆编号，**保留前导零**（如 `"00712"`）。
  ///
  /// 上游给的是字符串。转成 `int` 会丢前导零，导致不同车辆被合并成同一辆
  /// （`docs/DATA-CONTRACT.md` §2.4.2 末段）。
  final String busNumber;

  /// 由 [statusTypeRaw] 映射出的状态。
  final VehicleStatus status;

  /// 上游原始 `statusType` 值，**原样保留**。
  ///
  /// 为什么要留：出现 [VehicleStatus.unknown] 时，UI 要能显示「状态未知
  /// （2xx）」而不是编一个语义；日志里也要能看出上游新增了哪个值。
  final String statusTypeRaw;

  /// 车辆坐标，**GCJ-02**（AGENTS.md R9）。
  final GeoPoint position;

  /// 观测时刻，来自上游 `_recTime`（毫秒时间戳，见 §2.4.5）。
  ///
  /// 用上游时刻而不是本机 `DateTime.now()`：缓存与离线展示都要靠它判断
  /// 数据新鲜度（`docs/ARCHITECTURE.md` §2.2 的 `domain/policies/`）。
  final DateTime observedAt;

  /// 当前关注站的名称，上游 `stationName`。缺失时为 `null`。
  final String? focusStationName;

  /// 当前关注站的坐标，上游 `station_lat`/`station_lng`，GCJ-02。
  final GeoPoint? focusStationPosition;

  /// 距下一站的距离（米），上游 `busToStationNiheDistance`。
  ///
  /// 缺失时为 `null`，**不用 0 代替**（AGENTS.md R2：0 会被读成「已到站」）。
  final double? distanceToNextStopMeters;

  /// 航向角（度，0–360），上游 `angle`。
  final double? headingDegrees;

  /// 车辆**正驶向**的下一站站序，上游 `index`，**0 基**。
  ///
  /// 在途车的所在区间是 `[index-1, index]`；到站（`statusType=0`）时 `index`
  /// 就是所在站。2026-12-15 实测修正，证据见 `docs/DATA-CONTRACT.md` §2.4.2。
  ///
  /// 注意与 CMD=104 入参 `STATIONORDER` 区分：后者是 1 基。
  final int? stationIndex;

  /// 车辆类型文案，上游 `busType`（实测出现过 `"无障碍"`）。
  ///
  /// 上游空串表示「未标注」，此处归一为 `null`，避免 UI 显示一个空标签。
  final String? busType;

  /// 是否为同一次观测。用于列表 diff 时判断「还是那辆车、还是那个时刻」。
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Vehicle &&
          other.busNumber == busNumber &&
          other.status == status &&
          other.statusTypeRaw == statusTypeRaw &&
          other.position == position &&
          other.observedAt == observedAt &&
          other.focusStationName == focusStationName &&
          other.focusStationPosition == focusStationPosition &&
          other.distanceToNextStopMeters == distanceToNextStopMeters &&
          other.headingDegrees == headingDegrees &&
          other.stationIndex == stationIndex &&
          other.busType == busType);

  @override
  int get hashCode => Object.hash(
    busNumber,
    status,
    statusTypeRaw,
    position,
    observedAt,
    focusStationName,
    focusStationPosition,
    distanceToNextStopMeters,
    headingDegrees,
    stationIndex,
    busType,
  );

  /// 只打印可安全进日志的字段：编号、状态、时刻。
  ///
  /// **坐标不进 `toString()`**：日志里坐标只保留 3 位小数
  /// （`docs/ERRORS.md` §4.3），要打就显式调 [position] 并自己截断。
  @override
  String toString() =>
      'Vehicle($busNumber, ${status.name}, $statusTypeRaw, '
      'observedAt: ${observedAt.toIso8601String()})';
}
