// 手动与前台自动更新共用一个下载和事务导入入口，不启动后台定时任务。
import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../core/time/clock.dart';
import '../../domain/repositories/pack_update_port.dart';
import '../../domain/repositories/preferences_repository.dart';

class PackUpdateController extends ChangeNotifier {
  PackUpdateController({
    required this.port,
    this.onInstalled,
    this.preferences,
    this.clock = const SystemClock(),
  });

  final PackUpdatePort port;
  final Future<void> Function()? onInstalled;
  final PreferencesRepository? preferences;
  final Clock clock;
  static const _autoKey = 'packUpdate.auto';
  static const _timeKey = 'packUpdate.lastAttempt';

  bool _busy = false;
  bool _resuming = false;
  int _attempt = 0;
  bool _saving = false;
  bool _active = false;
  bool _disposed = false;
  bool _automatic = true;
  bool _loaded = false;
  String? _statusText;
  String? _preferenceError;
  DateTime? _lastAttempt;
  PackUpdateInstalled? _installed;

  bool get busy => _busy;
  bool get isConfigured => port.isConfigured;
  bool get automatic => _automatic;
  bool get canToggle => _loaded && !_saving && isConfigured;
  String? get preferenceError => _preferenceError;
  PackUpdateInstalled? get installed => _installed;
  String get statusLabel => _statusText ?? (isConfigured ? '未检查' : '未配置更新源');
  String? get note => isConfigured ? null : '当前构建没有配置离线数据包更新地址，暂时无法检查更新。离线包随 App 版本内置更新。';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> setAutomatic(bool value) async {
    final store = preferences;
    if (_disposed || !canToggle || store == null) return;
    _saving = true;
    _notify();
    try {
      await store.write(_autoKey, value.toString());
      _automatic = value;
      _preferenceError = null;
    } on Object {
      _preferenceError = '离线数据包自动更新设置未保存，请重试';
    } finally {
      _saving = false;
      _notify();
    }
  }

  void pause() => _active = false;

  Future<void> resume() async {
    _active = true;
    final store = preferences;
    if (_disposed || _resuming || !isConfigured || store == null || _busy || _saving) return;
    _resuming = true;
    // 读写偏好期间手动检查可能已经开始甚至完成，不能再发起第二轮。
    final attempt = _attempt;
    try {
      if (!_loaded) {
        final value = await store.read(_autoKey);
        final time = await store.read(_timeKey);
        _automatic = value == null || value == 'true';
        _lastAttempt = time == null ? null : DateTime.tryParse(time)?.toUtc();
        _loaded = true;
        _preferenceError = null;
        _notify();
      }
      if (_disposed || !_active || !_automatic || _saving || _busy || _attempt != attempt) return;
      final now = clock.now().toUtc();
      if (_lastAttempt case final last?) {
        final elapsed = now.difference(last);
        if (!elapsed.isNegative && elapsed < const Duration(hours: 24)) return;
      }
      // 尝试前持久化，避免断网时每次进入前台或重启都重新下载。
      await store.write(_timeKey, now.toIso8601String());
      _lastAttempt = now;
      _preferenceError = null;
      if (!_disposed && _active && _automatic && !_saving && _attempt == attempt) await checkNow();
    } on Object {
      // 读写失败不是首次使用。不能在不清楚用户选择时擅自发起自动下载。
      if (!_loaded) _automatic = false;
      _preferenceError = '无法读写更新偏好，本次未自动更新离线数据包';
      _notify();
    } finally {
      _resuming = false;
    }
  }

  Future<void> checkNow() async {
    if (_disposed || !isConfigured || _busy) return;
    _attempt++;
    _busy = true;
    _statusText = '正在检查…';
    _notify();
    try {
      final result = await port.checkAndInstall();
      if (_disposed) return;
      switch (result) {
        case PackUpdateInstalled(:final version):
          _installed = result;
          try {
            await onInstalled?.call();
            _statusText = '已更新到 $version 版';
          } on Object {
            // 执行回调时事务已提交，不能把刷新失败描述成导入回滚。
            _statusText = '已安装 $version 版，请重启应用刷新目录';
          }
        case PackUpdateUpToDate(:final currentVersion):
          _statusText = '最新（当前 $currentVersion 版）';
        case PackUpdateFailed(:final failure):
          _statusText = result.isNotConfigured ? '未配置更新源' : '${failure.message} · 旧包仍可用';
      }
    } on Object {
      _statusText = '检查异常中断 · 旧包仍可用';
    } finally {
      _busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
