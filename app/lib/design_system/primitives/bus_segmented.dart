/// 分段控件与 Tab 栏。`docs/UI-DESIGN.md` §6.3。
///
/// 两个都是泛型，因为设计里它们的选项几乎总是「有 id 的枚举」
/// （上行/下行、方向、时间粒度）。用 `int` 下标会让调用方把枚举
/// 转来转去，正是 §6.4 说的「布尔开关式参数」的近亲。
library;

import 'package:flutter/material.dart';

import '../foundation/vocabulary.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 分段控件（iOS 风格 Thumb 在一个胶囊里滑动）。
///
/// `T` 必须是可比较的值类型（枚举/String/int）。用 `==` 判断选中，
/// 不给 `T` 加 `key` 参数 —— 选项是值不是 Widget。
class BusSegmented<T extends Object> extends StatelessWidget {
  const BusSegmented({
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.size = Size.medium,
    super.key,
  });

  /// 选项列表。
  final List<T> options;

  /// 当前选中项。
  final T selected;

  /// 把选项转成显示文本。
  final String Function(T) labelOf;

  /// 选中变化。
  final ValueChanged<T> onChanged;

  /// 尺寸。
  final Size size;

  @override
  Widget build(BuildContext context) {
    final int index = options.indexOf(selected);

    return Container(
      height: size.minHeight,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: context.colors.surfaceMuted,
        borderRadius: AppRadiiShape.pill,
      ),
      child: Stack(
        children: <Widget>[
          // 滑块。用 AnimatedAlign 而不是 AnimatedPositioned：后者需要知道
          // 父宽，而父宽在这里由 IntrinsicWidth 之前的布局决定，拿到的是
          // 上一帧的值。Align 的分数是相对的，不依赖像素宽。
          if (index >= 0 && options.length > 1)
            AnimatedAlign(
              duration: context.motion.fast,
              curve: context.motion.standard,
              alignment: Alignment(
                options.length == 1 ? 0 : -1 + 2 * index / (options.length - 1),
                0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / options.length,
                child: Container(
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: AppRadiiShape.pill,
                    boxShadow: context.shapes.cardShadow,
                  ),
                ),
              ),
            ),
          Row(
            children: <Widget>[
              for (final T option in options)
                Expanded(
                  child: BusPressable(
                    semanticLabel: labelOf(option),
                    onTap: () => onChanged(option),
                    minSize: size.minHeight,
                    borderRadius: AppRadiiShape.pill,
                    selected: option == selected,
                    excludeSemantics: true,
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: context.motion.fast,
                        curve: context.motion.standard,
                        style: context.type.label.copyWith(
                          color: option == selected
                              ? context.colors.textPrimary
                              : context.colors.textSecondary,
                          fontWeight: option == selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                        child: Text(labelOf(option), maxLines: 1),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tab 栏（底边指示条 + 可选徽标数）。
class BusTabBar<T extends Object> extends StatelessWidget {
  const BusTabBar({
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.badgeOf,
    super.key,
  });

  /// 选项。
  final List<T> options;

  /// 当前项。
  final T selected;

  /// 文本。
  final String Function(T) labelOf;

  /// 切换。
  final ValueChanged<T> onChanged;

  /// 可选：每项右侧的计数徽标。
  final String? Function(T)? badgeOf;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        children: <Widget>[
          for (final T option in options)
            Expanded(
              child: BusPressable(
                semanticLabel: labelOf(option),
                onTap: () => onChanged(option),
                minSize: 48,
                borderRadius: AppRadiiShape.allXs,
                selected: option == selected,
                excludeSemantics: true,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          labelOf(option),
                          style: context.type.label.copyWith(
                            color: option == selected
                                ? context.colors.textPrimary
                                : context.colors.textSecondary,
                            fontWeight: option == selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                        if (badgeOf?.call(option) != null) ...<Widget>[
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: context.colors.surfaceMuted,
                              borderRadius: AppRadiiShape.allXs,
                            ),
                            child: Text(
                              badgeOf!(option) ?? '',
                              style: context.type.caption.copyWith(
                                color: context.colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    AnimatedContainer(
                      duration: context.motion.fast,
                      curve: context.motion.standard,
                      height: AppStrokes.rail,
                      width: option == selected ? 40 : 0,
                      color: context.colors.ink,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
