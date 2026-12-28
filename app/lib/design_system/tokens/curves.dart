/// 动效曲线。`docs/UI-DESIGN.md` §7.1。
///
/// 四条曲线都从 (0,0) 到 (1,1)：只控制过程，不控制端点。这保证
/// `Tween(begin: a, end: b)` 在任何曲线下首尾都精确落在 a、b 上——
/// 端点不对的曲线会让 0% 和 100% 处出现一帧跳变。
library;

import 'package:flutter/animation.dart';

/// 动效曲线。
abstract final class AppCurves {
  /// `Cubic(0.2, 0, 0, 1)`。默认：快起慢收，适合「有明确目标」的位移。
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  /// `Cubic(0, 0, 0, 1)`。入场：极快起速，几乎线性减速。
  static const Curve enter = Cubic(0, 0, 0, 1);

  /// `Cubic(0.3, 0, 1, 1)`。离场：慢起，加速离开。
  static const Curve exit = Cubic(0.3, 0, 1, 1);

  /// `Cubic(0.16, 1, 0.3, 1)`。强调：大幅位移，起手极快。
  static const Curve emphasized = Cubic(0.16, 1, 0.3, 1);
}
