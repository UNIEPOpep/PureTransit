/// 卡片与列表行。`docs/UI-DESIGN.md` §6.3。
library;

import 'package:flutter/material.dart';

import '../foundation/vocabulary.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 卡片。
///
/// 三种内容插槽 `header` / `body` / `footer` 是刻意拆开的：设计里卡片的
/// 上下两块要贴边（自己画分隔线），中间块才有内边距。用一个 `child`
/// 做不到，调用方会开始自己拼 `Column` + 内边距，节奏就不一致了。
class BusCard extends StatelessWidget {
  const BusCard({
    required this.body,
    this.header,
    this.footer,
    this.variant = Variant.filled,
    this.padding = const EdgeInsets.all(AppSpacing.cardPadding),
    this.onTap,
    this.semanticLabel,
    this.minHeight,
    super.key,
  });

  /// 主体（带内边距）。
  final Widget body;

  /// 顶部（贴边，自己负责内边距与分隔线）。
  final Widget? header;

  /// 底部（贴边）。
  final Widget? footer;

  /// 变体：`filled` 用 surface + 阴影；`outlined` 用 surface + 描边。
  final Variant variant;

  /// 主体内边距。
  final EdgeInsets padding;

  /// 整卡可点。给了它会包一层 [BusPressable]。
  final VoidCallback? onTap;

  /// 整卡可点时的读屏标签。
  final String? semanticLabel;

  /// 最小高度。
  final double? minHeight;

  @override
  Widget build(BuildContext context) {
    final bool outlined = variant == Variant.outlined;
    final Widget content = Container(
      constraints: minHeight == null
          ? const BoxConstraints()
          : BoxConstraints(minHeight: minHeight!),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadiiShape.allMd,
        border: outlined
            ? Border.all(color: context.colors.border, width: AppStrokes.hairline)
            : null,
        boxShadow: outlined ? null : context.shapes.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (header != null) header!,
          Padding(padding: padding, child: body),
          if (footer != null) footer!,
        ],
      ),
    );

    if (onTap == null) return content;

    return BusPressable(
      semanticLabel: semanticLabel ?? '卡片',
      onTap: onTap,
      minSize: 0,
      borderRadius: AppRadiiShape.allMd,
      child: content,
    );
  }
}

/// 列表行。最小高 56（§5.4）。
class BusListTile extends StatelessWidget {
  const BusListTile({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.dense = false,
    this.selected = false,
    this.enabled = true,
    this.divider = false,
    super.key,
  });

  /// 主标题。
  final String title;

  /// 副标题。
  final String? subtitle;

  /// 前置。
  final Widget? leading;

  /// 后置。
  final Widget? trailing;

  /// 点击。
  final VoidCallback? onTap;

  /// 长按。
  final VoidCallback? onLongPress;

  /// 紧凑：纵向 8 而不是 12，最小高降到 48。
  final bool dense;

  /// 选中态：底色 surfaceMuted + 标题加粗。
  final bool selected;

  /// 是否可交互。
  final bool enabled;

  /// 底部是否画 1dp 分隔线（缩进随 leading 存在与否）。
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final Color titleColor = enabled
        ? (selected ? context.colors.ink : context.colors.textPrimary)
        : context.colors.textMuted;

    final Widget row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.pageHorizontal,
        vertical: dense ? AppSpacing.sm : AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          if (leading != null) ...<Widget>[leading!, kGapMd],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (selected ? context.type.bodyStrong : context.type.body).copyWith(
                    color: titleColor,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.caption.copyWith(
                        color: enabled ? context.colors.textSecondary : context.colors.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[kGapMd, trailing!],
        ],
      ),
    );

    final Widget padded = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: dense ? AppSizes.minTouchTarget : AppSpacing.listRowMinHeight,
      ),
      child: row,
    );

    Widget tile = ColoredBox(
      color: selected ? context.colors.surfaceMuted : context.colors.surface,
      child: padded,
    );

    if (divider) {
      tile = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          tile,
          Divider(
            height: AppStrokes.hairline,
            thickness: AppStrokes.hairline,
            color: context.colors.borderSubtle,
            indent: leading != null ? AppSpacing.pageHorizontal + 24 + AppSpacing.md : 0,
          ),
        ],
      );
    }

    if (onTap == null && onLongPress == null) return tile;

    return BusPressable(
      semanticLabel: [title, if (subtitle != null) subtitle!].join('，'),
      onTap: enabled ? onTap : null,
      onLongPress: enabled ? onLongPress : null,
      selected: selected,
      minSize: 0,
      borderRadius: AppRadiiShape.allXs,
      excludeSemantics: true,
      child: tile,
    );
  }
}
