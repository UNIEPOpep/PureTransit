/// 静态目录的站名检索。检索一带的同名站牌不等于认定它们可以共站换乘。
library;

import '../../core/coord/distance.dart';
import '../../core/coord/gcj02.dart';
import '../entities/route_direction.dart';
import 'shared_routes.dart';

/// 保留括号内容和圈号，不能把八匹马（北）与八匹马（南）变成同一站。
String _key(String text) => text.toLowerCase().replaceAll('（', '(').replaceAll('）', ')');

final class StopSearchHit {
  const StopSearchHit._({
    required this.name,
    required this.stopIds,
    required this.platformCount,
    required this.routeNames,
    required this.metersAway,
    required this.matchStart,
    required this.matchEnd,
  });

  final String name;

  /// 详情页使用真实目录 id；有定位时最近的站牌排在第一位。
  final List<String> stopIds;
  final int platformCount;
  final List<String> routeNames;
  final int? metersAway;
  final int matchStart;
  final int matchEnd;

  int get _rank => matchStart != 0 ? 2 : (matchEnd == name.length ? 0 : 1);
}

/// 每个站牌可以有多个线路方向的 id。包内没有可靠的物理站牌编号，
/// 只把原名和坐标都相同的记录算作一个站牌，不拿线路条数当站台数。
final class _Station {
  _Station(this.name) : key = _key(name);

  final String name;
  final String key;
  final Map<GeoPoint, Set<String>> platforms = {};
  final Set<String> routes = {};

  StopSearchHit hit(int start, int end, GeoPoint? here) {
    final positions = platforms.keys.toList();
    int? meters;
    if (here != null) {
      final nearest = positions.reduce(
        (a, b) => distanceMeters(here, a) <= distanceMeters(here, b) ? a : b,
      );
      positions.remove(nearest);
      positions.insert(0, nearest);
      meters = distanceMeters(here, nearest).round();
    }
    return StopSearchHit._(
      name: name,
      stopIds: List.unmodifiable(positions.expand((p) => platforms[p] ?? const <String>{})),
      platformCount: positions.length,
      routeNames: List.unmodifiable(routes.toList()..sort()),
      metersAway: meters,
      matchStart: start,
      matchEnd: end,
    );
  }
}

/// 每份目录只建一次索引；输入时只查站名，不逐条访问线路站表或发网络请求。
final class StopSearchIndex {
  StopSearchIndex(Iterable<RouteDirection> catalog) {
    for (final direction in catalog) {
      for (final stop in direction.stops) {
        if (stop.id.trim().isEmpty || stop.name.trim().isEmpty) continue;
        final groups = _byName.putIfAbsent(stop.name, () => []);
        // 本地检索范围沿用换向半径，只比较每组首个坐标，避免沿同名站串联。
        final station = groups.firstWhere(
          (group) =>
              group.platforms.containsKey(stop.position) ||
              distanceMeters(group.platforms.keys.first, stop.position) <= sameStationRadiusMeters,
          orElse: () {
            final group = _Station(stop.name);
            groups.add(group);
            return group;
          },
        );
        station.platforms.putIfAbsent(stop.position, () => <String>{}).add(stop.id);
        station.routes.add(direction.route.name);
      }
    }
  }

  final Map<String, List<_Station>> _byName = {};

  List<StopSearchHit> search(String query, {GeoPoint? userPosition}) {
    final needle = _key(query.trim());
    if (needle.isEmpty) return const [];
    final hits = <StopSearchHit>[];
    for (final groups in _byName.values) {
      final start = groups.first.key.indexOf(needle);
      if (start < 0) continue;
      for (final group in groups) {
        hits.add(group.hit(start, start + needle.length, userPosition));
      }
    }
    hits.sort((a, b) {
      final rank = a._rank.compareTo(b._rank);
      if (rank != 0) return rank;
      if ((a.metersAway, b.metersAway) case (final int left, final int right)) {
        final distance = left.compareTo(right);
        if (distance != 0) return distance;
      }
      final byName = a.name.compareTo(b.name);
      return byName != 0 ? byName : a.stopIds.first.compareTo(b.stopIds.first);
    });
    return hits;
  }
}
