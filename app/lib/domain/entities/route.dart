/// 线路实体。字段语义见 `docs/DATA-CONTRACT.md` §5.1，术语见 `docs/GLOSSARY.md`。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

/// 一条公交线路的静态信息（不含方向、不含站点）。
///
/// 方向的建模是 [RouteDirection]：同一条线路的上下行是两个独立的
/// `RouteDirection`，唯一键是 `(name, direction)`（`docs/DATA-CONTRACT.md`
/// §5.2），不是 `id`。
final class Route {
  const Route({
    required this.id,
    required this.name,
    required this.displayName,
    this.firstLast,
    this.idIsFallback = false,
  });

  /// 稳定标识。上游给了 `routeId` 就用它；没给时退回 [name]。
  ///
  /// **`routeId` 可能缺失**（`docs/DATA-CONTRACT.md` §5.1）：CMD=102 的
  /// `buslines[]` 里没有 `routeBean`，只有线路名。缺失时用线路名兜底，并把
  /// [idIsFallback] 置 `true` —— 兜底值是「名字」，不是「上游的 id」，两者
  /// 混在一起会让后面所有按 id 去重、按 id 配色的逻辑悄悄错位（R2：宁可
  /// 标出来，不可让调用方以为这是真 id）。
  final String id;

  /// 上游原名，**带「路」后缀**，如 `3路`。
  ///
  /// 请求参数 `LINENAME` 用的就是这个值（`docs/DATA-CONTRACT.md` §2.6.
  /// 「这只是**显示**用。请求参数仍用带「路」的原名」）。
  final String name;

  /// 显示名，去了「路」后缀，如 `3`。由 `display_line()` 规则得出
  /// （`docs/DATA-CONTRACT.md` §2.6.1：`re.fullmatch(r"([A-Za-z]*\d+)路", line)`
  /// 匹配则去「路」，不匹配则原样保留，如 `夜间1路`）。
  ///
  /// **只用于展示**，不得拿它去发请求。
  final String displayName;

  /// 首末班时间文案，如 `06:20-23:00`。上游常缺，缺失时为 `null`。
  ///
  /// 保留上游原文而不解析成两个 `DateTime`：这一天里没有日期信息，解析反而
  /// 会造出一个「今天几点」的假事实（R2）。
  final String? firstLast;

  /// [id] 是否为兜底值（`true` 表示上游没给 `routeId`，`id` 实际上是 [name]）。
  final bool idIsFallback;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Route &&
          other.id == id &&
          other.name == name &&
          other.displayName == displayName &&
          other.firstLast == firstLast &&
          other.idIsFallback == idIsFallback);

  @override
  int get hashCode => Object.hash(id, name, displayName, firstLast, idIsFallback);

  @override
  String toString() => 'Route($id, $name, display: $displayName, fallback: $idIsFallback)';
}
