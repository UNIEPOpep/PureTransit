/// 解析 CMD=104 响应里的 `routeOnStationRTimeInfoList[]`。
///
/// 这个数组与 `list[]` 是**两个独立的东西**（`docs/DATA-CONTRACT.md` §2.4.4）：
/// `list[]` 是「这条线现在有哪些车、在哪」，`routeOnStationRTimeInfoList[]`
/// 是「这些车到某一站还要多久」。后者只有请求里带了 `STATIONORDER`
/// 才有内容，否则恒为 `[]`。
///
/// 三条字段陷阱（全部实测，`docs/DATA-CONTRACT.md:207-221`）：
/// 1. 除 `busToStationCount` / `busToStationTime` / `busToStationDistance`
///    是数值外，**其余全部是字符串**，包括 `stationIndex`；
/// 2. `stationIndex` 是 **0 基**，而请求参数 `STATIONORDER` 是 **1 基**；
/// 3. `busToStationTimeTips` 恒比 `busToStationTime` 大 1 分钟，是文案不是数据。
///
/// 解析原则与其他解析器一致：**字段缺失返回 null，类型不对抛 [Failure]**。
/// 例外：`busNumber` 缺失也是 `null`（未知），与上游明确给出的空串 `""`
/// 区分开；空串表示「字段存在但值为空」（等待发车时实测如此）。
library;

import '../../../core/error/failure.dart';
import '../../../domain/entities/station_arrival.dart';
import '../error_mapper.dart';

/// 从解码后的响应体里取出到站列表。
///
/// 返回空列表是合法的：调用方没传 `STATIONORDER`（上游就不给），
/// 或者该站暂时没有车。**返回空列表不等于失败**，调用方不得据此报错
/// （`docs/DATA-CONTRACT.md:170`）。
List<StationArrival> parseStationArrivals(Object? list) {
  if (list is! List) {
    // 契约里这个键恒存在（哪怕值是 `[]`）。类型不是数组说明契约变了。
    throw mapTypeMismatch('routeOnStationRTimeInfoList', list);
  }
  final List<StationArrival> arrivals = <StationArrival>[];
  for (final Object? element in list) {
    arrivals.add(parseStationArrival(element));
  }
  return List<StationArrival>.unmodifiable(arrivals);
}

/// 解析单个元素。
///
/// 与 `vehicles.dart` 的 `parseVehicle` 的区别：这里**不跳过缺字段的元素**，
/// 缺必需字段直接抛。理由是这个数组的元素少（一站最多几辆车），
/// 静默跳过会让「有 3 辆车在路上」变成「只有 2 辆」，属于丢掉信息。
StationArrival parseStationArrival(Object? element) {
  if (element is! Map) {
    throw mapTypeMismatch('routeOnStationRTimeInfoList[] 元素', element);
  }

  return StationArrival(
    stationIndex: _requireInt(element, 'stationIndex'),
    // `busNumber` 缺失 = 未知（`null`），上游明确给了空串则保留空串。
    // 不能把缺失折叠成 `''`：领域层用 `''` 表示「上游给了字段但值为空」，
    // 两者不是一回事（`docs/DATA-CONTRACT.md` §2.4.4 / `StationArrival.busNumber`）。
    busNumber: _optionalRawString(element, 'busNumber'),
    busToStationCount: _requireInt(element, 'busToStationCount'),
    busToStationMinutes: _requireDouble(element, 'busToStationTime'),
    // 距离是**可选**：契约里它是必需的 int，但少给一个距离不该让整条
    // 到站信息作废（车还有几站、几分钟仍然可用）。缺就 null，不补 0。
    busToStationMeters: _optionalInt(element, 'busToStationDistance'),
    busToStationTips: _optionalString(element, 'busToStationTips'),
  );
}

int _requireInt(Map<Object?, Object?> map, String field) {
  final Object? value = map[field];
  if (value == null) {
    throw mapMissingField(field);
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  if (value is String) {
    // `stationIndex` 实测是字符串 `"10"`；上游确实这么给。
    final int? parsed = int.tryParse(value.trim());
    if (parsed != null) {
      return parsed;
    }
  }
  throw mapTypeMismatch(field, value);
}

double _requireDouble(Map<Object?, Object?> map, String field) {
  final Object? value = map[field];
  if (value == null) {
    throw mapMissingField(field);
  }
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    final double? parsed = double.tryParse(value.trim());
    if (parsed != null) {
      return parsed;
    }
  }
  throw mapTypeMismatch(field, value);
}

/// 可选的整数字段：缺失 / 类型不对 → `null`。
///
/// 与 [_requireInt] 的区别：距离这类**展示增强**字段坏掉不该让整条记录抛，
/// 那会把「这一站有 3 辆车」变成「这一站取数失败」（R2 的反面：宁可少说
/// 一个数字，也不要丢掉整条事实）。
int? _optionalInt(Map<Object?, Object?> map, String field) {
  final Object? value = map[field];
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

String? _optionalString(Map<Object?, Object?> map, String field) {
  final Object? value = map[field];
  if (value == null) {
    return null;
  }
  if (value is String) {
    return value.isEmpty ? null : value;
  }
  if (value is num || value is bool) {
    return value.toString();
  }
  throw mapTypeMismatch(field, value);
}

/// 可选的字符串字段：**保留空串**，只把缺失 / `null` 映射成 `null`。
///
/// 用于 `busNumber` 这类「空串本身是有效观测值」的字段：
/// `_optionalString` 会把 `''` 和缺失混成同一个 `null`，再 `?? ''` 又
/// 会把缺失伪装成上游明确给出的空串。字段给了但不是字符串仍按
/// schema 漂移抛 [Failure]。
String? _optionalRawString(Map<Object?, Object?> map, String field) {
  final Object? value = map[field];
  if (value == null) {
    return null;
  }
  if (value is String) {
    return value;
  }
  throw mapTypeMismatch(field, value);
}
