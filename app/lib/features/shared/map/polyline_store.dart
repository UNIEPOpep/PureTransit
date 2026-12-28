/// 线路走向折线的按需解码与缓存。
///
/// 数据来源：静态包 `polylines.json` → `route_polylines` 表（`CatalogDao.loadPolyline`）。
/// 一条方向一个编码串，383 × 2 共约 30 万点。
///
/// **为什么按需解码而不是启动时全解**：全解 30 万点大约要 10 MB 堆和几百毫秒，
/// 而用户一次最多看 5 条线（对比上限 `maxCompareRoutes`）。解码结果在这里
/// 按 `RouteDirection.key` 缓存，同一条线第二次进地图不再解。
///
/// **为什么缓存的是解码结果而不是编码串**：编码串在 DAO 背后（sqlite 页缓存
/// 会命中），重复读不贵；重复解码才贵。缓存解码结果 = 一次解、多次画。
library;

import '../../../core/coord/gcj02.dart';
import '../../../core/geo/polyline_codec.dart';
import '../../../domain/entities/route_direction.dart';

/// 读编码串的端口。参数是 `(routeId, direction.name)`。
///
/// 用函数类型而不是接口：这个对象只有一个方法，且调用方（组合根）
/// 本来就拿着 `CatalogDao`；为它定义一个 repository 接口会让
/// `domain/` 多一个只有一个实现的抽象。
typedef PolylineLoader = Future<String?> Function(String routeId, String direction);

/// 线路走向折线缓存。
final class PolylineStore {
  PolylineStore({required PolylineLoader load}) : _load = load;

  final PolylineLoader _load;

  /// `RouteDirection.key`（`'229路/upper'`）→ 已解码点列。
  ///
  /// 解出空列表也存：否则每次滚动地图都会重读一次库、重解一次空串。
  final Map<String, List<GeoPoint>> _cache = <String, List<GeoPoint>>{};

  /// 取这些方向的折线。
  ///
  /// 返回值里**只包含真的有折线的方向**。调用方拿到缺键时的正确做法是
  /// 退回按站点连折线（那是真实的站点坐标，只是不贴道路），而不是当成
  /// 「线路是直的」（后者在语义上是把未知包装成已知，见 R2 与
  /// `route_line_layer.dart` 的 `polylines` 文档）。
  Future<Map<String, List<GeoPoint>>> shapesFor(Iterable<RouteDirection> directions) async {
    final List<RouteDirection> missing = <RouteDirection>[
      for (final RouteDirection direction in directions)
        if (!_cache.containsKey(direction.key)) direction,
    ];
    for (final RouteDirection direction in missing) {
      final String? encoded = await _load(direction.route.id, direction.direction.name);
      // 解不出（空串、坏字节、越界）一律记成空列表：结果是「这条线没有走向
      // 数据」，地图会退回连站。**不抛异常**——一张坏表不该让整页地图崩掉。
      _cache[direction.key] = encoded == null || encoded.isEmpty
          ? const <GeoPoint>[]
          : decodePolyline(encoded);
    }
    return <String, List<GeoPoint>>{
      for (final RouteDirection direction in directions)
        if (_cache[direction.key] case final List<GeoPoint> points when points.length >= 2)
          direction.key: points,
    };
  }

  /// 已经解过的方向数（测试用）。
  int get cachedCount => _cache.length;
}
