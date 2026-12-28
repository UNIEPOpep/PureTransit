/// 棒棒糖图。`docs/UI-DESIGN.md` §4.3「等待发车态」近 N 日首班时刻。
///
/// 每天一根竖线 + 一个点，点的高度 = 该日首班时刻（越晚越高）。值 `null`
/// = 那天没有可判定首班，不画点、语义写「无数据」，不是 00:00（R2）。
library;

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';

/// 单系列棒棒糖图。
class BusLollipopChart extends StatelessWidget {
  const BusLollipopChart({
    required this.labels,
    required this.values,
    required this.valueFormatter,
    required this.semanticLabel,
    this.height = 140,
    super.key,
  });

  /// 每个点的横轴标签（如「昨天」「周日」）。
  final List<String> labels;

  /// 每个点的值（如距零点分钟数），`null` = 无数据。
  final List<double?> values;

  /// 把值格式化成点标签（如 `16:55`）。返回 `null` 时不写点标签。
  final String? Function(double value) valueFormatter;

  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty || values.isEmpty) {
      return SizedBox(height: height);
    }

    return Semantics(
      label: _semanticsText(),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: height,
              child: CustomPaint(
                painter: _LollipopPainter(
                  values: values,
                  valueFormatter: valueFormatter,
                  stemColor: context.colors.border,
                  dotColor: context.colors.go,
                  labelStyle: context.type.caption.copyWith(color: context.colors.textSecondary),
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
      if (v == null) {
        buffer.write('无数据');
      } else {
        final String? formatted = valueFormatter(v);
        buffer.write(formatted ?? v.toString());
      }
    }
    return buffer.toString();
  }
}

class _LollipopPainter extends CustomPainter {
  const _LollipopPainter({
    required this.values,
    required this.valueFormatter,
    required this.stemColor,
    required this.dotColor,
    required this.labelStyle,
  });

  final List<double?> values;
  final String? Function(double value) valueFormatter;
  final Color stemColor;
  final Color dotColor;
  final TextStyle labelStyle;

  /// 顶部留给点标签、底部留给日标签的高度。
  static const double _topPad = 18;
  static const double _bottomPad = 8;
  static const double _dotRadius = 4;

  @override
  void paint(Canvas canvas, Size size) {
    const double plotTop = _topPad;
    final double plotBottom = size.height - _bottomPad;
    final double plotHeight = plotBottom - plotTop;

    final ({double min, double max}) bounds = _boundsOf(values);
    final double span = bounds.max - bounds.min;

    double yFor(double v) {
      final double frac = span <= 0 ? 0.5 : ((v - bounds.min) / span).clamp(0.0, 1.0);
      // 值越大（时刻越晚）越靠上。
      return plotBottom - plotHeight * frac;
    }

    final double slot = size.width / values.length;
    final Paint stem = Paint()
      ..color = stemColor
      ..strokeWidth = AppStrokes.hairline;
    final Paint dot = Paint()..color = dotColor;

    for (int i = 0; i < values.length; i++) {
      final double cx = slot * i + slot / 2;
      final double? v = values[i];
      if (v == null) continue;
      final double cy = yFor(v);
      canvas.drawLine(Offset(cx, plotBottom), Offset(cx, cy), stem);
      canvas.drawCircle(Offset(cx, cy), _dotRadius, dot);
      final String? label = valueFormatter(v);
      if (label != null) {
        _drawText(canvas, label, Offset(cx, cy - _topPad), maxWidth: slot);
      }
    }
  }

  void _drawText(Canvas canvas, String text, Offset center, {required double maxWidth}) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy));
  }

  @override
  bool shouldRepaint(_LollipopPainter old) =>
      old.stemColor != stemColor ||
      old.dotColor != dotColor ||
      old.labelStyle != labelStyle ||
      !_sameValues(old.values, values);

  static bool _sameValues(List<double?> a, List<double?> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

({double min, double max}) _boundsOf(List<double?> values) {
  double lo = double.infinity;
  double hi = double.negativeInfinity;
  for (final double? v in values) {
    if (v == null) continue;
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  if (lo == double.infinity) return (min: 0, max: 1);
  if (lo == hi) return (min: lo - 1, max: hi + 1);
  final double pad = (hi - lo) * 0.15;
  return (min: lo - pad, max: hi + pad);
}
