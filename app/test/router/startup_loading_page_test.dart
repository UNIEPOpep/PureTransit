import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart' show AppTheme;
import 'package:puretransit/router/startup_loading_page.dart';

void main() {
  Widget app({bool reduced = false}) => MaterialApp(
    theme: reduced ? AppTheme.dark() : AppTheme.light(),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: reduced, textScaler: const TextScaler.linear(2)),
        child: const StartupLoadingPage(),
      ),
    ),
  );

  testWidgets('启动页以品牌标志和行进的站点替代转圈，移除时立即停下', (tester) async {
    await tester.pumpWidget(app());
    expect(find.text('问津净途'), findsOneWidget);
    expect(find.text('正在打开本地数据…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final marker = find.byKey(const ValueKey('arrival-marker'));
    final start = tester.getCenter(marker);
    await tester.pump(const Duration(milliseconds: 420));
    expect(tester.getCenter(marker).dx, greaterThan(start.dx));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏深色下切换移除动画，站点静止、加载说明仍在', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 180));
    final MediaQueryData changed = MediaQuery.of(tester.element(find.byType(StartupLoadingPage)))
        .copyWith(disableAnimations: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MediaQuery(data: changed, child: const StartupLoadingPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final marker = find.byKey(const ValueKey('arrival-marker'));
    final stopped = tester.getCenter(marker);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getCenter(marker), stopped);
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.text('正在打开本地数据…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
