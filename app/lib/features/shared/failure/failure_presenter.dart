// 失败呈现。`docs/UI-DESIGN.md` §6.1 的 `features/shared/failure/`。
//
// 纯函数优先：把 `Failure` 翻成「标题 + 说明 + 是否给重试 + 强度」，
// Widget 只负责排版。这样 §8 第 8 步的失败态验收可以只测纯函数，
// 不需要真起一屏 Widget。
//
// 纯 Dart：不 import `flutter/*`、不 import `data/`（R3）。

import '../../../core/error/failure.dart';
import '../../../core/error/severity.dart';

/// 失败提示的强度。对应 `docs/ERRORS.md` 的三档。
enum FailureProminence {
  /// 内联：整块内容区被替换（有重试按钮）。
  blocking,

  /// 横幅：内容照常显示，顶部/底部一条可关闭提示。
  banner,

  /// 胶囊：只是刷新失败，旧值还在，给一个「重试」小胶囊。
  pill,
}

/// 失败展示模型。
final class FailurePresentation {
  const FailurePresentation({
    required this.title,
    required this.message,
    required this.retryable,
    required this.prominence,
    this.detail,
  });

  /// 标题。为空时 Widget 不渲染标题行。
  final String title;

  /// 主文案（已脱敏，来自 `Failure.message`）。
  final String message;

  /// 是否该给重试动作。只有 `Failure.retryable` 为真才给。
  final bool retryable;

  /// 强度。
  final FailureProminence prominence;

  /// 补充说明（`Failure.hint`）。`null` 表示没有。
  final String? detail;

  @override
  String toString() => 'FailurePresentation($title / $message, ${prominence.name})';
}

/// 把一次失败翻成展示模型。
///
/// [hasCachedData] 为真表示页面上还有旧值可看 —— 这时**不得**把内容整块
/// 换成错误页（`docs/ERRORS.md` §5：保留旧值 + 标明刷新失败）。这是本函数
/// 唯一的分支依据，其余全部照抄 `Failure` 的三个字段。
FailurePresentation presentFailure(Failure failure, {required bool hasCachedData}) {
  final FailureProminence prominence = hasCachedData
      ? FailureProminence.pill
      : (failure.severity == Severity.info || failure.severity == Severity.warning
            ? FailureProminence.banner
            : FailureProminence.blocking);
  return FailurePresentation(
    title: hasCachedData ? '刷新失败' : _titleOf(failure),
    message: failure.message,
    // `Failure.retryable` 是唯一判据。不要因为「反正是超时」就自作主张给重试：
    // 签名校验失败之类重试一万次也一样（`docs/ERRORS.md`）。
    retryable: failure.retryable,
    prominence: prominence,
    detail: failure.hint,
  );
}

/// 严重性 → 标题。文案与 `docs/ERRORS.md` §5.1 的四档一致。
String _titleOf(Failure failure) => switch (failure.severity) {
  Severity.info => '暂时拿不到数据',
  Severity.warning => '出了点问题',
  Severity.error => '暂时无法获取',
  Severity.fatal => '数据不可用',
};
