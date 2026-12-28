/// 可点击基座。`docs/UI-DESIGN.md` §6.3。
///
/// **所有可点击的东西都必须经过它**。原因不是「省事」，是四件容易各写各的
/// 事必须在一处保证：
///
/// 1. **触控目标 ≥ 48dp**。`Size.small` 的视觉高度只有 32，靠这里的
///    `minSize` 把命中区撑到 48，视觉尺寸不变。少了这一步，小 Chip 在
///    真机上「点不准」，而在模拟器上用手写笔又完全正常。
/// 2. **焦点环**。键盘/遥控器聚焦时画 2dp 环，外扩 2dp（§5.4）。用
///    `FocusableActionDetector` 而不是 `InkWell`，因为后者不暴露
///    `onShowFocusHighlight`，焦点环只能靠猜。
/// 3. **语义**。读屏需要一个「可点击」的按钮节点，且必须有 `label`。
///    没 label 的按钮在 TalkBack 里念「按钮」，用户不知道点的是什么。
/// 4. **减弱动画**。按下反馈在 `disableAnimations` 时应当是瞬时的，
///    不该还在做 150ms 淡变。
library;

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/raw_colors.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';

/// 可点击基座。
class BusPressable extends StatefulWidget {
  const BusPressable({
    required this.child,
    required this.semanticLabel,
    this.onTap,
    this.onLongPress,
    this.minSize = AppSizes.minTouchTarget,
    this.borderRadius = AppRadiiShape.allMd,
    this.pressedBackground,
    this.focusRing = true,
    this.enabled = true,
    this.selected,
    this.excludeSemantics = false,
    super.key,
  });

  /// 被包裹的内容。
  final Widget child;

  /// 读屏标签。**必填**：没有它，读屏只会念「按钮」。
  final String semanticLabel;

  /// 点击。
  final VoidCallback? onTap;

  /// 长按。
  final VoidCallback? onLongPress;

  /// 最小命中尺寸。默认 48（无障碍下限）。
  final double minSize;

  /// 高亮圆角。
  final BorderRadius borderRadius;

  /// 按下/悬停时的背景。`null` 表示用主题的 `surfaceMuted`。
  final Color? pressedBackground;

  /// 是否绘制键盘焦点环。
  final bool focusRing;

  /// 是否可交互。`false` 时吞掉点击但仍然朗读。
  final bool enabled;

  /// 选中态。`null` 表示「不表达选中」（按钮、链接），`true`/`false`
  /// 表示这一项是可选中的（Chip、分段、列表项）。读屏靠它念「已选中」。
  final bool? selected;

  /// 是否把子组件的语义排除（子组件自己已经有语义时用，避免重复朗读）。
  final bool excludeSemantics;

  @override
  State<BusPressable> createState() => _BusPressableState();
}

class _BusPressableState extends State<BusPressable> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _interactive => widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _setPressed(bool value) {
    if (!_interactive || _pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setHovered(bool value) {
    if (!_interactive || _hovered == value) return;
    setState(() => _hovered = value);
  }

  void _setFocused(bool value) {
    if (_focused == value) return;
    setState(() => _focused = value);
  }

  @override
  Widget build(BuildContext context) {
    final Color highlight = widget.pressedBackground ?? context.colors.surfaceMuted;
    final bool active = _pressed || _hovered;

    return Semantics(
      // `container: true` 让这一层成为**独立语义节点**。缺了它，本组件的
      // 标签会与外层（或内层未被 exclude 的）文本合并：设置页的「关于」
      // 卡片曾因此把应用名、授权声明、地图瓦片和内嵌的「开源许可」按钮
      // 揉成单个节点，读屏用户无法单独聚焦那个按钮。
      container: true,
      button: true,
      enabled: _interactive,
      selected: widget.selected,
      label: widget.semanticLabel,
      onTap: _interactive ? widget.onTap : null,
      onLongPress: _interactive ? widget.onLongPress : null,
      excludeSemantics: widget.excludeSemantics,
      child: FocusableActionDetector(
        enabled: _interactive,
        onShowFocusHighlight: _setFocused,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: _interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: (_) => _setHovered(true),
          onExit: (_) => _setHovered(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: _interactive ? widget.onTap : null,
            onLongPress: _interactive ? widget.onLongPress : null,
            child: ConstrainedBox(
              // 命中区下限。用 ConstrainedBox 而不是 SizedBox：它只在
              // 内容比 minSize 小时生效，大的内容不会被压回去。
              constraints: BoxConstraints(minWidth: widget.minSize, minHeight: widget.minSize),
              child: AnimatedContainer(
                duration: context.motion.fast,
                curve: context.motion.standard,
                decoration: BoxDecoration(
                  color: active ? highlight : RawColors.rawTransparent,
                  borderRadius: widget.borderRadius,
                  border: widget.focusRing && _focused
                      ? Border.all(color: context.colors.ink, width: AppStrokes.focus)
                      : null,
                ),
                // 焦点环外扩 2dp：用 padding 让边框不压住内容。
                padding: EdgeInsets.all(widget.focusRing && _focused ? AppStrokes.focusOffset : 0),
                child: Center(widthFactor: 1, heightFactor: 1, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 把任意控件包成「最小 48 命中区 + 语义节点」。
///
/// 与 [BusPressable] 的区别：这个不画高亮、不处理按压，只做**尺寸与语义**。
/// 用于「控件自己已经有手势」的场合（例如 `Switch`、`Checkbox`），
/// 套一层保证命中区够大，同时不抢它的手势。
class BusTapTarget extends StatelessWidget {
  const BusTapTarget({
    required this.child,
    required this.semanticLabel,
    this.minSize = AppSizes.minTouchTarget,
    super.key,
  });

  final Widget child;
  final String semanticLabel;
  final double minSize;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minSize, minHeight: minSize),
        child: Center(child: child),
      ),
    );
  }
}

/// 水平间距常量，避免原语里到处写 `SizedBox(width: 8)`。
const SizedBox kGapXs = SizedBox(width: AppSpacing.xs);
const SizedBox kGapSm = SizedBox(width: AppSpacing.sm);
const SizedBox kGapMd = SizedBox(width: AppSpacing.md);
const SizedBox kGapLg = SizedBox(width: AppSpacing.lg);

/// 垂直间距常量。
const SizedBox kVGapXs = SizedBox(height: AppSpacing.xs);
const SizedBox kVGapSm = SizedBox(height: AppSpacing.sm);
const SizedBox kVGapMd = SizedBox(height: AppSpacing.md);
const SizedBox kVGapLg = SizedBox(height: AppSpacing.lg);
