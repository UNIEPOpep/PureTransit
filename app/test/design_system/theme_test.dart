/// 主题层测试：语义色装配、`ThemeExtension` 行为、线路色板。
///
/// 这里测的是**装配**不是**取值**：色值本身由 `tokens_test.dart` 守着，
/// 本文件关心的是「装上 `ThemeData` 之后，`context.colors` 拿到的还是不是
/// 那一套」「深色主题的阴影是不是真的空了」「FNV-1a 算出来的槽位跨调用稳不稳」。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/theme/app_colors.dart';
import 'package:puretransit/design_system/theme/app_shapes.dart';
import 'package:puretransit/design_system/theme/app_theme.dart';
import 'package:puretransit/design_system/theme/route_palette.dart';
import 'package:puretransit/design_system/theme/theme_context.dart';
import 'package:puretransit/design_system/tokens/route_palette_raw.dart';

void main() {
  group('AppTheme 装配', () {
    test('浅色主题带上 AppThemeColors 且指向 AppColors.light', () {
      final ThemeData theme = AppTheme.light();
      final AppThemeColors? ext = theme.extension<AppThemeColors>();
      expect(ext, isNotNull);
      expect(ext!.colors, same(AppColors.light));
      expect(ext.shapes.elevated, isTrue);
      expect(theme.brightness, Brightness.light);
    });

    test('深色主题的 shapes 不带阴影', () {
      final ThemeData theme = AppTheme.dark();
      final AppThemeColors? ext = theme.extension<AppThemeColors>();
      expect(ext, isNotNull);
      expect(ext!.colors, same(AppColors.dark));
      expect(ext.shapes.elevated, isFalse);
      expect(ext.shapes.cardShadow, isEmpty);
      expect(ext.shapes.raisedShadow, isEmpty);
      expect(ext.shapes.sheetShadow, isEmpty);
      expect(theme.brightness, Brightness.dark);
    });

    test('浅色三种阴影各一条，offset/blur 符合 §5.4', () {
      final shapes = AppTheme.light().extension<AppThemeColors>()!.shapes;
      expect(shapes.cardShadow, hasLength(1));
      expect(shapes.cardShadow.single.offset, const Offset(0, 1));
      expect(shapes.cardShadow.single.blurRadius, 2);

      expect(shapes.raisedShadow.single.offset, const Offset(0, 4));
      expect(shapes.raisedShadow.single.blurRadius, 12);

      expect(shapes.sheetShadow.single.offset, const Offset(0, -2));
      expect(shapes.sheetShadow.single.blurRadius, 16);
    });

    test('ColorScheme 的 primary 是 ink，不是 Material 派生色', () {
      // 设计文档 §1「改为墨色强调」——如果有人改回 fromSeed，这里会红。
      expect(AppTheme.light().colorScheme.primary, AppColors.light.ink);
      expect(AppTheme.dark().colorScheme.primary, AppColors.dark.ink);
    });

    test('scaffold 背景是 bg 而不是默认 surface 白', () {
      expect(AppTheme.light().scaffoldBackgroundColor, AppColors.light.bg);
      expect(AppTheme.dark().scaffoldBackgroundColor, AppColors.dark.bg);
    });

    test('surfaceTintColor 透明（M3 染色会在这个黑白灰体系里变脏色）', () {
      expect(AppTheme.light().cardTheme.surfaceTintColor, Colors.transparent);
      expect(AppTheme.light().appBarTheme.surfaceTintColor, Colors.transparent);
    });

    test('Card 默认无阴影无外边距（层级靠描边和表面色阶）', () {
      expect(AppTheme.light().cardTheme.elevation, 0);
      expect(AppTheme.light().cardTheme.margin, EdgeInsets.zero);
    });
  });

  group('AppThemeColors lerp', () {
    test('t < 0.5 保持自身，t >= 0.5 切到另一侧（不做逐色插值）', () {
      const a = AppThemeColors(colors: AppColors.light, shapes: AppShapes.light);
      const b = AppThemeColors(colors: AppColors.dark, shapes: AppShapes.dark);

      expect(a.lerp(b, 0.0), same(a));
      expect(a.lerp(b, 0.49), same(a));
      expect(a.lerp(b, 0.5), same(b));
      expect(a.lerp(b, 1.0), same(b));
    });

    test('与不同类型 lerp 时返回自身', () {
      const a = AppThemeColors(colors: AppColors.light, shapes: AppShapes.light);
      expect(a.lerp(null, 0.9), same(a));
    });
  });

  group('context 扩展', () {
    testWidgets('套了主题后 context.colors 拿到对应一套', (WidgetTester tester) async {
      late AppColors seen;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (BuildContext context) {
              seen = context.colors;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen, same(AppColors.light));
    });

    testWidgets('没套 AppTheme 时按亮度兜底而不是抛异常', (WidgetTester tester) async {
      late AppColors seen;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: Builder(
            builder: (BuildContext context) {
              seen = context.colors;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen, same(AppColors.dark));
    });

    testWidgets('isDark 与主题亮度一致', (WidgetTester tester) async {
      late bool dark;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Builder(
            builder: (BuildContext context) {
              dark = context.isDark;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(dark, isTrue);
    });
  });

  group('线路色板', () {
    test('FNV-1a 有已知向量（防止换了算法还自称 FNV-1a）', () {
      // FNV-1a 32 位标准测试向量：
      //   ""       → 0x811C9DC5
      //   "a"      → 0xE40C292C
      //   "foobar" → 0xBF9CF968
      expect(RoutePalette.fnv1a(''), 0x811C9DC5);
      expect(RoutePalette.fnv1a('a'), 0xE40C292C);
      expect(RoutePalette.fnv1a('foobar'), 0xBF9CF968);
    });

    test('同一 routeId 永远同一槽位', () {
      for (final String id in <String>['1路', '7路', '38路', 'K1', '夜1']) {
        final int a = RoutePalette.slotOf(id);
        final int b = RoutePalette.slotOf(id);
        expect(a, b);
        expect(a, inInclusiveRange(0, 4));
      }
    });

    test('槽位分布不是退化到一个槽（5 个以上线路应覆盖至少 3 槽）', () {
      final Set<int> slots = <int>{
        for (final String id in <String>['1', '2', '3', '7', '18', '38', 'K1', '夜1'])
          RoutePalette.slotOf(id),
      };
      expect(slots.length, greaterThanOrEqualTo(3));
    });

    test('无撞色时 variant 0 用基础色', () {
      final int slot = RoutePalette.slotOf('7路');
      final RouteColorSlot c = RoutePalette.resolve('7路', <int>[]);
      expect(c.slot, slot);
      expect(c.variant, 0);
      expect(c.color, RoutePaletteRaw.base[slot]);
    });

    test('第二次撞色用深色变体', () {
      final int slot = RoutePalette.slotOf('7路');
      final RouteColorSlot c = RoutePalette.resolve('7路', <int>[slot]);
      expect(c.variant, 1);
      expect(c.color, RoutePaletteRaw.dark[slot]);
    });

    test('第三次撞色回基础色，且不变为 variant 3', () {
      final int slot = RoutePalette.slotOf('7路');
      final RouteColorSlot c = RoutePalette.resolve('7路', <int>[slot, slot]);
      expect(c.variant, 2, reason: '色板只有三档，靠线型继续区分');
      expect(c.color, RoutePaletteRaw.base[slot]);
    });

    test('第四次撞色仍回基础色（不越界）', () {
      final int slot = RoutePalette.slotOf('7路');
      final RouteColorSlot c = RoutePalette.resolve('7路', <int>[slot, slot, slot]);
      expect(c.variant, 2);
      expect(c.color, RoutePaletteRaw.base[slot]);
    });

    test('不同槽位的占用不算撞色', () {
      final int slot = RoutePalette.slotOf('7路');
      final List<int> others = <int>[
        for (int i = 0; i < RoutePaletteRaw.slotCount; i++)
          if (i != slot) i,
      ];
      expect(RoutePalette.resolve('7路', others).variant, 0);
    });

    test('colorOf 按持久化的 (slot, variant) 还原，不重算哈希', () {
      // 冷启动要求「上次看到的颜色这次还是这个」，所以信数据库里的值。
      expect(RoutePalette.colorOf(slot: 2, variant: 0), RoutePaletteRaw.base[2]);
      expect(RoutePalette.colorOf(slot: 2, variant: 1), RoutePaletteRaw.dark[2]);
      expect(RoutePalette.colorOf(slot: 2, variant: 2), RoutePaletteRaw.base[2]);
    });

    test('colorOf 对越界 slot 做钳制而不是抛异常', () {
      // 数据库里出现脏值时宁可显色也不崩。
      expect(RoutePalette.colorOf(slot: 99, variant: 0), RoutePaletteRaw.base[4]);
      expect(RoutePalette.colorOf(slot: -3, variant: 0), RoutePaletteRaw.base[0]);
    });

    test('RouteColorSlot 值相等（进数据库/比较时靠它）', () {
      expect(const RouteColorSlot(slot: 1, variant: 2), const RouteColorSlot(slot: 1, variant: 2));
      expect(
        const RouteColorSlot(slot: 1, variant: 2).hashCode,
        const RouteColorSlot(slot: 1, variant: 2).hashCode,
      );
      expect(
        const RouteColorSlot(slot: 1, variant: 2),
        isNot(const RouteColorSlot(slot: 1, variant: 1)),
      );
    });
  });
}
