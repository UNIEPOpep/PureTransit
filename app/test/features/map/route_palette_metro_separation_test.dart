/// 线路配色不得与地铁线撞色相。
///
/// 用户 2026-12-11 的反馈原文：「地铁已经用了红绿蓝紫四色，你再重复用色想
/// 干嘛？」。地铁在天地图底图上就是红/绿/蓝/紫四条细线，公交线如果再用同
/// 色相，用户会分不清哪条是地铁、哪条是公交。
///
/// 这条测试守的是**色相距离**，不是具体色值：配色表可以继续调，但只要有人
/// 把红绿蓝紫加回来，色相距离就会掉到阈值以下，测试立刻红。
///
/// 纯 Dart：`route_palette.dart` 只存 ARGB 整数，本文件自己算 HSL，不碰
/// `dart:ui`，所以能在纯 Dart VM 跑（与 `route_layer_manager_test.dart`
/// 同样的理由）。
library;

import 'package:flutter/painting.dart' show Color;
import 'package:puretransit/design_system/tokens/route_palette_raw.dart';
import 'package:puretransit/features/shared/map/layers/route_palette.dart';
import 'package:test/test.dart';

/// 地铁四条线的色相（度）：红 / 绿 / 蓝 / 紫。
///
/// 取的是常见地铁线色板的大致色相，不是本项目某个常量 —— 地铁色是外部事实
/// （底图上的线），不归本项目定义，所以写死在测试里当外部约束。
const Map<String, double> _metroHues = <String, double>{'红': 0, '绿': 120, '蓝': 210, '紫': 280};

/// 允许的最小色相距离（度）。
///
/// 阈值取自人眼对「同色相 / 不同色相」的粗略分辨经验：小于约 20° 会被认成
/// 同一种颜色。留 20° 余量，配色表里最紧的那一格（品红 334° 对地铁紫 280°，
/// 距离 26°）也过得去。
const double _minHueDistance = 20;

/// ARGB 整数 → 色相（度，0–360）。彩度接近 0 的颜色（中性灰）返回 `null`：
/// 无彩色没有色相，谈不上与谁撞色相。
double? _hueOf(int argb) {
  final double r = ((argb >> 16) & 0xFF) / 255;
  final double g = ((argb >> 8) & 0xFF) / 255;
  final double b = (argb & 0xFF) / 255;
  final double max = <double>[r, g, b].reduce((double a, double c) => a > c ? a : c);
  final double min = <double>[r, g, b].reduce((double a, double c) => a < c ? a : c);
  final double delta = max - min;
  // 明度是 0 或 1、或三个通道相等 → 无彩色。
  if (delta < 1e-6) {
    return null;
  }
  final double light = (max + min) / 2;
  final double saturation = delta / (1 - (2 * light - 1).abs());
  if (saturation < 0.1) {
    return null;
  }
  double hue;
  if (max == r) {
    hue = 60 * (((g - b) / delta) % 6);
  } else if (max == g) {
    hue = 60 * ((b - r) / delta + 2);
  } else {
    hue = 60 * ((r - g) / delta + 4);
  }
  return (hue + 360) % 360;
}

/// 两个色相在色环上的最短距离（度，0–180）。
double _hueDistance(double a, double b) {
  final double d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

void main() {
  group('线路配色避开地铁四色', () {
    test('每个彩色线路都与地铁红/绿/蓝/紫拉开 ≥ 20°', () {
      for (final int argb in routeColorValues) {
        final double? hue = _hueOf(argb);
        if (hue == null) {
          // 中性灰不参与色相冲突，跳过。
          continue;
        }
        _metroHues.forEach((String name, double metroHue) {
          expect(
            _hueDistance(hue, metroHue),
            greaterThanOrEqualTo(_minHueDistance),
            reason:
                '线路色 ${argb.toRadixString(16)}（色相 ${hue.toStringAsFixed(0)}°）'
                '与地铁$name（${metroHue.toStringAsFixed(0)}°）色相太近，会撞色',
          );
        });
      }
    });

    test('深色变体同样避开地铁四色（否则第二辆车又撞回去）', () {
      for (final int argb in routeColorDarkValues) {
        final double? hue = _hueOf(argb);
        if (hue == null) {
          continue;
        }
        _metroHues.forEach((String name, double metroHue) {
          expect(
            _hueDistance(hue, metroHue),
            greaterThanOrEqualTo(_minHueDistance),
            reason:
                '深色变体 ${argb.toRadixString(16)}（色相 ${hue.toStringAsFixed(0)}°）'
                '与地铁$name（${metroHue.toStringAsFixed(0)}°）色相太近',
          );
        });
      }
    });

    test('配色表里没有任何一格等于地铁四色的原色值', () {
      // 色相守住了还可能「恰好」是同一个色值（例如某个橙正好等于地铁橙，
      // 虽然地铁不用橙）。这里再钉一道：不得出现与地铁线常见的四个原色
      // 完全相同的值。
      const List<int> metroColors = <int>[
        0xFFE53935, // 红
        0xFF43A047, // 绿
        0xFF1E88E5, // 蓝
        0xFF8E24AA, // 紫
      ];
      for (final int argb in <int>[...routeColorValues, ...routeColorDarkValues]) {
        expect(metroColors, isNot(contains(argb)));
      }
    });

    test('设计系统那条色板（RoutePaletteRaw）同样避开地铁四色', () {
      // 上一轮只改了 `features/shared/map/layers/route_palette.dart`，地图页
      // 实际用的是 `RoutePaletteRaw` —— 两套色板，改一套等于没改（用户
      // 2026-12-13 第 7 条「之前跟你讲的和地铁撞色怎么还没改？」）。
      // 这里把两条色板一起钉住：任何一条把红绿蓝紫加回来都会红。
      for (final List<Color> palette in <List<Color>>[RoutePaletteRaw.base, RoutePaletteRaw.dark]) {
        for (final Color color in palette) {
          final int argb = color.toARGB32();
          final double? hue = _hueOf(argb);
          if (hue == null) continue;
          _metroHues.forEach((String name, double metroHue) {
            expect(
              _hueDistance(hue, metroHue),
              greaterThanOrEqualTo(_minHueDistance),
              reason:
                  'RoutePaletteRaw 的 ${argb.toRadixString(16)}（色相 '
                  '${hue.toStringAsFixed(0)}°）与地铁$name（${metroHue.toStringAsFixed(0)}°）太近',
            );
          });
        }
      }
    });

    test('两套色板的基础色必须一致（同一条线在地图与图例同色）', () {
      expect(RoutePaletteRaw.base.length, routeColorValues.length);
      for (var i = 0; i < RoutePaletteRaw.base.length; i += 1) {
        expect(
          RoutePaletteRaw.base[i].toARGB32(),
          routeColorValues[i],
          reason: '槽位 $i 两套色板不一致，地图与图例会给同一条线两个颜色',
        );
        expect(
          RoutePaletteRaw.dark[i].toARGB32(),
          routeColorDarkValues[i],
          reason: '槽位 $i 的深色变体两套不一致',
        );
      }
    });

    test('五条线彼此之间的色相也拉得开，不会自己撞自己', () {
      final List<double> hues = <double>[
        for (final int argb in routeColorValues)
          if (_hueOf(argb) case final double hue) hue,
      ];
      for (var i = 0; i < hues.length; i++) {
        for (var j = i + 1; j < hues.length; j++) {
          expect(
            _hueDistance(hues[i], hues[j]),
            greaterThanOrEqualTo(_minHueDistance),
            reason:
                '第 $i 与第 $j 条线色相太近（${hues[i].toStringAsFixed(0)}° / '
                '${hues[j].toStringAsFixed(0)}°），同时显示时分不清',
          );
        }
      }
    });
  });
}
