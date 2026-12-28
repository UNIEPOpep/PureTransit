import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart';

void main() {
  String res(String path) => File('android/app/src/main/res/$path').readAsStringSync();

  String? block(String text, String name) =>
      RegExp('<style name="${RegExp.escape(name)}"[^>]*>([\\s\\S]*?)</style>')
          .firstMatch(text)
          ?.group(1);

  String hex(int argb) => (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  test('原生启动主题沿用应用底色，并在 Flutter 首帧前保持同一品牌画面', () {
    for (final (String folder, AppColors colors) in <(String, AppColors)>[
      ('values', AppColors.light),
      ('values-night', AppColors.dark),
    ]) {
      final String colorFile = res('$folder/colors.xml');
      expect(
        colorFile,
        contains('<color name="pt_launch_bg">#${hex(colors.bg.toARGB32())}</color>'),
        reason: '$folder 的启动底色应与语义背景一致',
      );
      final String styles = res('$folder/styles.xml');
      for (final String theme in <String>['LaunchTheme', 'NormalTheme']) {
        final String? body = block(styles, theme);
        expect(body, isNotNull, reason: '$folder 缺少 $theme');
        expect(
          body,
          contains('<item name="android:windowBackground">@drawable/launch_background</item>'),
          reason: '$theme 在首帧前不得退回系统默认白底',
        );
      }
      final String api31 = res('$folder-v31/styles.xml');
      final String? splash = block(api31, 'LaunchTheme');
      expect(splash, isNotNull, reason: 'Android 12 的 $folder 需要独立的启动主题');
      expect(
        splash,
        contains('<item name="android:windowSplashScreenBackground">@color/pt_launch_bg</item>'),
      );
      expect(
        splash,
        contains(
          '<item name="android:windowSplashScreenAnimatedIcon">'
          '@android:color/transparent</item>',
        ),
        reason: '$folder 系统启动画面不得单独放大图标，避免先大图标后 112dp 动画跳变',
      );
      expect(
        splash,
        contains('<item name="android:windowBackground">@drawable/launch_background</item>'),
      );
    }
  });

  test('原生启动背景只有品牌底色，不单独叠静态大图标', () {
    for (final String file in <String>[
      'drawable/launch_background.xml',
      'drawable-v21/launch_background.xml',
    ]) {
      final String background = res(file);
      expect(background, contains('@color/pt_launch_bg'), reason: file);
      expect(
        background,
        isNot(contains('pt_launch_mark')),
        reason: '$file 不单独画静态图标，避免与 Flutter 启动动画形成两段跳变',
      );
      final String xml = background.replaceAll(RegExp(r'xmlns:android="[^"]+"'), '');
      expect(xml, isNot(contains('http://')), reason: '$file 不得引用远程位图');
      expect(xml, isNot(contains('https://')), reason: '$file 不得引用远程位图');
    }
  });

  test('主清单关闭云端备份与设备迁移恢复，并声明 release 必需权限', () {
    final String manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('android:allowBackup="false"'),
      reason: '本地未加密收藏/偏好库不得被 Auto Backup 上传云端或跨机恢复',
    );
    expect(manifest, contains('android.permission.INTERNET'));
    expect(manifest, contains('android.permission.ACCESS_FINE_LOCATION'));
    expect(manifest, isNot(contains('ACCESS_BACKGROUND_LOCATION')), reason: '只查附近与蓝点不需要后台定位');
    expect(
      manifest,
      isNot(contains('usesCleartextTraffic="true"')),
      reason: 'release 不得显式开启明文 HTTP 流量',
    );
  });
}
