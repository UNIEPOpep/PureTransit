/// 字阶主题。`docs/UI-DESIGN.md` §5.3。
///
/// `AppTypeScale` 是**值**，这里负责两件事：
/// 1. 把前景色套上去（`TextStyle.color` 必须在主题层给，不能在 tokens 里写死，
///    否则深色主题会拿到浅色主题的字色）；
/// 2. 提供 `typeScaleOf(context)` 之类的语义别名。
///
/// 不做 `TextTheme`：Material 的 `TextTheme` 别名（`titleMedium` 等）与本项目
/// 的 14 个字阶对不上，硬套会让「`bodySmall` 到底对应哪个」这种问题反复出现。
library;

import 'package:flutter/painting.dart';

import '../tokens/type_scale.dart';
import 'app_colors.dart';

/// 已着色的字阶。
final class AppTypography {
  const AppTypography({required this.colors});

  /// 把语义色套到字阶上。
  factory AppTypography.of(AppColors colors) => AppTypography(colors: colors);

  /// 这一套字阶使用的色板。
  final AppColors colors;

  TextStyle get etaHero => AppTypeScale.etaHero.copyWith(color: colors.textPrimary);

  TextStyle get etaUnit => AppTypeScale.etaUnit.copyWith(color: colors.textSecondary);

  TextStyle get etaStops => AppTypeScale.etaStops.copyWith(color: colors.textSecondary);

  TextStyle get etaInline => AppTypeScale.etaInline.copyWith(color: colors.textPrimary);

  TextStyle get routeTitle => AppTypeScale.routeTitle.copyWith(color: colors.textPrimary);

  /// 城市名 / 页面级主标题。
  TextStyle get cityTitle => AppTypeScale.cityTitle.copyWith(color: colors.textPrimary);

  TextStyle get title => AppTypeScale.title.copyWith(color: colors.textPrimary);

  TextStyle get bodyStrong => AppTypeScale.bodyStrong.copyWith(color: colors.textPrimary);

  TextStyle get body => AppTypeScale.body.copyWith(color: colors.textPrimary);

  TextStyle get railStop => AppTypeScale.railStop.copyWith(color: colors.textSecondary);

  TextStyle get railStopActive => AppTypeScale.railStopActive.copyWith(color: colors.textPrimary);

  TextStyle get timeGrid => AppTypeScale.timeGrid.copyWith(color: colors.textPrimary);

  TextStyle get badge => AppTypeScale.badge.copyWith(color: colors.textPrimary);

  TextStyle get label => AppTypeScale.label.copyWith(color: colors.textPrimary);

  TextStyle get caption => AppTypeScale.caption.copyWith(color: colors.textMuted);
}
