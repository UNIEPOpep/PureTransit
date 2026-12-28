// 地图「焦点站」的命中判定与状态。见 `docs/MAP.md` §4.7。
//
// 为什么要有焦点站：收藏一条线路方向时，用户等的是**某一站**的车。上游
// `CMD=104` 的 ETA 必须按 `stationIndex`（0 基站序）取，站名不能作主键
// （`docs/ETA.md` §5.2：环线的「火车站」出现在序号 1 与 20）。所以收藏
// 那一刻必须知道用户在看哪一站 —— 这就是焦点站。
//
// 本文件只做纯计算，不 import `flutter/*`：命中半径的推导、最近站的挑选
// 都能用纯 Dart 测，不必起 widget 测试。
library;

import 'dart:math' as math;

import '../../domain/entities/stop.dart';

/// 一个触点代表多少米，随缩放级别变化。
///
/// Web 墨卡托的世界宽度是 `2^zoom * 256` 像素，赤道周长约 40075016.686 米，
/// 于是每像素米数 = `40075016.686 * cos(lat) / (2^zoom * 256)`。
///
/// 为什么要按纬度修正：贵阳在 26.6°N，`cos(26.6°) ≈ 0.894`；不修正会让
/// 命中半径偏大 12%，在高纬城市偏差更明显。
double metersPerPixel(double zoom, double latitudeDegrees) {
  final double latRad = latitudeDegrees * math.pi / 180.0;
  return 40075016.686 * math.cos(latRad) / (math.pow(2.0, zoom) * 256.0);
}

/// 命中半径的下限（米）。手指出汗、贴膜、屏幕抖动都会让触点和目标差十几米，
/// 所以再近也要给这么宽 —— 但下限只在放大到很高级别时才起作用。
const double minHitRadiusMeters = 12.0;

/// 命中半径的**上限**（米）。这是本文件最重要的一条约束。
///
/// 为什么必须封顶：zoom 13 时 1 像素约 17 米（`2^13 * 256` 像素铺满赤道
/// 40075016 米，再乘 cos(26.6°)），22 像素就等于 **375 米** —— 公交站间距
/// 常见 300–600 米，这个半径会把隔壁那站抢过来。真机上的表现是「我点的明明
/// 是这站，收藏的却是上一站」，而且高亮跳到了别处，用户只会以为程序乱点。
///
/// 150 米是什么量级：约等于 zoom 13 下 8.8 像素（站点圆点直径只有 8 像素），
/// 也就是「手指压在圆点附近」能命中的范围；再远就不是在点这个站了。
const double maxHitRadiusMeters = 150.0;

/// 点击命中半径（米）。默认 22 像素的触摸容差，再按缩放换算成米后
/// 夹在 [minHitRadiusMeters] 与 [maxHitRadiusMeters] 之间。
///
/// 站点圆点本身只有 `stopDotRadiusPx = 4` 像素：用手指去精确点一个 4 像素的
/// 点几乎不可能，所以命中半径必须比视觉半径大得多，且随缩放换算成米。
///
/// 为什么不直接用固定米数：11 级时同一站间距只占几个像素，固定 40 米会
/// 几乎点不中；18 级时 40 米又是半个屏幕。像素口径 + 上下限两头都照顾到。
double hitRadiusMeters({
  required double zoom,
  required double latitudeDegrees,
  double touchPixels = 22.0,
}) {
  final double raw = touchPixels * metersPerPixel(zoom, latitudeDegrees);
  return raw.clamp(minHitRadiusMeters, maxHitRadiusMeters);
}

/// 两点的近似地表距离（米）。用等距圆柱近似 + 纬度收缩。
///
/// 不用 haversine：命中判定只关心「半径几米内」，几十米量级的近似完全够用，
/// 而等距圆柱公式没有三角函数嵌套、也更容易在测试里手算核对。
///
/// 贵阳纬度下 1° 纬度 ≈ 110574 米、1° 经度 ≈ 110574 * cos(lat) 米。
double approximateMeters({
  required double lat1,
  required double lng1,
  required double lat2,
  required double lng2,
}) {
  const double metersPerDegreeLat = 110574.0;
  final double midLatRad = ((lat1 + lat2) / 2.0) * math.pi / 180.0;
  final double dx = (lng2 - lng1) * metersPerDegreeLat * math.cos(midLatRad);
  final double dy = (lat2 - lat1) * metersPerDegreeLat;
  return math.sqrt(dx * dx + dy * dy);
}

/// 在 [stops] 里找离触点最近、且落在 [radiusMeters] 内的站。
///
/// 返回 `null` 表示没点中任何站 —— 调用方应当**清除焦点**而不是保持旧的：
/// 用户点空白处就是在说「不选哪一站」，留着旧高亮会让他以为收藏还会带上它。
///
/// 站点密集时可能有两个站都落在半径内；取最近的那个，距离相同时按 `id`
/// 字典序决定（保证同一处第二次点击命中同一个站，不随 List 顺序漂移）。
Stop? nearestStopWithin(
  List<Stop> stops, {
  required double latitude,
  required double longitude,
  required double radiusMeters,
}) {
  Stop? best;
  double bestMeters = double.infinity;
  for (final Stop stop in stops) {
    final double meters = approximateMeters(
      lat1: latitude,
      lng1: longitude,
      lat2: stop.position.latitude,
      lng2: stop.position.longitude,
    );
    if (meters > radiusMeters) {
      continue;
    }
    if (meters < bestMeters ||
        (meters == bestMeters && best != null && stop.id.compareTo(best.id) < 0)) {
      best = stop;
      bestMeters = meters;
    }
  }
  return best;
}
