/// `list[]` → [Vehicle] 的解析器。字段语义见 `docs/DATA-CONTRACT.md` §2.4.2。
///
/// 三条必须守住的规则：
///
/// 1. **字段名是下划线风格**（`station_lat` / `bus_lat`），与
///    `routeOnStationRTimeInfoList[]` 的驼峰风格不同。§2.4.2 原文：「解析器
///    必须分别处理，不得共用同一字段映射表」。所以本文件不做通用映射表。
/// 2. **坐标原样透传**。上游已是 GCJ-02（§6.1 实测：当 GCJ-02 解读时中位偏差
///    11.57 m，误转一次会变成 52.96 m、最大 227 m，而公交站距常 300–600 m）。
///    这里**不得**调用 `core/coord/` 的任何转换函数。
/// 3. **缺失就是 null**。没有 ETA、没有距离时留 `null`，不用 0 顶替
///    （AGENTS.md R2：0 会被读成「已到站」）。
library;

import '../../../core/coord/gcj02.dart';
import '../../../core/error/failure.dart';
import '../../../domain/entities/vehicle.dart';
import '../error_mapper.dart';

/// 解析 `list[]` 数组。
///
/// 入参是已解码的 `list` 值；调用方（`client.dart`）已用
/// [classifyRealtime] 确认过它存在。这里只做两件事：判类型、逐元素转
/// [Vehicle]。
///
/// 抛 [Failure] 而不是 `Exception`：与 `core/net/rate_limiter.dart` 的
/// `acquire()` 一致（那里冷却期直接 `throw Failure.of(...)`）。调用方用
/// `on Failure catch` 接住即可，不必再包一层自定义异常。
List<Vehicle> parseVehicles(Object? list) {
  if (list is! List) {
    throw mapTypeMismatch('list', list);
  }

  final List<Vehicle> vehicles = <Vehicle>[];
  for (final Object? element in list) {
    vehicles.add(parseVehicle(element));
  }
  return vehicles;
}

/// 解析单个 `list[]` 元素。
///
/// 必需字段：`busNumber`、`statusType`、`bus_lat`、`bus_lng`、`_recTime`。
/// 缺任一即抛 [Failure]；不做「跳过这个元素继续」—— 上游少给一辆车却让调用方
/// 以为车都在，比报错更危险（AGENTS.md R10 禁止静默失败）。
Vehicle parseVehicle(Object? element) {
  if (element is! Map) {
    throw mapTypeMismatch('list[] 元素', element);
  }

  final String busNumber = _requireString(element, 'busNumber');
  final String statusTypeRaw = _requireString(element, 'statusType');
  final double busLat = _requireDouble(element, 'bus_lat');
  final double busLng = _requireDouble(element, 'bus_lng');
  final DateTime observedAt = _requireMilliseconds(element, '_recTime');

  // 关注站坐标是可选的一对：只给一半就无法定位，整对作废（R2：不补 0）。
  final double? stationLat = _optionalDouble(element, 'station_lat');
  final double? stationLng = _optionalDouble(element, 'station_lng');
  final GeoPoint? focusStationPosition = stationLat != null && stationLng != null
      ? GeoPoint(stationLat, stationLng)
      : null;

  return Vehicle(
    busNumber: busNumber,
    status: _statusOf(statusTypeRaw),
    statusTypeRaw: statusTypeRaw,
    // 上游已是 GCJ-02，原样构造，不做任何偏移。
    position: GeoPoint(busLat, busLng),
    observedAt: observedAt,
    // 上游字段名是 `stationName`（不是 §2.4.2 里仍标 [推断] 的 `nextStationName`）。
    focusStationName: _optionalString(element, 'stationName'),
    focusStationPosition: focusStationPosition,
    distanceToNextStopMeters: _optionalDouble(element, 'busToStationNiheDistance'),
    headingDegrees: _optionalDouble(element, 'angle'),
    stationIndex: _optionalInt(element, 'index'),
    busType: _optionalString(element, 'busType'),
  );
}

/// `statusType` → [VehicleStatus]。见 §2.4.3。
///
/// 只有 `"0"` 与 `"2"` 有实测语义；其余一律 [VehicleStatus.unknown]，
/// 原值留在 `statusTypeRaw` 里供 UI 与日志使用。
/// §2.4.3 红线：**不得猜测未知值的语义**，也不得把它套进到站/行驶中逻辑。
VehicleStatus _statusOf(String statusType) {
  return switch (statusType) {
    '0' => VehicleStatus.arrived,
    '2' => VehicleStatus.moving,
    _ => VehicleStatus.unknown,
  };
}

// ---------------------------------------------------------------------------
// 取值助手
//
// 全部遵守同一条：**缺失返回 null，类型不对抛 Failure**。两者不能混 ——
// 「字段没给」是上游合法状态，「字段给了但不是契约里的类型」是 schema 漂移。
// ---------------------------------------------------------------------------

String _requireString(Map<Object?, Object?> map, String key) {
  if (!map.containsKey(key)) {
    throw mapMissingField(key);
  }
  final Object? value = map[key];
  if (value is! String) {
    throw mapTypeMismatch(key, value);
  }
  return value;
}

double _requireDouble(Map<Object?, Object?> map, String key) {
  if (!map.containsKey(key)) {
    throw mapMissingField(key);
  }
  final double? value = _asDouble(map[key]);
  if (value == null) {
    throw mapTypeMismatch(key, map[key]);
  }
  return value;
}

DateTime _requireMilliseconds(Map<Object?, Object?> map, String key) {
  if (!map.containsKey(key)) {
    throw mapMissingField(key);
  }
  final double? raw = _asDouble(map[key]);
  if (raw == null) {
    throw mapTypeMismatch(key, map[key]);
  }
  // `_recTime` 是毫秒时间戳（§2.4.5）。用 `isUtc: true` 存绝对时刻，
  // 展示时由 UI 调 `toLocal()` —— 若这里按本地时区解释，用户跨时区时
  // 「几分钟前」会算错。
  return DateTime.fromMillisecondsSinceEpoch(raw.round(), isUtc: true);
}

String? _optionalString(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
  if (value is! String) {
    if (value == null) {
      return null;
    }
    throw mapTypeMismatch(key, value);
  }
  // 上游用空串表示「未标注」（`busType` 实测如此，§2.4.2 末段）。
  // 归一成 null，UI 才不会渲染一个空的标签。
  return value.isEmpty ? null : value;
}

double? _optionalDouble(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
  if (value == null) {
    return null;
  }
  final double? parsed = _asDouble(value);
  if (parsed == null) {
    throw mapTypeMismatch(key, value);
  }
  return parsed;
}

int? _optionalInt(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  final double? parsed = _asDouble(value);
  if (parsed == null) {
    throw mapTypeMismatch(key, value);
  }
  return parsed.round();
}

/// 数值宽松解析：接受 `num`，也接受数字字符串。
///
/// 为什么容忍字符串：同一份契约里上游已经把 `stationIndex` 用字符串给过
/// （§2.4.4 的类型陷阱），把「数值字段偶尔是字符串」当硬错误会让整条线路
/// 直接不可用。但**非数字字符串仍然算类型不符**，不返回 0。
double? _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    final double? parsed = double.tryParse(value);
    if (parsed != null) {
      return parsed;
    }
  }
  return null;
}
