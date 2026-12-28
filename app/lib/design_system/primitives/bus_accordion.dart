/// 折叠面板。`docs/UI-DESIGN.md` §6.3。
///
/// 用 `AnimatedSize` + 单一展开状态，不引入第三方折叠库：设计里只需要
/// 「可多开 / 只开一个」两档，标准组件就够。
library;

import 'package:flutter/material.dart';

import '../foundation/vocabulary.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 一个折叠项。
@immutable
class BusAccordionItem {
  const BusAccordionItem({
    required this.id,
    required this.title,
    required this.content,
    this.subtitle,
    this.initiallyExpanded = false,
  });

  /// 唯一标识。
  final String id;

  /// 标题。
  final String title;

  /// 展开后的内容。
  final Widget content;

  /// 副标题。
  final String? subtitle;

  /// 初始是否展开。
  final bool initiallyExpanded;
}

/// 折叠面板。
class BusAccordion extends StatefulWidget {
  const BusAccordion({
    required this.items,
    this.multiple = false,
    this.variant = Variant.outlined,
    super.key,
  }) : assert(items.length > 0, '至少一项');

  /// 条目。
  final List<BusAccordionItem> items;

  /// 是否允许同时展开多个。
  final bool multiple;

  /// `outlined` 一条条描边；`filled` 用 surface 底无描边。
  final Variant variant;

  @override
  State<BusAccordion> createState() => _BusAccordionState();
}

class _BusAccordionState extends State<BusAccordion> {
  late Set<String> _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = <String>{
      for (final BusAccordionItem item in widget.items)
        if (item.initiallyExpanded) item.id,
    };
  }

  void _toggle(String id) {
    setState(() {
      if (_expanded.contains(id)) {
        _expanded.remove(id);
      } else {
        if (!widget.multiple) _expanded.clear();
        _expanded.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool outlined = widget.variant == Variant.outlined;
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadiiShape.allMd,
        border: outlined
            ? Border.all(color: context.colors.border, width: AppStrokes.hairline)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < widget.items.length; i++)
            _buildItem(widget.items[i], showDivider: i < widget.items.length - 1),
        ],
      ),
    );
  }

  Widget _buildItem(BusAccordionItem item, {required bool showDivider}) {
    final bool expanded = _expanded.contains(item.id);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BusPressable(
          semanticLabel: expanded ? '${item.title}，已展开' : item.title,
          onTap: () => _toggle(item.id),
          minSize: 0,
          borderRadius: AppRadiiShape.allXs,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        item.title,
                        style: context.type.bodyStrong.copyWith(color: context.colors.textPrimary),
                      ),
                      if (item.subtitle != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          item.subtitle!,
                          style: context.type.caption.copyWith(color: context.colors.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                AnimatedRotation(
                  duration: context.motion.fast,
                  curve: context.motion.standard,
                  turns: expanded ? 0.5 : 0,
                  child: Icon(
                    Icons.expand_more,
                    size: AppSizes.iconMedium,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: context.motion.fast,
          curve: context.motion.standard,
          alignment: Alignment.topCenter,
          child: expanded
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Align(alignment: Alignment.topLeft, child: item.content),
                )
              : const SizedBox(width: double.infinity),
        ),
        if (showDivider)
          Divider(
            height: AppStrokes.hairline,
            thickness: AppStrokes.hairline,
            color: context.colors.borderSubtle,
          ),
      ],
    );
  }
}
