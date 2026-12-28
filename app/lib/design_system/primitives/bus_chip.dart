/// 徽标与 Chip。`docs/UI-DESIGN.md` §6.3。
///
/// 两者视觉相近但**用途不同**，不合并：
/// - [BusBadge]：只读的信息块（线路号、方向、槽位），不可点，`tnum`。
/// - [BusChip]：可选的筛选块，有选中态，可点。
library;

import 'package:flutter/material.dart';

import '../foundation/tone_resolver.dart';
import '../foundation/vocabulary.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 只读徽标。线路号一律 `surfaceMuted` 底 + `textPrimary` 粗体（§5.2）。
class BusBadge extends StatelessWidget {
  const BusBadge({
    required this.label,
    this.tone = Tone.neutral,
    this.size = Size.small,
    this.leading,
    this.solid = false,
    super.key,
  });

  /// 文本。
  final String label;

  /// 色调。
  final Tone tone;

  /// 尺寸。
  final Size size;

  /// 前置图标。
  final Widget? leading;

  /// 实心（用 tone 的实心态）还是浅底。
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final ToneColors colors = ToneResolver.resolve(
      context.colors,
      tone,
      solid ? Variant.filled : Variant.text,
    );

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: size.minHeight * 0.66),
        padding: EdgeInsets.symmetric(
          horizontal: size == Size.small ? AppSpacing.sm : AppSpacing.md,
          vertical: AppSpacing.xs / 2 + 1,
        ),
        decoration: BoxDecoration(
          color: solid ? colors.background : context.colors.surfaceMuted,
          borderRadius: AppRadiiShape.allXs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (leading != null) ...<Widget>[
              IconTheme(
                data: IconThemeData(
                  size: size.iconSize,
                  color: solid ? colors.foreground : context.colors.textSecondary,
                ),
                child: leading!,
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // 小号用 `badge`（13/16 Bold tnum），大号升到 `bodyStrong`。
              style: (size == Size.small ? context.type.badge : context.type.bodyStrong).copyWith(
                color: solid ? colors.foreground : context.colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 可选 Chip。
class BusChip extends StatelessWidget {
  const BusChip({
    required this.label,
    this.selected = false,
    this.onTap,
    this.tone = Tone.accent,
    this.size = Size.small,
    this.leading,
    this.semanticLabel,
    super.key,
  });

  /// 文本。
  final String label;

  /// 选中态。
  final bool selected;

  /// 点击。`null` 表示只展示不可点。
  final VoidCallback? onTap;

  /// 选中时的色调。
  final Tone tone;

  /// 尺寸。
  final Size size;

  /// 前置图标。
  final Widget? leading;

  /// 读屏标签。默认用 `label` + 选中状态。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ToneColors colors = selected
        ? ToneResolver.resolve(context.colors, tone, Variant.filled)
        : ToneResolver.resolve(context.colors, tone, Variant.outlined);

    final Color textColor = selected ? colors.foreground : context.colors.textSecondary;

    final Widget body = Container(
      height: size.minHeight,
      padding: EdgeInsets.symmetric(horizontal: size == Size.small ? AppSpacing.md : AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: AppRadiiShape.pill,
        border: selected
            ? null
            : Border.all(color: context.colors.border, width: AppStrokes.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (leading != null) ...<Widget>[
            IconTheme(
              data: IconThemeData(size: size.iconSize, color: textColor),
              child: leading!,
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.label.copyWith(
              color: textColor,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) {
      return Semantics(
        label: semanticLabel ?? label,
        selected: selected,
        excludeSemantics: true,
        child: body,
      );
    }

    return BusPressable(
      semanticLabel: semanticLabel ?? label,
      onTap: onTap,
      selected: selected,
      minSize: AppSizes.minTouchTarget,
      borderRadius: AppRadiiShape.pill,
      child: body,
    );
  }
}
