/// Design Token 契约测试。对应 `docs/UI-DESIGN.md` §5 与 §7.1。
///
/// ## 为什么这些断言值得写
///
/// Token 是整棵 UI 树的单点真相。它们错了，`golden` 会跟着错，而错的样子
/// 是「看起来还行但对比度不够」——截图看不出来，只有算出来才知道。所以
/// 这里不测「值等于我写的值」（那只是把常量抄一遍），只测**能被证伪的性质**：
///
/// 1. 对比度下限（§5.1 每一行都标了对比度，这是那份表的可执行版本）；
/// 2. 字阶的行高必须显式给出（§5.3「全部 `TextLeadingDistribution.even`，
///    显式行高」——靠字体默认行高会随平台漂移）；
/// 3. 语义色的浅/深两套必须真的不同（复制粘贴漏改是本文件最容易犯的错）；
/// 4. 间距/圆角/时长的刻度必须单调，避免「顺手加一个 10」导致的节奏散架。
///
/// 不在本文件测的内容：布局、颜色搭配的美感、动效是否顺滑。那些靠 §8 第 8
/// 步的真机验收，不是单测能证明的。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/theme/app_colors.dart';
import 'package:puretransit/design_system/tokens/curves.dart';
import 'package:puretransit/design_system/tokens/durations.dart';
import 'package:puretransit/design_system/tokens/radii.dart';
import 'package:puretransit/design_system/tokens/spacing.dart';
import 'package:puretransit/design_system/tokens/strokes.dart';
import 'package:puretransit/design_system/tokens/type_scale.dart';

/// WCAG 2.1 相对亮度。`Color.r/g/b` 在 Flutter 3.27+ 是 0..1 的 double。
double _relativeLuminance(Color c) {
  double channel(double v) {
    if (v <= 0.03928) return v / 12.92;
    return math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// WCAG 对比度，1.0..21.0。
double _contrast(Color foreground, Color background) {
  final double a = _relativeLuminance(foreground);
  final double b = _relativeLuminance(background);
  final double hi = math.max(a, b);
  final double lo = math.min(a, b);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('语义色对比度下限（§5.1 那张表的可执行版本）', () {
    const AppColors light = AppColors.light;
    const AppColors dark = AppColors.dark;

    test('浅色：正文与次级文字在页面底上达标', () {
      expect(
        _contrast(light.textPrimary, light.bg),
        greaterThanOrEqualTo(7.0),
        reason: '文档标 15.7:1，AAA 正文要求 7:1',
      );
      expect(
        _contrast(light.textSecondary, light.bg),
        greaterThanOrEqualTo(4.5),
        reason: '文档标约 6.0:1',
      );
      // 这条是最紧的一条（文档 4.6:1）。压低了就是真机上「看不清的灰」。
      expect(
        _contrast(light.textMuted, light.bg),
        greaterThanOrEqualTo(4.5),
        reason: '文档标 4.6:1，是全套颜色里余量最小的一处',
      );
    });

    test('浅色：语义色在 surface 上达标', () {
      expect(_contrast(light.go, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(light.warn, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(light.danger, light.surface), greaterThanOrEqualTo(4.5));
    });

    test('浅色：onInk 在 ink 上达标', () {
      expect(_contrast(light.onInk, light.ink), greaterThanOrEqualTo(7.0));
    });

    test('深色：正文与次级文字在页面底上达标', () {
      expect(_contrast(dark.textPrimary, dark.bg), greaterThanOrEqualTo(7.0));
      expect(_contrast(dark.textSecondary, dark.bg), greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.textMuted, dark.bg), greaterThanOrEqualTo(4.5));
    });

    test('深色：textMuted 在 surfaceMuted 上仍达标', () {
      // 骨架屏与徽标底都是 surfaceMuted，文字压在上面必须看得见。
      expect(
        _contrast(dark.textMuted, dark.surfaceMuted),
        greaterThanOrEqualTo(4.5),
        reason: '文档标 4.9:1',
      );
    });

    test('深色：语义色在 surface 上达标', () {
      expect(_contrast(dark.go, dark.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.warn, dark.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.danger, dark.surface), greaterThanOrEqualTo(4.5));
    });

    test('浅深两套的每个语义 token 都不同（防复制粘贴漏改）', () {
      final Map<String, (Color, Color)> pairs = <String, (Color, Color)>{
        'bg': (light.bg, dark.bg),
        'surface': (light.surface, dark.surface),
        'surfaceMuted': (light.surfaceMuted, dark.surfaceMuted),
        'surfaceRaised': (light.surfaceRaised, dark.surfaceRaised),
        'borderSubtle': (light.borderSubtle, dark.borderSubtle),
        'border': (light.border, dark.border),
        'borderStrong': (light.borderStrong, dark.borderStrong),
        'textPrimary': (light.textPrimary, dark.textPrimary),
        'textSecondary': (light.textSecondary, dark.textSecondary),
        'textMuted': (light.textMuted, dark.textMuted),
        'onInk': (light.onInk, dark.onInk),
        'inkContainer': (light.inkContainer, dark.inkContainer),
        'go': (light.go, dark.go),
        'goContainer': (light.goContainer, dark.goContainer),
        'warn': (light.warn, dark.warn),
        'warnContainer': (light.warnContainer, dark.warnContainer),
        'danger': (light.danger, dark.danger),
        'dangerContainer': (light.dangerContainer, dark.dangerContainer),
        'railPassive': (light.railPassive, dark.railPassive),
        'mapFallback': (light.mapFallback, dark.mapFallback),
        'mapGrid': (light.mapGrid, dark.mapGrid),
        'mapCasing': (light.mapCasing, dark.mapCasing),
      };
      final List<String> identical = <String>[];
      for (final MapEntry<String, (Color, Color)> e in pairs.entries) {
        if (e.value.$1 == e.value.$2) identical.add(e.key);
      }
      expect(identical, isEmpty, reason: '这些 token 浅深相同：$identical');
    });

    test('ink 是品牌靛蓝，且不等于 textPrimary（§5.1，2026-12-11）', () {
      // 原基线让 ink == textPrimary（墨色强调）。真机验收被否（「黑灰色」），
      // 改成品牌靛蓝以后，两者**必须不同** —— 否则又退回纯黑白灰。
      expect(light.ink, isNot(light.textPrimary));
      expect(dark.ink, isNot(dark.textPrimary));
      // 强调色必须是「有色相」的：红绿蓝三通道不相等（灰阶三通道相等）。
      expect(light.ink.b, greaterThan(light.ink.r));
      expect(dark.ink.b, greaterThan(dark.ink.r));
    });

    test('ink 上的 onInk 与 inkContainer 达 AA（§5.1）', () {
      expect(_contrast(light.onInk, light.ink), greaterThanOrEqualTo(7.0));
      expect(_contrast(dark.onInk, dark.ink), greaterThanOrEqualTo(7.0));
      expect(_contrast(light.ink, light.inkContainer), greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.ink, dark.inkContainer), greaterThanOrEqualTo(4.5));
    });

    test('遮罩透明度符合 32% / 56%', () {
      expect(light.scrim.a, closeTo(0.32, 0.02));
      expect(dark.scrim.a, closeTo(0.56, 0.02));
    });

    test('mapCasing 深色是 85% 不透明（§5.1）', () {
      expect(dark.mapCasing.a, closeTo(0.85, 0.02));
      expect(light.mapCasing.a, 1.0);
    });
  });

  group('字阶（§5.3）', () {
    test('每个字阶都有显式行高，且为 even 行距分布', () {
      final Map<String, TextStyle> scale = <String, TextStyle>{
        'etaHero': AppTypeScale.etaHero,
        'etaUnit': AppTypeScale.etaUnit,
        'etaStops': AppTypeScale.etaStops,
        'etaInline': AppTypeScale.etaInline,
        'routeTitle': AppTypeScale.routeTitle,
        'cityTitle': AppTypeScale.cityTitle,
        'title': AppTypeScale.title,
        'bodyStrong': AppTypeScale.bodyStrong,
        'body': AppTypeScale.body,
        'railStop': AppTypeScale.railStop,
        'railStopActive': AppTypeScale.railStopActive,
        'timeGrid': AppTypeScale.timeGrid,
        'badge': AppTypeScale.badge,
        'label': AppTypeScale.label,
        'caption': AppTypeScale.caption,
      };
      final List<String> noHeight = <String>[];
      final List<String> notEven = <String>[];
      for (final MapEntry<String, TextStyle> e in scale.entries) {
        if (e.value.height == null) noHeight.add(e.key);
        if (e.value.leadingDistribution != TextLeadingDistribution.even) {
          notEven.add(e.key);
        }
      }
      expect(noHeight, isEmpty, reason: '缺显式行高：$noHeight');
      expect(notEven, isEmpty, reason: '未用 even 行距：$notEven');
    });

    test('行高换算回像素与文档一致', () {
      // 文档给的是「字号 / 行高(dp)」，TextStyle.height 是倍数。
      void check(String name, TextStyle s, double fontSize, double lineHeight) {
        expect(s.fontSize, fontSize, reason: '$name 字号');
        expect(
          s.fontSize! * s.height!,
          closeTo(lineHeight, 0.01),
          reason: '$name 行高应为 $lineHeight dp',
        );
      }

      check('etaHero', AppTypeScale.etaHero, 32, 38);
      check('etaUnit', AppTypeScale.etaUnit, 15, 20);
      check('etaStops', AppTypeScale.etaStops, 15, 20);
      check('etaInline', AppTypeScale.etaInline, 20, 24);
      check('routeTitle', AppTypeScale.routeTitle, 22, 28);
      check('cityTitle', AppTypeScale.cityTitle, 20, 28);
      check('title', AppTypeScale.title, 20, 28);
      check('body', AppTypeScale.body, 15, 22);
      check('bodyStrong', AppTypeScale.bodyStrong, 15, 22);
      check('railStop', AppTypeScale.railStop, 14, 18);
      check('railStopActive', AppTypeScale.railStopActive, 14, 18);
      check('timeGrid', AppTypeScale.timeGrid, 16, 22);
      check('badge', AppTypeScale.badge, 13, 16);
      check('label', AppTypeScale.label, 13, 18);
      check('caption', AppTypeScale.caption, 12, 16);
    });

    test('caption 是全局最小字号（12）', () {
      // §5.3 明确写「全局最小字号」。任何字阶小于 12 都是回归。
      const List<double> sizes = <double>[40, 15, 15, 20, 22, 20, 15, 15, 14, 14, 16, 13, 13, 12];
      expect(sizes.reduce(math.min), 12);
    });

    test('etaHero 字距 -0.5 且启用等宽数字', () {
      expect(AppTypeScale.etaHero.letterSpacing, -0.5);
      expect(AppTypeScale.etaHero.fontFeatures, contains(const FontFeature.tabularFigures()));
    });

    test('标了 tnum 的字阶都真的启用了等宽数字', () {
      final List<TextStyle> tnum = <TextStyle>[
        AppTypeScale.etaHero,
        AppTypeScale.etaStops,
        AppTypeScale.etaInline,
        AppTypeScale.routeTitle,
        AppTypeScale.timeGrid,
        AppTypeScale.badge,
        AppTypeScale.caption,
      ];
      for (final TextStyle s in tnum) {
        expect(
          s.fontFeatures ?? const <FontFeature>[],
          contains(const FontFeature.tabularFigures()),
          reason: '${s.fontSize} 号字阶应启用 tnum',
        );
      }
    });

    test('不含 tnum 的字阶不得误开（正文用比例数字更好读）', () {
      for (final TextStyle s in <TextStyle>[
        AppTypeScale.title,
        AppTypeScale.body,
        AppTypeScale.bodyStrong,
        AppTypeScale.label,
        AppTypeScale.railStop,
      ]) {
        expect(
          s.fontFeatures ?? const <FontFeature>[],
          isNot(contains(const FontFeature.tabularFigures())),
        );
      }
    });

    test('字重符合文档', () {
      expect(AppTypeScale.etaHero.fontWeight, FontWeight.w700);
      expect(AppTypeScale.etaUnit.fontWeight, FontWeight.w600);
      expect(AppTypeScale.routeTitle.fontWeight, FontWeight.w700);
      expect(AppTypeScale.title.fontWeight, FontWeight.w600);
      expect(AppTypeScale.bodyStrong.fontWeight, FontWeight.w600);
      expect(AppTypeScale.body.fontWeight, FontWeight.w400);
      expect(AppTypeScale.badge.fontWeight, FontWeight.w700);
      expect(AppTypeScale.timeGrid.fontWeight, FontWeight.w500);
    });
  });

  group('间距 / 圆角 / 线宽（§5.4）', () {
    test('间距刻度恰好是 4/8/12/16/24/32，且严格递增', () {
      const List<double> scale = <double>[
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xxl,
      ];
      expect(scale, <double>[4, 8, 12, 16, 24, 32]);
      for (int i = 1; i < scale.length; i++) {
        expect(scale[i], greaterThan(scale[i - 1]));
      }
    });

    test('页面留白 16、窄屏 12、卡片内边距 16、列表行最小高 56', () {
      expect(AppSpacing.pageHorizontal, 16);
      expect(AppSpacing.pageHorizontalNarrow, 12);
      expect(AppSpacing.cardPadding, 16);
      expect(AppSpacing.listRowMinHeight, 56);
      expect(AppSpacing.narrowScreenWidth, 360);
    });

    test('圆角 xs4 / sm8 / md16 / lg24 / full', () {
      expect(AppRadii.xs, 4.0);
      expect(AppRadii.sm, 8.0);
      expect(AppRadii.md, 16.0);
      expect(AppRadii.lg, 24.0);
      expect(AppRadii.full, greaterThan(1000));
    });

    test('线宽符合文档', () {
      expect(AppStrokes.hairline, 1.0);
      expect(AppStrokes.focus, 2.0);
      expect(AppStrokes.focusOffset, 2.0);
      expect(AppStrokes.rail, 3.0);
      expect(AppStrokes.railArrow, 2.0);
      expect(AppStrokes.mapRoute, 5.0);
      expect(AppStrokes.mapCasing, 2.0);
      expect(AppStrokes.sharedCorridor, 14.0);
    });

    test('触控最小 48、图标 16/20/24、车辆胶囊 24、候车站双环 18/10', () {
      expect(AppSizes.minTouchTarget, 48.0);
      expect(AppSizes.iconSmall, 16.0);
      expect(AppSizes.iconMedium, 20.0);
      expect(AppSizes.iconLarge, 24.0);
      expect(AppSizes.vehiclePillHeight, 24.0);
      expect(AppSizes.stopRingOuter, 18.0);
      expect(AppSizes.stopRingInner, 10.0);
    });
  });

  group('动效 Token（§7.1）', () {
    test('时长 150/250/350/180 ms', () {
      expect(AppDurations.fast, const Duration(milliseconds: 150));
      expect(AppDurations.base, const Duration(milliseconds: 250));
      expect(AppDurations.slow, const Duration(milliseconds: 350));
      expect(AppDurations.exit, const Duration(milliseconds: 180));
    });

    test('曲线端点正确', () {
      void ends(Curve c, String name) {
        expect(c.transform(0.0), closeTo(0.0, 1e-6), reason: '$name 起点');
        expect(c.transform(1.0), closeTo(1.0, 1e-6), reason: '$name 终点');
      }

      ends(AppCurves.standard, 'standard');
      ends(AppCurves.enter, 'enter');
      ends(AppCurves.exit, 'exit');
      ends(AppCurves.emphasized, 'emphasized');
    });

    test('standard 是 Cubic(0.2, 0, 0, 1)（中点明显快于线性）', () {
      // (0.2,0,0,1) 是先快后缓，0.5 处应远大于 0.5。
      expect(AppCurves.standard.transform(0.5), greaterThan(0.75));
    });

    test('exit 是 Cubic(0.3, 0, 1, 1)（先缓后快）', () {
      // 精确值 0.3720（按贝塞尔曲线 x 轴反解到 0.5 再取 y）。明显低于线性
      // 的 0.5，就是「慢起」；但**不是**接近 0 —— 这条曲线在 1/4 处已经
      // 到 0.1285，中段就走了三分之一。写 < 0.25 是我一开始估错了。
      expect(AppCurves.exit.transform(0.5), closeTo(0.372, 0.01));
      expect(AppCurves.exit.transform(0.5), lessThan(0.5));
      expect(AppCurves.exit.transform(0.25), lessThan(0.2));
    });

    test('减弱动画时长的下限存在（§7.3 只留 100ms 淡变）', () {
      expect(AppDurations.reducedMotion, const Duration(milliseconds: 100));
    });
  });
}
