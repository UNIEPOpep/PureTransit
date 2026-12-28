// 站点小圆点的数据部分。见 `docs/MAP.md` §4.1（图层栈的 L2「普通站点小圆点」）
// 与 `docs/ai/TASKS.md` T2.2。
//
// 纯 Dart：不 import `flutter/*`，也不碰 `dart:ui`。理由同 `route_palette.dart` ——
// 「多条选中线路的站点该怎么合并成一堆点」是能算的东西，放这里才能在沙箱里
// 用纯 Dart 写真测试；`stop_dot_layer.dart` 只负责把这些点交给 `CircleLayer`。
library;

import '../../../../domain/entities/route_direction.dart';
import '../../../../domain/entities/stop.dart';

/// 站点小圆点半径（像素）。`docs/MAP.md` §4.1 称 L2 为「普通站点小圆点」，
/// 它是最底的信息层：比它大的任何东西（线路 4 dp、脉冲环、车辆角标）
/// 都会把它盖住，这正是分层想要的效果。
const double stopDotRadiusPx = 4.0;

/// 站点小圆点描边宽度（像素）。白描边用来把点从底图上「抠」出来。
const double stopDotBorderWidthPx = 1.0;

/// 站点小圆点不透明度。与线路同档，保证同一层信息视觉权重一致。
const double stopDotOpacity = 0.85;

/// 焦点站圆点半径（像素）。比普通点大一倍多 —— 收藏会带上它，必须看得见。
const double focusedStopRadiusPx = 9.0;

/// 焦点站描边宽度（像素）。
const double focusedStopBorderWidthPx = 2.0;

/// 焦点站外环与圆点之间的间隙（像素）。
const double focusedStopHaloGapPx = 4.0;

/// 焦点站外环线宽（像素）。
const double focusedStopHaloWidthPx = 2.5;

/// 一个「要画的站点」，附带它属于哪条选中线路。
///
/// 带上 [routeKey] 是为了让图层能按线路取色（`RouteColorAssignment.colorOf`），
/// 同时保留原始 [stop] 以便 Tooltip 显示上游站名 —— `Stop.name` 不规范化，
/// 「头桥②」原样显示，否则用户会以为坐错了站。
final class RouteStopPoint {
  const RouteStopPoint({required this.routeKey, required this.stop});

  /// 形如 `3路/upper`（`RouteDirection.key`）。
  final String routeKey;

  final Stop stop;

  @override
  bool operator ==(Object other) =>
      other is RouteStopPoint && other.routeKey == routeKey && other.stop == stop;

  @override
  int get hashCode => Object.hash(routeKey, stop);

  @override
  String toString() => 'RouteStopPoint($routeKey, ${stop.name})';
}

/// 把多条选中线路的站点合并成一串**不重复**的点。
///
/// 去重的必要性有两层：
/// 1. 帧 —— 5 条线各 30 站、共站被画 2–5 次是纯粹的浪费（`docs/MAP.md` §4.5
///    要求 5 线 + 50 车 ≥ 55 FPS）；
/// 2. 正确 —— 同心圆叠在一起时，用户看到的是 z-order 最上面那个颜色，而
///    z-order 由列表顺序决定。不去重就等于「共站属于哪条线」由列表顺序
///    隐式决定，无法解释也无法测试。去重后规则变成「按 `routes` 的先后取
///    第一条包含它的线路」，可以写进测试。
///
/// 身份用 `stop.id`，**但 `id` 可能是空串**（`Stop.id` 的契约如此）；空串
/// 当不了身份 —— 若全部空 id 的站都被当成同一个站，整条线路只会剩一个点。
/// 所以空 id 退回按坐标认身份。
///
/// 退化到坐标的两个站若本是一站但 id 一空一满，会被画两次。这里**宁可重复
/// 也不合并**：合并错了会把两个不同站点说成同一个，属于凭空造事实（R2），
/// 而重复画一个点只是多一帧开销。
List<RouteStopPoint> stopPointsFor(List<RouteDirection> routes) {
  final seen = <String>{};
  final points = <RouteStopPoint>[];
  for (final route in routes) {
    for (final stop in route.stops) {
      if (!seen.add(_stopIdentity(stop))) {
        continue;
      }
      points.add(RouteStopPoint(routeKey: route.key, stop: stop));
    }
  }
  return points;
}

/// 站点身份。非空 `id` 直接用；空 `id` 退回坐标。
///
/// 坐标取 6 位小数（约 0.1 米）再比较：上游坐标是定点文本，同一站点从不同
/// 线路取回来的字节应当一致；截断到 6 位是为了避免浮点表示差异把同一个站
/// 拆成两个。
String _stopIdentity(Stop stop) {
  if (stop.id.isNotEmpty) {
    return 'id:${stop.id}';
  }
  final lat = stop.position.latitude.toStringAsFixed(6);
  final lng = stop.position.longitude.toStringAsFixed(6);
  return 'pos:$lat,$lng';
}
