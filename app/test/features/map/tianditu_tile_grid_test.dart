// `computeTileGrid` 的纯函数测试。
//
// 真机上「底图整块灰」那个 bug 的教训：绘制路径越复杂越难排查。这层是
// 纯数学（相机 → 瓦片坐标与屏幕位置），可以完全脱离 Flutter 绘制来验证，
// 所以这里把不变量钉死，将来换瓦片层时不必再上真机试错。
//
// 断言的是**覆盖性与对齐**，不是具体块数：块数取决于 floor 边界落在哪，
// 把它写死只会让测试在无关改动上变红。

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_grid.dart';

/// 视口四角 + 中心是否都落在某块瓦片里（用来验「没有空洞」）。
void expectViewportCovered(List<TilePlacement> tiles, Size size) {
  final List<Offset> probes = <Offset>[
    Offset.zero,
    Offset(size.width, 0),
    Offset(0, size.height),
    Offset(size.width, size.height),
    Offset(size.width / 2, size.height / 2),
  ];
  for (final Offset probe in probes) {
    final bool covered = tiles.any(
      (TilePlacement t) =>
          probe.dx >= t.left &&
          probe.dx <= t.left + t.size &&
          probe.dy >= t.top &&
          probe.dy <= t.top + t.size,
    );
    expect(covered, isTrue, reason: '视口 $probe 没有瓦片覆盖，会露出背景色');
  }
}

/// 贵阳附近的 z15 世界像素坐标（深在世界内部，不会碰到上/下边界）。
///
/// 用 (0,0) 当中心会落在世界左上角，视口有一半在图外 —— 那种输入下
/// 「没瓦片」是对的，但验不了「铺满视口」。
const Offset _guiyangPxAt15 = Offset(6678000, 3440000);

void main() {
  group('computeTileGrid', () {
    test('整数缩放时每块瓦片边长等于 tileSize', () {
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: _guiyangPxAt15,
        size: const Size(1133, 1637),
        zoom: 15,
        tileZoom: 15,
        buffer: 0,
      );
      expect(tiles, isNotEmpty);
      for (final TilePlacement placement in tiles) {
        expect(placement.z, 15);
        expect(placement.size, 256);
      }
      expectViewportCovered(tiles, const Size(1133, 1637));
    });

    test('小数缩放时瓦片按 2^(zoom-tileZoom) 放大', () {
      // centerPx 是相机缩放级别（16）下的像素，所以是 z15 的两倍。
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: _guiyangPxAt15 * 2,
        size: const Size(512, 512),
        zoom: 16,
        tileZoom: 15,
        buffer: 0,
      );
      expect(tiles, isNotEmpty);
      for (final TilePlacement placement in tiles) {
        expect(placement.size, moreOrLessEquals(512), reason: '256 × 2');
      }
      expectViewportCovered(tiles, const Size(512, 512));
    });

    test('小数缩放（非整倍数）也铺满视口且块尺寸一致', () {
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: const Offset(98765.4, 54321.9),
        size: const Size(1133, 1637),
        zoom: 14.37,
        tileZoom: 14,
        buffer: 0,
      );
      expect(tiles, isNotEmpty);
      final double expectedSize = 256 * math.pow(2, 14.37 - 14).toDouble();
      for (final TilePlacement placement in tiles) {
        expect(placement.size, moreOrLessEquals(expectedSize, epsilon: 0.001));
      }
      expectViewportCovered(tiles, const Size(1133, 1637));
    });

    test('buffer 会多画一圈，避免拖动时露白', () {
      final List<TilePlacement> without = computeTileGrid(
        centerPx: const Offset(4096, 4096),
        size: const Size(512, 512),
        zoom: 15,
        tileZoom: 15,
        buffer: 0,
      );
      final List<TilePlacement> withBuffer = computeTileGrid(
        centerPx: const Offset(4096, 4096),
        size: const Size(512, 512),
        zoom: 15,
        tileZoom: 15,
        buffer: 1,
      );
      expect(withBuffer.length, greaterThan(without.length));
      // 多出来的正好是外围一圈：宽高各 +2。
      final Set<int> colsWithout = without.map((TilePlacement t) => t.x).toSet();
      final Set<int> colsWith = withBuffer.map((TilePlacement t) => t.x).toSet();
      expect(colsWith.length - colsWithout.length, 2);
    });

    test('行号不会越出 0..2^z-1（纬度方向没有循环）', () {
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: Offset.zero,
        size: const Size(8192, 8192),
        zoom: 3,
        tileZoom: 3,
        buffer: 4,
      );
      const int maxIndex = (1 << 3) - 1;
      expect(tiles, isNotEmpty);
      for (final TilePlacement placement in tiles) {
        expect(placement.y, inInclusiveRange(0, maxIndex));
      }
    });

    test('经度方向跨 180° 时列号绕回来，不出现负数', () {
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: const Offset(-100, 1000),
        size: const Size(1024, 1024),
        zoom: 3,
        tileZoom: 3,
        buffer: 1,
      );
      const int maxIndex = (1 << 3) - 1;
      expect(tiles, isNotEmpty);
      for (final TilePlacement placement in tiles) {
        expect(placement.x, inInclusiveRange(0, maxIndex));
      }
    });

    test('同一坐标不会重复出现（不能重复请求同一块瓦片）', () {
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: const Offset(123456, 654321),
        size: const Size(1133, 1637),
        zoom: 14.37,
        tileZoom: 14,
        buffer: 1,
      );
      final Set<String> keys = tiles.map((TilePlacement t) => t.key).toSet();
      expect(keys, hasLength(tiles.length));
    });

    test('瓦片按屏幕位置递增排列（绘制顺序稳定）', () {
      final List<TilePlacement> tiles = computeTileGrid(
        centerPx: const Offset(123456, 654321),
        size: const Size(1133, 1637),
        zoom: 15,
        tileZoom: 15,
        buffer: 0,
      );
      // 行优先：先按 top 非降序扫一遍。
      for (int i = 1; i < tiles.length; i += 1) {
        expect(tiles[i].top, greaterThanOrEqualTo(tiles[i - 1].top - 0.001));
      }
    });
  });

  group('tiandituTileUrl', () {
    test('替换 z/x/y/s 四个占位符', () {
      const String template = 'https://t{s}.example/wmts?TILEMATRIX={z}&TILEROW={y}&TILECOL={x}';
      const TilePlacement placement = TilePlacement(x: 3, y: 5, z: 12, left: 0, top: 0, size: 256);
      final String url = tiandituTileUrl(
        template,
        placement,
        subdomains: const <String>['0', '1', '2', '3'],
      );
      expect(url, contains('TILEMATRIX=12'));
      expect(url, contains('TILEROW=5'));
      expect(url, contains('TILECOL=3'));
      expect(url, contains('t${(3 + 5) % 4}.example'));
      expect(url, isNot(contains('{')));
    });

    test('同一块瓦片每次算出同一个子域（避免重复下载）', () {
      const String template = 'https://t{s}.example/{z}/{x}/{y}';
      const TilePlacement placement = TilePlacement(
        x: 100,
        y: 200,
        z: 16,
        left: 0,
        top: 0,
        size: 256,
      );
      final String first = tiandituTileUrl(
        template,
        placement,
        subdomains: const <String>['0', '1', '2', '3', '4', '5', '6', '7'],
      );
      final String second = tiandituTileUrl(
        template,
        placement,
        subdomains: const <String>['0', '1', '2', '3', '4', '5', '6', '7'],
      );
      expect(first, second);
    });
  });
}
