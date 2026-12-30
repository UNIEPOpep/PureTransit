import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/error/failure.dart';
import '../../core/error/severity.dart';
import '../../domain/repositories/app_update_port.dart';
import 'app_update_source.dart';

/// 与 Android 只交换版本、摘要和状态；不接收远端提供的安装路径。
final class AndroidAppUpdate implements UpdatePlatform {
  const AndroidAppUpdate();
  static const _channel = MethodChannel('puretransit/app');

  Failure _error(String message) => Failure(
    code: 'APP_UPDATE_PLATFORM',
    message: message,
    severity: Severity.warning,
    retryable: true,
  );

  Future<T> _invoke<T>(String method, String message, [Object? args]) async {
    try {
      final value = await _channel.invokeMethod<T>(method, args);
      if (value != null) return value;
    } on PlatformException {
      throw _error(message);
    } on MissingPluginException {
      throw _error(message);
    }
    throw _error(message);
  }

  @override
  Future<String> installedVersion() async {
    const message = '无法读取当前应用版本';
    final info = await _invoke<Map<Object?, Object?>>('runtimeInfo', message);
    final value = info['version'];
    if (value is! String || value.isEmpty) throw _error(message);
    return value;
  }

  @override
  Future<Directory> updateDirectory() async {
    const message = '无法创建安装包缓存，请检查可用空间';
    final path = await _invoke<String>('appUpdateDirectory', message);
    if (path.isEmpty) throw _error(message);
    return Directory(path);
  }

  @override
  Future<InstallOutcome> install(AppRelease release) async {
    const message = '无法打开系统安装界面，请稍后重试';
    final result = await _invoke<String>('installAppUpdate', message, <String, Object>{
      'version': release.version,
      'size': release.size,
      'sha256': release.sha256,
    });
    return switch (result) {
      'requested' => InstallOutcome.requested,
      'permission' => InstallOutcome.permissionRequired,
      'background' => InstallOutcome.notForeground,
      'cancelled' => InstallOutcome.cancelled,
      'blocked' => throw _error('系统策略已阻止安装'),
      'storage' => throw _error('安装空间不足，请清理存储后重试'),
      'incompatible' => throw _error('此版本与设备不兼容'),
      'conflict' => throw _error('安装包与现有应用冲突'),
      'invalid' => throw _error('系统判定安装包无效，请重新下载'),
      'timeout' => throw _error('等待系统安装结果超时，请重新检查'),
      'signature' => throw _error('签名与当前应用不一致，已拒绝安装'),
      'version' => throw _error('安装包版本不匹配或不能升级，请重新检查'),
      'package' => throw _error('安装包不属于本应用，已拒绝安装'),
      'integrity' => throw _error('安装包不完整或已变更，请重新下载'),
      _ => throw _error(message),
    };
  }

  @override
  Future<void> openInstallSettings() async {
    const message = '无法打开系统授权页，请在系统设置中允许安装此来源的应用';
    if (!await _invoke<bool>('openAppInstallSettings', message)) throw _error(message);
  }
}
