/// 语义色。`docs/UI-DESIGN.md` §5.1。
///
/// 这一层是「用途」→「色值」的映射，也是全应用**唯一**该被 `ui` 查找颜色
/// 的地方。页面不写 `Colors.grey`，也不写 `RawColors.rawNeutral50`，只写
/// `context.colors.surfaceMuted`。
///
/// 用 `const` 构造 + `static const light/dark` 而不是 `ThemeExtension`：
/// `ThemeExtension` 需要 `lerp` 且每次 `Theme.of` 都会拷贝，而这两套色在
/// 运行期**根本不变**。用 `const` 类既能 `const` 传播（避免重建），
/// 又能被 `ThemeExtension` 包一层交给 `Theme.of` —— 见 `app_theme.dart`。
library;

import 'dart:ui' show Color;

import '../tokens/raw_colors.dart';

/// 一套语义色。
///
/// 字段顺序与 `docs/UI-DESIGN.md` §5.1 的表格一致，方便对照核对。
final class AppColors {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceRaised,
    required this.borderSubtle,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.ink,
    required this.onInk,
    required this.inkContainer,
    required this.go,
    required this.goContainer,
    required this.warn,
    required this.warnContainer,
    required this.danger,
    required this.dangerContainer,
    required this.railPassive,
    required this.trafficSlow,
    required this.scrim,
    required this.mapFallback,
    required this.mapGrid,
    required this.mapCasing,
  });

  /// 浅色。
  static const AppColors light = AppColors(
    bg: RawColors.rawCool25,
    surface: RawColors.rawNeutral0,
    surfaceMuted: RawColors.rawCool50,
    surfaceRaised: RawColors.rawNeutral0,
    borderSubtle: RawColors.rawNeutral150,
    border: RawColors.rawNeutral250,
    borderStrong: RawColors.rawNeutral500,
    textPrimary: RawColors.rawNeutral950,
    textSecondary: RawColors.rawNeutral650,
    textMuted: RawColors.rawNeutral600,
    ink: RawColors.rawIndigo700,
    onInk: RawColors.rawNeutral0,
    inkContainer: RawColors.rawIndigo50,
    go: RawColors.rawGreen700,
    goContainer: RawColors.rawGreen50,
    warn: RawColors.rawAmber800,
    warnContainer: RawColors.rawAmber50,
    danger: RawColors.rawRed700,
    dangerContainer: RawColors.rawRed50,
    railPassive: RawColors.rawNeutral500,
    // 路况「缓行」色带的专用亮橙（图形色，只需 3:1）。
    // 不用 `warn`：那是文字色，`#9A5000` 画成色带就是棕色。
    trafficSlow: RawColors.rawOrange600,
    scrim: RawColors.rawBlack32,
    mapFallback: RawColors.rawNeutral75,
    mapGrid: RawColors.rawNeutral200,
    mapCasing: RawColors.rawNeutral0,
  );

  /// 深色。
  static const AppColors dark = AppColors(
    bg: RawColors.rawDark0,
    surface: RawColors.rawDark25,
    surfaceMuted: RawColors.rawDark100,
    surfaceRaised: RawColors.rawDark50,
    borderSubtle: RawColors.rawDark150,
    border: RawColors.rawDark250,
    borderStrong: RawColors.rawDark500,
    textPrimary: RawColors.rawDark900,
    textSecondary: RawColors.rawDark650,
    textMuted: RawColors.rawDark600,
    ink: RawColors.rawIndigo300,
    onInk: RawColors.rawDark0,
    inkContainer: RawColors.rawIndigo950,
    go: RawColors.rawGreen300,
    goContainer: RawColors.rawGreen950,
    warn: RawColors.rawAmber300,
    warnContainer: RawColors.rawAmber950,
    danger: RawColors.rawRed300,
    dangerContainer: RawColors.rawRed950,
    railPassive: RawColors.rawDark500,
    // 深色底上亮橙仍然够亮（对 `#0F1115` 5.0:1），保持同一档语义。
    trafficSlow: RawColors.rawOrange600,
    // 56% 黑：深色主题本就暗，遮罩要比浅色重才能「压下去」。
    scrim: RawColors.rawBlack56,
    mapFallback: RawColors.rawDark40,
    mapGrid: RawColors.rawDark110,
    // 85% 不透明：深色地图上用纯白衬底会刺眼。
    mapCasing: RawColors.rawDark900At85,
  );

  /// 页面底。
  final Color bg;

  /// 卡片、面板。
  final Color surface;

  /// 次级容器、徽标底、骨架。
  final Color surfaceMuted;

  /// 悬浮胶囊、弹层。
  final Color surfaceRaised;

  /// 分割线。
  final Color borderSubtle;

  /// 卡片描边。
  final Color border;

  /// 需要辨识的描边（输入框），对比度 ≥ 3:1。
  final Color borderStrong;

  /// 主文字。
  final Color textPrimary;

  /// 次级文字。
  final Color textSecondary;

  /// 弱化文字（时间、样本量）。对比度仍 ≥ 4.5:1。
  final Color textMuted;

  /// 唯一强调色：主按钮、选中态、上游轨线、焦点环。
  final Color ink;

  /// ink 上的文字。
  final Color onInk;

  /// 选中 Chip、分段控件底。
  final Color inkContainer;

  /// 即将到站。
  final Color go;

  /// 即将到站的容器底色。
  final Color goContainer;

  /// 未发车、陈旧、估算。
  final Color warn;

  /// warn 的容器底色。
  final Color warnContainer;

  /// 删除、失败。
  final Color danger;

  /// danger 的容器底色。
  final Color dangerContainer;

  /// 下游轨线。**仅用于图形**，不要拿来当文字色。
  final Color railPassive;

  /// 路况「缓行」色带专用亮橙（`docs/UI-DESIGN.md` §5.1）。
  ///
  /// **不是** [warn]：`warn` 是文字色，压到 `#9A5000` 才够 4.5:1，画成 10dp
  /// 色带就是棕色（2026-12-14 用户第 5 条「橘色你怎么搞成棕色了？」）。
  /// 色带是图形，只需 3:1，所以另开一档。
  final Color trafficSlow;

  /// 模态遮罩。
  final Color scrim;

  /// 无瓦片时的底图。
  final Color mapFallback;

  /// 底图网格。
  final Color mapGrid;

  /// 线路衬底。
  final Color mapCasing;
}
