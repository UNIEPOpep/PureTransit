/// 按钮。`docs/UI-DESIGN.md` §6.3。
///
/// 三个原语共用同一套「变体 × 色调 × 尺寸」解析（[ToneResolver]），
/// 所以「危险按钮长什么样」只有一处定义。
///
/// 刻意**没有** `isPrimary` 这类布尔参数：变体用 [Variant] 枚举表达，
/// 布尔开关只能表达两态，第三个变体出现时就要加第二个布尔（§6.4 明确禁止）。
library;

import 'package:flutter/material.dart';

import '../foundation/tone_resolver.dart';
import '../foundation/vocabulary.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 文字按钮。
class BusButton extends StatelessWidget {
  const BusButton({
    required this.label,
    required this.onPressed,
    this.variant = Variant.filled,
    this.tone = Tone.accent,
    this.size = Size.medium,
    this.loading = false,
    this.expand = false,
    this.leading,
    this.trailing,
    super.key,
  });

  /// 文字。
  final String label;

  /// 点击。`null` 表示禁用（会自动切到 [Tone.disabled]）。
  final VoidCallback? onPressed;

  /// 变体。
  final Variant variant;

  /// 色调。
  final Tone tone;

  /// 尺寸。
  final Size size;

  /// 加载中：显示转圈、吞掉点击、仍朗读 label。
  final bool loading;

  /// 是否撑满可用宽度。
  final bool expand;

  /// 前图标。
  final Widget? leading;

  /// 后图标。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !loading;
    final Tone effectiveTone = enabled ? tone : Tone.disabled;
    final ToneColors colors = ToneResolver.resolve(context.colors, effectiveTone, variant);

    final EdgeInsets padding = EdgeInsets.symmetric(
      horizontal: size.horizontalPadding,
      vertical: (size.minHeight - 24) / 2,
    );

    final Widget content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (loading)
          SizedBox(
            width: size.iconSize,
            height: size.iconSize,
            child: CircularProgressIndicator(
              strokeWidth: AppStrokes.focus,
              color: colors.foreground,
            ),
          )
        else if (leading != null)
          IconTheme(
            data: IconThemeData(size: size.iconSize, color: colors.icon),
            child: leading!,
          ),
        if (loading || leading != null) kGapSm,
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // 字号只从字阶取，绝不写字面量（§6.2 规则 5）。
            // small 用 `label`（13/18），medium/large 用 `bodyStrong`（15/22）。
            style: (size == Size.small ? context.type.label : context.type.bodyStrong).copyWith(
              color: colors.foreground,
            ),
          ),
        ),
        if (trailing != null) ...<Widget>[
          kGapSm,
          IconTheme(
            data: IconThemeData(size: size.iconSize, color: colors.icon),
            child: trailing!,
          ),
        ],
      ],
    );

    return _Shell(
      colors: colors,
      size: size,
      variant: variant,
      expand: expand,
      semanticLabel: loading ? '$label，加载中' : label,
      onTap: enabled ? onPressed : null,
      child: Padding(padding: padding, child: content),
    );
  }
}

/// 图标按钮。
///
/// `semanticLabel` **必填**：只有图标的按钮在读屏里完全是哑的。
class BusIconButton extends StatelessWidget {
  const BusIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.variant = Variant.ghost,
    this.tone = Tone.neutral,
    this.size = Size.medium,
    this.selected = false,
    super.key,
  });

  /// 图标。
  final Widget icon;

  /// 读屏标签（必填）。
  final String semanticLabel;

  /// 点击。
  final VoidCallback? onPressed;

  /// 变体。
  final Variant variant;

  /// 色调。
  final Tone tone;

  /// 尺寸。
  final Size size;

  /// 选中态（例如收藏星）。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;
    final ToneColors colors = selected
        ? ToneResolver.selected(context.colors)
        : ToneResolver.resolve(context.colors, enabled ? tone : Tone.disabled, variant);

    return _Shell(
      colors: colors,
      size: size,
      variant: selected ? Variant.filled : variant,
      expand: false,
      semanticLabel: selected ? '$semanticLabel，已选中' : semanticLabel,
      onTap: enabled ? onPressed : null,
      square: true,
      child: IconTheme(
        data: IconThemeData(size: size.iconSize, color: colors.icon),
        child: icon,
      ),
    );
  }
}

/// 按钮外壳：背景 / 描边 / 圆角 / 尺寸 / 语义。
class _Shell extends StatelessWidget {
  const _Shell({
    required this.colors,
    required this.size,
    required this.variant,
    required this.expand,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.square = false,
  });

  final ToneColors colors;
  final Size size;
  final Variant variant;
  final bool expand;
  final String semanticLabel;
  final VoidCallback? onTap;
  final Widget child;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final bool hasBorder = variant == Variant.outlined;
    Widget box = Container(
      height: size.minHeight,
      width: square ? size.minHeight : null,
      constraints: expand
          ? const BoxConstraints(minWidth: double.infinity)
          : const BoxConstraints(),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: AppRadiiShape.pill,
        border: hasBorder ? Border.all(color: colors.border, width: AppStrokes.hairline) : null,
      ),
      alignment: Alignment.center,
      child: child,
    );

    if (expand) {
      box = SizedBox(width: double.infinity, child: box);
    }

    return BusPressable(
      semanticLabel: semanticLabel,
      // 按钮的读屏标签就是 `semanticLabel` 一处。关掉子语义合并，否则内部的
      // `Text(label)` 会再拼一遍，读屏念成「确 定 确 定」；同时子节点上的
      // 点击动作也不会被并进来（禁用时不该有 tap 动作）。
      excludeSemantics: true,
      onTap: onTap,
      minSize: size.minHeight,
      borderRadius: AppRadiiShape.pill,
      // Chip/按钮的高亮用表面色，避免在实心按钮上叠出一层怪色。
      pressedBackground: variant == Variant.filled ? null : context.colors.surfaceMuted,
      child: box,
    );
  }
}

/// 水平内边距常量，供按钮以外的原语复用同一节奏。
const EdgeInsets kButtonPaddingMedium = EdgeInsets.symmetric(
  horizontal: AppSpacing.lg,
  vertical: AppSpacing.md,
);

/// 小号按钮尺寸常量，避免调用方手算。
const double kButtonHeightSmall = 32;
