// 收藏的展示文案。纯 Dart，可测（AGENTS.md R3）。
//
// **为什么不再写「上行/下行」**：那是上游 `upperOrDown` 的编号（`DATA-CONTRACT.md`
// §2.6、`GLOSSARY.md:16`），不是地理方向，也不是乘客的语言。方向收藏必须把
// 方向说出来（同一个 `targetId` 的上下行是两条不同的收藏），但正确的说法是
// **往哪个终点站开** —— 那是静态包里的事实（站表末站），不是我们推断的。
//
// 所以本文件依赖 `features/shared/route/` 的文案纯函数与终点站查表，而不是
// 自己再写一份「上行/下行」：两处实现迟早会漂（旧注释里的担心正是这个）。
library;

import '../../domain/entities/direction.dart';
import '../../domain/entities/favorite.dart';
import '../shared/route/direction_label.dart';
import '../shared/route/terminus_index.dart';

/// 收藏种类的名词。
String favoriteKindLabel(FavoriteKind kind) => switch (kind) {
  FavoriteKind.route => '线路',
  FavoriteKind.direction => '线路方向',
  FavoriteKind.stop => '站点',
};

/// 收藏条目的副标题：种类 +（方向收藏才有）终点站。
///
/// [termini] 是启动流程装配好的线路方向索引。传 `null` 表示「这个宿主没有
/// 线路数据」——此时方向收藏只写「线路方向」，**不写方向未知**：不是
/// 查过没查到，而是根本没得查（两种「不知道」要分开，R2）。
String favoriteSubtitle(Favorite favorite, {TerminusIndex? termini}) {
  final String kind = favoriteKindLabel(favorite.key.kind);
  final Direction? direction = favorite.key.direction;
  if (direction == null) return kind;
  final TerminusIndex? index = termini;
  // 没有索引 = 没得查，不是查不到。这一支不加任何方向字样。
  if (index == null) return kind;
  final String? toward = index.terminusOf(favorite.key.targetId, direction);
  return '$kind · ${directionTowardLabel(toward)}';
}
