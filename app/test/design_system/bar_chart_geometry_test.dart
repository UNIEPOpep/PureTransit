// 图表几何：纯函数，不依赖渲染。先把「比例怎么算」钉死，
// Widget 层只负责把 Rect 画出来。
//
// 关键红线（R2）：`null` = 不知道（没有样本 / 包里没这项），
// 必须与「值就是 0」区分开 —— 前者不画柱，后者画零高柱。
library;

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/foundation/bar_chart_geometry.dart';

void main() {
  group('niceCeiling', () {
    test('0 或负数返回 1，避免除零', () {
      expect(BarChartGeometry.niceCeiling(0), 1);
      expect(BarChartGeometry.niceCeiling(-5), 1);
    });

    test('向上取整到 1/2/5 × 10^n 的档', () {
      expect(BarChartGeometry.niceCeiling(7), 10);
      expect(BarChartGeometry.niceCeiling(12), 20);
      expect(BarChartGeometry.niceCeiling(42), 50);
      expect(BarChartGeometry.niceCeiling(91), 100);
      expect(BarChartGeometry.niceCeiling(3), 5);
    });

    test('恰好等于档位时不进位', () {
      expect(BarChartGeometry.niceCeiling(10), 10);
      expect(BarChartGeometry.niceCeiling(100), 100);
    });

    test('小数：0.81 取 1.0 量级', () {
      expect(BarChartGeometry.niceCeiling(0.81), 1.0);
    });
  });

  group('verticalBars', () {
    const Size area = Size(100, 200);

    test('全 null：每个槽位都返回 null（不画柱，而不是零高）', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: area,
        values: <double?>[null, null],
        maxValue: 10,
      );
      expect(bars, hasLength(2));
      expect(bars.every((Rect? r) => r == null), isTrue);
    });

    test('值 0 与 null 不同：0 是零高矩形，null 是 null', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: area,
        values: <double?>[0, null],
        maxValue: 10,
      );
      expect(bars[0], isNotNull);
      expect(bars[0]!.height, 0);
      expect(bars[1], isNull);
    });

    test('最大值占满整个高度，落在顶部', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: area,
        values: <double?>[10],
        maxValue: 10,
      );
      final Rect bar = bars.single!;
      expect(bar.top, 0);
      expect(bar.height, 200);
    });

    test('半值一半高，顶部对齐基线（底对齐）', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: area,
        values: <double?>[5],
        maxValue: 10,
      );
      final Rect bar = bars.single!;
      expect(bar.height, 100);
      expect(bar.bottom, 200);
      expect(bar.top, 100);
    });

    test('柱子宽度 = 槽宽 × (1 - gapFraction)，相邻柱有间隙', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: area,
        values: <double?>[10, 10],
        maxValue: 10,
        gapFraction: 0.4,
      );
      final Rect a = bars[0]!;
      final Rect b = bars[1]!;
      expect(a.width, closeTo(50 * 0.6, 1e-6));
      expect(a.right, lessThanOrEqualTo(b.left));
    });

    test('负值或超过 maxValue 时夹到 0..1', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: area,
        values: <double?>[-3, 99],
        maxValue: 10,
      );
      expect(bars[0]!.height, 0);
      expect(bars[1]!.height, 200);
    });

    // 真机上「只有一天观测」时柱图会退化成一整块色板：单槽的槽宽等于
    // 整个绘图区，0.65 的柱宽就是 200+dp 的方块，读不出「一根柱」。
    test('槽很少时柱宽封顶，并居中在自己的槽里', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: const Size(300, 200),
        values: <double?>[7],
        maxValue: 10,
        maxBarWidth: 48,
      );
      final Rect bar = bars.single!;
      expect(bar.width, 48);
      expect(bar.left, (300 - 48) / 2);
    });

    test('槽比封顶值窄时仍按槽宽算，封顶不影响密集数据', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: const Size(100, 200),
        values: <double?>[10, 10],
        maxValue: 10,
        maxBarWidth: 48,
      );
      // 每槽 50dp，减掉 30% 间隙后 35dp，比 48 窄，所以不被封顶。
      expect(bars[0]!.width, closeTo(35, 1e-6));
      expect(bars[1]!.width, closeTo(35, 1e-6));
    });

    test('不传 maxBarWidth 时保持原来的槽宽行为', () {
      final List<Rect?> bars = BarChartGeometry.verticalBars(
        chartArea: const Size(300, 200),
        values: <double?>[7],
        maxValue: 10,
      );
      expect(bars.single!.width, closeTo(300 * 0.7, 1e-6));
    });
  });

  group('horizontalBars', () {
    const Size area = Size(200, 100);

    test('null 不画；0 画零宽矩形', () {
      final List<Rect?> bars = BarChartGeometry.horizontalBars(
        chartArea: area,
        values: <double?>[null, 0],
        maxValue: 10,
      );
      expect(bars[0], isNull);
      expect(bars[1]!.width, 0);
    });

    test('满值占满宽度', () {
      final List<Rect?> bars = BarChartGeometry.horizontalBars(
        chartArea: area,
        values: <double?>[10],
        maxValue: 10,
      );
      expect(bars.single!.width, 200);
      expect(bars.single!.left, 0);
    });
  });
}
