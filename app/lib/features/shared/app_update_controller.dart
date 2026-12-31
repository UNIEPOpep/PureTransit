import 'package:flutter/foundation.dart';

import '../../core/error/failure.dart';
import '../../core/error/severity.dart';
import '../../core/time/clock.dart';
import '../../domain/repositories/app_update_port.dart';
import '../../domain/repositories/preferences_repository.dart';

enum UpdatePhase {
  idle,
  checking,
  current,
  available,
  downloading,
  verifying,
  ready,
  permission,
  requested,
  cancelled,
  failed,
}

/// 应用级单一任务。离开设置页不会失去下载进度，授权返回也不重复下载。
final class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    required this.port,
    required this.preferences,
    this.clock = const SystemClock(),
    this.onAvailable,
  });
  final AppUpdatePort port;
  final PreferencesRepository preferences;
  final Clock clock;
  final void Function(String version)? onAvailable;
  static const _autoKey = 'appUpdate.auto';
  static const _timeKey = 'appUpdate.lastAttempt';
  static const _day = Duration(hours: 24);

  UpdatePhase _phase = UpdatePhase.idle;
  UpdatePhase get phase => _phase;
  AppRelease? _release;
  AppRelease? get release => _release;
  String? _installed;
  String? get installed => _installed;
  DownloadProgress? _progress;
  DownloadProgress? get progress => _progress;
  Failure? failure;
  String? preferenceError;
  bool automatic = true;
  bool _loaded = false;
  bool _saving = false;
  bool _foreground = false;
  bool _disposed = false;
  bool _cancelled = false;
  bool _returnFromSettings = false;
  bool _resuming = false;
  DateTime? _lastAttempt;
  bool get canToggle => !_saving && _loaded;
  bool get busy => switch (_phase) {
    UpdatePhase.checking || UpdatePhase.downloading || UpdatePhase.verifying => true,
    _ => false,
  };

  void _set(UpdatePhase phase) {
    _phase = phase;
    if (!_disposed) notifyListeners();
  }

  void _fail(Object error, String message) {
    failure = error is Failure
        ? error
        : Failure(
            code: 'APP_UPDATE_FAILED',
            message: message,
            severity: Severity.warning,
            retryable: true,
          );
    _set(UpdatePhase.failed);
  }

  Future<void> setAutomatic(bool value) async {
    if (!canToggle || _disposed) return;
    _saving = true;
    notifyListeners();
    try {
      await preferences.write(_autoKey, value.toString());
      automatic = value;
      preferenceError = null;
    } on Object {
      preferenceError = '自动检查设置未保存，请重试';
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _load() async {
    try {
      final value = await preferences.read(_autoKey);
      final time = await preferences.read(_timeKey);
      automatic = value == null || value == 'true';
      _lastAttempt = time == null ? null : DateTime.tryParse(time)?.toUtc();
      _loaded = true;
      preferenceError = null;
    } on Object {
      automatic = false;
      preferenceError = '无法读取更新偏好，已暂停自动检查';
    }
    if (!_disposed) notifyListeners();
  }

  void pause() => _foreground = false;

  Future<void> resume() async {
    _foreground = true;
    if (_disposed || _resuming || busy) return;
    _resuming = true;
    try {
      if (_returnFromSettings || _phase == UpdatePhase.ready) {
        _returnFromSettings = false;
        await install();
        return;
      }
      if (_phase == UpdatePhase.permission ||
          _phase == UpdatePhase.requested ||
          _phase == UpdatePhase.cancelled)
        return;
      if (!_loaded) await _load();
      if (_disposed || !_foreground || busy) return;
      // 自更新成功可能终止旧进程；版本回读与自动联网开关、限频无关。
      if (_installed == null) {
        try {
          _installed = await port.installedVersion();
          if (_disposed) return;
          notifyListeners();
        } on Object catch (error) {
          _fail(error, '无法读取当前应用版本');
          return;
        }
      }
      if (_disposed || !_foreground || busy) return;
      await check(automatic: true);
    } finally {
      _resuming = false;
    }
  }

  Future<void> check({required bool automatic}) async {
    if (busy || _disposed) return;
    final now = clock.now().toUtc();
    if (automatic) {
      if (!_foreground || !_loaded || !this.automatic || _saving) return;
      if (_lastAttempt case final last?) {
        final elapsed = now.difference(last);
        if (!elapsed.isNegative && elapsed < _day) return;
      }
    }
    _returnFromSettings = false;
    failure = null;
    _release = null;
    _progress = null;
    _set(UpdatePhase.checking);
    if (automatic) {
      // 先记尝试时间，失败、重启和连续恢复也不会形成请求风暴。
      _lastAttempt = now;
      try {
        await preferences.write(_timeKey, now.toIso8601String());
        preferenceError = null;
      } on Object {
        preferenceError = '无法保存检查时间，已暂停本次自动检查';
        _set(UpdatePhase.idle);
        return;
      }
    }
    try {
      if (!automatic || _installed == null) _installed = await port.installedVersion();
      if (_disposed) return;
      if (automatic && (!_foreground || !this.automatic)) {
        _set(UpdatePhase.idle);
        return;
      }
      final result = await port.latest();
      if (_disposed) return;
      if (compareAppVersions(result.version, _installed ?? '') <= 0) {
        _set(UpdatePhase.current);
        return;
      }
      _release = result;
      _set(UpdatePhase.available);
      if (automatic && this.automatic && _foreground) onAvailable?.call(result.version);
    } on Object catch (error) {
      _fail(error, '无法检查更新，请稍后重试');
    }
  }

  Future<void> download() async {
    final target = _release;
    if (busy || _disposed || target == null) return;
    _cancelled = false;
    _progress = null;
    failure = null;
    _set(UpdatePhase.downloading);
    try {
      await port.download(target, (progress) {
        if (_disposed || _cancelled || _phase != UpdatePhase.downloading) return;
        _progress = progress;
        notifyListeners();
      });
    } on Object catch (error) {
      if (!_cancelled) {
        _fail(error, '下载失败，请重试');
        return;
      }
      // 取消正在读写的请求会中断流，不是来源失败。
    }
    if (_disposed) return;
    _progress = null;
    if (_cancelled) {
      _set(UpdatePhase.available);
      return;
    }
    _set(UpdatePhase.ready);
    if (_foreground) await install();
  }

  void cancel() {
    if (_phase != UpdatePhase.downloading || _cancelled) return;
    _cancelled = true;
    port.cancel();
  }

  Future<void> install() async {
    final target = _release;
    if (_disposed ||
        !_foreground ||
        target == null ||
        !const {
          UpdatePhase.ready,
          UpdatePhase.permission,
          UpdatePhase.requested,
          UpdatePhase.cancelled,
        }.contains(_phase))
      return;
    _set(UpdatePhase.verifying);
    try {
      final result = await port.install(target);
      if (_disposed) return;
      if (result == InstallOutcome.requested) {
        // 自更新会重启进程。即便旧进程收到了成功回调，也以系统实装版本为准。
        final current = await port.installedVersion();
        if (_disposed) return;
        _installed = current;
        if (compareAppVersions(current, target.version) >= 0) {
          _release = null;
          _set(UpdatePhase.current);
          return;
        }
      }
      _set(switch (result) {
        InstallOutcome.cancelled => UpdatePhase.cancelled,
        InstallOutcome.requested => UpdatePhase.requested,
        InstallOutcome.permissionRequired => UpdatePhase.permission,
        InstallOutcome.notForeground => UpdatePhase.ready,
      });
    } on Object catch (error) {
      _fail(error, '安装包校验失败，请重新下载');
    }
  }

  Future<void> authorize() async {
    if (_phase != UpdatePhase.permission || _returnFromSettings || !_foreground || _disposed)
      return;
    _returnFromSettings = true;
    try {
      await port.openInstallSettings();
    } on Object catch (error) {
      _returnFromSettings = false;
      _fail(error, '无法打开系统授权页');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    port.cancel();
    super.dispose();
  }
}
