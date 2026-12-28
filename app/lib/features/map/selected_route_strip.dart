// 已选线路条：地图上那几条线，在图上一一对应。
//
// 2026-11-17 重构时从 `route_legend.dart` 改名而来，并换了摆法：原来的图例
// 是竖排若干行（色块 + 线路号 + 全名 + 星标），只有在「面板」里放得下；
// 现在它横排在搜索框下面，所以必须扁平成一行可横向滑动的小块。
//
// 保留的语义（`docs/MAP.md` §4.3）：
// - 色块显示的就是该线路此刻实际用的颜色（`RouteColorAssignment.colorOf`），
//   不另算一遍，免得条上的颜色与地图上的线不一致；
// - 撞色时"第 2 条起改用同色系深色变体"由配色表负责，这里只负责显示。
//
// 星标的两条规则不变（AGENTS.md R2）：
// - `isFavorite` / `onToggleFavorite` 同时非 null 才画星标 —— 收藏功能没接上时
//   宁可没有按钮，也不画一个点了没反应的空星；
// - 星标的亮灭由调用方按「线路 + 当前焦点站」判定，不看「这条线有没有收藏」。
library;

import 'package:flutter/material.dart';

import '../../domain/entities/route_direction.dart';
import 'route_labels.dart';
import '../shared/map/layers/route_layer_manager.dart';

/// 已选线路条：一行色块 + 线路号 + 星标，可横向滚动。
class SelectedRouteStrip extends StatelessWidget {
  const SelectedRouteStrip({
    super.key,
    required this.routes,
    required this.colors,
    this.isFavorite,
    this.onToggleFavorite,
    this.onOpenSelector,
    this.maxWidth,
  });

  /// 与地图上完全相同的线路顺序。
  final List<RouteDirection> routes;

  /// 配色分配；为 `null` 或取不到颜色时用中性灰，与图层内的回落一致。
  final RouteColorAssignment? colors;

  /// 这条线路方向**当前收藏键**是否已收藏。`null` = 收藏功能未接入。
  final bool Function(RouteDirection route)? isFavorite;

  /// 点星标时回调。与 [isFavorite] 同时提供才渲染星标。
  final void Function(RouteDirection route)? onToggleFavorite;

  /// 点末尾的「＋」时回调（打开线路面板）。`null` = 不显示该按钮。
  final VoidCallback? onOpenSelector;

  /// 横向最大宽度。`null` = 跟随父级（浮层里通常是屏幕宽减去两侧边距）。
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    if (routes.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    // 同一个线路号出现两次（上下行）时必须可区分，与选择面板用同一套规则。
    final labelCounts = <String, int>{};
    for (final RouteDirection route in routes) {
      labelCounts.update(route.route.displayName, (count) => count + 1, ifAbsent: () => 1);
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth ?? double.infinity),
      child: Material(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        elevation: 2,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: <Widget>[
                for (final RouteDirection route in routes)
                  _StripChip(
                    color: colors?.colorOf(route.key) ?? const Color(0xFF757575),
                    label: disambiguatedRouteLabel(
                      route.route.displayName,
                      duplicated: (labelCounts[route.route.displayName] ?? 0) > 1,
                      toward: route.stops.isEmpty ? null : route.stops.last.name,
                    ),
                    routeName: route.route.name,
                    favorite: isFavorite?.call(route),
                    onToggleFavorite: onToggleFavorite == null || isFavorite == null
                        ? null
                        : () => onToggleFavorite!(route),
                  ),
                if (onOpenSelector != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '继续添加线路',
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: onOpenSelector,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StripChip extends StatelessWidget {
  const _StripChip({
    required this.color,
    required this.label,
    required this.routeName,
    this.favorite,
    this.onToggleFavorite,
  });

  final Color color;
  final String label;

  /// 带「路」的请求值，只做 tooltip：`Route.name` 与 `displayName` 的差别
  /// 对用户没意义，但排查时有用。
  final String routeName;

  /// `null` = 收藏功能未接入（不渲染星标）。
  final bool? favorite;

  /// `null` = 不渲染星标。
  final VoidCallback? onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 16,
            height: 4,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: '$routeName · ${label.trim()}',
            child: Text(label, style: theme.textTheme.labelLarge),
          ),
          if (favorite != null && onToggleFavorite != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              iconSize: 18,
              tooltip: favorite! ? '取消收藏' : '收藏这条线路',
              onPressed: onToggleFavorite,
              icon: Icon(favorite! ? Icons.star : Icons.star_border, color: color),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
