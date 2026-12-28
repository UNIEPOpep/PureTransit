// 底部栏动作按钮（图标在上、文字在下）。
//
// 与 [BusButton] 的分工：`BusButton` 是**页面里的**按钮（有边框、有填充、
// 三种尺寸），本控件是**导航栏里的**动作（无边框、图标与文字竖排、主操作用
// 实心圆托起）。两者形状规则不同，硬塞进一个控件会变成一堆布尔开关
// （`docs/UI-DESIGN.md` §6.4 明令禁止）。
//
// 为什么需要它：掌上公交的线路页底部是「提醒 / 换向 / 地图（橙色大圆）/
// 反馈 / 更多」，五个入口平铺，中间那个是主操作。用三个 `BusButton` 画
// 出来是一排等重的描边按钮，视觉上分不出主次，也占不满 360dp 的宽度。

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import 'bus_pressable.dart';

/// 导航栏动作：图标在上、文字在下。
///
/// [emphasized] 为 `true` 时把图标托进一个实心圆并反白，用于「这一屏最想让
/// 人点的那个」。一屏最多一个（与 `Tone.accent` 同一条纪律）。
class BusRowAction extends StatelessWidget {
  const BusRowAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.emphasized = false,
    super.key,
  });

  /// 文字。读屏读它。
  final String label;

  /// 图标。`emphasized` 时会被染成圆底的反色。
  final Widget icon;

  /// 点击。`null` = 禁用，自动降到 `textMuted`。
  final VoidCallback? onPressed;

  /// 是否是这一屏的主操作。
  final bool emphasized;

  /// 图标区域高度。与 `AppSpacing.xl`（24）无关：它要能装下 40dp 的圆。
  static const double _badgeSize = 40;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;
    final Color iconColor = !enabled
        ? context.colors.textMuted
        : emphasized
        ? context.colors.onInk
        : context.colors.textSecondary;
    final Color labelColor = !enabled
        ? context.colors.textMuted
        : emphasized
        ? context.colors.textPrimary
        : context.colors.textSecondary;

    return BusPressable(
      semanticLabel: label,
      onTap: onPressed,
      minSize: 0,
      borderRadius: AppRadiiShape.allMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (emphasized)
              Container(
                width: _badgeSize,
                height: _badgeSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: enabled ? context.colors.ink : context.colors.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(color: iconColor, size: 22),
                  child: icon,
                ),
              )
            else
              SizedBox(
                height: _badgeSize,
                child: IconTheme.merge(
                  data: IconThemeData(color: iconColor, size: 20),
                  child: icon,
                ),
              ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              style: context.type.label.copyWith(color: labelColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
