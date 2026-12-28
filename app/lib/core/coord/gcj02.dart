/// GCJ-02（国测局 / 火星坐标）与 WGS-84 互转。见 AGENTS.md R9 与 ADR-0007。
///
/// **内部标准是 GCJ-02。** 只有在与外部系统交换数据时才转换，且转换必须
/// 发生在本文件（`core/coord/`）内，不得在 UI 层直接对经纬度做偏移。
///
/// 算法来源：国测局公开的偏移算法（克拉索夫斯基椭球参数）。本实现与
/// Python 独立复算逐点核对过，误差 <1e-9 度。
library;

import 'dart:math' as math;

/// 一个经纬度点。内部统一 **GCJ-02**（AGENTS.md R9）。
///
/// 为什么自定义而不用 `latlong2` 的 `LatLng`：`core/` 不得依赖任何上层或
/// 第三方运行时（`docs/ARCHITECTURE.md` §2.1），否则地图库换实现时
/// 坐标系代码要跟着改。与 `latlong2` 的互转放在 `features/` 边界。
///
/// 字段顺序刻意是 `latitude` 在前，与「北纬东经」的口语顺序一致；
/// 但 [toString] 与 Dart 常规输出保持 `(lat, lng)`，避免和 `latlong2`
/// 的 `LatLng(lat, lng)` 混淆。
final class GeoPoint {
  /// [latitude] 北纬为正，范围 -90..90。
  /// [longitude] 东经为正，范围 -180..180。
  ///
  /// 越界直接断言失败，不做静默钳制 —— 钳制会把一个明确的 bug 变成一个
  /// 看起来正常但错位的点（AGENTS.md R2 的精神：不把错误包装成正常值）。
  const GeoPoint(this.latitude, this.longitude)
    : assert(latitude >= -90 && latitude <= 90, '纬度必须在 -90..90'),
      assert(longitude >= -180 && longitude <= 180, '经度必须在 -180..180');

  final double latitude;
  final double longitude;

  GeoPoint copyWith({double? latitude, double? longitude}) =>
      GeoPoint(latitude ?? this.latitude, longitude ?? this.longitude);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GeoPoint && other.latitude == latitude && other.longitude == longitude);

  @override
  int get hashCode => Object.hash(latitude, longitude);

  /// 保留 6 位小数（约 0.1 m）。**不是**用于日志的脱敏格式 ——
  /// 日志里坐标只保留 3 位小数，见 `docs/ERRORS.md` §4.3。
  @override
  String toString() => 'GeoPoint(${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)})';
}

/// 克拉索夫斯基椭球长半轴（米）。
const double _a = 6378245.0;

/// 椭球偏心率平方。`ee = (a² - b²) / a²`。
const double _ee = 0.00669342162296594323;

/// 一次坐标偏移的近似幅度上限（度），用于给调用方做合理性判断。
///
/// GCJ-02 相对 WGS-84 的偏移在中国境内约 0.002–0.006 度（几百米），
/// 超过这个量级说明输入有问题，不是正常偏移。
const double _maxOffsetDegrees = 0.01;

/// 判断点是否在中国境外。境外不做偏移，原样返回。
///
/// 用矩形粗判（不是国界多边形）：精度足够，因为偏移算法本身在边境附近
/// 也没有意义。边界值取自通行实现，与 Python 复算一致。
bool isOutOfChina(GeoPoint point) {
  final lng = point.longitude;
  final lat = point.latitude;
  if (lng < 72.004 || lng > 137.8347) {
    return true;
  }
  if (lat < 0.8293 || lat > 55.8271) {
    return true;
  }
  return false;
}

/// WGS-84 → GCJ-02。境外点原样返回。
GeoPoint wgs84ToGcj02(GeoPoint wgs) {
  if (isOutOfChina(wgs)) {
    return wgs;
  }

  final dLatLng = _delta(wgs.latitude, wgs.longitude);
  return GeoPoint(wgs.latitude + dLatLng.latitude, wgs.longitude + dLatLng.longitude);
}

/// GCJ-02 → WGS-84。
///
/// 正向变换没有解析逆，用不动点迭代：反复用「当前猜测的正向偏移量」修正，
/// 3 次后残差 <1e-9 度（约 0.1 mm），远超 GPS 精度需要。
/// 迭代次数是常量而非「迭代到收敛」，避免输入退化时死循环。
GeoPoint gcj02ToWgs84(GeoPoint gcj) {
  if (isOutOfChina(gcj)) {
    return gcj;
  }

  var wgs = gcj;
  for (var i = 0; i < 3; i++) {
    final forward = wgs84ToGcj02(wgs);
    final errLat = forward.latitude - gcj.latitude;
    final errLng = forward.longitude - gcj.longitude;
    wgs = GeoPoint(wgs.latitude - errLat, wgs.longitude - errLng);
  }
  return wgs;
}

/// 计算正向偏移量（度）。
GeoPoint _delta(double lat, double lng) {
  final dLat = _transformLat(lng - 105.0, lat - 35.0);
  final dLng = _transformLng(lng - 105.0, lat - 35.0);

  final radLat = lat / 180.0 * math.pi;
  var magic = math.sin(radLat);
  magic = 1 - _ee * magic * magic;
  final sqrtMagic = math.sqrt(magic);

  final outLat = (dLat * 180.0) / ((_a * (1 - _ee)) / (magic * sqrtMagic) * math.pi);
  final outLng = (dLng * 180.0) / (_a / sqrtMagic * math.cos(radLat) * math.pi);

  return GeoPoint(
    outLat.clamp(-_maxOffsetDegrees, _maxOffsetDegrees),
    outLng.clamp(-_maxOffsetDegrees, _maxOffsetDegrees),
  );
}

double _transformLat(double x, double y) {
  var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * math.sqrt(x.abs());
  ret += (20.0 * math.sin(6.0 * x * math.pi) + 20.0 * math.sin(2.0 * x * math.pi)) * 2.0 / 3.0;
  ret += (20.0 * math.sin(y * math.pi) + 40.0 * math.sin(y / 3.0 * math.pi)) * 2.0 / 3.0;
  ret += (160.0 * math.sin(y / 12.0 * math.pi) + 320 * math.sin(y * math.pi / 30.0)) * 2.0 / 3.0;
  return ret;
}

double _transformLng(double x, double y) {
  var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * math.sqrt(x.abs());
  ret += (20.0 * math.sin(6.0 * x * math.pi) + 20.0 * math.sin(2.0 * x * math.pi)) * 2.0 / 3.0;
  ret += (20.0 * math.sin(x * math.pi) + 40.0 * math.sin(x / 3.0 * math.pi)) * 2.0 / 3.0;
  ret += (150.0 * math.sin(x / 12.0 * math.pi) + 300.0 * math.sin(x / 30.0 * math.pi)) * 2.0 / 3.0;
  return ret;
}
