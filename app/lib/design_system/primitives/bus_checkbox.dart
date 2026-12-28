/// 复选框。`docs/UI-DESIGN.md` §4.4「选择对比：每行出现复选框」。
///
/// 为什么不直接用 Material 的 `Checkbox`：本项目其它可选项都是 [BusChip]
/// 与 [BusSegmented] 的形状（胶囊 / 描边），Material 的方角复选框放在
/// 线路行里会显得是从另一个 App 里贴过来的。另外 Material 的默认尺寸是
/// 48dp 触控区 + 18dp 方框，而线路行只有 ~56dp 高，两个复选框并排时
/// 触控区会互相重叠。
///
/// 语义上它仍是「可勾选的项」：读屏读到的是 `checked` 状态（[Semantics]
/// 的 `checked`），不是「按钮」。
library;

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';

import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 复选框。
class BusCheckbox extends StatelessWidget {
  const BusCheckbox({
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.enabled = true,
    super.key,
  });

  /// 是否勾选。
  final bool value;

  /// 勾选状态变化。`null` 或 [enabled] 为 `false` 时不可点。
  final ValueChanged<bool>? onChanged;

  /// 读屏标签（通常是「把 248 路加入对比」这种带上下文的句子）。
  final String? semanticLabel;

  /// 是否可交互。`false` 时仍然朗读状态，只是不接受点击 ——
  /// 对比表满了以后本行不该假装还能勾，但也不该从界面消失。
  final bool enabled;

  /// 方框边长（dp）。
  static const double boxSize = 22;

  @override
  Widget build(BuildContext context) {
    final bool active = enabled && onChanged != null;
    return Semantics(
      checked: value,
      enabled: active,
      label: semanticLabel,
      child: BusPressable(
        semanticLabel: semanticLabel ?? (value ? '已选中' : '未选中'),
        excludeSemantics: true,
        enabled: active,
        borderRadius: AppRadiiShape.allSm,
        minSize: AppSizes.minTouchTarget,
        onTap: active ? () => onChanged?.call(!value) : null,
        child: SizedBox(
          width: AppSizes.minTouchTarget,
          height: AppSizes.minTouchTarget,
          child: Center(
            child: Container(
              width: boxSize,
              height: boxSize,
              decoration: BoxDecoration(
                color: value ? context.colors.ink : Colors.transparent,
                borderRadius: AppRadiiShape.allXs,
                border: Border.all(
                  color: value
                      ? context.colors.ink
                      : (active ? context.colors.borderStrong : context.colors.borderSubtle),
                  width: AppStrokes.hairline,
                ),
              ),
              child: value
                  ? Icon(Icons.check, size: AppSizes.iconSmall, color: context.colors.onInk)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
