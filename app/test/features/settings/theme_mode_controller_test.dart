/// `ThemeModeController` 的行为测试：解析、读、写、写失败回滚。
///
/// 为什么值这么小的一段逻辑也要测：主题模式是「用户选过、下次必须还在」的偏好。
/// 写失败时若不回滚，设置页会一直显示用户刚点的那个选项，而磁盘上还是旧值，
/// 下次启动突然变回去 —— 那是最难解释的一类缺陷。所以失败路径必须有断言。
library;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';
import 'package:puretransit/features/settings/theme_mode_controller.dart';
import 'package:test/test.dart';

/// 内存版偏好存储，可指定读/写失败。
final class _FakePreferences implements PreferencesRepository {
  final Map<String, String> values = <String, String>{};
  final List<(String, String?)> writes = <(String, String?)>[];
  Failure? readFailure;
  Failure? writeFailure;

  @override
  Future<String?> read(String key) async {
    final Failure? failure = readFailure;
    if (failure != null) throw failure;
    return values[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    final Failure? failure = writeFailure;
    if (failure != null) throw failure;
    writes.add((key, value));
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(values);
}

Failure _dbFailure() => Failure.of(ErrorCodes.dbQueryFailed);

void main() {
  group('解析', () {
    test('三个已知值各自映射到对应模式', () {
      expect(themeModeFromPref('light'), ThemeMode.light);
      expect(themeModeFromPref('dark'), ThemeMode.dark);
      expect(themeModeFromPref('system'), ThemeMode.system);
    });

    test('null 与未知值都回落跟随系统', () {
      expect(themeModeFromPref(null), ThemeMode.system);
      expect(themeModeFromPref('sepia'), ThemeMode.system);
    });

    test('写出去的值能被自己读回来', () {
      for (final ThemeMode mode in ThemeMode.values) {
        expect(themeModeFromPref(themeModeToPref(mode)), mode);
      }
    });
  });

  group('读取', () {
    test('没绑定存储时 load 停在跟随系统并标记已读', () async {
      final ThemeModeController controller = ThemeModeController();

      await controller.load();

      expect(controller.mode, ThemeMode.system);
      expect(controller.isLoaded, isTrue);
      expect(controller.canPersist, isFalse);
      expect(controller.failure, isNull);
    });

    test('读到 dark 就切到 dark', () async {
      final _FakePreferences prefs = _FakePreferences()..values['theme.mode'] = 'dark';
      final ThemeModeController controller = ThemeModeController(preferences: prefs);

      await controller.load();

      expect(controller.mode, ThemeMode.dark);
      expect(controller.failure, isNull);
      expect(controller.isLoaded, isTrue);
    });

    test('读失败时带回 Failure，不伪装成「没设置过」', () async {
      final _FakePreferences prefs = _FakePreferences()..readFailure = _dbFailure();
      final ThemeModeController controller = ThemeModeController(preferences: prefs);

      await controller.load();

      expect(controller.mode, ThemeMode.system);
      expect(controller.failure, isNotNull);
      expect(controller.isLoaded, isTrue);
    });
  });

  group('写入', () {
    test('选新值时立刻生效并写回偏好', () async {
      final _FakePreferences prefs = _FakePreferences();
      final ThemeModeController controller = ThemeModeController(preferences: prefs);
      await controller.load();
      int notifications = 0;
      controller.addListener(() => notifications++);

      await controller.select(ThemeMode.dark);

      expect(controller.mode, ThemeMode.dark);
      expect(prefs.values['theme.mode'], 'dark');
      expect(prefs.writes, <(String, String?)>[('theme.mode', 'dark')]);
      expect(notifications, 1);
    });

    test('写失败回滚到旧值，并把失败带出来', () async {
      final _FakePreferences prefs = _FakePreferences()
        ..values['theme.mode'] = 'light'
        ..writeFailure = _dbFailure();
      final ThemeModeController controller = ThemeModeController(preferences: prefs);
      await controller.load();

      await controller.select(ThemeMode.dark);

      expect(controller.mode, ThemeMode.light, reason: '写失败后界面不能停在没落盘的选项上');
      expect(controller.failure, isNotNull);
      expect(prefs.values['theme.mode'], 'light');
    });

    test('选中同一个值不重复写', () async {
      final _FakePreferences prefs = _FakePreferences();
      final ThemeModeController controller = ThemeModeController(preferences: prefs);
      await controller.load();

      await controller.select(ThemeMode.system);

      expect(prefs.writes, isEmpty);
    });

    test('没绑定存储时仍然让本次会话生效', () async {
      final ThemeModeController controller = ThemeModeController();
      await controller.load();

      await controller.select(ThemeMode.dark);

      expect(controller.mode, ThemeMode.dark);
      expect(controller.failure, isNull);
    });
  });
}
