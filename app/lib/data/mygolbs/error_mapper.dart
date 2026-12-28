/// 上游异常 → [Failure] 的**唯一**映射点。
///
/// `docs/ARCHITECTURE.md:202` 原文：「上游异常到 `Failure` 的映射只允许在
/// `data/mygolbs/error_mapper.dart` 一个文件。」
///
/// 为什么必须集中：同一个故障若在两个调用点各自 `Failure.of(...)`，很容易一个
/// 用 `UPSTREAM_STATUS_NOT_1`、另一个用 `UPSTREAM_NO_DATA`。而
/// `docs/ERRORS.md:85` 的红线正是「这两个码必须分开」—— 前者是真失败，后者是
/// 「正常但没车」。分散映射迟早把它们混起来，用户就会以为服务坏了。
///
/// 本文件刻意**不 import 任何第三方包**：dio 的异常先在
/// `dio_form_poster.dart` 里翻译成本文件的 [TransportException]，再由
/// [mapTransportException] 统一映射。这样解析层、客户端、测试都能在纯 Dart
/// 环境里跑，而「映射只在此文件」的约束也仍然成立。
library;

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';

/// 传输层故障的种类。
///
/// 刻意不用 dio 的 `DioExceptionType`：那会把第三方类型泄漏到 `data/` 的其余
/// 部分，且 dio 大版本升级会改动这个枚举。
enum TransportFault {
  /// 连接 / 发送 / 接收超时。见 `docs/ERRORS.md` §3.1 `NET_TIMEOUT`。
  timeout,

  /// 域名解析失败。见 `NET_DNS`。
  dns,

  /// TLS 握手或证书校验失败。见 `NET_TLS`（**不可重试**）。
  tls,

  /// 连接被拒绝或重置。见 `NET_CONN_RESET`。
  connectionReset,

  /// 无法归因的传输故障。
  unknown,
}

/// 传输层故障，由具体 HTTP 实现（当前是 dio）翻译而来。
final class TransportException implements Exception {
  TransportException(this.fault, this.cause, this.stackTrace);

  /// 故障种类。
  final TransportFault fault;

  /// 底层异常对象。
  ///
  /// **可能含有完整 URL**，所以 [toString] 绝不打印它 —— 一旦它进日志就违反
  /// AGENTS.md R7。要展示给用户请走 [Failure]，那里会强制 `redact()`。
  final Object cause;

  /// 抛出点堆栈，用于 [Failure.fromException] 的 `raw`。
  final StackTrace stackTrace;

  @override
  String toString() => 'TransportException(${fault.name})';
}

/// 传输层异常 → [Failure]。见 `docs/ERRORS.md` §3.1。
///
/// `NET_OFFLINE` 不在此处产生：要从一个异常声明「设备根本没网」需要读系统
/// 网络状态，仅凭 `SocketException` 无法区分「没网」与「服务端不可达」。
/// 宁可报 `NET_CONN_RESET` 也不编一个更具体的结论（AGENTS.md R2）。
Failure mapTransportException(TransportException error) {
  final ErrorSpec spec = switch (error.fault) {
    TransportFault.timeout => ErrorCodes.netTimeout,
    TransportFault.dns => ErrorCodes.netDns,
    TransportFault.tls => ErrorCodes.netTls,
    TransportFault.connectionReset => ErrorCodes.netConnReset,
    // 归因不了的传输故障退到「连接被重置」，并在 hint 里说明是兜底。
    // `Failure.code` 是对外契约，不得为这种情况新增码（`docs/ERRORS.md` §3）。
    TransportFault.unknown => ErrorCodes.netConnReset,
  };
  // `Failure.fromException` 没有 `hint` 参数（签名只收 spec/cause/stack/at），
  // 所以走 `Failure.of` 并把 cause 与栈拼进 raw —— `Failure` 构造器会对 raw
  // 强制 `redact()`（SECURITY.md §4），不需要在这里再脱一次。
  return Failure.of(
    spec,
    hint: error.fault == TransportFault.unknown ? '未知的传输故障' : null,
    raw: '${error.cause}\n${error.stackTrace}',
  );
}

/// HTTP 状态码 → [Failure]。
///
/// `docs/DATA-CONTRACT.md` §2.2 的分档：
/// - `401` / `403` / `429` → 拒绝访问，**必须进长冷却且不得重试**；
/// - 其它非 200（如 1 路 `DIRECTION=2` 的 500）→ 该方向不可用，
///   **不得当作「无车」**（§2.4.4 末段）。
///
/// 这里给 5xx 用 `UPSTREAM_STATUS_NOT_1` 而不是 `UPSTREAM_NO_DATA`，正是为了
/// 不把「服务端坏了」说成「现在没车」。hint 里带状态码方便排查。
Failure mapHttpStatus(int statusCode, {String? raw}) {
  if (statusCode == 401 || statusCode == 403 || statusCode == 429) {
    return Failure.of(ErrorCodes.upstreamDenied, hint: 'HTTP $statusCode，已进入冷却', raw: raw);
  }
  return Failure.of(ErrorCodes.upstreamStatusNot1, hint: 'HTTP $statusCode', raw: raw);
}

/// 业务层 `status != "1"`。见 `docs/DATA-CONTRACT.md` §2.2。
Failure mapStatusNot1({String? status, String? raw}) {
  return Failure.of(
    ErrorCodes.upstreamStatusNot1,
    hint: status == null ? null : 'status=$status',
    raw: raw,
  );
}

/// `hasReal == "0"`：上游明确说「这条线路现在没有实时数据」。
///
/// **这不是错误**，UI 应展示 `RealtimeUnavailable`，而不是错误条
/// （`docs/DATA-CONTRACT.md:97`）。这个函数只服务于日志、埋点、以及需要拿一个
/// `Failure` 来对齐 `docs/ERRORS.md` 错误码表的场合。
Failure mapUpstreamNoData({String? raw}) {
  return Failure.of(ErrorCodes.upstreamNoData, raw: raw);
}

/// 响应体不是合法 JSON。
Failure mapNonJson(String raw) {
  return Failure.of(ErrorCodes.parseNonJson, raw: raw);
}

/// 必要字段缺失。
Failure mapMissingField(String field) {
  return Failure.of(ErrorCodes.parseMissingField, hint: '缺少字段：$field');
}

/// 字段类型与契约不符。
///
/// 只报告运行时类型名，**不打印字段值** —— 值可能是载荷，不该进 hint。
Failure mapTypeMismatch(String field, Object? actual) {
  return Failure.of(ErrorCodes.parseTypeMismatch, hint: '字段 $field 的类型是 ${actual.runtimeType}');
}

/// `status == "1"` 但响应结构不可理解：既无 `list`，也没说「没有实时数据」。
///
/// 对应 `classify_realtime()` 的 `ApiError` 分支（`docs/DATA-CONTRACT.md:84-91`）。
Failure mapSchemaChanged({String? raw, String? hint}) {
  return Failure.of(ErrorCodes.upstreamSchemaChanged, hint: hint, raw: raw);
}

/// 出现未记录的 `statusType`。
///
/// 不阻断解析（其余字段仍然可信），只用于记 `unverified_status_type` ——
/// `docs/DATA-CONTRACT.md:147` 要求记录该事件。
Failure mapUnknownStatusType(String rawValue) {
  final String shown = rawValue.length > 16 ? rawValue.substring(0, 16) : rawValue;
  return Failure.of(ErrorCodes.upstreamUnknownStatusType, hint: 'statusType=$shown');
}
