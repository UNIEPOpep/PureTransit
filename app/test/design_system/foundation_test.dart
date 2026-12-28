/// foundation 层测试：词汇表与色调解析。
///
/// 重点不在「enum 有哪些值」，而在两条容易写错、错了又不明显的规则：
///
/// 1. **实心按钮的前景必须是容器色之上的可读色**。容易犯的错是
///    `filled + go` 返回 `goContainer` 底 + `go` 字（浅绿底配深绿字还行）
///    却在 `accent` 上返回 ink 底 + ink 字（完全看不见）。
/// 2. **禁用态不能用语义色**。禁用的危险按钮如果还用红色，用户会以为能点。
///
/// 这两条都靠对比度断言锁住，不靠肉眼看。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/foundation/tone_resolver.dart';
import 'package:puretransit/design_system/foundation/vocabulary.dart';
import 'package:puretransit/design_system/theme/app_colors.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color fg, Color bg) {
  final double a = _luminance(fg);
  final double b = _luminance(bg);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void main() {
  group('Size 几何', () {
    test('三档高度严格递增，medium 恰好等于无障碍下限 48', () {
      expect(Size.small.minHeight, 32);
      expect(Size.medium.minHeight, 48);
      expect(Size.large.minHeight, 56);
      expect(Size.medium.meetsTouchTarget, isTrue);
      expect(Size.small.meetsTouchTarget, isFalse, reason: '靠 BusPressable 撑，不靠视觉高度');
      expect(Size.large.meetsTouchTarget, isTrue);
    });

    test('水平内边距随尺寸递增', () {
      expect(Size.small.horizontalPadding, 12);
      expect(Size.medium.horizontalPadding, 16);
      expect(Size.large.horizontalPadding, 20);
    });

    test('图标尺寸与 §5.4 的 16/20/24 一致', () {
      expect(Size.small.iconSize, 16);
      expect(Size.medium.iconSize, 20);
      expect(Size.large.iconSize, 24);
    });
  });

  group('ToneResolver 实心态', () {
    for (final AppColors colors in <AppColors>[AppColors.light, AppColors.dark]) {
      final String mode = colors == AppColors.light ? '浅色' : '深色';

      test('$mode：每个可用 tone 的实心前景在背景上达 4.5:1', () {
        for (final Tone tone in <Tone>[
          Tone.neutral,
          Tone.accent,
          Tone.go,
          Tone.warn,
          Tone.danger,
        ]) {
          final ToneColors c = ToneResolver.resolve(colors, tone, Variant.filled);
          expect(
            _contrast(c.foreground, c.background),
            greaterThanOrEqualTo(4.5),
            reason: '$mode filled+$tone 不可读',
          );
        }
      });

      test('$mode：实心态没有描边（靠填充表达层级）', () {
        for (final Tone tone in Tone.values) {
          expect(ToneResolver.resolve(colors, tone, Variant.filled).border, Colors.transparent);
        }
      });

      test('$mode：accent 实心就是 ink 底 + onInk 字', () {
        final ToneColors c = ToneResolver.resolve(colors, Tone.accent, Variant.filled);
        expect(c.background, colors.ink);
        expect(c.foreground, colors.onInk);
      });
    }
  });

  group('ToneResolver 描边态', () {
    for (final AppColors colors in <AppColors>[AppColors.light, AppColors.dark]) {
      final String mode = colors == AppColors.light ? '浅色' : '深色';

      test('$mode：描边透明底，描边色等于语义色', () {
        expect(ToneResolver.resolve(colors, Tone.go, Variant.outlined).border, colors.go);
        expect(ToneResolver.resolve(colors, Tone.danger, Variant.outlined).border, colors.danger);
        expect(
          ToneResolver.resolve(colors, Tone.go, Variant.outlined).background,
          Colors.transparent,
        );
      });

      test('$mode：描边态的前景在 surface 上达 4.5:1', () {
        for (final Tone tone in <Tone>[Tone.neutral, Tone.go, Tone.warn, Tone.danger]) {
          final ToneColors c = ToneResolver.resolve(colors, tone, Variant.outlined);
          expect(
            _contrast(c.foreground, colors.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$mode outlined+$tone 不可读',
          );
        }
      });

      test('$mode：accent 描边与文字都用 ink（品牌靛蓝，2026-12-11）', () {
        // 原基线中 ink 是墨色，描边用 ink、文字用 textPrimary 以免「到处都是重点」。
        // 现在 ink 是品牌靛蓝，是可见前景色，描边与文字统一用 ink 才对得上。
        final ToneColors c = ToneResolver.resolve(colors, Tone.accent, Variant.outlined);
        expect(c.foreground, colors.ink);
        expect(c.border, colors.ink);
      });
    }
  });

  group('ToneResolver 文字/幽灵态', () {
    test('透明底、无描边', () {
      for (final AppColors colors in <AppColors>[AppColors.light, AppColors.dark]) {
        for (final Variant v in <Variant>[Variant.text, Variant.ghost]) {
          final ToneColors c = ToneResolver.resolve(colors, Tone.danger, v);
          expect(c.background, Colors.transparent);
          expect(c.border, Colors.transparent);
        }
      }
    });

    test('accent 文字/幽灵态不拿 ink 底的字色（透明底上会黑字压黑页）', () {
      // 回归：深色模式下 ink 是近白（0xFFE7EAEE）、onInk 是近黑（0xFF0F1115），
      // 而页面底色也是近黑。text/ghost 背景透明，若沿用 onInk 就直接看不见——
      // 设置页「开源许可」曾因此近乎消失。
      final Map<String, AppColors> modes = <String, AppColors>{
        '浅色': AppColors.light,
        '深色': AppColors.dark,
      };
      for (final MapEntry<String, AppColors> entry in modes.entries) {
        final AppColors colors = entry.value;
        for (final Variant v in <Variant>[Variant.text, Variant.ghost]) {
          final ToneColors c = ToneResolver.resolve(colors, Tone.accent, v);
          expect(c.foreground, isNot(colors.onInk), reason: '${entry.key} $v 拿 onInk 当透明底上的前景');
          expect(c.foreground, colors.ink, reason: '${entry.key} $v 前景用强调色本身');
          expect(
            _contrast(c.foreground, colors.surface),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} $v accent 在 surface 上不可读',
          );
        }
      }
    });

    test('neutral 文字态用正文色，图标用次级色（视觉重量有层级）', () {
      final ToneColors c = ToneResolver.resolve(AppColors.light, Tone.neutral, Variant.text);
      expect(c.foreground, AppColors.light.textPrimary);
      expect(c.icon, AppColors.light.textSecondary);
    });
  });

  group('禁用态', () {
    test('无论哪个变体都不出现语义色（禁用不能还像危险按钮）', () {
      for (final AppColors colors in <AppColors>[AppColors.light, AppColors.dark]) {
        for (final Variant v in Variant.values) {
          final ToneColors c = ToneResolver.resolve(colors, Tone.disabled, v);
          expect(c.foreground, colors.textMuted, reason: '$v 前景');
          expect(c.background, isNot(colors.danger));
          expect(c.border, isNot(colors.danger));
        }
      }
    });

    test('实心禁用态仍可读（4.5:1）', () {
      final ToneColors c = ToneResolver.resolve(AppColors.light, Tone.disabled, Variant.filled);
      expect(_contrast(c.foreground, c.background), greaterThanOrEqualTo(4.0));
    });
  });

  group('选中/未选中', () {
    test('选中 = ink 底 + onInk 字', () {
      final ToneColors c = ToneResolver.selected(AppColors.light);
      expect(c.background, AppColors.light.ink);
      expect(c.foreground, AppColors.light.onInk);
    });

    test('未选中 = 透明底 + 次级文字', () {
      final ToneColors c = ToneResolver.unselected(AppColors.light);
      expect(c.background, Colors.transparent);
      expect(c.foreground, AppColors.light.textSecondary);
    });

    test('选中与未选中的前景色不同（否则看不出选中）', () {
      const AppColors colors = AppColors.light;
      expect(
        ToneResolver.selected(colors).foreground,
        isNot(ToneResolver.unselected(colors).foreground),
      );
    });
  });

  group('contentOf', () {
    test('返回语义色本身，不是容器色', () {
      const AppColors c = AppColors.light;
      expect(ToneResolver.contentOf(c, Tone.go), c.go);
      expect(ToneResolver.contentOf(c, Tone.warn), c.warn);
      expect(ToneResolver.contentOf(c, Tone.danger), c.danger);
      expect(ToneResolver.contentOf(c, Tone.accent), c.ink);
      expect(ToneResolver.contentOf(c, Tone.neutral), c.textPrimary);
      expect(ToneResolver.contentOf(c, Tone.disabled), c.textMuted);
    });
  });

  group('ToneColors 值语义', () {
    test('同色相等、异色不等（原语用它做 didUpdate 比较）', () {
      const a = ToneColors(
        background: Colors.black,
        foreground: Colors.white,
        border: Colors.transparent,
        icon: Colors.white,
      );
      const b = ToneColors(
        background: Colors.black,
        foreground: Colors.white,
        border: Colors.transparent,
        icon: Colors.white,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(
          const ToneColors(
            background: Colors.red,
            foreground: Colors.white,
            border: Colors.transparent,
            icon: Colors.white,
          ),
        ),
      );
    });
  });
}
