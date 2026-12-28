/// 弹簧参数。`docs/UI-DESIGN.md` §7.1。
///
/// 设计稿给的是**刚度 + 阻尼比**，Flutter 的 `SpringDescription` 要的是
/// **质量 + 刚度 + 阻尼系数**。两者换算关系：
///
/// ```
/// ζ = damping / (2 * sqrt(mass * stiffness))
/// ```
///
/// 取质量 1.0（Flutter 惯用），则 `damping = 2 * ζ * sqrt(stiffness)`。
/// 这里把换算写在常量里并在 [dampingRatioOf] 里反算，测试就能直接验证
/// 「文档说 0.9，实现就是 0.9」，而不是验证我手算的 44.09 对不对。
library;

import 'dart:math' as math;

import 'package:flutter/physics.dart';

/// 弹簧规格。
abstract final class AppSprings {
  /// 刚度 600 / 阻尼比 0.9。用于吸附、选中、让位——快速且有轻微回弹。
  ///
  /// 阻尼 44.09 = 2 × 0.9 × √600。
  static const SpringDescription springCrisp = SpringDescription(
    mass: 1,
    stiffness: 600,
    damping: 44.09,
  );

  /// 刚度 400 / 阻尼比 0.75。用于换向、收藏星——明确可感知的弹跳。
  ///
  /// 阻尼 30.0 = 2 × 0.75 × √400。
  static const SpringDescription springBouncy = SpringDescription(
    mass: 1,
    stiffness: 400,
    damping: 30,
  );

  /// 刚度 120 / 阻尼比 1.0（无过冲）。用于地图上的车辆推进。
  ///
  /// 车辆位置每几秒才更新一次，过冲看起来像「车冲过头又退回来」，
  /// 是明显的错误暗示。所以这里必须恰好临界阻尼。
  ///
  /// 阻尼 21.91 = 2 × 1.0 × √120。
  static const SpringDescription springTrack = SpringDescription(
    mass: 1,
    stiffness: 120,
    damping: 21.91,
  );

  /// 反算阻尼比，供测试核对文档里的数字。
  static double dampingRatioOf(SpringDescription spring) =>
      spring.damping / (2 * math.sqrt(spring.mass * spring.stiffness));
}
