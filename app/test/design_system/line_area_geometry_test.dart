// 折线面积图的纯几何：把「逐时段值」变成坐标点与连续段。
//
// 关键：`null` 表示样本不足的时段，**必须断开**（画断线，不插值）——
// 这是 `docs/UI-DESIGN.md` §4.3「缺失的时段画成断线，不插值」的硬要求。
library;

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/foundation/line_area_geometry.dart';

void main() {
  group('points', () {
    const Size area = Size(200, 100);

    test('值均匀分布在横轴，纵向按 min..max 映射且底对齐', () {
      final List<Offset?> pts = LineAreaGeometry.points(
        chartArea: area,
        values: <double?>[0, 5, 10],
        minValue: 0,
        maxValue: 10,
      );
      expect(pts, hasLength(3));
      expect(pts[0]!.dx, 0);
      expect(pts[2]!.dx, 200);
      expect(pts[1]!.dx, 100);
      // 0 在底部（y=height），10 在顶部（y=0）。
      expect(pts[0]!.dy, 100);
      expect(pts[2]!.dy, 0);
      expect(pts[1]!.dy, 50);
    });

    test('单点时落在左端（避免除零）', () {
      final List<Offset?> pts = LineAreaGeometry.points(
        chartArea: area,
        values: <double?>[7],
        minValue: 0,
        maxValue: 10,
      );
      expect(pts.single!.dx, 0);
    });

    test('null 值返回 null 点（断线）', () {
      final List<Offset?> pts = LineAreaGeometry.points(
        chartArea: area,
        values: <double?>[3, null, 8],
        minValue: 0,
        maxValue: 10,
      );
      expect(pts[0], isNotNull);
      expect(pts[1], isNull);
      expect(pts[2], isNotNull);
    });

    test('超出范围夹到 0..1', () {
      final List<Offset?> pts = LineAreaGeometry.points(
        chartArea: area,
        values: <double?>[-5, 99],
        minValue: 0,
        maxValue: 10,
      );
      expect(pts[0]!.dy, 100);
      expect(pts[1]!.dy, 0);
    });
  });

  group('contiguousRuns', () {
    test('在 null 处把点切成多段', () {
      const List<Offset?> pts = <Offset?>[
        Offset(0, 10),
        Offset(10, 20),
        null,
        Offset(30, 15),
        Offset(40, 5),
        null,
        null,
        Offset(70, 8),
      ];
      final List<List<Offset>> runs = LineAreaGeometry.contiguousRuns(pts);
      expect(runs, hasLength(3));
      expect(runs[0], hasLength(2));
      expect(runs[1], hasLength(2));
      expect(runs[2], hasLength(1));
    });

    test('全 null 时没有段', () {
      expect(LineAreaGeometry.contiguousRuns(const <Offset?>[null, null]), isEmpty);
    });

    test('全有值时只有一段', () {
      final List<List<Offset>> runs = LineAreaGeometry.contiguousRuns(const <Offset?>[
        Offset(0, 1),
        Offset(1, 2),
        Offset(2, 3),
      ]);
      expect(runs, hasLength(1));
      expect(runs.single, hasLength(3));
    });
  });
}
