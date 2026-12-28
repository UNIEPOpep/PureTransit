/// [FormPoster] 的 `dio` 实现。见 `docs/DATA-CONTRACT.md` §2.1。
///
/// 这一层**唯一**的职责是把 HTTP 细节翻译成两种干净的东西：
/// - 正常返回 → [FormResponse]（状态码 + 响应体，**任何状态码都不算异常**）
/// - 传输失败 → [TransportException]（由 `error_mapper.dart` 转 `Failure`）
///
/// `dio` 的异常类型、`SocketException`、`TlsException` 全部止步于此，
/// 不得漏到上层 —— 否则 `Failure` 的映射就会散布到多个文件，
/// 违反 `docs/ARCHITECTURE.md:202`「映射只允许在 `error_mapper.dart`」。
library;

import 'dart:io';

import 'package:dio/dio.dart';

import 'error_mapper.dart';
import 'form_poster.dart';

/// 超时上限。`docs/ai/CONVENTIONS.md` §3.2 要求每个 `Future` 都有超时。
///
/// 为什么三个都设成 10 秒：上游是单次 HTTP 往返，没有长轮询也没有流式响应；
/// 实测响应最大约 149 KB，10 秒对移动网络足够宽裕。超时过长会让「没有车」
/// 与「网络卡住」在用户看来没有区别（`ERRORS.md` 要求两者能分开）。
const Duration mygolbsTimeout = Duration(seconds: 10);

/// 用 `dio` 发表单 POST。
final class DioFormPoster implements FormPoster {
  /// [dio] 可注入，便于测试时替换 `HttpClientAdapter`；生产环境用默认实例。
  DioFormPoster({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: mygolbsTimeout,
              sendTimeout: mygolbsTimeout,
              receiveTimeout: mygolbsTimeout,
              // 关键：**不要**让 dio 把非 2xx 当异常抛出。
              // 401/403/429 与其它状态码的处理方式不同（要长冷却 vs 普通失败），
              // 交给 mapHttpStatus 统一判断，而不是在这里就丢掉状态码。
              validateStatus: (status) => status != null,
              // 上游没有 cookie 语义，关掉可以少一处状态。
              followRedirects: false,
            ),
          );

  final Dio _dio;

  @override
  Future<FormResponse> postForm({required String url, required Map<String, String> fields}) async {
    final origin = _originOf(url);
    try {
      final response = await _dio.post<String>(
        url,
        // 手动编码，不用 Map：dio 默认把 Map 当 JSON 序列化，
        // 而上游对 JSON body 会直接失败（DATA-CONTRACT.md:41）。
        data: _encodeFields(fields),
        options: Options(
          contentType: 'application/x-www-form-urlencoded',
          responseType: ResponseType.plain,
          headers: <String, dynamic>{
            // Origin 缺失会被拒（DATA-CONTRACT.md:37）。
            // 从 url 现算，不写字面量（AGENTS.md R1）。
            'Origin': origin,
            'Referer': '$origin/',
          },
        ),
      );

      final status = response.statusCode;
      if (status == null) {
        // 没有状态码就无法区分「被拒」与「失败」，按未知传输故障处理，
        // 不猜成 200（AGENTS.md R2）。
        throw TransportException(TransportFault.unknown, 'HTTP 响应没有状态码', StackTrace.current);
      }
      return FormResponse(statusCode: status, body: response.data ?? '');
    } on TransportException {
      rethrow;
    } on DioException catch (e, st) {
      // 这里只处理**传输**层；状态码类的问题已经在上面作为正常响应返回。
      throw _translate(e, st);
    } on SocketException catch (e, st) {
      throw TransportException(_faultOfSocket(e), e, st);
    } on TlsException catch (e, st) {
      // HandshakeException 也走这里（它 implements TlsException）。
      throw TransportException(TransportFault.tls, e, st);
    } on HttpException catch (e, st) {
      throw TransportException(TransportFault.connectionReset, e, st);
    }
  }

  /// 把 `dio` 的异常折叠成 [TransportFault]。
  ///
  /// **不打印 `e.message`**：dio 的消息里常带完整 URL（`AGENTS.md` R7）。
  /// 需要定位时看 `error_mapper` 产出的 `Failure.code` 即可。
  TransportException _translate(DioException error, StackTrace stackTrace) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      // dio 5.11 新增 `transformTimeout`：响应体变换（解压/解码）阶段超时。
      // 对上层而言同样是「等太久」，归 timeout。
      case DioExceptionType.transformTimeout:
        return TransportException(TransportFault.timeout, error, stackTrace);
      case DioExceptionType.badCertificate:
        return TransportException(TransportFault.tls, error, stackTrace);
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        final inner = error.error;
        if (inner is SocketException) {
          return TransportException(_faultOfSocket(inner), error, stackTrace);
        }
        if (inner is TlsException) {
          return TransportException(TransportFault.tls, error, stackTrace);
        }
        if (inner is HttpException) {
          return TransportException(TransportFault.connectionReset, error, stackTrace);
        }
        return TransportException(TransportFault.unknown, error, stackTrace);
      case DioExceptionType.badResponse:
        // 已经 validateStatus 放行了所有状态码，走到这里说明适配器绕过了判断。
        // 不当成「无车」，也不编造状态码。
        return TransportException(TransportFault.unknown, error, stackTrace);
      case DioExceptionType.cancel:
        return TransportException(TransportFault.unknown, error, stackTrace);
    }
  }

  /// 区分「解析不了域名」与「连不上」。
  ///
  /// 只认 `SocketException` 自带的 OS 错误文案 —— 这不是猜语义，是
  /// 平台 API 明确给出的分类。分不出来时一律 `connectionReset`，
  /// **不要**硬判成「没网」（R2：`NET_OFFLINE` 只能由上层确实知道的情况产生）。
  TransportFault _faultOfSocket(SocketException error) {
    final message = error.message.toLowerCase();
    if (message.contains('failed host lookup') || message.contains('nodename nor servname')) {
      return TransportFault.dns;
    }
    return TransportFault.connectionReset;
  }

  /// 取 scheme + host + port，用来填 `Origin`。
  ///
  /// 上游是 https 默认端口时 `origin` 不含端口，正是协议要求的形态。
  static String _originOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      // 端点来自 EndpointVault，正常情况下必然可解析；解析不了说明
      // vault_data.dart 被改坏了。这里抛传输故障而不是 StateError，
      // 因为调用方按 Failure 处理，不该在数据层抛非 Failure 的异常（R10）。
      throw TransportException(TransportFault.unknown, '端点 URL 无法解析', StackTrace.current);
    }
    return uri.origin;
  }

  /// `application/x-www-form-urlencoded` 编码。
  ///
  /// 用 `Uri.encodeQueryComponent`：它对空格编成 `%20` 而不是 `+`。
  /// 上游实测只用到 ASCII 的 `CMD`/数字/线路名，中文线路名走 UTF-8 百分号
  /// 编码，服务端能解。若将来发现必须用 `+` 表示空格，改这一处即可，
  /// 别在调用点各自拼串。
  static String _encodeFields(Map<String, String> fields) {
    final pairs = <String>[];
    for (final entry in fields.entries) {
      final key = Uri.encodeQueryComponent(entry.key);
      final value = Uri.encodeQueryComponent(entry.value);
      pairs.add('$key=$value');
    }
    return pairs.join('&');
  }
}
