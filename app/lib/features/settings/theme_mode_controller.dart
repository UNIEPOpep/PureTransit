// 主题模式偏好的解析与持久化。
//
// 只做三件事：把 `theme.mode` 的文本 ↔ `ThemeMode` 对应起来、读出当前值、
// 写入新值。渲染（`MaterialApp.themeMode`）在 `features/app/app_root.dart`。
//
// 为什么解析集中在这里：`tables.dart` 的 `AppPrefs` 注释已经写明「每个 key 的
// 解析规则必须有唯一出口（不要在多处 bool.parse）」。散落的 `switch` 会在
// 加第四个选项时只改到一半。

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/material.dart' show ThemeMode;

import '../../core/error/failure.dart';
import '../../domain/repositories/preferences_repository.dart';

/// 主题模式在 `app_prefs` 里的键（命名约定见 `tables.dart` 的 `AppPrefs`）。
const String prefKeyThemeMode = 'theme.mode';

/// 文本 → 主题模式。
///
/// 未知值与 `null` 都回落 [ThemeMode.system]：这是**偏好**不是事实，读到不认识的
/// 值没有「正确值」可言，跟随系统是最不会让用户困惑的走向。注意这不算
/// AGENTS.md R2 的「把未知包装成已知」—— 我们不声称用户选过什么，只决定
/// 界面的默认呈现，并且 [ThemeModeController.failure] 会把读失败如实带出来。
ThemeMode themeModeFromPref(String? raw) {
  return switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.system,
  };
}

/// 主题模式 → 文本。
String themeModeToPref(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

/// 「跟随系统 / 浅色 / 深色」三项的当前值与持久化。
///
/// 写失败必须回滚到旧值并把 [Failure] 带出来（R10）：设置页据此提示
/// 「没能保存」，否则用户下次启动会发现选择被悄悄忘掉了。
final class ThemeModeController extends ChangeNotifier {
  ThemeModeController({PreferencesRepository? preferences}) : _preferences = preferences;

  PreferencesRepository? _preferences;
  ThemeMode _mode = ThemeMode.system;
  bool _loaded = false;
  Failure? _failure;

  /// 当前主题模式。绑定偏好之前恒为 [ThemeMode.system]。
  ThemeMode get mode => _mode;

  /// 是否已经尝试读过一次偏好（读失败也算读到，失败原因在 [failure]）。
  bool get isLoaded => _loaded;

  /// 最近一次读或写的失败；成功后清空。
  Failure? get failure => _failure;

  /// 偏好存储是否已接上。启动流程在数据库打开后才绑定。
  bool get canPersist => _preferences != null;

  /// 接上偏好存储。启动流程在 `AppDependencies` 就绪后调用，之后才 [load]。
  ///
  /// 允许「先建控制器、后绑定」是因为 `MaterialApp` 必须在第一帧就存在
  /// （`docs/ARCHITECTURE.md` §2.5 的启动状态机），而数据库是异步打开的。
  void bindPreferences(PreferencesRepository preferences) {
    _preferences = preferences;
  }

  /// 读一次已保存的偏好。可重复调用（设置页下拉刷新时会再读）。
  Future<void> load() async {
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) {
      // 没有存储就没有可读的值：停在「跟随系统」，并在 isLoaded 上说清
      // 「已经问过了」，避免调用方无限等待。
      _loaded = true;
      notifyListeners();
      return;
    }
    try {
      final String? raw = await preferences.read(prefKeyThemeMode);
      _mode = themeModeFromPref(raw);
      _failure = null;
    } on Failure catch (error) {
      // 读失败：保留当前值（第一帧是 system），把原因带出去。
      _failure = error;
    }
    _loaded = true;
    notifyListeners();
  }

  /// 选一个新值并写回偏好。写失败回滚到旧值。
  Future<void> select(ThemeMode next) async {
    if (_mode == next) return;

    final ThemeMode previous = _mode;
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) {
      // 没接上存储时仍然让本次会话生效：用户点了一下，界面必须立刻变。
      // 这是「本次不持久化」，不是「假装保存成功」——没有 Toast 说已保存。
      _mode = next;
      notifyListeners();
      return;
    }

    _mode = next;
    notifyListeners();

    try {
      await preferences.write(prefKeyThemeMode, themeModeToPref(next));
      _failure = null;
    } on Failure catch (error) {
      _mode = previous;
      _failure = error;
      notifyListeners();
    }
  }
}
