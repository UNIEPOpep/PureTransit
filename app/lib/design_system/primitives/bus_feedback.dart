/// 提示条、Toast、空态、骨架屏。`docs/UI-DESIGN.md` §6.3。
///
/// 这四个都是「不占主流程但必须被看见」的反馈，放在一起是因为它们共享
/// 同一条规则：**任何一闪而过的状态都必须有静态替代**（§7.3 减弱动画）。
/// 骨架屏 → 直接出内容；Toast → 可手动关闭；空态 → 本来就没有动画。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../foundation/tone_resolver.dart';
import '../foundation/vocabulary.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';
import 'bus_pressable.dart';

/// 行内提示条（Banner）。
class BusBanner extends StatelessWidget {
  const BusBanner({
    required this.message,
    this.tone = Tone.warn,
    this.icon,
    this.actions = const <Widget>[],
    this.onDismiss,
    this.dismissLabel = '关闭提示',
    super.key,
  });

  /// 文字。
  final String message;

  /// 色调。
  final Tone tone;

  /// 图标。
  final Widget? icon;

  /// 右侧操作。
  final List<Widget> actions;

  /// 关闭。`null` 表示不可关闭。
  final VoidCallback? onDismiss;

  /// 关闭按钮的读屏标签。
  final String dismissLabel;

  @override
  Widget build(BuildContext context) {
    final ToneColors colors = ToneResolver.resolve(context.colors, tone, Variant.text);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadiiShape.allSm,
        border: Border.all(color: colors.border, width: AppStrokes.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          IconTheme(
            data: IconThemeData(
              size: AppSizes.iconMedium,
              color: ToneResolver.contentOf(context.colors, tone),
            ),
            child: icon ?? const Icon(Icons.error_outline),
          ),
          kGapMd,
          Expanded(
            child: Text(
              message,
              style: context.type.body.copyWith(color: context.colors.textPrimary),
            ),
          ),
          if (actions.isNotEmpty) ...<Widget>[
            kGapSm,
            Row(mainAxisSize: MainAxisSize.min, children: actions),
          ],
          if (onDismiss != null)
            BusPressable(
              semanticLabel: dismissLabel,
              onTap: onDismiss,
              minSize: AppSizes.minTouchTarget,
              borderRadius: AppRadiiShape.allXs,
              child: Icon(
                Icons.close,
                size: AppSizes.iconSmall,
                color: context.colors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// 轻提示。用 `ScaffoldMessenger` 而不是自建 Overlay：
/// 后者在路由切换时不会跟随，提示会留在上一页上面。
class BusToast {
  const BusToast._();

  /// 用宿主给好的 messenger 弹一条。
  ///
  /// 为什么需要它（2026-12-17 真机）：组合根在 `initState` 里捕获的 `context`
  /// 位于 `MaterialApp` **之上**，`ScaffoldMessenger.of(context)` 找不到
  /// messenger 会抛断言。`MaterialApp.router` 的 `navigatorKey` 参数并不存在，
  /// 所以宿主只能把 `GlobalKey<ScaffoldMessengerState>` 挂到
  /// `scaffoldMessengerKey` 上，把 `currentState` 传进来。
  static void showThrough(
    ScaffoldMessengerState messenger,
    String message, {
    Tone tone = Tone.neutral,
    Duration duration = const Duration(milliseconds: 3000),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    // 主题从 messenger 自己的 context 读得到（`Theme` 是它的祖先），但
    // `ScaffoldMessenger.of(messenger.context)` 找不到 —— 它只会往上找，
    // 而 messenger 不可能是自己的祖先。所以这里直接调它的方法。
    final BuildContext style = messenger.context;
    final ToneColors colors = ToneResolver.resolve(style.colors, tone, Variant.filled);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      _snackBar(
        style,
        colors: colors,
        message: message,
        duration: duration,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  /// 弹一条。
  static void show(
    BuildContext context,
    String message, {
    Tone tone = Tone.neutral,
    Duration duration = const Duration(milliseconds: 3000),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    // `ScaffoldMessenger.maybeOf` 在当前 Flutter 上返回非空；没有 Scaffold 时
    // 会抛断言而不是返回 null，所以这里不再做空判（做了也是死代码）。
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final ToneColors colors = ToneResolver.resolve(context.colors, tone, Variant.filled);

    messenger.clearSnackBars();
    messenger.showSnackBar(
      _snackBar(
        context,
        colors: colors,
        message: message,
        duration: duration,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  static SnackBar _snackBar(
    BuildContext context, {
    required ToneColors colors,
    required String message,
    required Duration duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return SnackBar(
      content: Row(
        children: <Widget>[
          Expanded(
            child: Text(message, style: context.type.body.copyWith(color: colors.foreground)),
          ),
          if (actionLabel != null && onAction != null)
            BusPressable(
              semanticLabel: actionLabel,
              onTap: onAction,
              minSize: AppSizes.minTouchTarget,
              borderRadius: AppRadiiShape.allXs,
              child: Text(
                actionLabel,
                style: context.type.label.copyWith(
                  color: colors.foreground,
                  decoration: TextDecoration.underline,
                  decorationColor: colors.foreground,
                ),
              ),
            ),
        ],
      ),
      backgroundColor: colors.background,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: AppRadiiShape.allMd),
      margin: const EdgeInsets.all(AppSpacing.pageHorizontal),
      duration: duration,
    );
  }
}

/// 空态。
///
/// 布局是「撑满可用高度并居中，装不下就自己滚」：空态会被塞进任何高度的
/// 槽位（底部面板、卡片、半屏抽屉），真机上 240dp 的面板放图标 + 标题 +
/// 两行说明 + 按钮就会溢出（BOTTOM OVERFLOWED BY 31 PIXELS）。用
/// `SingleChildScrollView` + `ConstrainedBox(minHeight)` 而不是 `Column`：
/// 高的时候照旧居中，矮的时候能滚到按钮，两种都不裁内容。
class BusEmpty extends StatelessWidget {
  const BusEmpty({required this.title, this.description, this.icon, this.action, super.key});

  /// 标题（一句话说清「这里为什么是空的」）。
  final String title;

  /// 补充说明（怎么让它不空）。
  final String? description;

  /// 图标。
  final Widget? icon;

  /// 操作按钮。
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 高度无界（例如塞进另一个滚动区）时不去撑满，交给外层决定。
        final double minHeight = constraints.hasBoundedHeight ? constraints.maxHeight : 0;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (icon != null)
                      IconTheme(
                        data: IconThemeData(size: 48, color: context.colors.textMuted),
                        child: icon!,
                      ),
                    if (icon != null) kVGapLg,
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: context.type.bodyStrong.copyWith(color: context.colors.textPrimary),
                    ),
                    if (description != null) ...<Widget>[
                      kVGapSm,
                      Text(
                        description!,
                        textAlign: TextAlign.center,
                        style: context.type.body.copyWith(color: context.colors.textSecondary),
                      ),
                    ],
                    if (action != null) ...<Widget>[kVGapXl2, action!],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 垂直 24 的间距（空态按钮上方用）。
const SizedBox kVGapXl2 = SizedBox(height: AppSpacing.xl);

/// 骨架屏包裹器。
///
/// `showDelay` 是刻意的：数据 150ms 内到就不该闪一下骨架。
/// 减弱动画时**直接透传 child**，不做任何淡入。
class BusSkeleton extends StatefulWidget {
  const BusSkeleton({
    required this.loaded,
    required this.child,
    this.placeholder,
    this.showDelay = const Duration(milliseconds: 150),
    this.fadeDuration,
    super.key,
  });

  /// 是否已加载。
  final bool loaded;

  /// 加载完成后显示的内容。
  final Widget child;

  /// 占位内容。`null` 时显示一个 surfaceMuted 的圆角块。
  final Widget? placeholder;

  /// 延迟多久后才显示骨架（避免闪烁）。
  final Duration showDelay;

  /// 淡入时长。默认取主题的 `base`。
  final Duration? fadeDuration;

  @override
  State<BusSkeleton> createState() => _BusSkeletonState();
}

class _BusSkeletonState extends State<BusSkeleton> {
  bool _delayElapsed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startDelay();
  }

  @override
  void didUpdateWidget(covariant BusSkeleton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 从「已加载」变回「加载中」才重新计时；反过来什么都不用做。
    if (oldWidget.loaded && !widget.loaded && !_delayElapsed) {
      _startDelay();
    }
  }

  /// 用 `Timer` 而不是 `Future.delayed`：后者无法取消，组件在 150ms 内
  /// 被销毁时测试框架会报「A Timer is still pending」。这不是测试洁癖——
  /// 页面秒关时那个定时器会一直挂到触发为止。
  void _startDelay() {
    _timer?.cancel();
    if (widget.loaded) return;
    if (widget.showDelay == Duration.zero) {
      _delayElapsed = true;
      return;
    }
    _timer = Timer(widget.showDelay, () {
      if (!mounted) return;
      setState(() => _delayElapsed = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loaded) {
      final Duration duration = widget.fadeDuration ?? context.motion.base;
      if (context.motion.isReduced) {
        return widget.child;
      }
      return AnimatedSwitcher(
        duration: duration,
        switchInCurve: context.motion.enter,
        child: widget.child,
      );
    }

    return AnimatedSwitcher(
      duration: context.motion.fast,
      child: _delayElapsed
          ? (widget.placeholder ?? _DefaultSkeletonBlock())
          : const SizedBox.shrink(),
    );
  }
}

class _DefaultSkeletonBlock extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: context.colors.surfaceMuted,
        borderRadius: AppRadiiShape.allMd,
      ),
    );
  }
}
