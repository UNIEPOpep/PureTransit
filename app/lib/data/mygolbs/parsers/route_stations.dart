/// 解析 CMD=103 响应：某线路某方向的站表 + 数字 `routeId`。
///
/// 字段语义见 `docs/DATA-CONTRACT.md` §2.5，命令表见 §2.3。
///
/// 四条必须守住的规则：
///
/// 1. **`stationId` 实测全为 `0`（或字符串 `"0"`），不可作主键**。
///    1 路是环线，`火车站` 同时出现在 `stationOrder` 1 与 20 —— 用站名或
///    `stationId` 当主键会把两个不同位置合并成一个（`DATA-CONTRACT.md` §2.5）。
///    因此站序 `stationOrder`（**1 基**）才是这一响应里唯一能区分站的量。
/// 2. **字段拼法是 `station_lon` / `station_lat`**，不是 `station_lng`。
///    上游在三个命令里给了三种拼法（103 用 `_lon`、104 用 `_lng`、102 用
///    `lat`/`lng`），解析器必须按命令分流（§2.4.4 / §2.9）。
/// 3. **顶层 `routeId` 是数字 id**（1 路 = 11），是调用 CMD=116 / 207 的唯一来源
///    （那两个命令传线路名会 HTTP 500，见 §2.10）。这里只读不改语义。
/// 4. **缺失就是 `null`，不用 0 或下标顶替**（R2）。坐标缺失的站不造点。
library;

import '../../../core/coord/gcj02.dart';
import '../../../core/error/failure.dart';
import '../../../domain/entities/route_stations.dart';
import '../../../domain/entities/stop.dart';
import '../error_mapper.dart';

/// 解析整份 CMD=103 响应体（已解码的顶层 Map）。
///
/// [line] 与 [directionParam] 只用来**合成站点 id**，不参与任何判断。传进来
/// 而不是在解析器里猜，是因为：
///
/// - 站点的稳定标识必须是 `(线路, 方向, 站序)` 三元组 —— `stationId` 全是 0
///   （见文件头第 1 条），站名在环线上会重复。
/// - 合成规则必须与静态包一致：`pipeline/mygolbs_pipeline/catalog.py` 用的是
///   `f"{line}:{direction}:{order}"`。两处不一致会让「同一个站」在不同数据源
///   下拿到两个 id，收藏就会各存一条。
///
/// [directionParam] 传上游原值（`"1"` / `"2"`），不是 [Direction] 枚举：
/// 本层是数据层，不该把领域枚举渗进合成键（那样枚举改名会静默改掉已存的收藏）。
///
/// 抛 [Failure] 而不是 `Exception`：与其它解析器一致，让调用方总是面
/// 对同一套错误模型（`docs/ERRORS.md` §3.2）。
RouteStations parseRouteStations(
  Object? decoded, {
  required String line,
  required String directionParam,
}) {
  if (decoded is! Map) {
    throw mapTypeMismatch('CMD=103 响应顶层', decoded);
  }

  final Object? data = decoded['data'];
  if (data is! List) {
    // 契约里 `data` 恒存在（哪怕是 `[]`）。类型不是数组说明契约变了。
    throw mapTypeMismatch('data', data);
  }

  final String keyPrefix = '$line:$directionParam';

  final List<Stop> stops = <Stop>[];
  for (final Object? element in data) {
    final Stop? stop = _stopOf(element, keyPrefix);
    // 缺站序或坐标的站**跳过而不是造一个**：造点会把车画到几内亚湾
    // （缺坐标默认成 0,0 的真实故事），跳过只是少画一个站。
    if (stop != null) {
      stops.add(stop);
    }
  }

  // 上游顺序即线路走向，但仍按站序排一次：`stationOrder` 是显式语义，
  // 而数组顺序只是传输顺序。两者冲突时以显式字段为准。
  stops.sort((Stop a, Stop b) => (a.sequence ?? 0).compareTo(b.sequence ?? 0));

  return RouteStations(stops: stops, routeId: _routeIdOf(decoded));
}

/// 单个站。缺站序或坐标返回 `null`。
Stop? _stopOf(Object? element, String keyPrefix) {
  if (element is! Map) {
    return null;
  }

  final int? order = _int(element, 'stationOrder');
  if (order == null || order < 1) {
    return null;
  }

  // 座标字段是 `station_lon` / `station_lat`（§2.5）。旧版探针里也有
  // 写成 `station_lng` 的响应，两个都试一次，仍是 `null` 才跳过。
  final double? lat = _double(element, 'station_lat');
  final double? lng = _double(element, 'station_lon') ?? _double(element, 'station_lng');
  if (lat == null || lng == null) {
    return null;
  }
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
    return null;
  }

  final String name = _string(element, 'stationName')?.trim() ?? '';

  return Stop(
    // 合成键，与静态包一致（见 [parseRouteStations] 的文档）。
    id: '$keyPrefix:$order',
    name: name.isEmpty ? '（未命名站点 $order）' : name,
    position: GeoPoint(lat, lng),
    sequence: order,
  );
}

String? _routeIdOf(Map<Object?, Object?> decoded) {
  final Object? value = decoded['routeId'];
  if (value is int) {
    return '$value';
  }
  if (value is String) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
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
