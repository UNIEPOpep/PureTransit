/// 设置页的行为测试：三块内容、离线包两种状态、主题切换真的落到控制器。
///
/// 这一页的大部分价值在「不撒谎」上：没装包时说「尚未安装」，没有版本清单时
/// 说「未检查」并禁用按钮。所以断言集中在**文案与按钮可用性**，
/// 而不是像素。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:puretransit/domain/repositories/app_update_port.dart';
import 'package:puretransit/features/shared/app_update_controller.dart';

import 'update_fakes.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';
import 'package:puretransit/domain/repositories/pack_update_port.dart';
import 'package:puretransit/features/settings/pack_update_controller.dart';
import 'package:puretransit/features/settings/settings_page.dart';
import 'package:puretransit/features/settings/dark_map_filter_controller.dart';
import 'package:puretransit/features/settings/theme_mode_controller.dart';

final class _MemoryPreferences implements PreferencesRepository {
  final Map<String, String> values = <String, String>{};

  /// 让下一次读/写失败。
  Failure? failWith;

  @override
  Future<String?> read(String key) async {
    if (failWith case final Failure failure) throw failure;
    return values[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    if (failWith case final Failure failure) throw failure;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(values);
}

Widget _host(Widget child) {
  return MaterialApp(theme: AppTheme.light(), home: child);
}

final class _PackPort implements PackUpdatePort {
  @override
  bool get isConfigured => true;
  @override
  Future<PackUpdateResult> checkAndInstall() async =>
      const PackUpdateInstalled(version: '2026.12.31', routeCount: 23, stopCount: 41);
}

void main() {
  testWidgets('自动更新离线数据包可单独关闭，手动更新后立即切换版本和方向数', (tester) async {
    final prefs = UpdatePrefs()..values['appUpdate.auto'] = 'true';
    final pack = PackUpdateController(port: _PackPort(), preferences: prefs);
    addTearDown(pack.dispose);
    await pack.resume();
    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: ThemeModeController(preferences: prefs),
          darkMap: DarkMapFilterController(preferences: prefs),
          activePackVersion: '2026.12.26',
          routeCount: 22,
          packUpdate: pack,
        ),
      ),
    );
    final toggle = find.text('自动更新离线数据包');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(find.text('2026.12.31 版'), findsOneWidget);
    expect(find.text('23 条线路方向'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(prefs.values['packUpdate.auto'], 'false');
    expect(prefs.values['appUpdate.auto'], 'true');
    await tester.ensureVisible(find.text('检查更新'));
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已更新到 2026.12.31'), findsOneWidget);
  });
  testWidgets('手动检查可重试，切源重置进度，授权与离线数据包互不干扰', (tester) async {
    final prefs = UpdatePrefs()..values['appUpdate.auto'] = 'false';
    final port = UpdatePort()..failed = true;
    final c = AppUpdateController(port: port, preferences: prefs);
    addTearDown(c.dispose);
    await c.resume();
    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: ThemeModeController(preferences: prefs),
          darkMap: DarkMapFilterController(preferences: prefs),
          appUpdate: c,
        ),
      ),
    );
    expect(find.text('应用更新'), findsOneWidget);
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pump();
    }

    await tap('检查应用更新');
    expect(find.textContaining('已是最新'), findsNothing);
    port.failed = false;
    await tap('重新检查');
    expect(find.textContaining('0.1.2'), findsOneWidget);
    port.waiting = Completer<void>();
    await tap('下载更新');
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.5);
    port.report?.call((source: AppUpdateSource.github, received: 0));
    await tester.pump();
    expect(find.textContaining('GitHub'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0);
    port.outcome = InstallOutcome.permissionRequired;
    port.waiting?.complete();
    await tester.pumpAndSettle();
    await tap('去授权');
    expect(port.opens, 1);
    expect(find.text('状态：未检查'), findsOneWidget);
  });
  testWidgets('没装离线包时如实写「尚未安装」', (WidgetTester tester) async {
    final ThemeModeController theme = ThemeModeController(preferences: _MemoryPreferences());

    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: theme,
          darkMap: DarkMapFilterController(preferences: _MemoryPreferences()),
          activePackVersion: null,
          routeCount: null,
        ),
      ),
    );

    expect(find.text('尚未安装离线数据包'), findsOneWidget);
    expect(find.text('线路条数未知'), findsOneWidget);
    // 没有版本清单来源就不能说「最新」。
    expect(find.text('状态：未检查'), findsOneWidget);
    expect(find.text('最新'), findsNothing);
  });

  testWidgets('已装包时显示版本与线路条数', (WidgetTester tester) async {
    final ThemeModeController theme = ThemeModeController(preferences: _MemoryPreferences());

    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: theme,
          darkMap: DarkMapFilterController(preferences: _MemoryPreferences()),
          activePackVersion: '2026-11-28',
          routeCount: 312,
        ),
      ),
    );

    expect(find.text('2026-11-28 版'), findsOneWidget);
    expect(find.text('312 条线路方向'), findsOneWidget);
  });

  testWidgets('「检查更新」在缺少版本清单时禁用', (WidgetTester tester) async {
    final ThemeModeController theme = ThemeModeController(preferences: _MemoryPreferences());

    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: theme,
          darkMap: DarkMapFilterController(preferences: _MemoryPreferences()),
        ),
      ),
    );

    final BusButton button = tester.widget<BusButton>(find.widgetWithText(BusButton, '检查更新'));
    expect(button.onPressed, isNull);
  });

  testWidgets('选「深色」会写进偏好并生效', (WidgetTester tester) async {
    final _MemoryPreferences prefs = _MemoryPreferences();
    final ThemeModeController theme = ThemeModeController(preferences: prefs);
    await theme.load();

    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: theme,
          darkMap: DarkMapFilterController(preferences: _MemoryPreferences()),
        ),
      ),
    );
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    expect(theme.mode, ThemeMode.dark);
    expect(prefs.values['theme.mode'], 'dark');
  });

  testWidgets('设置可以进入关于，许可与版本不再重复铺开', (WidgetTester tester) async {
    final ThemeModeController theme = ThemeModeController(preferences: _MemoryPreferences());
    int opened = 0;
    await tester.pumpWidget(
      _host(
        SettingsPage(
          theme: theme,
          darkMap: DarkMapFilterController(preferences: _MemoryPreferences()),
          onOpenAbout: () => opened++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final about = find.text('关于问津净途');
    await tester.ensureVisible(about);
    await tester.tap(about);
    expect(opened, 1);
    expect(find.text('开源许可'), findsNothing);
  });

  testWidgets('深色地图方式三档都在，选一档写进偏好', (WidgetTester tester) async {
    final _MemoryPreferences prefs = _MemoryPreferences();
    final DarkMapFilterController darkMap = DarkMapFilterController(preferences: prefs);
    await darkMap.load();
    final ThemeModeController theme = ThemeModeController(preferences: _MemoryPreferences());
    addTearDown(darkMap.dispose);

    await tester.pumpWidget(_host(SettingsPage(theme: theme, darkMap: darkMap)));

    expect(find.text('深色模式地图'), findsOneWidget);
    for (final MapTileFilter filter in MapTileFilter.presets) {
      expect(find.text(filter.label), findsOneWidget, reason: '预设 ${filter.id} 的文案要在');
    }

    await tester.tap(find.text(MapTileFilter.dim15.label));
    await tester.pumpAndSettle();

    expect(darkMap.filter.id, 'dim15');
    expect(prefs.values[prefKeyDarkMapFilter], 'dim15');
  });

  testWidgets('深色地图读失败时如实提示，不假装已保存', (WidgetTester tester) async {
    final _MemoryPreferences prefs = _MemoryPreferences()
      ..failWith = Failure.of(ErrorCodes.dbQueryFailed);
    final DarkMapFilterController darkMap = DarkMapFilterController(preferences: prefs);
    await darkMap.load();
    final ThemeModeController theme = ThemeModeController(preferences: _MemoryPreferences());
    addTearDown(darkMap.dispose);

    await tester.pumpWidget(_host(SettingsPage(theme: theme, darkMap: darkMap)));

    expect(find.textContaining('没能读写本机偏好'), findsOneWidget);
  });
}
