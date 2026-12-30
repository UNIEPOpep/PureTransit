import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/dart.dart' show DartSha256;

import '../../core/error/failure.dart';
import '../../core/error/severity.dart';
import '../../core/net/rate_limiter.dart';
import '../../domain/repositories/app_update_port.dart';
import 'app_update_source.dart';

/// 不把错误响应、带签名的临时下载地址或本地路径传入界面。
Failure _failure(String code, String message) => Failure(
  code: 'APP_UPDATE_$code',
  message: message,
  severity: Severity.warning,
  retryable: true,
);

final class AppUpdateClient implements AppUpdatePort {
  AppUpdateClient({required this.platform, Future<UpdateResponse> Function(Uri)? open})
    : _open = open;

  final UpdatePlatform platform;
  final Future<UpdateResponse> Function(Uri)? _open;
  final _limits = <String, RateLimiter>{};
  _Transfer? _active;
  int _generation = 0;

  @override
  Future<String> installedVersion() => platform.installedVersion();
  @override
  Future<InstallOutcome> install(AppRelease release) => platform.install(release);
  @override
  Future<void> openInstallSettings() => platform.openInstallSettings();
  @override
  void cancel() {
    _generation++;
    _active?.abort();
  }

  @override
  Future<AppRelease> latest() => _trySources(null, (source, transfer, stream) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > maxIndexBytes) throw const FormatException('清单过大');
      bytes.add(chunk);
    }
    return parseRelease(bytes.takeBytes(), source);
  });

  @override
  Future<void> download(AppRelease release, void Function(DownloadProgress) onProgress) async {
    // 文件名只可能来自已校验的十六进制摘要。临时文件不暴露给安装器。
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(release.sha256) ||
        release.size < 1 ||
        release.size > maxApkBytes) {
      throw _failure('INVALID', '安装包信息无效，请重新检查');
    }
    try {
      compareAppVersions(release.version, '0.0.0');
      final generation = _generation;
      final directory = await platform.updateDirectory();
      if (generation != _generation) throw _failure('CANCELLED', '已取消下载');
      final path = '${directory.path}/${release.sha256}';
      final staging = File('$path.part');
      await _trySources<void>(release, (source, transfer, stream) async {
        var received = 0;
        final hash = const DartSha256().newHashSink();
        final file = await staging.open(mode: FileMode.write);
        try {
          onProgress((source: source, received: 0));
          await for (final chunk in stream) {
            transfer.ensureActive();
            received += chunk.length;
            if (received > release.size) throw const FormatException('安装包过大');
            await file.writeFrom(chunk);
            hash.add(chunk);
            onProgress((source: source, received: received));
          }
        } finally {
          await file.close();
          hash.close();
        }
        transfer.ensureActive();
        final hex = (await hash.hash()).bytes
            .map((v) => v.toRadixString(16).padLeft(2, '0'))
            .join();
        if (received != release.size || hex != release.sha256) {
          throw const FormatException('安装包校验失败');
        }
        transfer.ensureActive();
        await staging.rename('$path.apk');
      });
    } on FileSystemException {
      throw _failure('STORAGE', '无法保存安装包，请检查可用空间');
    } on FormatException {
      throw _failure('INVALID', '安装包信息无效，请重新检查');
    }
  }

  Future<T> _trySources<T>(
    AppRelease? release,
    Future<T> Function(AppUpdateSource, _Transfer, Stream<List<int>>) consume,
  ) async {
    final check = release == null;
    for (final source in AppUpdateSource.values) {
      final transfer = _Transfer(_open, _limits);
      _active = transfer;
      try {
        final stream = await transfer.start(source, release);
        final result = await consume(source, transfer, stream);
        transfer.ensureActive();
        return result;
      } on FileSystemException {
        // 本机写入失败不应换源再下载一次。
        rethrow;
      } on Object {
        if (transfer.cancelled) throw _failure('CANCELLED', '已取消下载');
        // 只对来源失败做一次兜底，最终报错区分检查与下载。
        if (source == AppUpdateSource.github) {
          throw check
              ? _failure('CHECK', '无法检查更新，两个来源均不可用')
              : _failure('DOWNLOAD', '下载失败，两个来源均未提供可验证的安装包');
        }
      } finally {
        transfer.close();
        if (identical(_active, transfer)) _active = null;
      }
    }
    throw StateError('无可用更新源');
  }
}

/// 每个来源独占短生命周期连接，取消或换源时中断未完成的请求。
final class _Transfer {
  _Transfer(this.open, this.limits);
  final Future<UpdateResponse> Function(Uri)? open;
  final Map<String, RateLimiter> limits;
  HttpClient? _client;
  bool cancelled = false;
  bool _expired = false;
  Timer? _deadline;

  void ensureActive() {
    if (cancelled || _expired) throw const HttpException('请求已终止');
  }

  void abort() {
    cancelled = true;
    close();
  }

  void close() {
    _deadline?.cancel();
    _client?.close(force: true);
  }

  Future<UpdateResponse> _request(Uri uri) async {
    if (open case final handler?) return handler(uri);
    final client = _client ??= HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close();
    return UpdateResponse(
      response.statusCode,
      response,
      location: response.headers.value(HttpHeaders.locationHeader),
      length: response.contentLength,
    );
  }

  Future<Stream<List<int>>> start(AppUpdateSource source, AppRelease? release) async {
    var uri = releaseUri(source, release);
    final limit = release?.size ?? maxIndexBytes;
    final timeout = Duration(seconds: release == null ? 8 : 20);
    _deadline = Timer(release == null ? timeout : const Duration(minutes: 10), () {
      _expired = true;
      close();
    });
    for (var hop = 0; hop <= 3; hop++) {
      final limiter = limits.putIfAbsent(uri.host, RateLimiter.new);
      await limiter.acquire();
      ensureActive();
      final response = await _request(uri).timeout(timeout);
      ensureActive();
      if (response.status == 429) limiter.onRateLimited(const Duration(minutes: 1));
      if (response.status == 200) {
        if ((response.length ?? -1) > limit) throw const FormatException('响应过大');
        return response.body.timeout(timeout);
      }
      final location = response.location;
      if (source != AppUpdateSource.github ||
          release == null ||
          location == null ||
          !const {301, 302, 303, 307, 308}.contains(response.status))
        break;
      uri = uri.resolve(location);
      if (!validAssetRedirect(uri)) break;
      await response.body.listen(null).cancel();
    }
    throw const HttpException('更新源响应无效');
  }
}
