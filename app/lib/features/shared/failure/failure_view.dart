// 失败的三种呈现。`docs/UI-DESIGN.md` §6.4 / `docs/ERRORS.md`。
//
// 呈现档位由纯函数 [presentFailure] 决定（`failure_presenter.dart`，已有单测），
// 这里只负责把档位画成 Widget。**档位判断不写在 build 里** —— 那样没法单测，
// 而且同一条失败在两个页面里很容易画出两个不同的样子。

import 'package:flutter/material.dart';

import '../../../design_system/foundation/vocabulary.dart';
import '../../../design_system/primitives/bus_button.dart';
import '../../../design_system/primitives/bus_card.dart';
import '../../../design_system/primitives/bus_feedback.dart';
import '../../../design_system/theme/theme_context.dart';
import '../../../design_system/tokens/spacing.dart';
import 'failure_presenter.dart';

/// 失败视图。按 [FailurePresentation.prominence] 三选一。
///
/// 刻意**不**在这里决定「要不要显示重试按钮」：`retryable` 来自
/// [FailurePresentation]，非可重试错误的失败里画一个按了没用的按钮是骗人。
class FailureView extends StatelessWidget {
  const FailureView({required this.presentation, this.onRetry, this.onReset, super.key});

  /// 呈现模型（`presentFailure` 的产物）。
  final FailurePresentation presentation;

  /// 重试回调。`null` 时**不画**重试按钮（与 `retryable == false` 是两回事：
  /// 前者是「这个页面没提供重试入口」，后者是「重试也不可能成功」）。
  final VoidCallback? onRetry;

  /// 重置离线数据回调（仅启动失败页用）。
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    return switch (presentation.prominence) {
      FailureProminence.blocking => _blocking(context),
      FailureProminence.banner => _banner(context),
      FailureProminence.pill => _pill(context),
    };
  }

  /// 整页阻断：页面主体被失败占满。
  Widget _blocking(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageHorizontal),
      child: BusEmpty(
        title: presentation.title,
        description: presentation.message,
        icon: Icon(Icons.cloud_off_outlined, size: 32, color: context.colors.textMuted),
        action: _actions(context, primaryLabel: '重试'),
      ),
    );
  }

  /// 横幅：页面还能用，但有一个需要注意的问题。
  Widget _banner(BuildContext context) {
    return BusBanner(
      message: '${presentation.title}。${presentation.message}',
      tone: Tone.warn,
      icon: Icon(Icons.info_outline, size: 20, color: context.colors.warn),
      actions: <Widget>[if (_retryButton(context) case final Widget button) button],
    );
  }

  /// 胶囊：有旧数据时的轻量提示，不打断阅读。
  Widget _pill(BuildContext context) {
    return BusCard(
      variant: Variant.outlined,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      body: Row(
        children: <Widget>[
          Icon(Icons.sync_problem_outlined, size: 16, color: context.colors.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '${presentation.title} · ${presentation.message}',
              style: context.type.caption.copyWith(color: context.colors.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_retryButton(context) case final Widget button) button,
        ],
      ),
    );
  }

  Widget? _actions(BuildContext context, {required String primaryLabel}) {
    if (!presentation.retryable && onReset == null) return null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (presentation.retryable && onRetry != null)
          BusButton(label: primaryLabel, onPressed: onRetry),
        if (onReset != null) ...<Widget>[
          const SizedBox(width: AppSpacing.md),
          BusButton(label: '重置离线数据', variant: Variant.outlined, onPressed: onReset),
        ],
      ],
    );
  }

  Widget? _retryButton(BuildContext context) {
    if (!presentation.retryable || onRetry == null) return null;
    return BusButton(label: '重试', variant: Variant.text, size: Size.small, onPressed: onRetry);
  }
}
