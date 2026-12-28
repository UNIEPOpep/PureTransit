/// 统一日志入口。见 `docs/ai/CONVENTIONS.md` §7。
///
/// 为什么不用 `print`：`print` 在 release 构建里也会输出、没有级别、无法
/// 按 tag 过滤，且 `docs/ai/CONVENTIONS.md` 明确禁止。这里走
/// `dart:developer` 的 `log`，它在 release 下由 VM 侧决定是否保留，
/// 也能被 DevTools 按 name 过滤。
///
/// **红线（AGENTS.md R7）：任何 URL 都不得进入日志。**
/// 需要标识是哪个端点时，用 `EndpointVault.tag()` 得到的短标记，
/// 不要拼 `reveal()` 的结果：
///
/// ```dart
/// log.d('requesting ${EndpointVault.tag()}');
/// ```
library;

import 'dart:developer' as developer;

/// 日志级别。与 `Severity` 分开：`Severity` 面向用户，这里是面向开发者。
enum LogLevel {
  /// 细粒度调试信息，默认不输出。
  debug,

  /// 常规流程节点。
  info,

  /// 可恢复的异常，值得关注但不影响主流程。
  warning,

  /// 影响功能的错误。
  error,
}

/// 日志实现。默认输出到 `dart:developer`；测试可替换为收集器。
abstract interface class LogSink {
  /// 写一条日志。[name] 用于过滤（通常是调用方模块名或端点标记）。
  void write(LogLevel level, String message, {String? name, Object? error, StackTrace? stackTrace});
}

/// 生产用实现：交给 `dart:developer`。
final class DeveloperLogSink implements LogSink {
  const DeveloperLogSink();

  @override
  void write(
    LogLevel level,
    String message, {
    String? name,
    Object? error,
    StackTrace? stackTrace,
  }) {
    developer.log(
      message,
      name: name ?? 'puretransit',
      level: _levelValue(level),
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// `dart:developer` 的 level 是任意 int，惯例沿用 `dart:logging` 的分级。
  int _levelValue(LogLevel level) => switch (level) {
    LogLevel.debug => 500,
    LogLevel.info => 800,
    LogLevel.warning => 900,
    LogLevel.error => 1000,
  };
}

/// 全局日志门面。
///
/// 为什么是可变全局而非注入：日志会被 `core/` 内部、`data/`、`features/`
/// 各处调用，逐层注入 `LogSink` 会把签名污染到每一个函数；而日志不是业务
/// 状态，全局单点在测试里用 [replaceSink] 换掉即可。
abstract final class log {
  static LogSink _sink = const DeveloperLogSink();

  /// 低于此级别的日志被丢弃。debug 构建可设为 [LogLevel.debug]。
  static LogLevel minLevel = LogLevel.info;

  /// 替换输出目标（测试用）。传 `null` 恢复默认。
  static void replaceSink(LogSink? sink) {
    _sink = sink ?? const DeveloperLogSink();
  }

  /// 调试级。
  static void d(String message, {String? name}) => _write(LogLevel.debug, message, name: name);

  /// 信息级。
  static void i(String message, {String? name}) => _write(LogLevel.info, message, name: name);

  /// 警告级。
  static void w(String message, {String? name, Object? error, StackTrace? stackTrace}) =>
      _write(LogLevel.warning, message, name: name, error: error, stackTrace: stackTrace);

  /// 错误级。
  static void e(String message, {String? name, Object? error, StackTrace? stackTrace}) =>
      _write(LogLevel.error, message, name: name, error: error, stackTrace: stackTrace);

  static void _write(
    LogLevel level,
    String message, {
    String? name,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (level.index < minLevel.index) {
      return;
    }
    _sink.write(level, message, name: name, error: error, stackTrace: stackTrace);
  }
}
