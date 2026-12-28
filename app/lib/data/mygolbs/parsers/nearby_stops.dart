/// 解析 CMD=106 响应：当前位置周边的站点。
///
/// 字段语义见 `docs/DATA-CONTRACT.md` §2.9、`docs/PROTOCOL.md` §5。
///
/// 三条必须守住的规则：
///
/// 1. **字段拼法是 `lat` / `lon`**，不是 `station_lat` / `station_lng`，
///    也不是 `station_lon`。这是上游的**第三种**坐标拼法（103 用 `_lon`、
///    104 用 `_lng`、106 用裸 `lat`/`lon`，§2.9）。
/// 2. **`dis` 不保证有序**。实测 399 出现在 359 之前（`PROTOCOL.md` §5），
///    所以必须由客户端排序 —— 直接把上游顺序当「由近到远」会让用户以为
///    最上面那个最近。
/// 3. **`dis` 是整数米**，缺失时不能用 0 顶替（0 会被排到最前，
///    变成一个「就在你脚下」的假站点）。
///
/// 返回的站点 `id` 用「站名 + 坐标」合成：106 **不返回任何 id**，
/// 而站名在贵阳会重复（`大十字` / `大十字①` 是两站，`MAP.md` §4.4）。
library;

import '../../../core/coord/gcj02.dart';
import '../../../domain/entities/nearby_stop.dart';
import '../../../domain/entities/stop.dart';
import '../error_mapper.dart';

/// 解析整份 CMD=106 响应体（已解码的顶层 Map）。
///
/// 返回**按 `dis` 升序**（见文件头第 2 条）。缺坐标或缺 `dis` 的条目跳过：
/// 没有距离就无法排序，也就无法回答「哪个最近」，硬排是在编。
List<NearbyStop> parseNearbyStops(Object? decoded) {
  if (decoded is! Map) {
    throw mapTypeMismatch('CMD=106 响应顶层', decoded);
  }

  final Object? data = decoded['data'];
  if (data is! List) {
    // 契约里 `data` 恒存在（哪怕 `[]`）。类型不是数组说明契约变了。
    throw mapTypeMismatch('data', data);
  }

  final List<NearbyStop> result = <NearbyStop>[];
  for (final Object? element in data) {
    final NearbyStop? stop = _one(element);
    if (stop != null) {
      result.add(stop);
    }
  }

  result.sort((NearbyStop a, NearbyStop b) => a.distanceMeters.compareTo(b.distanceMeters));
  return List<NearbyStop>.unmodifiable(result);
}

NearbyStop? _one(Object? element) {
  if (element is! Map) {
    return null;
  }

  final String name = _string(element, 'name')?.trim() ?? '';
  if (name.isEmpty) {
    return null;
  }

  final double? lat = _double(element, 'lat');
  final double? lon = _double(element, 'lon');
  if (lat == null || lon == null) {
    return null;
  }
  if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
    return null;
  }

  final int? distance = _int(element, 'dis');
  if (distance == null || distance < 0) {
    return null;
  }

  return NearbyStop(
    stop: Stop(
      // 106 不给 id。用「站名@坐标」合成：同名同址才是同一个站，
      // 同名不同址（大十字 / 大十字①）得到不同 id —— 这正是我们要的。
      id: 'nearby:$name@${lat.toStringAsFixed(6)},${lon.toStringAsFixed(6)}',
      name: name,
      position: GeoPoint(lat, lon),
    ),
    distanceMeters: distance,
  );
}

String? _string(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
  return value is String ? value : null;
}

int? _int(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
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

/// 坐标在 106 里是**字符串 10 位小数**（`PROTOCOL.md` §5）。
double? _double(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
  if (value is double) {
    return value;
  }
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : double.tryParse(trimmed);
  }
  return null;
}
