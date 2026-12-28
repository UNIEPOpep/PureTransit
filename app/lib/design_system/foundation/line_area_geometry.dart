/// 折线面积图的纯几何。与 [BarChartGeometry] 一样：只算坐标与分段，
/// 不碰 Canvas，好让「断线不插值」这条规则能用普通单测钉死。
library;

import 'dart:ui';

/// 折线/面积图几何工具。全部静态纯函数。
abstract final class LineAreaGeometry {
  /// 把值序列映射成坐标点（纵轴底对齐）。
  ///
  /// - [values]：每点值，`null` = 该点没有数据（返回 `null` 点，用于断线）。
  /// - [minValue]/[maxValue]：纵轴范围；值超界夹到 0..1。
  ///
  /// 单点时横坐标固定在左端（`0`），避免除以 `(n-1)=0`。
  static List<Offset?> points({
    required Size chartArea,
    required List<double?> values,
    required num minValue,
    required num maxValue,
  }) {
    if (values.isEmpty) return const <Offset?>[];
    final int n = values.length;
    final double span = maxValue.toDouble() - minValue.toDouble();
    return <Offset?>[
      for (int i = 0; i < n; i++)
        if (values[i] case final double v)
          Offset(
            n == 1 ? 0 : chartArea.width * i / (n - 1),
            chartArea.height * (1 - _fraction(v, minValue, span)),
          )
        else
          null,
    ];
  }

  /// 把带 `null` 的点序列切成若干「连续段」。遇到 `null` 断开。
  ///
  /// 每段至少 1 个点；全 `null` 返回空列表。调用方对每段单独画折线，
  /// 段之间不连线 —— 这就是「缺失时段画成断线，不插值」。
  static List<List<Offset>> contiguousRuns(List<Offset?> points) {
    final List<List<Offset>> runs = <List<Offset>>[];
    List<Offset> current = <Offset>[];
    for (final Offset? point in points) {
      if (point == null) {
        if (current.isNotEmpty) {
          runs.add(current);
          current = <Offset>[];
        }
      } else {
        current.add(point);
      }
    }
    if (current.isNotEmpty) runs.add(current);
    return runs;
  }

  static double _fraction(double value, num minValue, double span) {
    if (span <= 0) return 0;
    return ((value - minValue) / span).clamp(0.0, 1.0);
  }
}
