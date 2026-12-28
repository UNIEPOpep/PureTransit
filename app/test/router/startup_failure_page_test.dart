// 启动失败页的两个动作（`docs/UI-DESIGN.md` §2.2 / §4.7）。
//
// 这条路径平时走不到，正因为如此才要用测试钉住「按钮到底做什么」和
// 「什么阶段给哪个按钮」—— 用户在这页时 App 已经打不开了，按错一次就只剩卸载。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/router/router.dart';

Widget _wrap(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

BootstrapStatus _failed(StartupFailureStage stage, Failure failure) {
  final BootstrapStatus status = BootstrapStatus();
  status.markUnavailable(stage: stage, failure: failure);
  return status;
}

void main() {
  testWidgets('数据库阶段：只给「重试」，不给「重置离线数据」', (WidgetTester tester) async {
    // `allowsReset` 在数据库阶段为 false —— 库都打不开时清离线数据既修不好，
    // 又可能连带删掉用户偏好（§2.2 的红线）。
    int retries = 0;
    await tester.pumpWidget(
      _wrap(
        StartupFailurePage(
          bootstrap: _failed(StartupFailureStage.database, Failure.of(ErrorCodes.dbOpenFailed)),
          onRetry: () => retries += 1,
          onResetOfflineData: () async {},
        ),
      ),
    );

    expect(find.text('重试'), findsOneWidget);
    expect(find.text('重置离线数据'), findsNothing);

    await tester.tap(find.text('重试'));
    expect(retries, 1);
  });

  testWidgets('无包阶段：只给「重置离线数据」，不给「重试」', (WidgetTester tester) async {
    // 本机一个包都没有，重试也变不出一个（§2.2 对 `allowsRetry` 的注释）。
    int resets = 0;
    await tester.pumpWidget(
      _wrap(
        StartupFailurePage(
          bootstrap: _failed(StartupFailureStage.missingPack, Failure.of(ErrorCodes.packAbsent)),
          onRetry: () {},
          onResetOfflineData: () async => resets += 1,
        ),
      ),
    );

    expect(find.text('重试'), findsNothing);
    expect(find.text('重置离线数据'), findsOneWidget);

    await tester.tap(find.text('重置离线数据'));
    await tester.pump();
    expect(resets, 1);
  });

  testWidgets('写明重置不删收藏与偏好', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        StartupFailurePage(
          bootstrap: _failed(StartupFailureStage.missingPack, Failure.of(ErrorCodes.packAbsent)),
          onResetOfflineData: () async {},
        ),
      ),
    );

    expect(find.textContaining('不会删除你的收藏和偏好'), findsOneWidget);
  });

  testWidgets('重置进行中：按钮转圈并置灰，连点无效', (WidgetTester tester) async {
    int resets = 0;
    await tester.pumpWidget(
      _wrap(
        StartupFailurePage(
          bootstrap: _failed(StartupFailureStage.missingPack, Failure.of(ErrorCodes.packAbsent)),
          resetting: true,
          onResetOfflineData: () async => resets += 1,
        ),
      ),
    );

    final BusButton button = tester.widget<BusButton>(find.widgetWithText(BusButton, '重置离线数据'));
    expect(button.loading, isTrue);
    expect(button.onPressed, isNull, reason: '重置中必须不可再点');
    expect(resets, 0);
  });

  testWidgets('说清失败阶段与原因提示', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        StartupFailurePage(
          bootstrap: _failed(StartupFailureStage.missingPack, Failure.of(ErrorCodes.packAbsent)),
          onResetOfflineData: () async {},
        ),
      ),
    );

    expect(find.textContaining('还没有可用的离线数据包'), findsOneWidget);
    expect(find.textContaining('重新安装 App'), findsOneWidget);
  });

  testWidgets('未接动作时按钮置灰，不假装能点', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        StartupFailurePage(
          bootstrap: _failed(StartupFailureStage.database, Failure.of(ErrorCodes.dbOpenFailed)),
        ),
      ),
    );

    final BusButton button = tester.widget<BusButton>(find.widgetWithText(BusButton, '重试'));
    expect(button.onPressed, isNull);
  });
}
