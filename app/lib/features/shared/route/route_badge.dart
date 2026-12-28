// 线路号徽标。`docs/UI-DESIGN.md` §5.2 末段。
//
// **2026-12-12 改配色**（用户 m17337：「黑灰色」）：原来是
// `surfaceMuted` 灰底 + `textPrimary` 近黑字，于是首页整页只有黑灰两级。
// 现在改成 `inkContainer` 浅蓝底 + `ink` 品牌靛蓝字 —— 这两个 token
// `docs/UI-DESIGN.md` §5.1 早就定义了（8.12:1 对比度），但全仓库没有一处
// 用过，等于白定义。对照 trackr 同一台真机：它的线路徽标正是浅蓝底深蓝字。
//
// 注意这**不是**「徽标随线路分色」：分色只发生在地图线条上（`§5.2`）。
// 所有徽标同一个强调色，线路身份仍靠文字，与改动前一致。
//
// 这个组件存在的意义是让所有出现线路号的地方（收藏卡、搜索行、站点详情、
// 地图图例）走同一个排版，而不是各自用 `Text(routeName, style: ...)`。

import 'package:flutter/material.dart';

import '../../../design_system/theme/theme_context.dart';
import '../../../design_system/tokens/radii.dart';
import '../../../design_system/tokens/spacing.dart';
import '../../../design_system/tokens/strokes.dart';

/// 线路号徽标。
///
/// [routeName] 是上游线路名（如 `1路`、`B258路`），**原样显示**：上游可能给出
/// 带前缀的编号，去掉前缀会让用户在下车时认错车。
class RouteBadge extends StatelessWidget {
  const RouteBadge({required this.routeName, this.compact = false, super.key});

  /// 线路名。
  final String routeName;

  /// 紧凑档：用于列表行内（高 24、`badge` 字阶）。
  ///
  /// 用枚举语义的布尔而非 `size: Size.small`：徽标的两种尺寸只由「在卡片标题里」
  /// 还是「在列表行里」决定，与按钮的 Size 档不是同一个概念轴。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '线路 $routeName',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpacing.sm : AppSpacing.md,
          vertical: compact ? 2 : AppSpacing.xs,
        ),
        constraints: const BoxConstraints(minWidth: AppSizes.vehiclePillHeight),
        decoration: BoxDecoration(
          // 品牌强调色容器（浅蓝）。不描边：浅蓝底本身与页面底已经分得开，
          // 再加一圈灰边会让徽标显脏（trackr 也没有边）。
          color: context.colors.inkContainer,
          borderRadius: AppRadiiShape.allSm,
        ),
        child: Text(
          routeName,
          style: (compact ? context.type.badge : context.type.bodyStrong).copyWith(
            color: context.colors.ink,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// 线路颜色小方块。用在地图图例与「线路对比」面板里。
///
/// 与 [RouteBadge] 是两个东西：徽标标识**线路身份**（文字），色块标识
/// **本次地图分派给它的颜色**（`§5.2` 的 5 槽位 + 深色变体）。
class RouteSwatch extends StatelessWidget {
  const RouteSwatch({required this.color, this.size = AppSizes.iconSmall, super.key});

  /// 分派给该线路的颜色。
  final Color color;

  /// 边长。
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadiiShape.allXs,
        border: Border.all(color: context.colors.mapCasing, width: AppStrokes.hairline),
      ),
    );
  }
}
