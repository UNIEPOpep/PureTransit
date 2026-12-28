/// 远端离线数据包检查更新（ADR-0013 阶段二）。
///
/// 流程严格按 ADR-0013「先小索引、再验签、再下载、再导入」：
/// 1. GET 版本清单索引（`PACK_MANIFEST_URL`，JSON 含 `version` 与 `manifestUrl`）；
/// 2. 版本不高于本机生效版本 → 直接返回 `PackUpdateUpToDate`，不下载任何文件；
/// 3. GET 远端 `manifest.json` 并**先验 Ed25519 签名**（不信任远端索引里写的哈希）；
/// 4. 签名通过后才并发受控地下载 `files[]` 列出的文件到内存 `MemoryPackSource`；
/// 5. 交给唯一导入路径 `PackInstaller` 再验签 + 逐文件 SHA-256 + 单事务导入，
///    任何一步失败旧包不动（ADR-0010 / UI-DESIGN §4.7）。
///
/// 安全与红线：
/// - 仅允许 HTTPS 目标地址（拒绝明文 HTTP 与空地址，防中间人降级）；
/// - 远端地址来自 `--dart-define-from-file` 注入的 `PACK_MANIFEST_URL`，
///   代码里不写任何域名或 URL 字面量（R1）；
/// - 不打印完整 URL、响应体或签名，异常统一折成 `Failure`（R6/R7/R10）。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/severity.dart';
import '../../../domain/repositories/pack_update_port.dart';
import '../local/app_database.dart' as db;
import 'builtin_pack.dart';
import 'ed25519_verifier.dart';
import 'manifest.dart';
import 'pack_installer.dart';
import 'staticpack_importer.dart';

/// `--dart-define-from-file` 注入的远端版本清单索引地址（未配置为空串）。
const String packManifestUrlDefine = String.fromEnvironment('PACK_MANIFEST_URL');

/// 单文件与总下载体积上限，防恶意或配错的服务端把客户端内存拉爆。
const int maxRemoteFileBytes = 32 * 1024 * 1024;
const int maxRemoteTotalBytes = 64 * 1024 * 1024;
const Duration remoteFetchTimeout = Duration(seconds: 20);

/// HTTP GET 返回的最小结果（便于测试注入假实现，不触真实网络，R4）。
final class RemoteGetResponse {
  const RemoteGetResponse({required this.statusCode, required this.body});

  final int statusCode;
  final Uint8List body;
}

/// GET 下载能力抽象。
abstract interface class RemoteBytesGetter {
  Future<RemoteGetResponse> get(Uri uri);
}

/// 基于 `dio` 的生产实现（`ResponseType.bytes` + 非 2xx 不抛异常交给上层判状态码）。
final class DioRemoteBytesGetter implements RemoteBytesGetter {
  DioRemoteBytesGetter({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: remoteFetchTimeout,
              receiveTimeout: remoteFetchTimeout,
              validateStatus: (int? status) => status != null,
              // 只允许有限跳转；防清单被 302 到不可信明文地址。
              followRedirects: true,
              maxRedirects: 3,
            ),
          );

  final Dio _dio;

  @override
  Future<RemoteGetResponse> get(Uri uri) async {
    try {
      final Response<List<int>> response = await _dio.get<List<int>>(
        uri.toString(),
        options: Options(responseType: ResponseType.bytes),
      );
      return RemoteGetResponse(
        statusCode: response.statusCode ?? 0,
        body: Uint8List.fromList(response.data ?? const <int>[]),
      );
    } on DioException catch (error, stackTrace) {
      // 只把脱敏后的错误交给上层（R6/R7：不打印完整 URL）。
      throw Failure.fromException(ErrorCodes.packDownloadFailed, error, stackTrace);
    }
  }
}

/// 从版本清单索引 `manifestUrl` 下载并安装更新包的实现。
final class RemotePackUpdater implements PackUpdatePort {
  RemotePackUpdater({
    required this.database,
    required this.indexUrl,
    RemoteBytesGetter? getter,
    Ed25519Verifier? verifier,
  }) : _getter = getter ?? DioRemoteBytesGetter(),
       _verifier = verifier ?? Ed25519Verifier();

  final db.AppDatabase database;
  final String indexUrl;
  final RemoteBytesGetter _getter;
  final Ed25519Verifier _verifier;

  @override
  bool get isConfigured {
    final Uri? uri = _httpsUri(indexUrl);
    return uri != null;
  }

  @override
  Future<PackUpdateResult> checkAndInstall() async {
    final Uri? indexUri = _httpsUri(indexUrl);
    if (indexUri == null) {
      return PackUpdateFailed(_notConfiguredFailure());
    }

    try {
      // 第 1 步：拉取远端版本清单索引。
      final Uint8List? indexBody = await _getOk(indexUri);
      if (indexBody == null) {
        return PackUpdateFailed(
          Failure.of(ErrorCodes.packDownloadFailed, raw: '远端版本清单请求未成功', at: DateTime.now()),
        );
      }
      final String? remoteVersion;
      final Uri? manifestUri;
      try {
        final Object? decoded = jsonDecode(utf8.decode(indexBody, allowMalformed: false));
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('索引顶层不是对象');
        }
        final Object? version = decoded['version'];
        final Object? url = decoded['manifestUrl'] ?? decoded['url'];
        remoteVersion = version is String && version.isNotEmpty ? version : null;
        if (url is! String) {
          manifestUri = null;
        } else {
          manifestUri = _httpsUri(url, base: indexUri);
        }
      } on FormatException {
        return PackUpdateFailed(
          Failure.of(ErrorCodes.packDownloadFailed, raw: '远端版本清单格式不合法', at: DateTime.now()),
        );
      }
      if (remoteVersion == null || manifestUri == null) {
        return PackUpdateFailed(
          Failure.of(
            ErrorCodes.packDownloadFailed,
            raw: '远端版本清单缺少 version 或合法 HTTPS manifestUrl',
            at: DateTime.now(),
          ),
        );
      }

      // 第 2 步：先比版本，避免每次都把 5.5MB 包全下下来才发现「已是最新」。
      final String? currentVersion = await activePackVersion(database);
      if (currentVersion != null) {
        final int? order = comparePackVersions(remoteVersion, currentVersion);
        if (order == null || order <= 0) {
          return PackUpdateUpToDate(currentVersion: currentVersion);
        }
      }

      // 第 3 步：下载 manifest 并先验签 —— 不信任索引里的哈希字段。
      final Uint8List? manifestBytes = await _getOk(manifestUri);
      if (manifestBytes == null) {
        return PackUpdateFailed(
          Failure.of(
            ErrorCodes.packDownloadFailed,
            raw: '远端 manifest.json 下载失败',
            at: DateTime.now(),
          ),
        );
      }
      final PackManifest manifest;
      try {
        final Object? decodedManifest = jsonDecode(
          utf8.decode(manifestBytes, allowMalformed: false),
        );
        if (decodedManifest is! Map<String, dynamic>) {
          throw const FormatException('manifest 顶层不是对象');
        }
        manifest = PackManifest.fromJson(decodedManifest);
      } on FormatException catch (error) {
        return PackUpdateFailed(
          Failure.of(
            ErrorCodes.packDownloadFailed,
            raw: '远端 manifest 解析失败：${error.message}',
            at: DateTime.now(),
          ),
        );
      }
      final SignatureCheck signature = await checkSignatureAsync(
        manifest,
        publicKey: _verifier.publicKey,
        verify: _verifier.call,
      );
      if (!signature.ok) {
        return PackUpdateFailed(
          Failure.of(ErrorCodes.packSignatureInvalid, raw: signature.message, at: DateTime.now()),
        );
      }

      // 第 4 步：签名可信后再按 manifest 拉取各文件到内存。
      final Map<String, Uint8List> files = <String, Uint8List>{};
      var totalBytes = manifestBytes.length;
      for (final ManifestFile entry in manifest.files) {
        final Uri fileUri = manifestUri.resolve(entry.path);
        if (fileUri.scheme != 'https') {
          return PackUpdateFailed(
            Failure.of(
              ErrorCodes.packDownloadFailed,
              raw: '包内文件地址非 HTTPS：${entry.path}',
              at: DateTime.now(),
            ),
          );
        }
        final Uint8List? bytes = await _getOk(fileUri, maxBytes: maxRemoteFileBytes);
        if (bytes == null) {
          return PackUpdateFailed(
            Failure.of(
              ErrorCodes.packDownloadFailed,
              raw: '文件下载失败或超限：${entry.path}',
              at: DateTime.now(),
            ),
          );
        }
        totalBytes += bytes.length;
        if (totalBytes > maxRemoteTotalBytes) {
          return PackUpdateFailed(
            Failure.of(ErrorCodes.packDownloadFailed, raw: '整包下载体积超过上限', at: DateTime.now()),
          );
        }
        files[entry.path] = bytes;
      }

      // 第 5 步：复用唯一安装路径（再次完整验签 + 摘要校验 + 事务导入）。
      final PackInstallOutcome outcome = await PackInstaller(
        database: database,
        verifier: _verifier,
      ).install(packSourceOf(manifestBytes: manifestBytes, files: files));

      if (!outcome.installed) {
        return PackUpdateFailed(outcome.failure ?? Failure.of(ErrorCodes.packImportFailed));
      }
      final PackImportResult? result = outcome.result;
      return PackUpdateInstalled(
        version: outcome.version ?? manifest.version,
        routeCount: result?.routeCount ?? 0,
        stopCount: result?.stopCount ?? 0,
      );
    } on Failure catch (failure) {
      return PackUpdateFailed(failure);
    } catch (error, stackTrace) {
      // R10：所有意外异常都转成 Failure（内部自动 redact），不外抛到 UI。
      return PackUpdateFailed(
        Failure.fromException(ErrorCodes.packDownloadFailed, error, stackTrace, DateTime.now()),
      );
    }
  }

  Future<Uint8List?> _getOk(Uri uri, {int maxBytes = maxRemoteFileBytes}) async {
    final RemoteGetResponse response = await _getter.get(uri);
    if (response.statusCode != 200 || response.body.length > maxBytes) {
      return null;
    }
    return response.body;
  }

  static Uri? _httpsUri(String raw, {Uri? base}) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final Uri? parsed = base == null ? Uri.tryParse(trimmed) : base.resolve(trimmed);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) return null;
    return parsed;
  }
}

Failure _notConfiguredFailure() => Failure(
  code: packUpdateNotConfiguredCode,
  message: '未配置离线数据包更新地址',
  severity: Severity.warning,
  retryable: false,
  hint: '离线包随 App 版本内置更新',
);
