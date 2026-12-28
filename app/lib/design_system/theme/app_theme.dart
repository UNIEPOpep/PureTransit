/// 主题装配。`docs/UI-DESIGN.md` §5、§6.1。
///
/// 对外只给两个入口：[AppTheme.light] 与 [AppTheme.dark]，各自返回一个
/// `ThemeData`。页面**不**直接构造 `ThemeData`，也不读 `ColorScheme` 的
/// 自动派生色——那份派生表与本项目的墨色强调体系对不上。
///
/// 为什么还要返回 `ThemeData` 而不是自建 `InheritedWidget`：`MaterialApp`
/// 要求一个 `ThemeData`（`Scaffold`、`TextSelectionTheme`、系统覆盖层都靠它），
/// 绕不过去。做法是「把 `ThemeData` 当载体，语义色通过
/// [AppThemeColors] 这个 `ThemeExtension` 挂上去」，两边都不丢。
library;

import 'package:flutter/material.dart';

import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/type_scale.dart';
import 'app_colors.dart';
import 'app_shapes.dart';

/// 把 [AppColors] 挂进 `ThemeData` 的 `ThemeExtension`。
///
/// `ThemeExtension` 要求 `copyWith` / `lerp`。主题切换是**淡变**而不是
/// 逐色插值：插值会在中途出现灰扑扑的过渡色，看起来像掉帧。所以 `lerp`
/// 直接按 `t >= 0.5` 取一侧，`copyWith` 保持 `identical` 语义。
@immutable
final class AppThemeColors extends ThemeExtension<AppThemeColors> {
  const AppThemeColors({required this.colors, required this.shapes});

  /// 当前这一套。
  final AppColors colors;

  /// 阴影规格（深色为空）。
  final AppShapes shapes;

  @override
  AppThemeColors copyWith({AppColors? colors, AppShapes? shapes}) =>
      AppThemeColors(colors: colors ?? this.colors, shapes: shapes ?? this.shapes);

  @override
  AppThemeColors lerp(ThemeExtension<AppThemeColors>? other, double t) {
    if (other is! AppThemeColors) return this;
    // 过半即切换，不做逐色插值（理由见类文档）。
    return t < 0.5 ? this : other;
  }
}

/// 主题工厂。
abstract final class AppTheme {
  /// 浅色主题。
  static ThemeData light() => _build(AppColors.light, AppShapes.light, Brightness.light);

  /// 深色主题。
  static ThemeData dark() => _build(AppColors.dark, AppShapes.dark, Brightness.dark);

  static ThemeData _build(AppColors colors, AppShapes shapes, Brightness brightness) {
    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: colors.ink,
      onPrimary: colors.onInk,
      primaryContainer: colors.inkContainer,
      onPrimaryContainer: colors.textPrimary,
      secondary: colors.ink,
      onSecondary: colors.onInk,
      secondaryContainer: colors.inkContainer,
      onSecondaryContainer: colors.textPrimary,
      tertiary: colors.go,
      onTertiary: colors.onInk,
      tertiaryContainer: colors.goContainer,
      onTertiaryContainer: colors.textPrimary,
      error: colors.danger,
      onError: colors.onInk,
      errorContainer: colors.dangerContainer,
      onErrorContainer: colors.textPrimary,
      surface: colors.surface,
      onSurface: colors.textPrimary,
      onSurfaceVariant: colors.textSecondary,
      outline: colors.border,
      outlineVariant: colors.borderSubtle,
      shadow: colors.ink,
      scrim: colors.scrim,
      inverseSurface: colors.textPrimary,
      onInverseSurface: colors.surface,
      inversePrimary: colors.inkContainer,
      surfaceTint: colors.surface,
    );

    final TextTheme textTheme = TextTheme(
      // 只映射项目实际用到的几个，其余留默认。不对应的地方不硬套（见类文档）。
      displaySmall: AppTypeScale.etaHero.copyWith(color: colors.textPrimary),
      headlineSmall: AppTypeScale.routeTitle.copyWith(color: colors.textPrimary),
      titleMedium: AppTypeScale.title.copyWith(color: colors.textPrimary),
      bodyMedium: AppTypeScale.body.copyWith(color: colors.textPrimary),
      bodySmall: AppTypeScale.caption.copyWith(color: colors.textMuted),
      labelMedium: AppTypeScale.label.copyWith(color: colors.textPrimary),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.bg,
      canvasColor: colors.surface,
      dividerColor: colors.borderSubtle,
      textTheme: textTheme,
      // 墨色强调体系不用 Material 的「染色」：Card / AppBar 的 M3 默认会
      // 往表面色里掺 primary 的色相，在这个黑白灰体系里会变成脏色。
      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: AppRadiiShape.allMd),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bg,
        foregroundColor: colors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypeScale.title.copyWith(color: colors.textPrimary),
      ),
      dividerTheme: DividerThemeData(color: colors.borderSubtle, thickness: 1, space: 1),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      extensions: <ThemeExtension<dynamic>>[AppThemeColors(colors: colors, shapes: shapes)],
      // 间距与圆角作为「约定」挂在 `ThemeData` 上没用（没有对应字段），
      // 它们靠 `AppSpacing` / `AppRadiiShape` 直接 import。这里只确保
      // 触控尺寸与文字缩放的基线一致。
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
  }

  /// 页面左右留白，供需要在 `ThemeData` 之外做布局的调用方复用。
  static double pageHorizontal(double width) => AppSpacing.pageHorizontalFor(width);
}
