/// 解析 CMD=115 响应：某个站点经停哪些线路。
///
/// 字段语义见 `docs/DATA-CONTRACT.md` §2.9、`docs/PROTOCOL.md` §8。
///
/// 三条必须守住的规则：
///
/// 1. **入参是 `STATIONNAME`，不是 stationID。** 上游没有能用的站点 id
///    （`stationId` 恒 0，见 §2.5），所以「查这个站有哪几条线」只能用站名问。
///    无 `STATIONNAME` 时上游返回**静默空数组且 `status` 仍 1**（§2.9），
///    因此空数组不代表「这个站没有线路」，调用方要自己区分。
/// 2. **`routeBean.id` 恒为 `-1`（空占位版）**，不能拿它当线路 id 用。
///    真要 `routeBean`（首末班、票价）应走 CMD=114（§2.9）。
///    这里读的是外层行上的 `lineName` / `upperOrDown`，那两列是可信的。
/// 3. **缺失就是 `null`**（R2）。`routeBean` 里全是空串时，`firstLast` 必须是
///    `null` 而不是 `"-"` 或 `"00:00-00:00"`。
library;

import '../../../domain/entities/direction.dart';
import '../../../domain/entities/line_entry.dart';
import '../../../domain/entities/route.dart';
import '../../../domain/policies/route_display.dart';
import '../error_mapper.dart';

/// 解析整份 CMD=115 响应体（已解码的顶层 Map）。
///
/// 返回按上游顺序，**不排序**：上游把「离该站最近的一条」排在前面是可能的，
/// 重排会造出一个我们并不知道的事实（与 `line_entries.dart` 同决定）。
List<LineEntry> parseStationRoutes(Object? decoded) {
  if (decoded is! Map) {
    throw mapTypeMismatch('CMD=115 响应顶层', decoded);
  }

  final Object? data = decoded['data'];
  if (data is! List) {
    // 契约里 `data` 恒存在（哪怕 `[]`）。类型不是数组说明契约变了。
    throw mapTypeMismatch('data', data);
  }

  // 与 `line_entries.dart` 相同的归并：`(lineName, upperOrDown)` 才是唯一键，
  // 同一线路的上下行会各占一行。
  final Map<String, Route> routeByName = <String, Route>{};
  final Map<String, List<Direction>> directionsByName = <String, List<Direction>>{};
  final Map<String, Map<Direction, String>> terminusByName = <String, Map<Direction, String>>{};

  for (final Object? element in data) {
    if (element is! Map) {
      throw mapTypeMismatch('data[] 元素', element);
    }

    final String? rawName = _string(element, 'lineName');
    final String name = rawName?.trim() ?? '';
    if (name.isEmpty) {
      // 没名字的行无法归并，也发不出请求 —— 跳过而非编一个空名线路。
      continue;
    }

    routeByName.putIfAbsent(name, () => _routeOf(element, name));

    final Direction? direction = _directionOf(element);
    if (direction != null) {
      final List<Direction> bucket = directionsByName.putIfAbsent(name, () => <Direction>[]);
      if (!bucket.contains(direction)) {
        bucket.add(direction);
      }
      // `CMD=115` 的行同样带 `from` / `to`（`DATA-CONTRACT.md` §2.6.3）。
      // 同方向重复出现时保留先到的值，理由同 `line_entries.dart`。
      final String? toward = _string(element, 'to');
      if (toward != null && toward.trim().isNotEmpty) {
        terminusByName
            .putIfAbsent(name, () => <Direction, String>{})
            .putIfAbsent(direction, () => toward.trim());
      }
    }
  }

  return List<LineEntry>.unmodifiable(<LineEntry>[
    for (final String name in routeByName.keys)
      LineEntry(
        route: routeByName[name]!,
        directions: List<Direction>.unmodifiable(_sorted(directionsByName[name])),
        terminusNames: Map<Direction, String>.unmodifiable(
          terminusByName[name] ?? const <Direction, String>{},
        ),
      ),
  ]);
}

/// 由一行原始数据造 [Route]。
///
/// `routeBean.id` 恒为 `-1`（空占位），**不用它**当 id：用了会让所有线路
/// 共享同一个 id `-1`，收藏与去重全部错乱（§2.9 红线的直接后果）。
/// 因此这里一律走线路名兜底并置 `idIsFallback = true`。
Route _routeOf(Map<Object?, Object?> row, String name) {
  return Route(
    id: name,
    name: name,
    displayName: displayLine(name),
    firstLast: _firstLastOf(row),
    idIsFallback: true,
  );
}

/// 首末班文案，来自 `routeBean.suTime` / `routeBean.euTime`。
///
/// 115 的 `routeBean` 多为空串（空占位版），此时返回 `null`。
/// 与 `line_entries.dart` 同决定：半个区间不是区间，补一半等于编。
String? _firstLastOf(Map<Object?, Object?> row) {
  final Object? bean = row['routeBean'];
  if (bean is! Map) {
    return null;
  }
  final String? begin = _string(bean, 'suTime')?.trim();
  final String? end = _string(bean, 'euTime')?.trim();
  if (begin == null || begin.isEmpty || end == null || end.isEmpty) {
    return null;
  }
  return '$begin-$end';
}

Direction? _directionOf(Map<Object?, Object?> row) {
  final String? raw = _string(row, 'upperOrDown')?.trim();
  return switch (raw) {
    '1' => Direction.upper,
    '2' => Direction.down,
    _ => null,
  };
}

List<Direction> _sorted(List<Direction>? directions) {
  if (directions == null || directions.isEmpty) {
    return const <Direction>[];
  }
  final List<Direction> sorted = List<Direction>.of(directions);
  sorted.sort((Direction a, Direction b) => a.index.compareTo(b.index));
  return sorted;
}

String? _string(Map<Object?, Object?> map, String key) {
  final Object? value = map[key];
  return value is String ? value : null;
}
