/// 柱状图。`docs/UI-DESIGN.md` §4.3 的「逐日/逐时段」图形。
///
/// 只画柱，不做交互（点击气泡留给具体页面用 [GestureDetector] 包一层）。
/// 数值是 `double?`：`null` 槽不画柱、语义里写「无数据」，**不写成 0**（R2）。
///
/// 为什么自绘而不引第三方图表库：设计只要单一系列、无缩放、无图例的柱状图，
/// 引一个通用库会把「空值怎么显示」交给库的默认行为，而这里空值语义是红线。
library;

import 'package:flutter/material.dart';

import '../foundation/bar_chart_geometry.dart';
import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';

/// 单系列柱状图。
class BusBarChart extends StatelessWidget {
  const BusBarChart({
    required this.labels,
    required this.values,
    required this.semanticLabel,
    this.valueSuffix = '',
    this.height = 160,
    this.gapFraction = 0.35,
    this.maxBarWidth = defaultMaxBarWidth,
    super.key,
  });

  /// 每个槽的横轴标签（轴下显示）。与 [values] 等长。
  final List<String> labels;

  /// 每个槽的值，`null` = 该槽没有数据。
  final List<double?> values;

  /// 整图读屏标题。
  final String semanticLabel;

  /// 数值单位后缀，进读屏语义（如「 辆」）。
  final String valueSuffix;

  /// 绘图区高度（不含轴标签）。
  final double height;

  /// 柱间空白占槽宽比例。
  final double gapFraction;

  /// 柱宽上限（dp）。`null` = 不封顶。
  ///
  /// 默认 [defaultMaxBarWidth]：槽少时（典型是「只有一天观测」）一根柱会
  /// 涨成整块色板，读起来像加载占位。封顶后柱居中在槽里，柱数多时仍按
  /// 槽宽自动收窄。
  final double? maxBarWidth;

  /// 柱宽上限默认值。48dp 约等于三个字号 15 的字宽，比它更宽就不再像
  /// 「一根柱」。
  static const double defaultMaxBarWidth = 48;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty || values.isEmpty) {
      return SizedBox(height: height);
    }

    final double maxValue = _maxValue.toDouble();
    final num ceiling = BarChartGeometry.niceCeiling(maxValue);

    return Semantics(
      label: _semanticsText(),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: height,
              child: CustomPaint(
                painter: _BarChartPainter(
                  values: values,
                  maxValue: ceiling,
                  gapFraction: gapFraction,
                  maxBarWidth: maxBarWidth,
                  barColor: context.colors.go,
                  baselineColor: context.colors.border,
                ),
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            _AxisLabels(labels: labels),
          ],
        ),
      ),
    );
  }

  double get _maxValue {
    double m = 0;
    for (final double? v in values) {
      if (v != null && v > m) m = v;
    }
    return m;
  }

  String _semanticsText() {
    final StringBuffer buffer = StringBuffer(semanticLabel);
    for (int i = 0; i < labels.length; i++) {
      final double? v = i < values.length ? values[i] : null;
      buffer.write('，${labels[i]} ');
      buffer.write(v == null ? '无数据' : '${_formatNumber(v)}$valueSuffix');
    }
    return buffer.toString();
  }
}

String _formatNumber(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(1);
}

class _AxisLabels extends StatelessWidget {
  const _AxisLabels({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final String label in labels)
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: context.type.caption,
            ),
          ),
      ],
    );
  }
}

class _BarChartPainter extends CustomPainter {
  const _BarChartPainter({
    required this.values,
    required this.maxValue,
    required this.gapFraction,
    required this.maxBarWidth,
    required this.barColor,
    required this.baselineColor,
  });

  final List<double?> values;
  final num maxValue;
  final double gapFraction;
  final double? maxBarWidth;
  final Color barColor;
  final Color baselineColor;

  static const double _radius = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint bar = Paint()..color = barColor;
    final Paint baseline = Paint()
      ..color = baselineColor
      ..strokeWidth = AppStrokes.hairline;

    // 基线。
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), baseline);

    final List<Rect?> rects = BarChartGeometry.verticalBars(
      chartArea: size,
      values: values,
      maxValue: maxValue,
      gapFraction: gapFraction,
      maxBarWidth: maxBarWidth,
    );
    for (final Rect? r in rects) {
      if (r == null) continue;
      if (r.height <= 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          r,
          topLeft: const Radius.circular(_radius),
          topRight: const Radius.circular(_radius),
        ),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_BarChartPainter old) =>
      old.maxValue != maxValue ||
      old.gapFraction != gapFraction ||
      old.barColor != barColor ||
      old.baselineColor != baselineColor ||
      !_sameValues(old.values, values);

  static bool _sameValues(List<double?> a, List<double?> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// 供页面复用的圆角常量，避免这里 `AppRadii` 与 painter 内 `_radius` 两处口径。
const BorderRadius barChartBarRadius = AppRadiiShape.allXs;
