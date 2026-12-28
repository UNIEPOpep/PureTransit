// 首页收藏行（trackr 式通栏行）。
//
// 与 `HomePanel` 里的 [FavoriteTile] 的区别只在**排布**，不在语义：
// 面板里那一版是卡片（左徽标 + 中两行 + 卡片留白），首屏信息流里这一版是
// 通栏行（徽标 + 左文 + 右对齐的 ETA），行与行之间一条分隔线。
//
// 为什么右对齐 ETA 单独一列：trackr 的首页扫读路径是「先看车牌/线路，
// 再往右看还要多久」。把分钟数混在左列第三行里，用户得逐行读文字才找得到
// 数字 —— 那是列表的读法，不是「一眼看下一班」的读法。
//
// 文案一律复用 [FavoriteTile.etaLines]：同一块数据在面板与首屏不能有
// 两套说法（`docs/ERRORS.md` §2.3）。
library;

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/entities/favorite.dart';
import '../favorites/favorites_controller.dart';
import '../shared/route/terminus_index.dart';
import '../shared/route/favorite_card_content.dart';
import '../shared/route/route_badge.dart';
import 'home_panel.dart' show FavoriteEtaLines, FavoriteTile;

/// 首屏的一条收藏。
class FavoriteFeedTile extends StatelessWidget {
  const FavoriteFeedTile({
    required this.favorite,
    required this.state,
    this.termini,
    this.onTap,
    super.key,
  });

  final Favorite favorite;
  final FavoriteEtaState state;
  final TerminusIndex? termini;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final FavoriteCardContent content = favoriteCardContent(favorite, termini: termini);
    final FavoriteEtaLines eta = FavoriteTile.etaLines(state, favorite: favorite);

    // 读屏按看得见的顺序念，空项不拼（否则会出现「248路，，6 分钟」）。
    final String semantic = <String>[
      favorite.displayName,
      if (content.endpoints case final String endpoints) endpoints,
      if (content.station case final String station) station,
      ...eta.readAloud,
    ].join('，');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BusPressable(
          onTap: onTap,
          semanticLabel: semantic,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (favorite.key.kind != FavoriteKind.stop) ...<Widget>[
                  RouteBadge(routeName: favorite.displayName, compact: true),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        content.endpoints ?? content.title,
                        style: context.type.bodyStrong,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (content.station case final String station) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          station,
                          style: context.type.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (eta.secondary case final String secondary) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          secondary,
                          style: context.type.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (eta.primary case final String primary) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  // 未关联候车站时这一格是动作提示而不是分钟数：用 ETA 的
                  // 大字阶会把「点击选择候车站」画成整行最响的一句话（真机
                  // 2026-12-17 实测，把起终点挤成了省略号）。
                  Text(
                    primary,
                    style: switch (state) {
                      FavoriteEtaNotLinked() => context.type.caption.copyWith(
                        color: context.colors.textSecondary,
                      ),
                      _ => context.type.etaInline,
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const Divider(height: 1, thickness: 1),
      ],
    );
  }
}
