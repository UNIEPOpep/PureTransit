// 把「站点 id」翻译成「这个站有哪些线路方向经停」。
//
// 为什么这一段是纯函数而不是塞进控制器：它只做静态包内的匹配，不涉及网络与
// 状态；放在页面里会导致每次 build 都全表扫一遍，放在控制器里又让「怎么分组」
// 和「怎么刷新」两件事混在一起。纯函数可以直接用测试钉住边界（同名站、多站台、
// 同一线路一个站出现两次）。
//
// `/stop/:id?also=` 中每个 id 都要解析到具体的线路方向和站序；
// 不同的 id 仍可能是同一站牌（见 StopDetailTarget.platformViews）。

import '../../core/coord/gcj02.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import 'stop_detail_controller.dart';

/// 一个站台及其经停线路。
final class StopPlatform {
  StopPlatform({required this.stop, required List<StopDetailLine> lines})
    : lines = List<StopDetailLine>.unmodifiable(lines);

  /// 站台对应的站点。
  final Stop stop;

  /// 经停这个站台的线路方向，已按线路号排序。
  final List<StopDetailLine> lines;
}

/// 解析结果。
final class StopDetailTarget {
  StopDetailTarget({
    required this.stop,
    required List<StopPlatform> platforms,
    required List<String> missingStopIds,
  }) : platforms = List<StopPlatform>.unmodifiable(platforms),
       missingStopIds = List<String>.unmodifiable(missingStopIds);

  /// 主站（`/stop/:id` 的那一个）。找不到时为 null。
  final Stop? stop;

  /// 按站台分组；单站台时只有一个元素。
  final List<StopPlatform> platforms;

  /// `also` 里在静态包中不存在的 id。**不静默丢弃**：页面要说清楚
  /// 「另有 1 个站台不在当前数据包里」，否则用户会以为少显示了。
  final List<String> missingStopIds;

  /// 除主站外还有几个站台。
  bool get hasMultiplePlatforms => platforms.length > 1;

  /// 是否真的需要按站台分组展示。
  ///
  /// **不能只看 [hasMultiplePlatforms]**：首页「附近」传进来的 `also` 是整簇
  /// 站台 id，这些 id 往往**站名完全相同**（上游把本向/对向、甚至同一站台的
  /// 不同记录各给一个 id）。按 id 分组会让同一个「明珠大道」裂成 4 个组、
  /// 每组 1 条线，页面上就是 4 行一模一样的「明珠大道 · 往 X 方向」标题，
  /// 而真正的排序（哪条线最快来）被组顺序覆盖掉（2026-12-14 用户第 1、2 条：
  /// 「那么多『明珠大道·往X方向』是重复的」「按到站/按线路号有区别吗」）。
  ///
  /// 站名相同的各站牌由切换按钮选择，只有名称不同时才需要分组标题。
  bool get needsPlatformGrouping {
    if (platforms.length <= 1) return false;
    final Set<String> names = <String>{for (final StopPlatform p in platforms) p.stop.name};
    return names.length > 1;
  }

  /// 同名站牌按目录坐标切换。保留深链的主站顺序，同一坐标的不同线路一起排序。
  /// 不同站名的旧链接仍按原来的分组展示；不按线路 id 猜有几个物理站牌。
  List<StopDetailTarget> get platformViews {
    if (platforms.length < 2 || needsPlatformGrouping) return [this];
    final groups = <GeoPoint, List<StopPlatform>>{};
    for (final platform in platforms) {
      groups.putIfAbsent(platform.stop.position, () => []).add(platform);
    }
    if (groups.length == 1) return [this];
    return [
      for (final group in groups.values)
        StopDetailTarget(stop: group.first.stop, platforms: group, missingStopIds: missingStopIds),
    ];
  }

  /// 两个站牌不一定是对向；至少一条相同线路的方向相反才可标「反向站台」。
  bool hasReverseOf(StopDetailTarget other) {
    final lines = other.allLines;
    return allLines.any(
      (a) => lines.any(
        (b) => a.routeName == b.routeName && a.direction.direction != b.direction.direction,
      ),
    );
  }

  /// 全部线路方向（跨站台，已去重）。
  List<StopDetailLine> get allLines => <StopDetailLine>[
    for (final StopPlatform platform in platforms) ...platform.lines,
  ];

  bool get isEmpty => allLines.isEmpty;

  /// 与首页一致：上下行、环线重复停靠均只算一条线路。
  int get routeCount => {for (final line in allLines) line.routeName}.length;
}

/// 找出 [stopId]（以及 [alsoStopIds]）经停的线路方向。
StopDetailTarget resolveStopDetailTarget(
  List<RouteDirection> directions, {
  required String stopId,
  Iterable<String> alsoStopIds = const <String>[],
}) {
  final Set<String> wanted = <String>{
    if (stopId.isNotEmpty) stopId,
    for (final String id in alsoStopIds)
      if (id.isNotEmpty && id != stopId) id,
  };

  final Map<String, Stop> stopById = <String, Stop>{};
  final Map<String, List<StopDetailLine>> linesByStop = <String, List<StopDetailLine>>{};

  for (final RouteDirection direction in directions) {
    for (var index = 0; index < direction.stops.length; index += 1) {
      final Stop stop = direction.stops[index];
      if (!wanted.contains(stop.id)) continue;
      stopById[stop.id] = stop;
      // 同一线路方向里同一个站出现两次（环线）时只记第一次：候车站默认取
      // 第一次经过的位置，用户可在详情页换站序。
      final List<StopDetailLine> lines = linesByStop.putIfAbsent(stop.id, () => <StopDetailLine>[]);
      final bool already = lines.any(
        (StopDetailLine line) =>
            line.direction.route.name == direction.route.name &&
            line.direction.direction == direction.direction,
      );
      if (already) continue;
      lines.add(StopDetailLine(direction: direction, stationIndex: index));
    }
  }

  final List<StopPlatform> platforms = <StopPlatform>[];
  final List<String> missing = <String>[];
  for (final String id in wanted) {
    final Stop? stop = stopById[id];
    if (stop == null) {
      missing.add(id);
      continue;
    }
    final List<StopDetailLine> lines = linesByStop[id] ?? <StopDetailLine>[];
    lines.sort((StopDetailLine a, StopDetailLine b) => a.routeName.compareTo(b.routeName));
    platforms.add(StopPlatform(stop: stop, lines: lines));
  }

  return StopDetailTarget(
    stop: platforms.isEmpty ? null : platforms.first.stop,
    platforms: platforms,
    missingStopIds: missing,
  );
}
