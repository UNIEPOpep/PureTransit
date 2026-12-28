// 收藏卡的文案组装。纯 Dart 纯函数，`docs/UI-DESIGN.md` §4.1。
//
// 为什么单独拆一层：卡片的每一行都是「有就写、没有就不写」，而「没有」有
// 三种完全不同的原因 —— 索引里查不到、用户没选候车站、收藏的是整条线路。
// 三种在界面上必须分得开（R2），但 Widget 里写 switch 会变成一坨条件拼接，
// 没法单测。这里全部返回 `String?`，`null` 就是「这一行不出现」。
//
// 另一个理由是可复用：地图页的收藏浮层（`features/favorites/`）与首页面板
// （`features/home/`）画的是同一张卡，文案只能有一份。

import '../../../domain/entities/direction.dart';
import '../../../domain/entities/favorite.dart';
import 'direction_label.dart';
import 'terminus_index.dart';

/// 一张收藏卡要显示的内容。
///
/// 每一段都可能是 `null`（不显示），除了 [title]。
final class FavoriteCardContent {
  const FavoriteCardContent({required this.title, this.endpoints, this.station, this.routeMeta});

  /// 主标题：线路名（`248路`）或站名。
  final String title;

  /// 副标题一：`龙洞堡客站 → 宾阳大道（中）`。
  ///
  /// 只有方向收藏、且索引里查得到这条线时才非空。
  final String? endpoints;

  /// 副标题二：`明珠大道 · 第 12 站`。没选候车站时是 `null`。
  ///
  /// 方向收藏才有。查得到站序但查不到站名时只写站序；两者都查不到而用户
  /// 确实选过站，就只写「第 N 站」——**不**把站序丢掉。
  final String? station;

  /// 整线收藏的补充信息：`首班 06:30 · 末班 20:00`。
  ///
  /// 上游没给 `firstLast` 时是 `null`（不写「首末班未知」占位）。
  final String? routeMeta;
}

/// 组装一张收藏卡的文案。
///
/// [termini] 为 `null` 表示宿主没有线路数据（不是「查过没查到」），此时
/// 不写起终点、不写站名 —— 但**仍然**写用户选过的站序，因为那来自收藏
/// 记录本身，不依赖静态包。
String favoriteCardTitle(Favorite favorite) => favorite.displayName;

FavoriteCardContent favoriteCardContent(Favorite favorite, {TerminusIndex? termini}) {
  final FavoriteKey key = favorite.key;
  final Direction? direction = key.direction;

  // 整线收藏：没有方向，起终点与站序都无从谈起；能补的是首末班，
  // 但它不在 `Favorite` 里（README §4.1 的 route 分支），故留空。
  if (direction == null) {
    return FavoriteCardContent(title: favorite.displayName);
  }

  final String? origin = termini?.originOf(key.targetId, direction);
  final String? terminus = termini?.terminusOf(key.targetId, direction);
  final String? endpoints = (origin == null || terminus == null) ? null : '$origin → $terminus';

  // 站序来自收藏记录；站名来自静态包。两者来源不同，所以分别判定。
  final int? sequence = key.stationSequence;
  final String? stationName = sequence == null
      ? null
      : termini?.stopNameAt(key.targetId, direction, sequence);
  // 没选候车站时这一行不出现：卡片还会给一行「点击选择候车站」的动作提示，
  // 两行都在说同一件事，会把起终点挤成省略号。
  final String? station = switch ((sequence, stationName)) {
    (null, _) => null,
    (final int seq, final String name) => '$name · 第 $seq 站',
    (final int seq, null) => '第 $seq 站',
  };

  return FavoriteCardContent(title: favorite.displayName, endpoints: endpoints, station: station);
}

/// 还没关联到候车站时的动作提示：`docs/UI-DESIGN.md` §4.1 要求这一类收藏
/// 「只显示『点击选择方向/候车站』，不得伪造双班 ETA」。
///
/// 整线收藏没有方向，能选的是方向；方向收藏缺的是站。两者分开说，
/// 用户才知道点进去要补什么。
String favoriteNotLinkedHint(Favorite favorite) =>
    favorite.key.direction == null ? '点击选择方向' : '点击选择候车站';

/// 方向收藏的副标题兜底：起终点查不到时退回「方向 X / 方向未知」。
///
/// 与 [favoriteCardContent] 的分工：那边给的是「有起终点就画起终点」，
/// 这里的产物**永远非空**，用于读屏标签与紧凑行（对比行、搜索结果），
/// 它们没有第二行的余地。
String favoriteDirectionLabel(Favorite favorite, {TerminusIndex? termini}) {
  final Direction? direction = favorite.key.direction;
  if (direction == null) return '';
  final String? terminus = termini?.terminusOf(favorite.key.targetId, direction);
  return directionTowardLabel(terminus);
}
