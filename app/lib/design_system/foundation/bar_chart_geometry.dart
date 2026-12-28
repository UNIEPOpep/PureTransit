/// 柱状图/条形图的纯几何计算。
///
/// 这里**只算 Rect**，不碰 `Canvas`、不碰 `BuildContext`：把「比例换算」
/// 从渲染里拆出来，才能用普通单测钉死边界（尤其是 `null` 与 `0` 的区别）。
///
/// 放在 `foundation/` 而不是 `primitives/`：它没有 Widget，只是数学。
/// 依赖方向仍是 tokens→theme→foundation→primitives 里最内的一层。
///
/// ## `null` 与 `0` 的区别（R2）
///
/// 值是 `double?` 而不是 `double`，因为「这个时段没有样本」与「这个时段
/// 样本里就是 0」是两件事。`null` 返回 `null` 矩形（不画），`0` 返回高度 0
/// 的矩形（画一条贴着基线的线）。调用方据 this 决定是画柱还是写「样本不足」。
library;

import 'dart:ui';

/// 柱状几何工具。全部是静态纯函数。
abstract final class BarChartGeometry {
  /// 把一个最大值向上取整到「好看」的档位：1 / 2 / 5 × 10^n。
  ///
  /// 用途是给坐标轴一个整的顶端（最大值 42 时顶到 50，而不是 42 这种
  /// 没法读的数）。0 或负数返回 1，避免下游除零。
  static num niceCeiling(num value) {
    if (value <= 0) return 1;
    final double magnitude = _pow10(value.toDouble().abs().floorLog10());
    final double normalized = value.toDouble() / magnitude; // 落在 [1, 10)
    final double nice = switch (normalized) {
      <= 1 => 1,
      <= 2 => 2,
      <= 5 => 5,
      _ => 10,
    };
    return nice * magnitude;
  }

  /// 竖直柱（底对齐基线）。返回每个槽位的矩形，`null` 表示该槽不画。
  ///
  /// - [chartArea]：绘图区（不含坐标轴标签）。
  /// - [values]：每槽的值，`null` = 该槽没有数据。
  /// - [maxValue]：纵轴顶端（通常传 [niceCeiling] 的结果）。
  /// - [gapFraction]：柱间空白占槽宽的比例，默认 0.3。
  /// - [maxBarWidth]：柱宽上限（dp）。`null` = 不封顶（按槽宽算）。
  ///
  /// 为什么要封顶：槽很少时（典型是「只有一天观测」）槽宽等于整个绘图区，
  /// 一根柱会涨成几百 dp 的色块，看上去像加载占位而不是一个数据点。
  /// 封顶后柱居中在自己的槽里，剩下的空白交给读屏标签去解释。
  static List<Rect?> verticalBars({
    required Size chartArea,
    required List<double?> values,
    required num maxValue,
    double gapFraction = 0.3,
    double? maxBarWidth,
  }) {
    if (values.isEmpty) return const <Rect?>[];
    final double slotWidth = chartArea.width / values.length;
    final double slotBarWidth = slotWidth * (1 - gapFraction.clamp(0.0, 0.9));
    final double barWidth = maxBarWidth == null
        ? slotBarWidth
        : slotBarWidth.clamp(0.0, maxBarWidth);
    final double bottom = chartArea.height;
    return <Rect?>[
      for (int i = 0; i < values.length; i++)
        if (values[i] case final double v)
          _barRect(
            left: i * slotWidth + (slotWidth - barWidth) / 2,
            width: barWidth,
            fraction: _fraction(v, maxValue),
            area: chartArea,
            bottom: bottom,
          )
        else
          null,
    ];
  }

  /// 水平条（左对齐）。同上，`null` 槽不画。
  static List<Rect?> horizontalBars({
    required Size chartArea,
    required List<double?> values,
    required num maxValue,
    double gapFraction = 0.3,
  }) {
    if (values.isEmpty) return const <Rect?>[];
    final double slotHeight = chartArea.height / values.length;
    final double barHeight = slotHeight * (1 - gapFraction.clamp(0.0, 0.9));
    return <Rect?>[
      for (int i = 0; i < values.length; i++)
        if (values[i] case final double v)
          Rect.fromLTWH(
            0,
            i * slotHeight + (slotHeight - barHeight) / 2,
            chartArea.width * _fraction(v, maxValue),
            barHeight,
          )
        else
          null,
    ];
  }

  static Rect _barRect({
    required double left,
    required double width,
    required double fraction,
    required Size area,
    required double bottom,
  }) {
    final double height = area.height * fraction;
    return Rect.fromLTWH(left, bottom - height, width, height);
  }

  static double _fraction(double value, num maxValue) {
    if (maxValue <= 0) return 0;
    return (value / maxValue).clamp(0.0, 1.0);
  }

  static double _pow10(int exponent) {
    double result = 1;
    if (exponent >= 0) {
      for (int i = 0; i < exponent; i++) {
        result *= 10;
      }
    } else {
      for (int i = 0; i < -exponent; i++) {
        result /= 10;
      }
    }
    return result;
  }
}

extension on double {
  /// 向下取整的以 10 为底的对数（对 0 与负数返回 0）。
  int floorLog10() {
    if (this <= 0) return 0;
    int e = 0;
    double v = this;
    while (v >= 10) {
      v /= 10;
      e++;
    }
    while (v < 1) {
      v *= 10;
      e--;
    }
    return e;
  }
}
