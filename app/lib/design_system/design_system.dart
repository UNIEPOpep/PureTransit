/// 设计系统唯一入口。
///
/// 调用方只 `import` 这一个文件；内部结构（`tokens/` → `theme/` →
/// `foundation/` → `primitives/`）由 [test/architecture_test.dart] 强制，
/// 但 `features/` 不需要知道这个顺序。
///
/// 为什么不拆成 `tokens.dart` / `primitives.dart` 多个 barrel：
/// 拆了以后「这个色该从 tokens 还是 theme 拿」就变成了调用方的选择，
/// 而 §6.2 的规则是**只有 theme 层的 `context.colors` 可以用**。
library;

export 'foundation/bar_chart_geometry.dart';
export 'foundation/line_area_geometry.dart';
export 'foundation/tone_resolver.dart';
export 'foundation/vocabulary.dart';
export 'primitives/bus_accordion.dart';
export 'primitives/bus_bar_chart.dart';
export 'primitives/bus_line_area_chart.dart';
export 'primitives/bus_lollipop_chart.dart';
export 'primitives/bus_button.dart';
export 'primitives/bus_card.dart';
export 'primitives/bus_checkbox.dart';
export 'primitives/bus_chip.dart';
export 'primitives/metro_badge.dart';
export 'primitives/bus_feedback.dart';
export 'primitives/bus_floating_bar.dart';
export 'primitives/bus_motion_widgets.dart';
export 'primitives/bus_pressable.dart';
export 'primitives/bus_reorderable_list.dart';
export 'primitives/bus_row_action.dart';
export 'primitives/bus_segmented.dart';
export 'primitives/bus_sheet.dart';
export 'primitives/bus_text_field.dart';
export 'theme/app_colors.dart';
export 'theme/app_motion.dart';
export 'theme/app_shapes.dart';
export 'theme/app_theme.dart';
export 'theme/app_typography.dart';
export 'theme/route_palette.dart';
export 'theme/theme_context.dart';
export 'tokens/curves.dart';
export 'tokens/durations.dart';
export 'tokens/map_overlay_colors.dart';
export 'tokens/map_tile_filter.dart';
export 'tokens/radii.dart';
export 'tokens/route_palette_raw.dart';
export 'tokens/spacing.dart';
export 'tokens/springs.dart';
export 'tokens/strokes.dart';
export 'tokens/type_scale.dart';
