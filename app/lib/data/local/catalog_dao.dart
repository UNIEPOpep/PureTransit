// 从本地库读线路目录（静态包导入后的结果）。
//
// 为什么需要它：`features/map/route_selector.dart` 需要 `RouteDirection`
// （含站序），而静态包把目录拆成了三张表（`routes` + `route_stops` + `stops`，
// `docs/ARCHITECTURE.md` §5.1）。三表拼装是有外键顺序与去重细节的活，不能让
// UI 层各拼一次。
//
// 为什么在 `data/local/`：它只碰 Drift，不碰网络，也不定义业务类型以外的东西。
//
// 两条**不回退**的边界（R2）：
// - `route_stops.stop_id` 在 `stops` 里找不到时**跳过该站**并计入
//   `missingStops`，不编造坐标。静态包校验过摘要，正常不该发生；发生了说明
//   包内部不自洽，静默补一个 (0,0) 会让所有站堆到几内亚湾。
// - 一个方向若一站都拼不出来，就**不产出**这个 `RouteDirection`：产出一个
//   `stops` 为空的会让人以为「这条线没有站」。

import 'package:drift/drift.dart';

import '../../domain/entities/direction.dart';
import '../../domain/entities/metro_link.dart';
import '../../domain/entities/route.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../../core/coord/gcj02.dart';
import 'app_database.dart' as db;
import 'stats_dao.dart' show prefKeyStatsMinSamples;

/// 线路目录的一次快照。
final class CatalogSnapshot {
  CatalogSnapshot({required List<RouteDirection> directions, required this.missingStops})
    : directions = List<RouteDirection>.unmodifiable(directions);

  /// 可供选择的线路方向（上下行分开），按线路名、方向排序。
  final List<RouteDirection> directions;

  /// 有 `route_stops` 记录但 `stops` 表里找不到对应站的条数。
  ///
  /// 非 0 说明包内部不自洽。**不吞**它：启动流程把它写进日志，UI 不展示
  /// （用户看了也没法处理），但排查问题时不至于两眼一抹黑。
  final int missingStops;

  bool get isEmpty => directions.isEmpty;
}

/// 线路目录读取。
final class CatalogDao {
  CatalogDao(this._db);

  final db.AppDatabase _db;

  /// 读全部线路方向。
  ///
  /// 一次读三张表再在内存里拼，而不是发 N 条 join 查询：静态包的目录规模在
  /// 千条线路量级，三条全表查询的内存占用很小，而按线路发 N 次查询会变成
  /// 「打开地图就发几百条 SQL」。
  Future<CatalogSnapshot> loadDirections() async {
    final List<db.Route> routes = await _db.select(_db.routes).get();
    final List<db.Stop> stops = await _db.select(_db.stops).get();
    final List<db.RouteStop> links = await _db.select(_db.routeStops).get();
    // 首末班在方向表上（v6 起）。一次全读、内存里建索引：这张表每方向一行，
    // 383 条线路 × 2 方向 ≈ 700 行，逐方向查会变成 N 次查询。
    final Map<(String, String), db.RouteDirection> directionRows =
        <(String, String), db.RouteDirection>{
          for (final db.RouteDirection row in await _db.select(_db.routeDirections).get())
            (row.routeId, row.direction): row,
        };
    // 票价（v8 起）同口径：每方向一行，一次全读、内存里建索引。
    final Map<(String, String), db.RouteFare> fareRows = <(String, String), db.RouteFare>{
      for (final db.RouteFare row in await _db.select(_db.routeFares).get())
        (row.routeId, row.direction): row,
    };

    final Map<String, db.Route> routeById = <String, db.Route>{
      for (final db.Route route in routes) route.id: route,
    };
    final Map<String, db.Stop> stopById = <String, db.Stop>{
      for (final db.Stop stop in stops) stop.id: stop,
    };

    // (routeId, direction) -> links，保持 1 基站序，缺失的站序不补空位。
    final Map<(String, String), List<db.RouteStop>> grouped =
        <(String, String), List<db.RouteStop>>{};
    var missingStops = 0;
    for (final db.RouteStop link in links) {
      if (!stopById.containsKey(link.stopId)) {
        missingStops++;
        continue;
      }
      grouped.putIfAbsent((link.routeId, link.direction), () => <db.RouteStop>[]).add(link);
    }

    final List<RouteDirection> directions = <RouteDirection>[];
    for (final MapEntry<(String, String), List<db.RouteStop>> entry in grouped.entries) {
      final db.Route? route = routeById[entry.key.$1];
      if (route == null) {
        // 外键已在导入时保证这个分支不该出现；真出现了说明库被外力改过。
        continue;
      }
      final Direction? direction = _directionOf(entry.key.$2);
      if (direction == null) {
        // `route_stops.direction` 只允许 `upper` / `down`（§6.4 校验过）。
        // 其它值不猜成 upper（R2）。
        continue;
      }

      entry.value.sort((db.RouteStop a, db.RouteStop b) => a.sequence.compareTo(b.sequence));
      final List<Stop> ordered = <Stop>[
        for (final db.RouteStop link in entry.value)
          Stop(
            id: link.stopId,
            name: stopById[link.stopId]!.name,
            position: GeoPoint(stopById[link.stopId]!.lat, stopById[link.stopId]!.lng),
            sequence: link.sequence,
          ),
      ];
      if (ordered.isEmpty) {
        continue;
      }

      // 首末班从方向表读，不从线路表读：同一线路上下行可以不同（实测 308
      // 条双方向线路里 175 条不同）。线路级的 `route.firstLast` 只服务
      // 「实时接口直接给的线路」那条路径，静态包路径下它是 NULL。
      final db.RouteDirection? timing = directionRows[(route.id, entry.key.$2)];
      // 票价与首末班同源同表口径：拿不到行 = 这一版包没给，`fareYuan` 为
      // null 让界面说「票价未知」，不回填数字（R2）。
      final db.RouteFare? fare = fareRows[(route.id, entry.key.$2)];
      directions.add(
        RouteDirection(
          route: Route(
            id: route.id,
            name: route.name,
            displayName: route.displayName,
            firstLast: route.firstLast,
            idIsFallback: route.idIsFallback,
          ),
          direction: direction,
          stops: ordered,
          firstTime: timing?.firstTime,
          lastTime: timing?.lastTime,
          segmentCount: timing?.segmentCount ?? 0,
          fareYuan: fare?.fareYuan,
          fareRaw: fare?.fareRaw ?? '',
        ),
      );
    }

    directions.sort((RouteDirection a, RouteDirection b) {
      final int byName = a.route.displayName.compareTo(b.route.displayName);
      if (byName != 0) return byName;
      return a.direction.index.compareTo(b.direction.index);
    });

    return CatalogSnapshot(directions: directions, missingStops: missingStops);
  }

  /// 读一条线路方向的走向折线（编码串，尚未解码）。
  ///
  /// 返回 `null` 的两种情形都是**事实**，不要合并成一个错误（R2）：
  /// - 这一版包里没有这条线（旧包、或该方向单行缺折线）；
  /// - 库被重置过、还没重新导入。
  ///
  /// 不解码：解码在地图侧（`features/shared/map/route_polyline_decoder.dart`），
  /// 因为解码结果只有画线时才有用，而画线只在打开线路地图时发生。
  Future<String?> loadPolyline({required String routeId, required String direction}) async {
    final db.RoutePolyline? row = await (_db.select(
      _db.routePolylines,
    )..where((t) => t.routeId.equals(routeId) & t.direction.equals(direction))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    // 空串是「行存在但线是空的」，与「没有这一行」不同；但两者对调用方
    // 的意义相同（画不出线）。这里如实返回空串，由读取侧决定怎么表达。
    return row.encoded;
  }

  /// 读一条线路方向所有站的地铁接驳，按 1 基站序分组。
  ///
  /// 返回空 Map = 「这一版包没有这条方向的接驳数据」或「这条方向确实不接地铁」。
  /// 两者对 UI 的意义相同（不画换乘标志），但**都是事实**，不要编一个空标志
  /// （R2）。数据来自 `metro_links.json`（CMD=103 的 `StationRelatedRouteName`）。
  ///
  /// 一个站可能接两条地铁（「喷水池」接 1、2 号线），所以值是列表。
  Future<Map<int, List<MetroLink>>> loadMetroLinks({
    required String routeId,
    required String direction,
  }) async {
    final List<db.MetroLink> rows = await (_db.select(
      _db.metroLinks,
    )..where((t) => t.routeId.equals(routeId) & t.direction.equals(direction))).get();
    // 按站序在内存里排：接驳行很少（一条线最多几十条），不值得为它拼一个
    // 依赖生成类型名的 orderBy。组内同样是稳定顺序。
    rows.sort((db.MetroLink a, db.MetroLink b) => a.stationSequence.compareTo(b.stationSequence));
    final Map<int, List<MetroLink>> grouped = <int, List<MetroLink>>{};
    for (final db.MetroLink row in rows) {
      grouped
          .putIfAbsent(row.stationSequence, () => <MetroLink>[])
          .add(
            MetroLink(
              stationSequence: row.stationSequence,
              metroLine: row.metroLine,
              metroColor: row.metroColor,
            ),
          );
    }
    return grouped;
  }

  /// 一次读出全部地铁接驳，按 `(线路 id, direction)` → `{站序 → 接驳列表}`
  /// 组织。
  ///
  /// 为什么批量读而不是逐个方向查：接线时要给线路详情页供数，逐个方向读会
  /// 让页面构造变成异步瀑布；接驳表本身只有几千行，一次读进内存最省事，也
  /// 与 `CatalogSnapshot.directions` 一次性加载的口径一致。
  Future<Map<(String, String), Map<int, List<MetroLink>>>> loadAllMetroLinks() async {
    final List<db.MetroLink> rows = await _db.select(_db.metroLinks).get();
    rows.sort((db.MetroLink a, db.MetroLink b) {
      final int byRoute = a.routeId.compareTo(b.routeId);
      if (byRoute != 0) return byRoute;
      final int byDir = a.direction.compareTo(b.direction);
      if (byDir != 0) return byDir;
      return a.stationSequence.compareTo(b.stationSequence);
    });
    final Map<(String, String), Map<int, List<MetroLink>>> result =
        <(String, String), Map<int, List<MetroLink>>>{};
    for (final db.MetroLink row in rows) {
      final Map<int, List<MetroLink>> bySeq = result.putIfAbsent((
        row.routeId,
        row.direction,
      ), () => <int, List<MetroLink>>{});
      bySeq
          .putIfAbsent(row.stationSequence, () => <MetroLink>[])
          .add(
            MetroLink(
              stationSequence: row.stationSequence,
              metroLine: row.metroLine,
              metroColor: row.metroColor,
            ),
          );
    }
    return result;
  }

  /// 当前生效的静态包版本；没有导入过任何包时返回 `null`。
  /// 清掉所有静态包数据，保留用户数据（`docs/UI-DESIGN.md` §4.7 的
  /// 「重置离线数据」）。
  ///
  /// 删的：目录四表、三张统计表、`pack_meta`（含历史版本行）。
  /// **不**删的：`favorites` / `compare_entries` / `app_prefs` / `eta_history`
  /// / `vehicle_cache`。设计里写明「重置不删除用户收藏和偏好」—— 用户点这个
  /// 按钮是为了修数据包，不是为了清空自己攒了半年的收藏。
  ///
  /// 单事务：删一半会留下「有线路没站点」的中间态，那种库比没有包更难诊断。
  Future<void> resetPackData() {
    return _db.transaction(() async {
      await _db.delete(_db.routePolylines).go();
      await _db.delete(_db.metroLinks).go();
      await _db.delete(_db.routeStops).go();
      await _db.delete(_db.routeDirections).go();
      await _db.delete(_db.stops).go();
      await _db.delete(_db.routes).go();
      await _db.delete(_db.punctualityBuckets).go();
      await _db.delete(_db.attendanceDays).go();
      await _db.delete(_db.attendanceSummaries).go();
      await _db.delete(_db.packMeta).go();
      // 包给出的 `min_samples` 跟着包走：包被清掉了，这个结论就没有来源，
      // 留着它会让统计页拿上一版的阈值当本版的事实（R2）。
      await (_db.delete(_db.appPrefs)..where((t) => t.key.equals(prefKeyStatsMinSamples))).go();
    });
  }

  Future<String?> activePackVersion() async {
    // 不写 `where((db.PackMeta t) => ...)` 的类型注解：`PackMeta` 是
    // `tables.dart` 里的表类，`app_database.dart` 只是 import 它而没有 export，
    // 所以 `db.` 前缀下拿不到这个名字。闭包参数由 drift 的类型推导得出。
    final db.PackMetaData? row = await (_db.select(
      _db.packMeta,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    return row?.version;
  }
}

/// 包里的方向字符串 -> 领域枚举。无法识别返回 `null`，**不猜成 upper**。
Direction? _directionOf(String raw) => switch (raw) {
  'upper' => Direction.upper,
  'down' => Direction.down,
  _ => null,
};
