/// 输入框。`docs/UI-DESIGN.md` §6.3。
///
/// 搜索框与普通输入框是同一个原语，靠 `clearable` / `prefix` / `suffix`
/// 区分，不拆成两个类：拆了以后光标颜色、错误态、清除按钮的语义会各写一遍。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 单行输入框。
class BusTextField extends StatelessWidget {
  const BusTextField({
    this.controller,
    this.hint,
    this.clearable = false,
    this.errorText,
    this.autofocus = false,
    this.prefix,
    this.suffix,
    this.enabled = true,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.semanticLabel,
    super.key,
  });

  /// 控制器。
  final TextEditingController? controller;

  /// 占位文字。
  final String? hint;

  /// 显示清除按钮（仅在有内容时）。
  final bool clearable;

  /// 错误文字。非 `null` 时描边转 danger、下方显示该文字。
  final String? errorText;

  /// 自动聚焦。
  final bool autofocus;

  /// 前置图标。
  final Widget? prefix;

  /// 后置图标。
  final Widget? suffix;

  /// 是否可用。
  final bool enabled;

  /// 键盘动作。
  final TextInputAction? textInputAction;

  /// 文本变化。
  final ValueChanged<String>? onChanged;

  /// 提交。
  final ValueChanged<String>? onSubmitted;

  /// 点清除时的额外回调（例如立刻重查）。
  final VoidCallback? onClear;

  /// 读屏标签。默认取 [hint]。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final bool hasError = errorText != null;

    final Widget field = Container(
      height: AppSizes.minTouchTarget,
      decoration: BoxDecoration(
        color: context.colors.surfaceMuted,
        borderRadius: AppRadiiShape.pill,
        border: Border.all(
          color: hasError ? context.colors.danger : context.colors.borderSubtle,
          width: AppStrokes.hairline,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Row(
        children: <Widget>[
          if (prefix != null) ...<Widget>[
            IconTheme(
              data: IconThemeData(size: AppSizes.iconMedium, color: context.colors.textSecondary),
              child: prefix!,
            ),
            kGapSm,
          ],
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              autofocus: autofocus,
              textInputAction: textInputAction,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              cursorColor: context.colors.ink,
              cursorWidth: AppStrokes.focus,
              style: context.type.body.copyWith(color: context.colors.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: hint,
                hintStyle: context.type.body.copyWith(color: context.colors.textMuted),
              ),
            ),
          ),
          if (controller != null && clearable)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller!,
              builder: (BuildContext context, TextEditingValue value, _) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return IconButton(
                  onPressed: () {
                    controller!.clear();
                    onChanged?.call('');
                    onClear?.call();
                  },
                  icon: Icon(
                    Icons.close,
                    size: AppSizes.iconSmall,
                    color: context.colors.textSecondary,
                  ),
                  tooltip: '清除',
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(AppSizes.minTouchTarget),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                );
              },
            ),
          if (suffix != null) ...<Widget>[
            IconTheme(
              data: IconThemeData(size: AppSizes.iconMedium, color: context.colors.textSecondary),
              child: suffix!,
            ),
          ],
        ],
      ),
    );

    return Semantics(
      label: semanticLabel ?? hint,
      textField: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          field,
          if (hasError)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.lg, top: AppSpacing.xs),
              child: Text(
                errorText!,
                style: context.type.caption.copyWith(color: context.colors.danger),
              ),
            ),
        ],
      ),
    );
  }
}

/// 把 [BusTextField] 的输入限制为「数字 + 中文 + 拉丁」，防表情符号撑破行高。
final List<TextInputFormatter> kDefaultTextFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.deny(RegExp(r'[\u{1F000}-\u{1FAFF}]', unicode: true)),
];
