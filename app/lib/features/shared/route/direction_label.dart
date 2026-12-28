// 方向文案。`docs/UI-DESIGN.md` §6.4 的纯函数层之一（要求 100% 单测）。
//
// 为什么从 `features/map/route_labels.dart` 挪到这里：收藏页、站点详情、搜索
// 结果、线路详情都要说方向，而 §6.2 规定 feature 之间不得互相
// import。放在 `features/shared/` 才能四处共用；`features/map/route_labels.dart`
// 保留为一个 re-export，旧调用点不用改。
//
// **为什么不再用「上行/下行」**：那是上游 `upperOrDown` 的编号（`DATA-CONTRACT.md`
// §2.6、`GLOSSARY.md:16`），不是地理方向，也不是乘客的语言。3 路的「上行」
// 可能一路往南。用户看到两个方向必须能分清「这班车往哪开」，而「上行」两个字
// 回答不了这个问题。所以改成用**该方向的终点站**命名（「方向 黄山冲」）——
// 终点站是上游 `buslines[].to` 给的事实（`DATA-CONTRACT.md` §2.6.3），
// 不是我们推断的（AGENTS.md R2）。
//
// 纯 Dart：不 import `flutter/*`（纯函数层要能在纯 Dart VM 里断言）。

import '../../../domain/entities/direction.dart';

/// 终点站未知时的方向文案。
///
/// 不用「上行/下行」兜底：那是把上游编号当成用户答案。宁可承认不知道
/// （`DATA-CONTRACT.md` §2.6.3 说 `to` 可能缺失），也不给一个乘客读不懂的
/// 结论（AGENTS.md R2）。
const String unknownDirectionLabel = '方向未知';

/// 方向的用户文案。
///
/// [toward] 是该方向的终点站名（上游 `buslines[].to` / 站表末站）。
/// 空串与 `null` 同义：都没有可用终点站。
String directionTowardLabel(String? toward) {
  if (toward == null) return unknownDirectionLabel;
  final String trimmed = toward.trim();
  if (trimmed.isEmpty) return unknownDirectionLabel;
  return '方向 $trimmed';
}

/// 紧凑方向文案：「往 X」。
///
/// 用在**列表行内**（首页附近的线路方向、站点详情的经停行）—— 那里横向空间
/// 只有半行，`方向 X` 的服务语「方向」二字占掉一个半汉字，「往 X」更短，
/// 也仍是乘客自己的说法（掌上公交的站台徽标同样写「往 青岩」）。
///
/// 与 [directionTowardLabel] 的关系：语义完全相同，只是去掉「方向」这个
/// 说明性前缀；**未知时仍退回 [unknownDirectionLabel]**，不编一个方向名（R2）。
String directionTowardShortLabel(String? toward) {
  if (toward == null) return unknownDirectionLabel;
  final String trimmed = toward.trim();
  if (trimmed.isEmpty) return unknownDirectionLabel;
  return '往 $trimmed';
}

/// 线路号 + 可选的方向后缀。
///
/// [duplicated] 为真表示同一个线路号在这一批线路里出现了不止一次（同一条线的
/// 上行与下行是两个独立实体：站序不同、站数不同）。此时只写「3」会让用户看到
/// 两个一模一样的选项，无法判断点哪个。
///
/// [toward] 是终点站名。**只有它确实能把两个方向区分开时才加后缀**：
/// 环线的首末站同名（`DATA-CONTRACT.md` §2.6.3），此时后缀反而是两条一样的
/// 文案，不如不加 —— 剩下的区分交给点击后的站序（§4.5「查看站序」）。
String disambiguatedRouteLabel(String label, {required bool duplicated, required String? toward}) {
  if (!duplicated) return label;
  final String suffix = directionTowardLabel(toward);
  if (suffix == unknownDirectionLabel) return label;
  return '$label $suffix';
}

/// 一批线路里，同号线路的两个方向是否共享同一个终点站（环线）。
///
/// 供调用方决定后缀是否真能区分：`true` 表示「加了后缀也分不开」。
bool sharesTerminus(List<String?> towardNames) {
  final List<String> known = <String>[
    for (final String? name in towardNames)
      if (name != null && name.trim().isNotEmpty) name.trim(),
  ];
  return known.length > 1 && known.toSet().length == 1;
}

/// 上游方向编号 → 是否可识别。仅供日志与排查，**不得**用于用户文案。
///
/// 保留它是为了让「上游给了什么」与「我们给用户看什么」保持可追溯：
/// 排查时能确认某个方向确实来自 `upperOrDown`，而不是我们编的。
String directionDebugLabel(Direction direction) => switch (direction) {
  Direction.upper => 'upper',
  Direction.down => 'down',
};
