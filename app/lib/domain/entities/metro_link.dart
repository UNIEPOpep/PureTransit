/// 公交站 ↔ 地铁站接驳（静态包 `metro_links.json`）。
///
/// 为什么单独建模而不是塞进 [Stop]：这是**线路方向 × 站序**的属性，不是站点
/// 的属性。同一条公交线路上行 44 站里有 4 个换乘站，而另一条线路经过同一个
/// 地理位置的站**不一定**接同一条地铁（上游按各线路自己的站表给关联）。
/// 塞进 `Stop` 会逼我们做站点去重，而本版本没有站点主数据（见
/// `docs/DATA-CONTRACT.md` §2.6）。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dart:ui`（AGENTS.md R3）。颜色存
/// 六位十六进制字符串，交给 UI 层转 `Color` —— 色值不属于 domain。
library;

/// 一条「这个站接哪条地铁」的记录。
///
/// 数据来自 CMD=103 响应顶层 `StationRelatedRouteName[]`
/// （`docs/PROTOCOL.md` §3.4）。**不得**按站名或坐标邻近去推测：实测
/// 「贵州大学」公交站与地铁 3 号线「贵州大学（地铁站）」相距 720 m，
/// 同名不同址，按名字猜会把换乘标志挂到错站（AGENTS.md R2）。
final class MetroLink {
  const MetroLink({
    required this.stationSequence,
    required this.metroLine,
    required this.metroColor,
  });

  /// 该公交站在这条线路方向上的站序，**1 基**，与 `route_stops.sequence`、
  /// 展示用的「第 N 站」同口径。
  ///
  /// 打包侧已把上游 0 基的 `stationindex` 换成 `data[].stationOrder`，因为
  /// 数组下标与站序不保证相等（实测 248 路上恰好相等，但没有保证）。
  final int stationSequence;

  /// 地铁线路短名，形如 `3号线`（**不是**包内线路名 `地铁3号线`）。
  ///
  /// 保留上游短名：标志上只画得下「3号线」三个字，且「地铁」二字在换乘
  /// 标志上是冗余的（颜色与 logo 已经说明它是地铁）。
  final String metroLine;

  /// 地铁官方色，六位十六进制（如 3 号线 `f11b04` 红）。
  ///
  /// 用城市的官方线色而不是我们的五色线路板：地铁色是城市标识，改了用户
  /// 认不出。空串表示上游没给颜色，UI 用中性色兜底。
  final String metroColor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetroLink &&
          other.stationSequence == stationSequence &&
          other.metroLine == metroLine &&
          other.metroColor == metroColor);

  @override
  int get hashCode => Object.hash(stationSequence, metroLine, metroColor);

  @override
  String toString() => 'MetroLink(seq: $stationSequence, $metroLine)';
}

/// 按站序分组的便捷视图。
///
/// 一个公交站可以同时接两条地铁（如「喷水池」接 1 号线与 2 号线），所以
/// 值是**列表**而不是单条。
Map<int, List<MetroLink>> groupMetroLinksBySequence(List<MetroLink> links) {
  final Map<int, List<MetroLink>> grouped = <int, List<MetroLink>>{};
  for (final MetroLink link in links) {
    grouped.putIfAbsent(link.stationSequence, () => <MetroLink>[]).add(link);
  }
  return grouped;
}
