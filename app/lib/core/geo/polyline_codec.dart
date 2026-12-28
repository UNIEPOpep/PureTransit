/// Google polyline 编码/解码。见 `pipeline/mygolbs_pipeline/polyline.py`（编码侧）。
///
/// 为什么要有这个文件：上游 `CMD=103` 的 `nihelist` 是线路真实走向折线，
/// 直接用它画线才会贴着道路（`docs/DATA-CONTRACT.md` §4.4）。而 383 条线路
/// × 2 方向约 30 万个点，按 JSON 存要 40 MB，装不进 APK；编码后约 1 MB。
/// 编码在管道侧做（`pipeline/mygolbs_pipeline/polyline.py`），解码在这里做。
///
/// **放在 `core/`**：这是纯字节格式转换，不依赖任何上层，也不认识「线路」
/// 这个概念。放进 `domain/` 会让人以为折线是领域概念；放进 `features/`
/// 会让「导入侧也想校验」时陷入跨层引用。
///
/// 精度 `PRECISION = 5`（约 1.1 米），与管道侧一致。改这里必须同时改
/// `pipeline/mygolbs_pipeline/polyline.py`，否则包里的线会在客户端解开成
/// 一团错位的点——**不会有任何异常**，只会画出错的线。
library;

import '../coord/gcj02.dart';

/// 编码精度（小数位）。两侧必须一致。
const int polylinePrecision = 5;

double _factor([int precision = polylinePrecision]) {
  // 用整数乘 10 的幂而不是 `math.pow` 返回 num 再转 double：
  // `math.pow(10, 5)` 是 num，参与浮点运算要先转，小数位可能差 1 ulp，
  // 解码后就会稳定偏 1e-11 度（看不出，但往返测试会失败）。
  var scale = 1.0;
  for (var i = 0; i < precision; i++) {
    scale *= 10;
  }
  return scale;
}

/// 解码编码串为 GCJ-02 点列。
///
/// **不做坐标转换**：上游 `nihelist` 已经是 GCJ-02（`docs/REVERSE-ENGINEERING.md`
/// §188 用 OSM 对照验证过），偏移只在地图边界（`mapLatLng`）发生，见 R9。
///
/// 畸形输入返回空列表而不是抛异常：这条路径的调用方是「画一条折线」，
/// 折线画不出来时应当如实显示「暂无走向数据」（R2），而不是让整页崩掉。
/// 但**空列表是「解不出」**，调用方不得把它当成「线路是直的」。
List<GeoPoint> decodePolyline(String encoded) {
  if (encoded.isEmpty) {
    return const <GeoPoint>[];
  }
  final double scale = _factor();
  final List<GeoPoint> points = <GeoPoint>[];
  var index = 0;
  var lat = 0;
  var lng = 0;

  while (index < encoded.length) {
    final (int, int)? dLat = _decodeValue(encoded, index);
    if (dLat == null) return const <GeoPoint>[];
    lat += dLat.$1;
    index = dLat.$2;

    final (int, int)? dLng = _decodeValue(encoded, index);
    if (dLng == null) return const <GeoPoint>[];
    lng += dLng.$1;
    index = dLng.$2;

    final double latitude = lat / scale;
    final double longitude = lng / scale;
    // `GeoPoint` 的断言会拦越界值。这里的输入来自外部字节，越界说明包坏了，
    // 不能让 assert 在最外层炸掉整页地图。
    if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
      return const <GeoPoint>[];
    }
    points.add(GeoPoint(latitude, longitude));
  }
  return points;
}

/// 读一个变长整数。返回 `(值, 新下标)`；遇到非法字符返回 `null`。
///
/// 返回 `record` 而不是用出参，是因为 `null` 要能表达「这段字节坏了」而
/// `0` 是合法的增量（两个点重合）。
(int, int)? _decodeValue(String encoded, int start) {
  var result = 0;
  var shift = 0;
  var index = start;
  while (true) {
    if (index >= encoded.length) return null;
    final int b = encoded.codeUnitAt(index) - 63;
    if (b < 0 || b > 63) return null;
    index++;
    // `0x1f` 是 5 位掩码：低 5 位是本次的负载，第 6 位是「还有后续」。
    result |= (b & 0x1f) << shift;
    shift += 5;
    if (b < 0x20) break;
    // 防御：单个数超过 32 位一定是包坏了，继续读会溢出成负数。
    if (shift > 32) return null;
  }
  // 最后一个字节的最低位是符号位。
  final int value = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
  return (value, index);
}

/// 编码 GCJ-02 点列为字符串。生产链路不用它（编码在管道侧），
/// 保留是为了让往返测试能验证解码器，也为了让 `pipeline` 的偏移
/// 能在 Dart 侧独立复算（见 `docs/ai/HANDOFF.md` 的复算约定）。
String encodePolyline(List<GeoPoint> points) {
  final double scale = _factor();
  final StringBuffer buffer = StringBuffer();
  var prevLat = 0;
  var prevLng = 0;
  for (final GeoPoint point in points) {
    final int lat = (point.latitude * scale).round();
    final int lng = (point.longitude * scale).round();
    _encodeValue(lat - prevLat, buffer);
    _encodeValue(lng - prevLng, buffer);
    prevLat = lat;
    prevLng = lng;
  }
  return buffer.toString();
}

void _encodeValue(int value, StringBuffer buffer) {
  // 负数的补码处理：左移一位后取反，与 Google 的算法一致。
  var v = value < 0 ? ~(value << 1) : (value << 1);
  while (v >= 0x20) {
    // `0x20` 是「还有后续」标志位，低 5 位是负载。
    buffer.writeCharCode((0x20 | (v & 0x1f)) + 63);
    v >>= 5;
  }
  buffer.writeCharCode(v + 63);
}
