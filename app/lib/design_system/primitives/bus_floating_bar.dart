/// 浮动操作栏。`docs/UI-DESIGN.md` §6.3。
///
/// 设计里它出现在 ETA 页底部（「刷新 / 收藏 / 换向」），压在内容上。
/// 关键约束是**底部安全区**：不加 `MediaQuery.paddingOf().bottom`，
/// 在手势条机型上按钮会被系统条盖住一半。
library;

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 浮动操作栏。
class BusFloatingBar extends StatelessWidget {
  const BusFloatingBar({
    required this.actions,
    this.alignment = MainAxisAlignment.end,
    this.margin,
    super.key,
  });

  /// 动作（通常是 `BusButton` / `BusIconButton`）。
  final List<Widget> actions;

  /// 水平对齐。
  final MainAxisAlignment alignment;

  /// 外边距。默认 16 + 底部安全区。
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets effectiveMargin =
        margin ??
        EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          0,
          AppSpacing.pageHorizontal,
          AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
        );

    return Padding(
      padding: effectiveMargin,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: context.colors.surfaceRaised,
          borderRadius: AppRadiiShape.pill,
          boxShadow: context.shapes.raisedShadow,
          border: Border.all(color: context.colors.borderSubtle, width: AppStrokes.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: alignment,
          children: <Widget>[
            for (int i = 0; i < actions.length; i++) ...<Widget>[if (i > 0) kGapXs, actions[i]],
          ],
        ),
      ),
    );
  }
}
