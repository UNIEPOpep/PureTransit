/// `kAppVersion` 必须与 `pubspec.yaml` 的 `version:` 一致。
///
/// 手写常量换掉 `package_info_plus` 的代价就是会漂移（见 `core/app_info.dart`
/// 的注释）。这条测试把漂移变成红灯，而不是等用户在「关于」里看到一个
/// 半年前的版本号。
library;

import 'dart:io';

import 'package:puretransit/core/app_info.dart';
import 'package:test/test.dart';

void main() {
  test('kAppVersion 与 pubspec.yaml 的 version 一致', () {
    // `flutter test` 的工作目录是 `app/`（AGENTS.md §5.2 的命令表）。
    final File pubspec = File('pubspec.yaml');
    expect(pubspec.existsSync(), isTrue, reason: '工作目录应是 app/');

    final String? line = pubspec
        .readAsLinesSync()
        .where((String l) => l.startsWith('version:'))
        .firstOrNull;
    expect(line, isNotNull, reason: 'pubspec.yaml 必须有 version: 行');

    final String version = line!.substring('version:'.length).trim();
    expect(version, matches(RegExp(r'^\d+\.\d+\.\d+$')), reason: '版本名不得带 Android 版本码');
    expect(
      kAppVersion,
      version,
      reason: '改了 pubspec.yaml 的版本就要同步 core/app_info.dart 的 kAppVersion',
    );
  });
}
