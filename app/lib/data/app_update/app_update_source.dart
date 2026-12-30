import 'dart:convert';
import 'dart:io';

import '../../core/endpoint/endpoint_vault.dart';
import '../../domain/repositories/app_update_port.dart';

abstract interface class UpdatePlatform {
  Future<Directory> updateDirectory();
  Future<String> installedVersion();
  Future<InstallOutcome> install(AppRelease release);
  Future<void> openInstallSettings();
}

/// 传输边界不跟随重定向，目标交给上层逐跳核对。
final class UpdateResponse {
  const UpdateResponse(this.status, this.body, {this.location, this.length});
  final int status;
  final Stream<List<int>> body;
  final String? location;
  final int? length;
}

const maxApkBytes = 256 * 1024 * 1024;
const maxIndexBytes = 1024 * 1024;
const _repo = 'UNIEPOpep/PureTransit';

Uri releaseUri(AppUpdateSource source, [AppRelease? release]) {
  if (release == null) {
    return source == AppUpdateSource.primary
        ? Uri.https(EndpointVault.appDistribution, '/app/latest.json')
        : Uri.https(EndpointVault.releaseApi, '/repos/$_repo/releases/latest');
  }
  final tag = 'v${release.version}';
  final name = 'puretransit-release-$tag.apk';
  return source == AppUpdateSource.primary
      ? Uri.https(EndpointVault.appDistribution, '/app/$name')
      : Uri.https(EndpointVault.releaseSite, '/$_repo/releases/download/$tag/$name');
}

/// 发行附件只允许重定向至 GitHub 自己的文件分发主机。主站与清单不跳转。
bool validAssetRedirect(Uri target) =>
    target.scheme == 'https' &&
    target.userInfo.isEmpty &&
    target.port == 443 &&
    !target.hasFragment &&
    EndpointVault.isReleaseAsset(target.host);

AppRelease parseRelease(List<int> bytes, AppUpdateSource source) {
  const invalid = FormatException('无法识别应用版本信息');
  final Object? root = jsonDecode(utf8.decode(bytes));
  if (root is! Map<String, Object?>) throw invalid;
  Object? version = root['version'];
  Object? size = root['size'];
  Object? digest = root['sha256'];
  Object? notes = root['notes'];
  if (source == AppUpdateSource.github) {
    final tag = root['tag_name'];
    final assets = root['assets'];
    if (root['draft'] != false ||
        root['prerelease'] != false ||
        tag is! String ||
        !tag.startsWith('v') ||
        assets is! List<Object?>)
      throw invalid;
    // 首版是唯一使用历史构建号的公开标签；不把任意后缀剥成正式版。
    version = tag == 'v0.1.0+1' ? '0.1.0' : tag.substring(1);
    final matches = assets.whereType<Map<String, Object?>>().where(
      (a) => a['name'] == 'puretransit-release-$tag.apk' && a['state'] == 'uploaded',
    );
    if (matches.length != 1) throw invalid;
    final asset = matches.single;
    final hash = asset['digest'];
    if (hash is! String || !hash.startsWith('sha256:')) throw invalid;
    digest = hash.substring(7);
    size = asset['size'];
    notes = root['body'];
  }
  if (version is! String ||
      size is! int ||
      size <= 0 ||
      size > maxApkBytes ||
      digest is! String ||
      !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(digest))
    throw invalid;
  compareAppVersions(version, '0.0.0');
  final text = notes is String ? notes.trim() : '';
  return AppRelease(
    version: version,
    size: size,
    sha256: digest.toLowerCase(),
    notes: text.isEmpty ? null : String.fromCharCodes(text.runes.take(600)),
  );
}
