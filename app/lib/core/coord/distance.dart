/// 球面距离计算。见 `docs/ARCHITECTURE.md` §2.1：`core/coord/` 的职责写明包含
/// 「GCJ-02 ↔ WGS-84 转换、距离计算」。
///
/// `core/` 不得 import `flutter/*` 或任何上层（AGENTS.md R3），所以这里只用
/// `dart:math`。
library;

import 'dart:math' as math;

import 'gcj02.dart';

/// 地球平均半径（米），IUGG 的 `R1 = (2a + b) / 3`。
///
/// 共站判定只比较 50 米量级的容差，在这个尺度上椭球与球体的差异远小于定位
/// 本身误差，因此不必上 Vincenty。
const double earthMeanRadiusMeters = 6371008.8;

/// 两个经纬度点之间的大圆距离（米），haversine 公式。
///
/// 两端必须是**同一坐标系**。本函数不做坐标转换：距离与坐标系选择无关，
/// 转换只会引入误差（AGENTS.md R9；上游坐标即 GCJ-02 已实测，见
/// `docs/DATA-CONTRACT.md` §6.1 与 `docs/MAP.md` §2.3）。
double distanceMeters(GeoPoint a, GeoPoint b) {
  final lat1 = _toRadians(a.latitude);
  final lat2 = _toRadians(b.latitude);
  final dLat = lat2 - lat1;
  final dLng = _toRadians(b.longitude - a.longitude);

  final sinHalfLat = math.sin(dLat / 2);
  final sinHalfLng = math.sin(dLng / 2);
  final h = sinHalfLat * sinHalfLat + math.cos(lat1) * math.cos(lat2) * sinHalfLng * sinHalfLng;

  // 浮点误差可能让 h 略大于 1，而 asin 的入参必须落在 [0, 1]，否则出 NaN。
  final clamped = h > 1.0 ? 1.0 : h;
  return 2 * earthMeanRadiusMeters * math.asin(math.sqrt(clamped));
}

double _toRadians(double degrees) => degrees * math.pi / 180.0;
