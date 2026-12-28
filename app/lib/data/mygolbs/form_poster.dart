/// 表单 POST 的最小抽象。见 `docs/DATA-CONTRACT.md` §2.1。
///
/// 上游只接受 `application/x-www-form-urlencoded`（**不是 JSON**，
/// 见 `DATA-CONTRACT.md:41`）。把这层抽出来，是为了让 [MygolbsClient]
/// 能在没有真实网络、没有 `dio` 的环境里被测试 —— 测试注入一个假实现即可
/// （`docs/ai/CONVENTIONS.md` §6.3 禁止真实网络）。
///
/// 契约：
/// - 实现**不得**在非 200 时抛异常：状态码要原样交给调用方判断，
///   因为 401/403/429 与其它错误码的处理方式完全不同
///   （`DATA-CONTRACT.md:56`：401/403/429 要立即停止并长冷却）。
/// - 实现**不得**把 URL 写进日志或异常信息（`AGENTS.md` R7）。
/// - 传输层失败统一抛 [TransportException]，由
///   `error_mapper.dart` 转成 `Failure`；**不要让 `dio` 的异常类型漏到
///   本层之外**（`docs/ARCHITECTURE.md:202`）。
library;

/// 一次表单 POST 的结果。
///
/// 只保留调用方判断所需的两样东西：状态码与响应体。
/// 响应头目前没有任何用途（上游不用 cookie/etag），刻意不提供 ——
/// 以后真需要再加，避免顺手把 `set-cookie` 之类带进日志。
final class FormResponse {
  const FormResponse({required this.statusCode, required this.body});

  /// HTTP 状态码。**200 不代表业务成功**（`DATA-CONTRACT.md:46`）。
  final int statusCode;

  /// 原始响应体。可能很大（实测某个读命令 149 KB），只在内存里过一遍。
  final String body;

  /// **不输出 [body]**：它可能含上游返回的敏感字段，而 `toString`
  /// 会进日志（`AGENTS.md` R6/R7）。
  @override
  String toString() => 'FormResponse($statusCode, ${body.length} chars)';
}

/// 发一次 `application/x-www-form-urlencoded` POST。
abstract interface class FormPoster {
  /// [url] 来自 `EndpointVault.reveal()`，用完即弃，**不要缓存**。
  ///
  /// 失败抛 `TransportException`（定义在 `error_mapper.dart` 里，
  /// 与本接口同属数据层，避免为了一个枚举在两个文件间来回依赖）。
  Future<FormResponse> postForm({required String url, required Map<String, String> fields});
}
