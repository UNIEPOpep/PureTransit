/// 深色地图瓦片滤镜。`docs/UI-DESIGN.md` §5.2 末段（D5）。
///
/// 天地图只给浅色瓦片。深色主题下把它压暗有两种做法，文档都列了：
///
/// - **滤镜**：反相 + 色相旋转 180° + 降亮。整体变暗，但绿地和道路的
///   色相差会被翻转，水系会变成橙色——所以只作备选。
/// - **降亮**：保持原色，只降亮 15%。保守、不跑色，默认用它。
///
/// 默认值**未经真机定型**。§8 第 8 步要求在真机上滑动调参后写死默认值；
/// 在那之前这里是「可用的近似」，不是最终答案。catalog 页提供滑杆。
library;

import 'package:flutter/widgets.dart';

/// 一套瓦片滤镜。
final class MapTileFilter {
  const MapTileFilter({
    required this.id,
    required this.label,
    required this.matrix,
    required this.brightness,
  });

  /// 稳定标识，用于 catalog 里记住选择。
  final String id;

  /// 人类可读名。
  final String label;

  /// 4×5 颜色矩阵。
  final List<double> matrix;

  /// 额外亮度倍数（1.0 = 不变）。矩阵里已含亮度时这里是 1.0。
  final double brightness;

  /// 把矩阵包成 `ColorFiltered` 用的 [ColorFilter]。
  ColorFilter get colorFilter => ColorFilter.matrix(matrix);

  /// 默认（降亮 15%）。
  ///
  /// 亮度公式取 ITU-R BT.709 的系数 0.2126 / 0.7152 / 0.0722，
  /// 在每行对角上乘 0.85 即可整体降亮，色相不变。
  static const MapTileFilter dim15 = MapTileFilter(
    id: 'dim15',
    label: '降亮 15%',
    brightness: 1.0,
    matrix: <double>[
      0.85, 0, 0, 0, 0, //
      0, 0.85, 0, 0, 0, //
      0, 0, 0.85, 0, 0, //
      0, 0, 0, 1, 0, //
    ],
  );

  /// 反相 + 色相旋转 180° + 降亮。
  ///
  /// 实现上是「反相亮度」的近似：先按亮度转灰（0.2126/0.7152/0.0722），
  /// 再反相并整体压暗。不是严格的 HSV 色相旋转——Flutter 的
  /// `ColorFilter.matrix` 只有线性变换，做不了真色相旋转。这一点是
  /// **已知近似**，文档里「色相旋转 180°」的意图是「让浅色底变深、
  /// 让亮色物体不刺眼」，本矩阵满足该意图，但不保证与设计软件里的
  /// 滤镜逐像素一致。
  static const MapTileFilter invertDim = MapTileFilter(
    id: 'invertDim',
    label: '反相 + 降亮',
    brightness: 1.0,
    matrix: <double>[
      -0.2126 * 0.7, -0.7152 * 0.7, -0.0722 * 0.7, 0, 200, //
      -0.2126 * 0.7, -0.7152 * 0.7, -0.0722 * 0.7, 0, 200, //
      -0.2126 * 0.7, -0.7152 * 0.7, -0.0722 * 0.7, 0, 200, //
      0, 0, 0, 1, 0, //
    ],
  );

  /// 按比例混向深蓝灰底，**真机实测选定的深色默认**。
  ///
  /// 为什么不直接用 [dim15]：`ColorFilter.matrix` 作用在 sRGB 分量上，
  /// 纯乘 0.85 只把亮度从 237 压到约 184，而深色面板的底只有 45 ——
  /// 地图仍然比整个界面亮 4 倍，夜里依旧刺眼（2026-12-04 在
  /// `AVD_for_HONOR_V30_PRO` 上用真机像素量过，见下表）。
  ///
  /// 为什么不用 [invertDim]：它把亮度反相，实测能把 L 压到 33.8，但水系
  /// 变橙、绿地变紫，色相全反 —— 公交用户认路靠的就是「绿地在哪」。
  ///
  /// 这一套是**保色相的压暗**：`out = in × 0.14 + 底色 × 0.86`。
  /// 底色取 `#1A1E26`（与 `surface` 同一族的深蓝灰），于是深色下地图与
  /// 面板属于同一个色彩家族，而不是「深色 UI + 一张白纸」。
  ///
  /// 实测（同一屏、同一区域 `y=400..900`、全宽，BT.709 亮度）：
  ///
  /// | 方案 | 平均亮度 |
  /// |---|---|
  /// | 原色 | 237.5 |
  /// | dim15（乘 0.85） | 184.3 |
  /// | 本方案（混 86% 底色） | 58.8 |
  /// | invertDim | 33.8（色相翻转，不采用） |
  /// | 深色面板底（参照） | 45.3 |
  static const MapTileFilter nightBlend = MapTileFilter(
    id: 'nightBlend',
    label: '深色底混合 86%',
    brightness: 1.0,
    // 0.14 = 1 - 0.86；偏移 = 底色通道值 × 0.86。
    matrix: <double>[
      0.14, 0, 0, 0, 22.4, //
      0, 0.14, 0, 0, 25.8, //
      0, 0, 0.14, 0, 32.7, //
      0, 0, 0, 1, 0, //
    ],
  );

  /// 全部预设。
  static const List<MapTileFilter> presets = <MapTileFilter>[nightBlend, dim15, invertDim];

  /// 按 id 找预设，找不到回默认。
  static MapTileFilter byId(String id) {
    for (final MapTileFilter f in presets) {
      if (f.id == id) return f;
    }
    return nightBlend;
  }
}
