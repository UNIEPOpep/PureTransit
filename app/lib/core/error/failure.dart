import 'error_codes.dart';
import 'redact.dart';
import 'severity.dart';

/// 全应用统一的失败描述。见 `docs/ERRORS.md` §2。
///
/// 设计原则（原文三条）：
/// - P1 双轨呈现：中文翻译 + 原始信息可折叠
/// - P2 原始信息必须脱敏（AGENTS.md R6）
/// - P3 不吞异常（AGENTS.md R10）
///
/// [raw] 是**已经过 [redact] 的**字符串。构造时再脱敏一次是幂等的，
/// 但更重要的是：调用方可能绕过工厂直接 `Failure(raw: ...)`，所以构造器
/// 也要保证这个不变量，不能只在 `fromException` 里做。
final class Failure {
  /// 直接构造。[raw] 会在构造器内被强制脱敏，调用方不必自己处理。
  Failure({
    required this.code,
    required this.message,
    required this.severity,
    required this.retryable,
    this.hint,
    String? raw,
    DateTime? at,
  }) : raw = raw == null ? null : redact(raw),
       at = at ?? DateTime.now();

  /// 从一张 [ErrorSpec] 表项构造，文案/严重性/可否重试全部取自表。
  ///
  /// 这是绝大多数场景该用的入口：错误码与文案的对应关系只维护在
  /// `error_codes.dart` 一处，不会出现同一个码两处文案不一致。
  factory Failure.of(ErrorSpec spec, {String? hint, String? raw, DateTime? at}) {
    return Failure(
      code: spec.code,
      message: spec.message,
      severity: spec.severity,
      retryable: spec.retryable,
      hint: hint ?? spec.hint,
      raw: raw,
      at: at,
    );
  }

  /// 从捕获到的异常构造。见 `docs/ai/CONVENTIONS.md` §3.1。
  ///
  /// 这是 `catch` 块里唯一允许的返回方式：异常消息进 [raw] 并自动脱敏，
  /// 不允许把 `e.toString()` 直接拼进 [message] 给用户看。
  factory Failure.fromException(
    ErrorSpec spec,
    Object error, [
    StackTrace? stackTrace,
    DateTime? at,
  ]) {
    return Failure(
      code: spec.code,
      message: spec.message,
      severity: spec.severity,
      retryable: spec.retryable,
      hint: spec.hint,
      raw: stackTrace == null ? error.toString() : '$error\n$stackTrace',
      at: at,
    );
  }

  /// 稳定错误码，`SCREAMING_SNAKE_CASE`。用于 UI 分支与日志聚合。
  final String code;

  /// 面向用户的中文文案。
  final String message;

  /// 用户可执行的下一步建议。
  final String? hint;

  /// 已脱敏的原始信息，仅详情页可折叠展示。
  final String? raw;

  /// 发生时刻，取本地时钟。
  final DateTime at;

  final Severity severity;

  final bool retryable;

  /// 是否应当在 UI 上阻断用户（[Severity.fatal]）。
  bool get isFatal => severity == Severity.fatal;

  /// 该错误是否值得主动提示用户。info 级通常只在对应区域内联显示。
  bool get isUserVisible => severity != Severity.info || retryable;

  /// 派生一个新实例，用于补充上下文而保留原码与时间。
  Failure copyWith({
    String? code,
    String? message,
    String? hint,
    String? raw,
    DateTime? at,
    Severity? severity,
    bool? retryable,
  }) {
    return Failure(
      code: code ?? this.code,
      message: message ?? this.message,
      severity: severity ?? this.severity,
      retryable: retryable ?? this.retryable,
      hint: hint ?? this.hint,
      raw: raw ?? this.raw,
      at: at ?? this.at,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Failure &&
          other.code == code &&
          other.message == message &&
          other.hint == hint &&
          other.raw == raw &&
          other.at == at &&
          other.severity == severity &&
          other.retryable == retryable);

  @override
  int get hashCode => Object.hash(code, message, hint, raw, at, severity, retryable);

  /// 刻意**不包含** [raw]：`toString` 会进日志，日志不该带原始响应体。
  @override
  String toString() => 'Failure($code, ${severity.name}, at: $at)';
}
