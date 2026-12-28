/// `BuildContext` 上的主题快捷入口。
///
/// 页面里写 `context.colors.textSecondary` 而不是
/// `Theme.of(context).colorScheme.onSurfaceVariant`：后者是 Material 的
/// 语义，与 `docs/UI-DESIGN.md` §5.1 的 24 个语义 token 不是一一对应，
/// 硬套会让「这个灰是 textMuted 还是 textSecondary」变成猜测。
library;

import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_motion.dart';
import 'app_shapes.dart';
import 'app_theme.dart';
import 'app_typography.dart';

/// 主题上下文扩展。
extension AppThemeContext on BuildContext {
  /// 当前语义色板。
  AppColors get colors {
    final AppThemeColors? ext = Theme.of(this).extension<AppThemeColors>();
    if (ext != null) return ext.colors;
    // 兜底：某个测试或用例忘了套 `AppTheme` 时，按亮度给一套，
    // 而不是抛异常——抛在这里会让「忘了套主题」表现为一个难读的堆栈。
    return Theme.of(this).brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  }

  /// 当前阴影规格。
  AppShapes get shapes {
    final AppThemeColors? ext = Theme.of(this).extension<AppThemeColors>();
    if (ext != null) return ext.shapes;
    return Theme.of(this).brightness == Brightness.dark ? AppShapes.dark : AppShapes.light;
  }

  /// 已着色的字阶。
  AppTypography get type => AppTypography.of(colors);

  /// 动效参数（已处理减弱动画）。
  AppMotion get motion => AppMotion.of(this);

  /// 是否深色。
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
