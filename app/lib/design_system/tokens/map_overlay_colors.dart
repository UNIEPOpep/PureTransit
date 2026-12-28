/// 地图覆盖层的固定色。`docs/UI-DESIGN.md` §4.1 图层表。
///
/// 为什么单列一个 token 文件，而不是塞进 `theme/app_colors.dart`：
/// §5.1 的语义色板是「浅色一套 / 深色一套」的成对 token，由 `context.colors`
/// 取用。下面这三个色**不分主题**——它们是地图数据的注记（共线通道、方向
/// 箭头、用户位置），地图瓦片本身有独立滤镜（`map_tile_filter.dart`），
/// 跟着界面主题换色反而会让「通道比线路暗」这个关系随主题翻转。
///
/// 值仍是 `Color(0x…)`，所以必须留在 `tokens/` 下 —— §6.2 规则 5 的
/// 架构测试就是这么判的（`test/architecture_test.dart`）。
library;

import 'dart:ui' show Color;

/// 地图覆盖层的固定色。
abstract final class MapOverlayColors {
  /// 共线段通道的中性衬底 `#546E7A`。
  ///
  /// 刻意不取任何线路色：通道表达的是「几条线共用这一段」，用某条线的
  /// 颜色会把它读成那条线的属性。
  static const Color segmentChannel = Color(0xFF546E7A);

  /// 共站脉冲环的深中性色 `#263238`（蓝灰 900）。
  ///
  /// 与 [segmentChannel] 同一色系、深浅相反：共线段是「带」，共站是「点」，
  /// 两者形成同一套视觉语言，但仍与任何线路色无关。脉动时只有透明度在变，
  /// 颜色本身不参与「这是哪条线」的辨识。
  static const Color sharedStop = Color(0xFF263238);

  /// 方向箭头 `›` 的 `#455A64`（80% 不透明）。
  ///
  /// 与通道同色系但更淡：箭头是次要提示，不能盖过站点与车辆。
  static const Color directionArrow = Color(0xCC455A64);

  /// 用户位置圆点的 `#2196F3`。
  static const Color userDot = Color(0xFF2196F3);

  /// 用户位置外圈光晕的 `#2196F3`（20% 不透明）。
  static const Color userHalo = Color(0x332196F3);

  /// 用户位置圆点的描边 `#FFFFFF`。
  static const Color userDotBorder = Color(0xFFFFFFFF);
}
