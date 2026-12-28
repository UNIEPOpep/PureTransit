// 收藏列表的展示层。见 `docs/ai/TASKS.md` T3.2、`docs/PRODUCT.md:42`（P1）、
// `docs/ROADMAP.md:92`（「首页显示收藏线路的下一班，无需点击」）。
//
// 本文件只负责「把控制器里的三态渲染成人能读懂的字」，不做任何数据判断：
// 排序在 `domain/policies/favorite_order.dart`，取数在控制器与用例里。
//
// 两条必须守住的展示规则（AGENTS.md R2 / R6）：
// 1. `Failure` 只拼 `message` + `hint`，**永远不碰 `raw`** —— `raw` 是上游原文，
//    即使已被 `redact()` 过也不该出现在列表里。
// 2. 「还没关联到线路」「该站不属于这个方向」「上游说这一站现在没车」是三件
//    不同的事，不能都显示成「暂无预测」。前两者是我们不知道问哪一站 / 问了
//    但问错了站，后者才是上游真的没给预测（`docs/ETA.md` §5.2 / §5.3）。
library;

import 'package:flutter/material.dart';

import '../../core/error/failure.dart';
import '../../domain/entities/arrival_estimate.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/stop_eta.dart';
import '../shared/route/terminus_index.dart';
import 'favorite_labels.dart';
import 'favorites_controller.dart';

/// 收藏列表。
///
/// [maxItems] 非空时只显示前几条（首屏用，避免面板把地图盖住），其余用
/// 「还有 N 条」提示；此时不隐藏任何一条的真实状态，只是不给它位置。
class FavoritesView extends StatelessWidget {
  const FavoritesView({
    super.key,
    required this.controller,
    this.termini,
    this.maxItems,
    this.shrinkWrap = true,
    this.scrollable = true,
  });

  final FavoritesController controller;

  /// 线路方向 → 终点站名的查表。`null` = 宿主没有线路数据（只写「线路方向」）。
  final TerminusIndex? termini;

  /// 最多显示几条。`null` = 全部。
  final int? maxItems;

  /// 列表按内容高度收缩；嵌在外层滚动容器里时必须为 `true`。
  final bool shrinkWrap;

  /// 是否自己滚。`false` = 交给外层滚动容器。
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        // 首次读取期间显式说「正在读」，而不是先闪一下空态再跳出来：
        // 空态是结论（确实没有收藏），此刻还没有结论。
        if (controller.loading && controller.favorites.isEmpty) {
          return const _Notice(icon: Icons.hourglass_bottom, text: '正在读取收藏…');
        }
        final List<Favorite> all = controller.favorites;
        if (all.isEmpty) {
          // 还没读过库就说「还没有收藏」，是把「不知道」说成「没有」（R2）。
          // 入口层若不注入仓储（[FavoritesController] 也就没被创建过），
          // 这档正是首屏的真实状态：没有收藏功能可用。
          if (!controller.hasLoaded) {
            return const _Notice(icon: Icons.star_border, text: '收藏功能尚未接入本地数据库，首屏暂时无法显示下一班。');
          }
          return const _Notice(icon: Icons.star_border, text: '还没有收藏。收藏的线路与站点会出现在这里，首屏直接显示下一班。');
        }
        final int shown = maxItems == null
            ? all.length
            : (all.length > maxItems! ? maxItems! : all.length);
        final List<Favorite> visible = all.sublist(0, shown);
        // 收藏条数没有上限（用户可以收藏很多条），所以列表本身要能滚。
        // 之前这里是裸 `Column`：它只会按内容自然高度铺开，父级给的高度
        // 不够时就是渲染层的黄黑溢出条（360x640 + 3 条收藏实测溢 44dp）。
        // `shrinkWrap` 让「只有一两条」时面板仍按内容收缩，不会撑成空盒子。
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView.builder(
                shrinkWrap: shrinkWrap,
                physics: scrollable ? null : const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: visible.length,
                itemBuilder: (BuildContext context, int index) => _FavoriteTile(
                  favorite: visible[index],
                  state: controller.etaStateOf(visible[index].key),
                  termini: termini,
                  onRemove: () => controller.remove(visible[index].key),
                ),
              ),
            ),
            if (shown < all.length)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  '还有 ${all.length - shown} 条收藏',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            if (controller.lastFailure != null) ...[
              const SizedBox(height: 8),
              _Rejection(failure: controller.lastFailure!, onDismiss: controller.clearFailure),
            ],
          ],
        );
      },
    );
  }
}

/// 一条收藏。
class _FavoriteTile extends StatelessWidget {
  const _FavoriteTile({
    required this.favorite,
    required this.state,
    required this.termini,
    required this.onRemove,
  });

  final Favorite favorite;
  final FavoriteEtaState state;
  final TerminusIndex? termini;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final _EtaLine eta = _etaLine(state);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_kindIcon(favorite.key.kind), size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(favorite.displayName, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  favoriteSubtitle(favorite, termini: termini),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  eta.text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: eta.muted
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.onSurface,
                    fontWeight: eta.muted ? FontWeight.w400 : FontWeight.w600,
                  ),
                ),
                if (eta.note != null)
                  Text(
                    eta.note!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(onPressed: onRemove, icon: const Icon(Icons.star, size: 18), tooltip: '取消收藏'),
        ],
      ),
    );
  }
}

/// 一行 ETA 文案及其语气。
class _EtaLine {
  const _EtaLine(this.text, {this.note, this.muted = false});

  final String text;
  final String? note;

  /// 灰色 = 这不是一个预测值（未关联 / 查不到 / 不属于该方向）。
  final bool muted;
}

/// 把 ETA 三态翻译成一句人话。
///
/// 返回非 null 且 `muted == false` 时，[ _EtaLine.text ] 里一定有一个真实的
/// 分钟数，且它来自 `presentationOf`（`docs/ETA.md` §3.2 的四档文案：high 直接分钟、
/// medium 带区间、low 前加「约」且说明随预测依据、unavailable 是「暂无预测」）。
_EtaLine _etaLine(FavoriteEtaState state) {
  return switch (state) {
    // 没关联到「线路方向 + 站序」：我们根本不知道该问哪一站。
    // 这不是「暂无预测」，所以不能借用那句话。
    //
    // 2026-11-16 起站序由「收藏时地图上的焦点站」提供（`FavoriteKey.stationSequence`），
    // 所以这一支只剩两种情况：① 收藏时地图上没点过站；② 线路收藏（没有方向）。
    // 旧文案「线路数据尚未接入」容易让人以为要等数据包 —— 数据包早已接上，
    // 缺的是用户没选站，说清楚才找得到地方补救。
    FavoriteEtaNotLinked() => const _EtaLine(
      '未选择具体站点',
      note: '在地图上点一下要等的站，再收藏即可显示这一站的下一班',
      muted: true,
    ),
    // 还没查过。
    FavoriteEtaUnknown() => const _EtaLine('尚未查询', muted: true),
    // 查了，但该站不属于这个方向 —— `docs/ETA.md` §5.2 的 null 语义。
    // 地图上「不显示这一站」是对的；但这是一条用户亲手收藏的记录，
    // 从列表里凭空消失比说清楚更糟，所以这里如实说明原因，不给分钟数。
    FavoriteEtaKnown(eta: null) => const _EtaLine('该站不在这个线路方向上', muted: true),
    FavoriteEtaKnown(eta: final StopEta eta) => _knownLine(eta),
    FavoriteEtaFailed(failure: final failure) => _EtaLine(
      '暂时取不到（${failure.message}）',
      // 只拼 message + hint，绝不碰 raw（AGENTS.md R6）。
      note: failure.hint,
      muted: true,
    ),
  };
}

_EtaLine _knownLine(StopEta eta) {
  if (!eta.hasPrediction) {
    // `emptyLabel` 已按三态给出「首班未发车」/「暂无预测」，
    // 刻意不要把 `notDeparted` 说成「暂无实时数据」（R2）。
    return _EtaLine(eta.emptyLabel, muted: true);
  }
  final ArrivalEstimate next = eta.estimates.first;
  final EtaPresentation presentation = presentationOf(next);
  final int more = eta.estimates.length - 1;
  return _EtaLine(
    more > 0 ? '${presentation.headline} · 另有 $more 班' : presentation.headline,
    note: presentation.hasNote ? presentation.note : null,
  );
}

IconData _kindIcon(FavoriteKind kind) => switch (kind) {
  FavoriteKind.route => Icons.route,
  FavoriteKind.direction => Icons.swap_vert,
  FavoriteKind.stop => Icons.place_outlined,
};

/// 与 `features/map/route_selector.dart` 的 `_Notice` 同款。那边是私有类，
/// 跨特性不 import 其实现，故按同一视觉规格再写一份。
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// 与 `features/map/route_selector.dart` 的 `_Rejection` 同款。
class _Rejection extends StatelessWidget {
  const _Rejection({required this.failure, required this.onDismiss});

  final Failure failure;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? hint = failure.hint;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: theme.colorScheme.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hint == null ? failure.message : '${failure.message}（$hint）',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close, size: 18),
              tooltip: '知道了',
            ),
          ],
        ),
      ),
    );
  }
}
