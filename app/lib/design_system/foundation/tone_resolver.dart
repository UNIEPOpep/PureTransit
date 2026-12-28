/// 语义色调 → 实际颜色。`docs/UI-DESIGN.md` §4.0「色调」与 §5.1。
///
/// 这一层解决一个问题：同一个「go 绿」在实心按钮上是**背景**，在文字上
/// 是**前景**，在描边上又是**边框**，三种用法需要的深浅不同（深绿底配白字
/// 才够对比，浅绿底配深绿字才够对比）。让调用方自己挑 `go` 还是
/// `goContainer` 迟早会挑错，所以这里按 [Variant] 决定用哪一个。
///
/// 输出是一个 [ToneColors] 四元组，原语只需无脑套用。
library;

import 'package:flutter/painting.dart';

import '../theme/app_colors.dart';
import '../tokens/raw_colors.dart';
import 'vocabulary.dart';

/// 一组已解析、可直接套用的颜色。
final class ToneColors {
  const ToneColors({
    required this.background,
    required this.foreground,
    required this.border,
    required this.icon,
  });

  /// 背景。透明表示「无背景」。
  final Color background;

  /// 文字与图标。
  final Color foreground;

  /// 描边。透明表示「无描边」。
  final Color border;

  /// 图标专用色。多数情况与 [foreground] 相同，个别变体需要降低一档。
  final Color icon;

  @override
  bool operator ==(Object other) =>
      other is ToneColors &&
      other.background == background &&
      other.foreground == foreground &&
      other.border == border &&
      other.icon == icon;

  @override
  int get hashCode => Object.hash(background, foreground, border, icon);

  @override
  String toString() => 'ToneColors(bg: $background, fg: $foreground, border: $border)';
}

/// 色调解析。
abstract final class ToneResolver {
  /// 解析 [tone] × [variant] 的颜色组合。
  ///
  /// 规则：
  /// - `filled`：容器色作背景，语义色作前景；`accent` 用 ink 底 + onInk 字。
  /// - `outlined`：透明底，语义色作前景与描边；禁用态用弱化描边。
  /// - `text` / `ghost`：透明底无描边，语义色作前景。
  static ToneColors resolve(AppColors colors, Tone tone, Variant variant) {
    // 语义色对：`(容器色, 前景色)`。禁用态不需要语义色。
    final (Color container, Color content) = switch (tone) {
      Tone.neutral => (colors.surfaceMuted, colors.textPrimary),
      Tone.accent => (colors.ink, colors.onInk),
      Tone.go => (colors.goContainer, colors.go),
      Tone.warn => (colors.warnContainer, colors.warn),
      Tone.danger => (colors.dangerContainer, colors.danger),
      Tone.disabled => (colors.surfaceMuted, colors.textMuted),
    };

    final Color border = switch (tone) {
      Tone.disabled => colors.borderSubtle,
      Tone.neutral => colors.border,
      Tone.accent => colors.ink,
      Tone.go => colors.go,
      Tone.warn => colors.warn,
      Tone.danger => colors.danger,
    };

    return switch (variant) {
      // accent 的实心就是 ink 底 + onInk 字，与容器色/前景色对一致。
      Variant.filled => ToneColors(
        background: container,
        foreground: content,
        border: RawColors.rawTransparent,
        icon: content,
      ),
      Variant.outlined => ToneColors(
        background: RawColors.rawTransparent,
        // accent 的描边就是 ink，文字也用 ink：品牌靛蓝本身就是可读前景色
        // （浅色 9.77:1 / 深色 9.99:1 对 bg，`docs/UI-DESIGN.md` §5.1）。
        foreground: tone == Tone.accent ? colors.ink : content,
        border: border,
        icon: tone == Tone.accent ? colors.ink : content,
      ),
      // 文字/幽灵：不与背景争，前景用语义色本身。neutral 用正文色。
      //
      // accent 例外：它的 `content` 是 `onInk`，那是给「ink 底」配的字色。
      // 文字/幽灵没有底色，直接用 onInk 会变成「白字压白页」（浅色）或
      // 「黑字压黑页」（深色）—— 设置页的「开源许可」曾因此在深色下近乎消失。
      // 所以 accent 的透明底用强调色本身（ink），而不是 onInk。
      Variant.text || Variant.ghost => ToneColors(
        background: RawColors.rawTransparent,
        foreground: switch (tone) {
          Tone.neutral => colors.textPrimary,
          // accent 用 ink 本身做文字色。它不是 onInk（那是给 ink 底配的字色），
          // 而是强调色本身 —— 在透明底上它的对比度已经达标（§5.1）。
          Tone.accent => colors.ink,
          Tone.disabled => colors.textMuted,
          _ => content,
        },
        border: RawColors.rawTransparent,
        icon: switch (tone) {
          Tone.neutral => colors.textSecondary,
          Tone.accent => colors.ink,
          _ => content,
        },
      ),
    };
  }

  /// 选中态。Chip / 分段控件 / 列表项用。
  ///
  /// 选中 = ink 底 + onInk 字（`inkContainer` 只用于「选中项的容器底」，
  /// 例如分段控件的整体底槽）。这与 §5.1 对 `ink` 的定义一致：唯一强调色。
  static ToneColors selected(AppColors colors) => ToneColors(
    background: colors.ink,
    foreground: colors.onInk,
    border: RawColors.rawTransparent,
    icon: colors.onInk,
  );

  /// 未选中态。
  static ToneColors unselected(AppColors colors) => ToneColors(
    background: RawColors.rawTransparent,
    foreground: colors.textSecondary,
    border: RawColors.rawTransparent,
    icon: colors.textSecondary,
  );

  /// 语义色本身（不要容器）。
  ///
  /// 用于「只要一个绿点 / 一段绿字」的场合，例如 ETA 的 go 色数字。
  static Color contentOf(AppColors colors, Tone tone) => switch (tone) {
    Tone.neutral => colors.textPrimary,
    Tone.accent => colors.ink,
    Tone.go => colors.go,
    Tone.warn => colors.warn,
    Tone.danger => colors.danger,
    Tone.disabled => colors.textMuted,
  };
}
