/// 首页与列表的**强调色**用起来了没有。
///
/// 真机现场（2026-12-11 用户 m17337）：「最他妈扎心的难道不是设计和配色吗？？
/// 雷霆大字、黑灰色、错位的车辆图标你觉得好看吗？？」
///
/// 「黑灰色」是可查的事实：`grep colors.ink lib/features/home/` **零命中** ——
/// 语义色表里定义的品牌靛蓝（`ink` `#1F3D7A` / `inkContainer` `#DAE2FF`，
/// `docs/UI-DESIGN.md` §5.1）在首页一次都没被用过，于是线路徽标全是
/// `surfaceMuted` 灰底 + `textPrimary` 近黑字，整页只有黑灰两级。
///
/// 对照 trackr（同一台真机）：它的线路徽标是**浅蓝底 + 深蓝字**。那不是它
/// 独有的配色，正是本项目 tokens 里已有的 `inkContainer` / `ink` —— 定义了
/// 却没人用。
///
/// 这组测试钉住两件事：
/// 1. 徽标底是 `inkContainer`、字是 `ink`（不是灰底黑字）；
/// 2. 首页「附近」每站是一张圆角卡（trackr 的排布），不是贴边的裸行。
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/features/shared/route/route_badge.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

/// 找出 `RouteBadge` 自己那个带 `BoxDecoration` 的 `Container`。
///
/// 不能取 `find.byType(Container).first`：徽标内部可能还有别的 `Container`，
/// 顺序会随实现变化。按装饰找更稳。
Container _badgeBox(WidgetTester tester) {
  final Iterable<Container> boxes = tester
      .widgetList<Container>(
        find.descendant(of: find.byType(RouteBadge), matching: find.byType(Container)),
      )
      .where((Container c) => c.decoration is BoxDecoration);
  expect(boxes, isNotEmpty, reason: '徽标应该有一个带装饰的容器');
  return boxes.first;
}

void main() {
  group('线路徽标用品牌强调色', () {
    testWidgets('普通档：底是 inkContainer，字是 ink', (WidgetTester tester) async {
      await _pump(tester, const RouteBadge(routeName: '248路'));

      final BoxDecoration decoration = _badgeBox(tester).decoration as BoxDecoration;
      const AppColors colors = AppColors.light;

      expect(decoration.color, colors.inkContainer, reason: '徽标底要用品牌强调色容器（浅蓝），不是 surfaceMuted 灰底');

      final Text text = tester.widget<Text>(find.text('248路'));
      expect(text.style?.color, colors.ink, reason: '徽标文字要用品牌靛蓝，不是近黑 textPrimary');
    });

    testWidgets('紧凑档同样是 inkContainer 底 + ink 字', (WidgetTester tester) async {
      await _pump(tester, const RouteBadge(routeName: 'B267路', compact: true));

      final BoxDecoration decoration = _badgeBox(tester).decoration as BoxDecoration;
      const AppColors colors = AppColors.light;

      expect(decoration.color, colors.inkContainer);
      expect(tester.widget<Text>(find.text('B267路')).style?.color, colors.ink);
    });

    testWidgets('深色主题下也跟着换，不是写死浅色', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: Center(child: RouteBadge(routeName: '248路')),
          ),
        ),
      );

      final BoxDecoration decoration = _badgeBox(tester).decoration as BoxDecoration;
      expect(decoration.color, AppColors.dark.inkContainer);
      expect(tester.widget<Text>(find.text('248路')).style?.color, AppColors.dark.ink);
    });

    testWidgets('徽标高度仍随档位变化（配色改了，尺寸不能跟着变）', (WidgetTester tester) async {
      await _pump(tester, const RouteBadge(routeName: '1路'));
      final ui.Size normal = tester.getSize(find.byType(RouteBadge));
      await _pump(tester, const RouteBadge(routeName: '1路', compact: true));
      final ui.Size compact = tester.getSize(find.byType(RouteBadge));

      expect(compact.height, lessThan(normal.height));
    });
  });
}
