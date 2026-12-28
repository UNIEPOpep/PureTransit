/// `buslines[]` → [LineEntry] 的解析器。字段语义见 `docs/DATA-CONTRACT.md` §2.6。
///
/// 用在两条读命令上：
/// - `CMD=119` 线路目录（入参 `KEY`）
/// - `CMD=102` 线路搜索（入参 `KEYWORD`）
///
/// 三条必须守住的规则：
///
/// 1. **两种键集都要能吃**。实测 `CMD=119` 的行有 23 个键（多一个 `company`），
///    `CMD=102` 只有 22 个。解析器只读它真正需要的字段，**不得**因为多出或
///    缺少 `company` / `shortName` 之类就报错。
/// 2. **`(lineName, upperOrDown)` 才是线路方向的唯一键**（§2.6）。同一个
///    `lineName` 会出现两行（上行 / 下行），所以要按名字归并成一个 [LineEntry]，
///    `directions` 收齐它出现过的方向。
/// 3. **缺失就是 null，不用默认值补齐**（AGENTS.md R2）。首末班 828 行全空串
///    ⇒ `firstLast` 必须是 `null`；没有 `routeId` ⇒ `id` 退回名字并把
///    [Route.idIsFallback] 置 `true`，不许假装那是上游 id。
library;

import '../../../core/error/failure.dart';
import '../../../domain/entities/direction.dart';
import '../../../domain/entities/line_entry.dart';
import '../../../domain/entities/route.dart';
import '../../../domain/policies/route_display.dart';
import '../error_mapper.dart';

/// 解析 `buslines[]` 数组。
///
/// 入参是已解码的 `buslines` 值。返回顺序 = 上游首次出现顺序（不排序：
/// 上游的顺序本身可能带运营含义，重排会造出一个我们并不知道的事实）。
///
/// 抛 [Failure] 而不是 `Exception`：与 `parsers/vehicles.dart` 一致，
/// 调用方用 `on Failure catch` 接住。
List<LineEntry> parseLineEntries(Object? buslines) {
  if (buslines is! List) {
    throw mapTypeMismatch('buslines', buslines);
  }

  final Map<String, List<Direction>> directionsByName = <String, List<Direction>>{};
  final Map<String, Route> routeByName = <String, Route>{};
  final Map<String, Map<Direction, String>> terminusByName = <String, Map<Direction, String>>{};

  for (final Object? element in buslines) {
    if (element is! Map) {
      throw mapTypeMismatch('buslines[] 元素', element);
    }

    final String name = _requireString(element, 'lineName');
    final Direction? direction = _optionalDirection(element, 'upperOrDown');

    // 同名只在第一次出现时构造 Route；后面的行只补方向。
    routeByName.putIfAbsent(name, () => _routeOf(element, name));

    if (direction != null) {
      final List<Direction> bucket = directionsByName.putIfAbsent(name, () => <Direction>[]);
      if (!bucket.contains(direction)) {
        bucket.add(direction);
      }
      // 终点站按方向存（`DATA-CONTRACT.md` §2.6.3）。同一方向重复出现时取第一次
      // ——不覆盖：两行给了不同终点说明上游自相矛盾，保留先到的并让后面的一致性
      // 由测试发现，而不是让后一行悄悄改写用户看到的方向名。
      final String? toward = _optionalString(element, 'to');
      if (toward != null) {
        terminusByName
            .putIfAbsent(name, () => <Direction, String>{})
            .putIfAbsent(direction, () => toward);
      }
    }
  }

  return <LineEntry>[
    for (final String name in routeByName.keys)
      LineEntry(
        route: routeByName[name]!,
        // 上行在前：LineEntry 的文档承诺了这个顺序。
        directions: List<Direction>.unmodifiable(_sortedDirections(directionsByName[name])),
        terminusNames: Map<Direction, String>.unmodifiable(
          terminusByName[name] ?? const <Direction, String>{},
        ),
      ),
  ];
}

/// 由一行原始数据造 [Route]。
///
/// `routeId` 在本轮实测的两份响应里都不存在（§2.6），所以 `id` 必然退回名字。
/// 仍然写成「有就用」的形态，是为了将来上游补上 `routeId` 时不必改调用方。
Route _routeOf(Map<Object?, Object?> row, String name) {
  final String? routeId = _optionalId(row, 'routeId');
  final String? firstLast = _firstLastOf(row);

  return Route(
    id: routeId ?? name,
    name: name,
    displayName: displayLine(name),
    firstLast: firstLast,
    idIsFallback: routeId == null,
  );
}

/// 首末班文案。
///
/// 只有起止时间**都**给了才拼成 `06:20-23:00`；只给一半就返回 `null` ——
/// 半个区间不是区间，补一半等于编（R2）。实测 828 行两个字段都是空串，
/// 所以正常情况下这里恒为 `null`。
String? _firstLastOf(Map<Object?, Object?> row) {
  final String? begin = _optionalString(row, 'beginTime');
  final String? end = _optionalString(row, 'endTime');
  if (begin == null || end == null) {
    return null;
  }
  return '$begin-$end';
}

List<Direction> _sortedDirections(List<Direction>? directions) {
  if (directions == null || directions.isEmpty) {
    return const <Direction>[];
  }
  final List<Direction> sorted = List<Direction>.of(directions);
  sorted.sort((Direction a, Direction b) => a.index.compareTo(b.index));
  return sorted;
}

/// `upperOrDown` → [Direction]。
///
/// 只认字符串 `"1"` / `"2"`（实测就是字符串）。其它值返回 `null`，
/// 由 [LineEntry.directions] 留空表达「上游没给可识别方向」—— 不猜。
Direction? _optionalDirection(Map<Object?, Object?> row, String key) {
  final String? raw = _optionalString(row, key);
  return switch (raw) {
    '1' => Direction.upper,
    '2' => Direction.down,
    _ => null,
  };
}

/// 必需字符串字段。缺失或类型不符都抛 [Failure]。
String _requireString(Map<Object?, Object?> row, String key) {
  if (!row.containsKey(key)) {
    throw mapMissingField(key);
  }
  final Object? value = row[key];
  if (value is String) {
    return value;
  }
  throw mapTypeMismatch(key, value);
}

/// 可选字符串字段。**空串归一成 `null`**：上游用空串表达「没有」，
/// 原样传下去会让调用方以为存在一个空名字。
String? _optionalString(Map<Object?, Object?> row, String key) {
  final Object? value = row[key];
  if (value is! String || value.isEmpty) {
    return null;
  }
  return value;
}

/// 可选 id 字段。**字符串与整数都收**。
///
/// 同一个上游在 `CMD=103` 的响应里把 `routeId` 给成整数（`docs/DATA-CONTRACT.md`
/// §2.5 实测 `routeId` 是 int `11`），而 `CMD=119` / `CMD=102` 的 `buslines[]`
/// 根本没有这个字段 —— 也就是说「上游会怎么给」只在一处实测过，且是整数。
/// 因此这里两种都认：`11` 与 `'11'` 都是 id `11`。仍不接受其它类型（如 `true`
/// 或对象），那种情况按缺失处理，不编一个 id（AGENTS.md R2）。
String? _optionalId(Map<Object?, Object?> row, String key) {
  final Object? value = row[key];
  if (value is String) {
    return value.isEmpty ? null : value;
  }
  if (value is int) {
    return '$value';
  }
  return null;
}
