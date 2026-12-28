/// 首页悬浮搜索胶囊（`docs/UI-DESIGN.md` §4.1、§2.1）。
///
/// ## 为什么需要这个文件
///
/// 真机实测发现 `/search` 与 `/settings` 两条路由**在 App 内不可达**：
/// 首页渲染的是路由化之前的内联搜索面板，而设计写的是「顶部悬浮搜索胶囊
/// （内含设置入口）」，点它才进 `/search`。搜索页有 32 项测试、也接在路由表
/// 上，但从首页走不过去 —— 页面再多、路由表再全，没有入口就等于不存在。
///
/// 所以这里钉四件事：
/// 1. 胶囊高 48dp（§6.3 的触控下限，不是随手写的高度）；
/// 2. 点胶囊主体 → `onOpenSearch`；
/// 3. 点胶囊里的设置图标 → `onOpenSettings`，且**不会**同时触发搜索；
/// 4. 两个目标各自带读屏标签（没有标签，读屏只会念「按钮」）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/features/home/home_search_capsule.dart';

void main() {
  Widget host({VoidCallback? onOpenSearch, VoidCallback? onOpenSettings, String? hint}) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: HomeSearchCapsule(
            onOpenSearch: onOpenSearch,
            onOpenSettings: onOpenSettings,
            hint: hint ?? HomeSearchCapsule.defaultHint,
          ),
        ),
      ),
    );
  }

  testWidgets('胶囊高 48dp，符合触控下限', (WidgetTester tester) async {
    await tester.pumpWidget(host(onOpenSearch: () {}));
    await tester.pump();

    final double height = tester.getSize(find.byType(HomeSearchCapsule)).height;
    expect(height, HomeSearchCapsule.height, reason: '胶囊高度漂了 —— 它同时是弹层顶边与地图留白的基准');
    expect(HomeSearchCapsule.height, greaterThanOrEqualTo(48), reason: '低于 48dp 违反 §6.3 触控下限');
  });

  testWidgets('占位文字默认是「搜索线路或站点」，可被覆盖', (WidgetTester tester) async {
    await tester.pumpWidget(host(onOpenSearch: () {}));
    await tester.pump();
    expect(find.text('搜索线路或站点'), findsOneWidget);

    await tester.pumpWidget(host(onOpenSearch: () {}, hint: '搜站名'));
    await tester.pump();
    expect(find.text('搜站名'), findsOneWidget);
  });

  testWidgets('点胶囊主体进搜索，不会误触设置', (WidgetTester tester) async {
    int searches = 0;
    int settings = 0;
    await tester.pumpWidget(
      host(onOpenSearch: () => searches += 1, onOpenSettings: () => settings += 1),
    );
    await tester.pump();

    // 点文字区域：离右侧设置图标足够远。
    await tester.tap(find.text(HomeSearchCapsule.defaultHint));
    await tester.pump();

    expect(searches, 1);
    expect(settings, 0, reason: '点搜索区却打开了设置 —— 两个目标重叠了');
  });

  testWidgets('点设置图标进设置，不会同时进搜索', (WidgetTester tester) async {
    int searches = 0;
    int settings = 0;
    await tester.pumpWidget(
      host(onOpenSearch: () => searches += 1, onOpenSettings: () => settings += 1),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('设置'));
    await tester.pump();

    expect(settings, 1);
    expect(searches, 0, reason: '点设置却进了搜索 —— 命中区域盖住了图标');
  });

  testWidgets('两个入口都有读屏标签，且不只是「按钮」', (WidgetTester tester) async {
    await tester.pumpWidget(host(onOpenSearch: () {}, onOpenSettings: () {}));
    await tester.pump();

    final Finder searchTarget = find.bySemanticsLabel('搜索线路或站点');
    expect(searchTarget, findsOneWidget, reason: '搜索入口没有语义标签');

    final Finder settingsTarget = find.bySemanticsLabel('设置');
    expect(settingsTarget, findsOneWidget, reason: '设置入口没有语义标签');
  });

  testWidgets('回调为 null 时仍渲染，点击无副作用', (WidgetTester tester) async {
    await tester.pumpWidget(host());
    await tester.pump();

    expect(find.byType(HomeSearchCapsule), findsOneWidget);
    await tester.tap(find.text(HomeSearchCapsule.defaultHint));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
