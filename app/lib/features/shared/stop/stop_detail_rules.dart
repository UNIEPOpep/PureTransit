// 站点详情页的两条纯规则：站台标题怎么拼、对比选择能勾几条。
// `docs/UI-DESIGN.md` §4.4「多个物理站台」与「选择对比」。
//
// 为什么单独成文件、且不 import Flutter：这两条都要能被 `package:test`
// 直接覆盖（标题拼接、勾选上限与「已在对比中的也算」的边界），而 Widget
// 测试跑一条这样的规则要 pump 整页地图与 ETA 控制器。纯函数能一次钉住
// 全部边界，页面只负责把结果画出来。
//
// 放在 `features/shared/stop/` 而不是 `features/stop_detail/`：架构测试对
// `features/shared/` 完全豁免跨 feature 引用，而站点详情的对比选择需要
// 与 `features/compare/` 的 `CompareRoute`、以及 `features/map` 的图层
// 同处一处。住进 shared 后两边都能用，不必互相 import。

import '../../../domain/entities/compare_route.dart';
import '../../../domain/entities/route_direction.dart';
import '../../../domain/policies/compare_limit.dart';
import '../route/terminus_index.dart';

/// 站台分组标题。
///
/// 单站台时不写标题（页面直接不画），多站台时按设计稿给
/// 「站台 · 往 X / Y 方向」：站名本身已经在 AppBar 上，标题里重复一次只会
/// 让两行字长得一样。
///
/// 终点站名一个都取不到（静态包缺站序）时**不编造方向**，只写站名 ——
/// 写「往 方向」比不写更糟（AGENTS.md R2）。
String platformHeaderLabel({
  required String stopName,
  required Iterable<RouteDirection> lines,
  required TerminusIndex? termini,
}) {
  final List<String> toward = <String>[];
  for (final RouteDirection route in lines) {
    if (termini == null) break;
    final String? name = termini.terminusOf(route.route.id, route.direction);
    final String trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) continue;
    if (toward.contains(trimmed)) continue;
    toward.add(trimmed);
  }
  if (toward.isEmpty) return stopName;
  return '$stopName · 往 ${toward.join(' / ')} 方向';
}

/// 对比选择里「还能不能再勾一条」的判定。
///
/// [selected] 是当前勾选的条数（**包含**已经持久化在对比表里的那些 ——
/// 设计稿 §4.4 明写「已在对比中的线路也计入」），[total] 是当前对比表里
/// 已有的条数。
///
/// 两种「满了」必须分开表达：
/// - 本次勾选已到上限 → 不能再勾，但取消勾选仍然有效；
/// - 对比表本身已满 → 一条都勾不了，连「已在对比中」的那些也不该被
///   当成「还能再加」。
bool canSelectMore({required int selected, required int total}) {
  if (total >= maxCompareRoutes) return false;
  return selected < maxCompareRoutes;
}

/// 已勾选 + 已在对比表中的合计数。
///
/// 页面用它算「在地图上对比（n）」的 n 与上限判定。**去重**是刻意的：
/// 一条线路既在对比表里又出现在本页经停列表里时，只能算一次，否则
/// 4 条已对比 + 1 条新勾会报「5/5 满」而实际只有 4 条。
int compareSelectionCount({
  required List<CompareRoute> existing,
  required Set<String> selectedKeys,
}) {
  final Set<String> keys = <String>{
    for (final CompareRoute route in existing) route.key.value,
    ...selectedKeys,
  };
  return keys.length;
}
