/// 折线面积图。`docs/UI-DESIGN.md` §4.3「全天历史行驶耗时」。
///
/// 缺失时段画断线，**不插值**（用 [LineAreaGeometry.contiguousRuns] 分段）。
/// 值 `null` = 没有该时段数据，不画点、语义写「无数据」，不是 0（R2）。
library;

import 'package:flutter/material.dart';

import '../foundation/line_area_geometry.dart';
import '../theme/theme_context.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';

/// 单系列折线面积图。
class BusLineAreaChart extends StatelessWidget {
  const BusLineAreaChart({
    required this.labels,
    required this.values,
    required this.semanticLabel,
    this.valueSuffix = '',
    this.height = 160,
    super.key,
  });

  final List<String> labels;

  /// 每个时段的值，`null` = 该时段没有数据（断线）。
  final List<double?> values;

  final String semanticLabel;
  final String valueSuffix;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty || values.isEmpty) {
      return SizedBox(height: height);
    }

    final ({double min, double max}) bounds = _boundsOf(values);

    return Semantics(
      label: _semanticsText(),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: height,
              child: CustomPaint(
                painter: _LineAreaPainter(
                  values: values,
                  minValue: bounds.min,
                  maxValue: bounds.max,
                  lineColor: context.colors.go,
                  fillColor: context.colors.go.withValues(alpha: 0.14),
                  baselineColor: context.colors.border,
                ),
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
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
            ),
          ],
        ),
      ),
    );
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

/// 从数据里取纵轴范围：下界取下限与 0 较低者、上界留 10% 余量。
({double min, double max}) _boundsOf(List<double?> values) {
  double lo = double.infinity;
  double hi = double.negativeInfinity;
  for (final double? v in values) {
    if (v == null) continue;
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  if (lo == double.infinity) return (min: 0, max: 1);
  final double min = lo < 0 ? lo : 0;
  final double headroom = (hi - min) * 0.1;
  return (min: min, max: hi + (headroom == 0 ? 1 : headroom));
}

String _formatNumber(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(1);
}

class _LineAreaPainter extends CustomPainter {
  const _LineAreaPainter({
    required this.values,
    required this.minValue,
    required this.maxValue,
    required this.lineColor,
    required this.fillColor,
    required this.baselineColor,
  });

  final List<double?> values;
  final double minValue;
  final double maxValue;
  final Color lineColor;
  final Color fillColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint baseline = Paint()
      ..color = baselineColor
      ..strokeWidth = AppStrokes.hairline;
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), baseline);

    final List<Offset?> pts = LineAreaGeometry.points(
      chartArea: size,
      values: values,
      minValue: minValue,
      maxValue: maxValue,
    );
    final List<List<Offset>> runs = LineAreaGeometry.contiguousRuns(pts);

    final Paint fill = Paint()..color = fillColor;
    final Paint stroke = Paint()
      ..color = lineColor
      ..strokeWidth = AppStrokes.focus
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final List<Offset> run in runs) {
      if (run.length >= 2) {
        final Path area = Path()..moveTo(run.first.dx, size.height);
        for (final Offset p in run) {
          area.lineTo(p.dx, p.dy);
        }
        area.lineTo(run.last.dx, size.height);
        area.close();
        canvas.drawPath(area, fill);
      }
      if (run.length >= 2) {
        final Path line = Path()..moveTo(run.first.dx, run.first.dy);
        for (int i = 1; i < run.length; i++) {
          line.lineTo(run[i].dx, run[i].dy);
        }
        canvas.drawPath(line, stroke);
      }
      // 单点段也画一个点，避免「一个孤立有效值」消失。
      if (run.length == 1) {
        canvas.drawCircle(run.first, 3, Paint()..color = lineColor);
      }
    }
  }

  @override
  bool shouldRepaint(_LineAreaPainter old) =>
      old.minValue != minValue ||
      old.maxValue != maxValue ||
      old.lineColor != lineColor ||
      old.fillColor != fillColor ||
      !_sameValues(old.values, values);

  static bool _sameValues(List<double?> a, List<double?> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
