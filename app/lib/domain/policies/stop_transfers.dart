// 「这一站还能换乘几条别的线路」的纯逻辑。`docs/UI-DESIGN.md` §4.3「线路概况」。
//
// 为什么不是新写一套判定：换乘与共站问的是同一件事的两个方向 —— 共站问
// 「哪几条**选中**线路共用这一站」，换乘问「这一站**全城**还有哪些线路停靠」。
// 判定必须一模一样（规范化站名相同 **且** 距离 ≤ 50 m，`docs/MAP.md` §4.4），
// 否则同一个站在地图上标成共站、在概况里说「换乘 0 条」，两个页面互相打脸。
// 所以这里直接复用 `shared_routes.dart` 的 [normalizeStopName] 与
// [sharedStopToleranceMeters]，不复制一份常量。
//
// **同一条线路的上下行不算换乘**：它们是同一条线的两个方向，乘客在同一个
// 站台上等不到「换一条线路」。计数按线路名（`Route.name`，带「路」）去重。
//
// 纯 Dart：不 import `flutter/*`，可在纯 Dart VM 里覆盖（AGENTS.md R3）。

import '../../core/coord/distance.dart';
import '../../core/coord/gcj02.dart';
import '../entities/direction.dart';
import '../entities/route_direction.dart';
import '../entities/stop.dart';
import 'shared_routes.dart';

/// 「同站其它线路」块里的一条线路（详情页 `§4.2`，用户 2026-12-13 第 5 条）。
///
/// [stationIndex] 是这条线路该方向上这一站的 0 基站序 —— 站表里没有这一站时
/// 为 `-1`，调用方**不得**拿它去请求 ETA（上游会答非所问），也不得编一个
/// 附近的序号顶替（R2），如实跳过即可。
final class SameStationRoute {
  const SameStationRoute({required this.direction, required this.stationIndex});

  /// 这条线路（含方向）。
  final RouteDirection direction;

  /// 该方向站表里这一站的 0 基站序；`-1` = 方向里有这条线但站表对不上。
  final int stationIndex;
}

/// 附近列表里一个站台被哪几条线的哪个方向停靠（用户 2026-12-13 第 10 条）。
///
/// 「本向 / 对向」只有在**指定了一条线路**时才有意义 —— 上游 106 只给站名
/// 与坐标，站台自己不带方向。所以这里按线路名分组，每个线路名给出它停在这个
/// 站台上的全部方向；界面拿它画「248路 · 2 个方向」这类切换。
final class PlatformServing {
  const PlatformServing({
    required this.routeName,
    required this.directions,
    required this.terminuses,
    this.stationIndexes = const <int>[],
  });

  /// 线路名（`Route.name`，带「路」）。
  final String routeName;

  /// 与 [directions] 同序的 0 基站序（该方向站表里这一站的序号）。
  ///
  /// `-1` = 这条线经停本站，但站表里对不上这一站 —— 调用方**不得**拿它去
  /// 请求 ETA（上游会答非所问），也不许编一个邻近序号顶替（R2）。
  /// 缺省为空表（构造方没算），此时界面按 `-1` 同样处理。
  final List<int> stationIndexes;

  /// 停在这个站台上的方向，按目录顺序。同一方向出现两次（上游奇偶站台各一条
  /// 记录）时只留一条。
  ///
  /// 这里放的是方向本身而不是整个 `RouteDirection`：界面只需要「往哪开」
  /// 与「点下去进哪条线」，整条方向的站表留在索引里，不必带到这里。
  final List<Direction> directions;

  /// 与 [directions] 同序的终点站名（站表末站，`docs/DATA-CONTRACT.md` §2.6.3）。
  ///
  /// 空列表说明这个方向的站表是空的 —— 界面只能说「方向未知」，不许编。
  final List<String?> terminuses;

  bool get isBidirectional => directions.length > 1;
}

/// 一个站簇里的一条出现：哪个线路名的哪条线路停在这里。
final class _Entry {
  const _Entry({required this.routeName, required this.stop, required this.direction});

  final String routeName;
  final Stop stop;
  final RouteDirection direction;
}

/// 「某站能换乘几条别的线路」的查表。
///
/// 构建一次 O(站点总数)，之后每次查询 O(同名站数)。线路概况页一次要问整条
/// 线路的每一站，逐站重扫全目录会变成「打开概况页扫几十万次」。
final class StopTransferIndex {
  StopTransferIndex._(this._byNormalizedName);

  /// 按规范化站名分组。比较时只用规范化名，展示仍用上游原名。
  final Map<String, List<_Entry>> _byNormalizedName;

  /// 从静态包目录建索引。
  ///
  /// 传入空目录时索引为空 —— 此时任何查询都返回 `null`（「不知道」），
  /// 而不是 0（「确认没有」）。这两件事在 R2 下不能混。
  factory StopTransferIndex.fromDirections(Iterable<RouteDirection> directions) {
    final Map<String, List<_Entry>> byName = <String, List<_Entry>>{};
    for (final RouteDirection direction in directions) {
      for (final Stop stop in direction.stops) {
        final String normalized = normalizeStopName(stop.name);
        if (normalized.isEmpty) continue;
        (byName[normalized] ??= <_Entry>[]).add(
          _Entry(routeName: direction.route.name, stop: stop, direction: direction),
        );
      }
    }
    return StopTransferIndex._(byName);
  }

  /// 该站上除 [routeKey] 所属线路外，还有几条不同的线路停靠。
  ///
  /// - 返回 `null`：这一站的站名规范化后没有信息量（例如整名只是「（新区）」），
  ///   或索引为空 / 查不到这一站 —— 无法比较，不是「0 条」。
  /// - 返回 `0`：确认只有自己（或自己这条线路的另一个方向）停靠。
  ///
  /// [routeKey] 是 `RouteDirection.key`（`线路名/方向`），只用前半段识别
  /// 「自己」，因为同一条线的另一方向同样不该算作换乘。
  int? transfersAt(String routeKey, Stop stop) {
    final String normalized = normalizeStopName(stop.name);
    if (normalized.isEmpty) return null;

    final List<_Entry>? entries = _byNormalizedName[normalized];
    if (entries == null || entries.isEmpty) return null;

    final int slash = routeKey.indexOf('/');
    final String ownRouteName = slash < 0 ? routeKey : routeKey.substring(0, slash);

    final Set<String> others = <String>{};
    for (final _Entry entry in entries) {
      if (entry.routeName == ownRouteName) continue;
      if (distanceMeters(entry.stop.position, stop.position) > sharedStopToleranceMeters) {
        continue;
      }
      others.add(entry.routeName);
    }
    return others.length;
  }

  /// 这一站上有哪些线路经停（按线路名去重，含「自己」）。
  ///
  /// 与 [transfersAt] **同一套判定**（规范化站名相同且距离 ≤ 50 m），只是
  /// 换了个问法：附近标签要画「经停线路徽标（最多 5 个 + N）」
  /// （`docs/UI-DESIGN.md` §4.1），需要具体名字而不是条数。两处判定若漂开，
  /// 同一站会出现「3 条换乘」却只画出 2 个徽标。
  ///
  /// 返回 `null` 表示查不到（空索引 / 站名无信息量）—— **不是**空列表：
  /// 空列表会被画成「0 条线路经停」，把不知道说成了确定（R2）。
  ///
  /// 顺序按目录里的出现顺序，调用方据此截断到 5 个；不做字母排序，
  /// 因为上游目录顺序本身已按线路号排过。
  List<String>? routesAt(Stop stop) {
    final String normalized = normalizeStopName(stop.name);
    if (normalized.isEmpty) return null;

    final List<_Entry>? entries = _byNormalizedName[normalized];
    if (entries == null || entries.isEmpty) return null;

    final List<String> names = <String>[];
    for (final _Entry entry in entries) {
      if (distanceMeters(entry.stop.position, stop.position) > sharedStopToleranceMeters) {
        continue;
      }
      if (names.contains(entry.routeName)) continue;
      names.add(entry.routeName);
    }
    return names;
  }

  /// 候车站上还停着哪些**别的线路**（每线取一个方向、一个站台记录）。
  ///
  /// 详情页「同站其它线路」块的数据源（用户 2026-12-13 第 5 条）。掌上公交
  /// 在等车站下方画 `248路 8站 10分钟` 这样的行 —— 用户在换乘站看到的不只是
  /// 「3 条换乘」这个数字，而是**每条线的车还有多远**。
  ///
  /// 判定与 [transfersAt] 完全一致（规范化站名相同且距离 ≤ 50 m，同一条线
  /// 的两个方向不算）。每条线路只出一条记录，方向取**该线站表里这一站靠得
  /// 更近的那个方向**（同一条线两个方向常共用站簇里不同的站台点，取更近的
  /// 让 ETA 更贴近用户脚下那个站台）；两个方向与这一站同样近时取先出现的
  /// （目录顺序，行为确定可测）。
  ///
  /// 返回 `null` 表示查不到（空索引 / 站名无信息量）—— 不是空列表（R2）。
  /// 返回的记录带该线该方向的 [SameStationRoute.stationIndex]（0 基），
  /// 调用方拿它直接请求 ETA，不必再在自己这边搜站表。
  List<SameStationRoute>? sameStationRoutes(String routeKey, Stop stop) {
    final String normalized = normalizeStopName(stop.name);
    if (normalized.isEmpty) return null;

    final List<_Entry>? entries = _byNormalizedName[normalized];
    if (entries == null || entries.isEmpty) return null;

    final String ownRouteName = _ownRouteNameOf(routeKey);
    final Map<String, _Entry> bestByRoute = <String, _Entry>{};
    for (final _Entry entry in entries) {
      if (entry.routeName == ownRouteName) continue;
      final double meters = distanceMeters(entry.stop.position, stop.position);
      if (meters > sharedStopToleranceMeters) continue;
      final _Entry? current = bestByRoute[entry.routeName];
      if (current == null ||
          distanceMeters(entry.stop.position, stop.position) <
              distanceMeters(current.stop.position, stop.position)) {
        bestByRoute[entry.routeName] = entry;
      }
    }
    return <SameStationRoute>[
      for (final MapEntry<String, _Entry> pair in bestByRoute.entries)
        SameStationRoute(
          direction: pair.value.direction,
          stationIndex: _indexOfStop(pair.value.direction, pair.value.stop),
        ),
    ];
  }

  String _ownRouteNameOf(String routeKey) {
    final int slash = routeKey.indexOf('/');
    return slash < 0 ? routeKey : routeKey.substring(0, slash);
  }

  /// [stop] 在这个方向站表里的 0 基站序；对不上返回 `-1`。
  ///
  /// 用 id 找而不是 `stops.indexOf(stop)`：`Stop` 的 `==` 含 `sequence`，
  /// 索引里的站与站表里的站是同一个对象，但一旦有人复制出等值不同对象的
  /// `Stop`（缺 `sequence`），`indexOf` 就会静默返回 `-1`。
  /// 方向终点站：站表末站的站名。站表为空时 `null`（不知道）。
  static String? _terminusOf(RouteDirection direction) {
    if (direction.stops.isEmpty) return null;
    return direction.stops.last.name;
  }

  int _indexOfStop(RouteDirection direction, Stop stop) {
    for (int i = 0; i < direction.stops.length; i += 1) {
      if (direction.stops[i].id == stop.id) return i;
    }
    return -1;
  }

  /// 「附近」那一行（站名 + 站簇）对应的**静态包站**：这个站台上叫这个
  /// 名字、离 [position] 最近的那条站表记录。
  ///
  /// 为什么需要：CMD=106 只给站名和坐标，点方向行时要带这一站进详情页
  /// （`seq`），而站序只能从站表里数。用 [routesAt] 同一个判定（规范化站名
  /// 相同且 ≤ 50 m），找不到返回 `null` —— 调用方不带 `seq`，不许编。
  Stop? stopAt(String name, GeoPoint position) {
    final String normalized = normalizeStopName(name);
    if (normalized.isEmpty) return null;
    final List<_Entry>? entries = _byNormalizedName[normalized];
    if (entries == null || entries.isEmpty) return null;

    Stop? best;
    double bestDistance = double.infinity;
    for (final _Entry entry in entries) {
      final double meters = distanceMeters(entry.stop.position, position);
      if (meters > sharedStopToleranceMeters) continue;
      if (meters < bestDistance) {
        bestDistance = meters;
        best = entry.stop;
      }
    }
    return best;
  }

  /// 这个站台上各线路名分别有几个方向停靠（附近卡片的方向切换）。
  ///
  /// **两个半径**（2026-12-15 修正，用户第 3 条）：
  /// - 「哪几条线路停这一站」仍用共站口径 **≤ 50 m**（与 [routesAt] 一致）；
  /// - 「这条线的另一个方向也停这一带」用 **≤ [sameStationRadiusMeters]**
  ///   （500 m，与换向的同一站半径同一个数）。
  ///
  /// 为什么不能都用 50 m：本向与对向站台隔一条马路，实测常见 20–150 m
  /// （明珠大道 5 条线全是 109 m）—— 用 50 m 会把它们的对向方向当成「别的
  /// 站」，双向线路被判成单方向，首页卡片上的方向行时有时无。
  ///
  /// 返回空表表示「这个站台一条线路都没有」；**索引为空或站名
  /// 无信息量时同样返回空表** —— 调用方拿不到线路就不画切换 UI，
  /// 与「查过了确实没有线路」在视觉上是同一个结果（都不画），不需要区分。
  List<PlatformServing> platformServings(Stop stop) {
    final String normalized = normalizeStopName(stop.name);
    if (normalized.isEmpty) return const <PlatformServing>[];
    final List<_Entry>? entries = _byNormalizedName[normalized];
    if (entries == null || entries.isEmpty) return const <PlatformServing>[];

    final Map<String, List<_Entry>> byRoute = <String, List<_Entry>>{};
    // 第一步：50 m 内的站点决定「这个站台有哪些线路」（与 routesAt 同口径）。
    for (final _Entry entry in entries) {
      if (distanceMeters(entry.stop.position, stop.position) > sharedStopToleranceMeters) {
        continue;
      }
      final List<_Entry> picked = byRoute[entry.routeName] ??= <_Entry>[];
      if (picked.any((_Entry e) => e.direction.direction == entry.direction.direction)) {
        continue;
      }
      picked.add(entry);
    }
    // 第二步：对上面这些线路，再找它的对向站台（同名、同线、另一方向），
    // 半径用 sameStationRadiusMeters。只给「已经在本站台上的线路」补方向——
    // 把 500 m 内别的同名站（另一个真的站）的线路拉进来是不对的。
    for (final _Entry entry in entries) {
      final List<_Entry>? picked = byRoute[entry.routeName];
      if (picked == null) continue;
      if (distanceMeters(entry.stop.position, stop.position) > sameStationRadiusMeters) {
        continue;
      }
      if (picked.any((_Entry e) => e.direction.direction == entry.direction.direction)) {
        continue;
      }
      picked.add(entry);
    }
    return <PlatformServing>[
      for (final MapEntry<String, List<_Entry>> pair in byRoute.entries)
        PlatformServing(
          routeName: pair.key,
          directions: <Direction>[for (final _Entry e in pair.value) e.direction.direction],
          terminuses: <String?>[for (final _Entry e in pair.value) _terminusOf(e.direction)],
          // 站序与被合并的那条出现同源：`_Entry` 就是「这条线路这个方向停在
          // 这个站点上」，所以问它所在方向的站表。`_indexOfStop` 按 id 找，
          // 不受 `Stop.==` 含 `sequence` 影响（见该方法注释）。
          stationIndexes: <int>[
            for (final _Entry e in pair.value) _indexOfStop(e.direction, e.stop),
          ],
        ),
    ];
  }

  /// 与 [stop] 同处一个站簇的全部站台 id，[stop] 自己排在最前。  ///
  /// **为什么需要它**：「附近」一行画的是**站簇**（站名相同且相距 ≤ 50 m
  /// 的若干条线路各有一条记录），但点击只能带一个 `id` 进站点详情。真机
  /// 现场（2026-12-11）：明珠大道一行画了 5 个徽标，点进去只有 1 条线路 ——
  /// 因为详情页只认那一个 `id` 名下的记录。
  ///
  /// 判定与 [routesAt] / [transfersAt] 完全一致，两处若漂开，会出现
  /// 「首页 5 个徽标、详情 1 条线路」的自相矛盾。
  ///
  /// 返回 `null` 表示查不到（空索引 / 站名无信息量），不是空列表：
  /// 空列表会被上层画成「这个站没有线路」（R2）。
  ///
  /// 自己排第一是为了让调用方能把 `ids.first` 当主站用，不必再判方向。
  List<String>? coLocatedStopIds(Stop stop) {
    final String normalized = normalizeStopName(stop.name);
    if (normalized.isEmpty) return null;

    final List<_Entry>? entries = _byNormalizedName[normalized];
    if (entries == null || entries.isEmpty) return null;

    // 自己排最前：即使同名站里没有和自己 id 相同的记录（例如上游给这一站
    // 换了 id），主站仍然是调用方手里那个。
    final List<String> ids = <String>[stop.id];
    for (final _Entry entry in entries) {
      final String id = entry.stop.id;
      if (ids.contains(id)) continue;
      if (distanceMeters(entry.stop.position, stop.position) > sharedStopToleranceMeters) {
        continue;
      }
      ids.add(id);
    }
    return ids;
  }
}
