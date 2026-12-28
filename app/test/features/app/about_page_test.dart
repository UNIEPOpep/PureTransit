import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/app_info.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/features/app/about_page.dart';

void main() {
  const channel = MethodChannel('puretransit/app');
  const device = {
    'version': '2.3.4+56',
    'android': '14',
    'api': '34',
    'brand': '测试品牌',
    'model': 'Model X',
    'abi': 'arm64-v8a',
    'serial': '不应出现的唯一标识',
  };

  final links = <Object?>[];
  final writes = <Object?>[];
  Future<void> pump(WidgetTester tester, {bool unavailable = false, bool large = false}) async {
    links.clear();
    writes.clear();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'runtimeInfo') {
        if (unavailable) throw PlatformException(code: 'error', message: '隐私原文');
        return device;
      }
      expect(call.method, 'openGitHub');
      links.add(call.arguments);
      return true;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') writes.add(call.arguments);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: large ? AppTheme.dark() : AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(large ? 2 : 1)),
          child: AboutPage(activePackVersion: unavailable ? null : '2026.12.13'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(links, isEmpty);
    expect(writes, isEmpty);
  }

  testWidgets('名片与 Star 分别指向作者和项目，不附加参数', (tester) async {
    await pump(tester);
    expect(find.text('UNIEPO'), findsOneWidget);
    expect(find.text('An OIer & Maker'), findsOneWidget);
    expect(find.text('如果你支持问津净途纯净无广告，欢迎在 GitHub 给个 Star。'), findsOneWidget);
    await tester.tap(find.text('@UNIEPOpep'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看 GitHub 仓库'));
    await tester.pumpAndSettle();
    final host = ['github', 'com'].join('.');
    expect(links, [
      Uri.https(host, '/UNIEPOpep').toString(),
      Uri.https(host, '/UNIEPOpep/PureTransit').toString(),
    ]);
    expect(writes, isEmpty);
  });

  testWidgets('作者名片使用随包的头像，点头像打开作者主页', (tester) async {
    await pump(tester);
    final avatar = find.image(const AssetImage('assets/uniepopep.png'));
    expect(avatar, findsOneWidget);
    expect(find.text('U'), findsNothing);
    await tester.tap(avatar);
    await tester.pumpAndSettle();
    expect(links, [
      Uri.https(['github', 'com'].join('.'), '/UNIEPOpep').toString(),
    ]);
  });

  testWidgets('一键复制与预览完全一致，只含安装版本和允许的环境字段', (tester) async {
    await pump(tester);
    const preview =
        '问津净途 2.3.4+56\n系统：Android 14（API 34）\n设备：测试品牌 Model X\n'
        '架构：arm64-v8a\n离线包：2026.12.13';
    expect(find.text(preview), findsOneWidget);
    expect(find.textContaining('不应出现的唯一标识'), findsNothing);
    final copy = find.text('复制运行环境');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(writes, [
      {'text': preview},
    ]);
    expect(find.text('运行环境已复制'), findsOneWidget);
    expect(links, isEmpty);
  });

  testWidgets('系统信息不可用时标明缺失，仍能复制内置版本和离线包状态', (tester) async {
    await pump(tester, unavailable: true);
    const preview = '问津净途 $kAppVersion（内置版本）\n系统与设备信息暂不可用\n离线包：尚未安装';
    expect(find.text(preview), findsOneWidget);
    expect(find.textContaining('隐私原文'), findsNothing);
    final copy = find.text('复制运行环境');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(writes, [
      {'text': preview},
    ]);
  });

  testWidgets('项目双语许可离线可读且和根许可一致，第三方许可可单独聚焦', (tester) async {
    await pump(tester);
    expect(find.textContaining('BY-NC-SA-NCA 1.0'), findsOneWidget);
    final thirdParty = find.bySemanticsLabel('第三方开源许可');
    await tester.ensureVisible(find.text('第三方开源许可'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(thirdParty).getSemanticsData().hasAction(ui.SemanticsAction.tap),
      isTrue,
    );
    expect(find.textContaining('无隶属或授权关系'), findsOneWidget);
    expect(find.textContaining('天地图'), findsOneWidget);
    final license = find.text('查看项目许可证');
    await tester.ensureVisible(license);
    await tester.tap(license);
    await tester.pumpAndSettle();
    final text = await rootBundle.loadString('assets/project_license.txt');
    expect(text, File('../LICENSE').readAsStringSync());
    expect(find.textContaining('简体中文法律文本'), findsWidgets);
    expect(links, isEmpty);
  });

  testWidgets('深色窄屏放大两倍仍能滚动到许可和复制入口', (tester) async {
    tester.view.physicalSize = const ui.Size(320, 580);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, large: true);
    for (final label in ['复制运行环境', '第三方开源许可']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
