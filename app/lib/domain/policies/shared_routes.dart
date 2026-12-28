/// 多线路共站 / 共线段的纯逻辑。规则见 `docs/MAP.md` §4.4。
///
/// 为什么放在 `domain/policies/` 而不是 `features/map/`：这些判定是**规则**，
/// 不是渲染（`docs/ARCHITECTURE.md` §2.2 把「置信度分级、样本量判定、数据
/// 新鲜度」这类纯规则都放 `policies/`）。放在这里还有个硬好处：本文件不
/// import `flutter/*`，因此能被 `package:test` 在纯 Dart VM 里直接覆盖
/// —— `features/map/` 那边要用 `Color`（`dart:ui`），纯 Dart 起不来。
/// 配色与画线的映射在 `app/lib/features/map/route_palette.dart`。
library;

import '../../core/coord/distance.dart';
import '../../core/coord/gcj02.dart';
import '../entities/route_direction.dart';
import '../entities/shared_segment.dart';
import '../entities/shared_stop.dart';
import '../entities/stop.dart';

/// 判定共站时允许的坐标容差（米）。`docs/MAP.md` §4.4 的硬数值。
///
/// 为什么不是 0：上游在不同线路里给同一个站点的坐标会有米级差异（同一份
/// 站表被不同命令以不同精度回传）。为什么不是 200 m：贵阳存在同名不同址的
/// 站，相距几百米，放宽会把它们合并成一个假站点（R2）。
const double sharedStopToleranceMeters = 50.0;

/// 认定「同一站的两个方向」的坐标半径（米）。与换向的 `sameStationRadiusMeters`
/// 同一个数：本向与对向站台隔一条马路，实测常见 20–150 m（明珠大道 109 m），
/// 用 50 m 的共站容差会把双向线路判成单方向（2026-12-15 用户第 3 条）。
///
/// **不能拿它替换 [sharedStopToleranceMeters]**：那是「几条线共用这一站」的
/// 共站 / 换乘判定；「这条线的两个方向都停这一带」是另一件事，容差更大。
const double sameStationRadiusMeters = 500.0;

/// 括号内容：全角 `（）` 与半角 `()` 都要去。
final RegExp _bracketContent = RegExp(r'[（(].*?[）)]');

/// 圈号一到十。
final RegExp _circledNumber = RegExp(r'[①②③④⑤⑥⑦⑧⑨⑩]');

/// 规范化站名，只用于**比较**，不用于展示。
///
/// 逐字实现 `docs/MAP.md` §4.4：
/// ```dart
/// raw.replaceAll(RegExp(r'[（(].*?[）)]'), '')  // 去括号内容
///    .replaceAll(RegExp(r'[①②③④⑤⑥⑦⑧⑨⑩]'), '') // 去圈号
///    .trim();
/// ```
///
/// 为什么去括号内容而不是保留：上游把「站名 + 方位/副站名」写成
/// `头桥(东)`、`师大（宝山校区）`，括号里是同一站的不同侧，共站判定要合并。
/// 展示时一律用原始 [Stop.name]——把 `头桥②` 显示成 `头桥` 会让乘客以为
/// 坐错站（R2：宁可多显示一个字，不可让用户以为站变了）。
String normalizeStopName(String raw) =>
    raw.replaceAll(_bracketContent, '').replaceAll(_circledNumber, '').trim();

/// 一次「某线路方向上的某站」出现在哪个聚类里。
final class _Member {
  _Member(this.routeIndex, this.stop);

  final int routeIndex;
  final Stop stop;
}

/// 一个按（规范化站名 + 坐标容差）归并出来的站簇。
final class _Cluster {
  _Cluster(this.normalizedName);

  final String normalizedName;
  final List<_Member> members = <_Member>[];

  /// 涉及几个不同的线路方向（去重）。
  int get routeCount => members.map((member) => member.routeIndex).toSet().length;
}

/// 一次完整分析的中间结果。
final class _Analysis {
  _Analysis(this.clusters, this.clusterAt);

  final List<_Cluster> clusters;

  /// `clusterAt[routeIndex][stopIndex]` = 该站所属簇的索引，未归簇为 `null`。
  ///
  /// 未归簇只有两种情况：该站规范化后是空串（`（新区）` 这种只有括号内容的
  /// 站名），或者……没有别的线路在同一位置有同名站——后者说明它不共站，但
  /// 它**仍然有簇**，只是簇里线路数不足 2。所以 `null` 只表示「无法可靠比较」。
  final List<List<int?>> clusterAt;
}

/// 把各线路的站点按「规范化站名相同 **且** 距离 ≤ 50 m」聚成站簇。
///
/// 聚类用单链（谁先落进某个已有成员的 50 m 内就归谁）。链式传递的后果是：
/// A–B 相距 50 m、B–C 相距 50 m、A–C 相距 100 m 时三点会归成一簇。这在
/// 上游数据里是可接受的取舍——同一站的坐标抖动远小于 50 m，而两个真站点
/// 相距不到 100 m 时本来就该当成同一个换乘点。
_Analysis _analyze(List<RouteDirection> routes) {
  final clusters = <_Cluster>[];
  final clusterAt = <List<int?>>[];

  for (var r = 0; r < routes.length; r++) {
    final stops = routes[r].stops;
    final row = List<int?>.filled(stops.length, null);
    for (var s = 0; s < stops.length; s++) {
      final stop = stops[s];
      final normalized = normalizeStopName(stop.name);
      if (normalized.isEmpty) {
        // 站名规范化后为空（例如整名就是「（新区）」）。这种名字不携带任何
        // 可比较的信息，强行按空串归并会把不同站点合并——那正是 R2 禁止的
        // 「把未知包装成已知」。所以不参与共站判定，原样保留为 null。
        continue;
      }
      var target = -1;
      for (var c = 0; c < clusters.length; c++) {
        if (clusters[c].normalizedName != normalized) continue;
        for (final member in clusters[c].members) {
          if (distanceMeters(member.stop.position, stop.position) <= sharedStopToleranceMeters) {
            target = c;
            break;
          }
        }
        if (target >= 0) break;
      }
      if (target < 0) {
        clusters.add(_Cluster(normalized));
        target = clusters.length - 1;
      }
      clusters[target].members.add(_Member(r, stop));
      row[s] = target;
    }
    clusterAt.add(row);
  }

  return _Analysis(clusters, clusterAt);
}

/// 出现在**至少两条**选中线路中的站点，按首次出现的顺序。
///
/// 单条线路输入必然返回空表（`docs/MAP.md` §4.4：共站要求 >= 2 条线路）。
List<SharedStop> computeSharedStops(List<RouteDirection> routes) {
  if (routes.length < 2) return const <SharedStop>[];
  final analysis = _analyze(routes);
  return _sharedStopsFrom(analysis, routes);
}

List<SharedStop> _sharedStopsFrom(_Analysis analysis, List<RouteDirection> routes) {
  final result = <SharedStop>[];
  for (final cluster in analysis.clusters) {
    if (cluster.routeCount < 2) continue;
    final occurrences = <StopOccurrence>[
      for (final member in cluster.members)
        StopOccurrence(routeKey: routes[member.routeIndex].key, stop: member.stop),
    ];
    result.add(SharedStop(normalizedName: cluster.normalizedName, occurrences: occurrences));
  }
  return result;
}

/// 至少两条线路**同向**连续共用的站段，按首次发现的顺序。
///
/// 实现分两步：先找「在至少两条线路里都紧挨着出现」的相邻共站对作为种子，
/// 再从种子向两端延伸——只有当**参与该段的所有线路**都在同一位置接上同一个
/// 站时才继续延伸。这样得到的段在每一条参与线路上都严格连续，中间不夹
/// 非共站（`docs/MAP.md` §4.4 的「连续」）。
List<SharedSegment> computeSharedSegments(List<RouteDirection> routes) {
  if (routes.length < 2) return const <SharedSegment>[];

  final analysis = _analyze(routes);
  final sharedStops = _sharedStopsFrom(analysis, routes);
  if (sharedStops.isEmpty) return const <SharedSegment>[];

  // 簇索引 -> 该簇对应的 SharedStop（只有线路数 >= 2 的簇才在表里）。
  final sharedClusterIds = <int>[];
  for (var c = 0; c < analysis.clusters.length; c++) {
    if (analysis.clusters[c].routeCount >= 2) sharedClusterIds.add(c);
  }
  final sharedIndexById = <int, int>{
    for (var i = 0; i < sharedClusterIds.length; i++) sharedClusterIds[i]: i,
  };

  final clusterAt = analysis.clusterAt;

  // 第一步：种子。key 是 "a:b"，value 是「该相邻对出现在哪些线路、结束下标」。
  final seedEnds = <String, Map<int, int>>{};
  for (var r = 0; r < clusterAt.length; r++) {
    final row = clusterAt[r];
    for (var s = 0; s + 1 < row.length; s++) {
      final a = row[s];
      final b = row[s + 1];
      if (a == null || b == null) continue;
      if (!sharedIndexById.containsKey(a) || !sharedIndexById.containsKey(b)) continue;
      if (a == b) continue; // 同一簇相邻出现：环线绕回同站，不构成「段」。
      final key = '$a:$b';
      final ends = seedEnds.putIfAbsent(key, () => <int, int>{});
      // 同一线路同一段路重复经过时取首次出现，见文件头「链式」说明。
      ends.putIfAbsent(r, () => s + 1);
    }
  }

  // 第二步：延伸。相同的站序列在多个种子里出现时合并参与线路（取并集是对的：
  // 若该序列在 A、B 连续、也在 B、C 连续，则 A、B、C 都连续）。
  final sequenceRoutes = <String, Set<int>>{};
  final sequenceClusters = <String, List<int>>{};

  for (final entry in seedEnds.entries) {
    final routeEnds = entry.value;
    if (routeEnds.length < 2) continue;

    final parts = entry.key.split(':');
    final sequence = <int>[int.parse(parts[0]), int.parse(parts[1])];
    final ends = Map<int, int>.from(routeEnds);
    final participants = routeEnds.keys.toList();

    while (true) {
      int? next;
      var consistent = true;
      final advanced = <int, int>{};
      for (final r in participants) {
        final end = ends[r]!;
        final row = clusterAt[r];
        if (end + 1 >= row.length) {
          consistent = false;
          break;
        }
        final candidate = row[end + 1];
        if (candidate == null || !sharedIndexById.containsKey(candidate)) {
          consistent = false;
          break;
        }
        if (next == null) {
          next = candidate;
        } else if (next != candidate) {
          consistent = false;
          break;
        }
        advanced[r] = end + 1;
      }
      if (!consistent || next == null) break;
      ends.addAll(advanced);
      sequence.add(next);
    }

    final key = sequence.join(',');
    sequenceClusters[key] = sequence;
    sequenceRoutes.putIfAbsent(key, () => <int>{}).addAll(participants);
  }

  // 第三步：剔除冗余段。
  //
  // 种子是「每一对相邻共站」，所以一条 3 站共线会同时产出 'A,B,C' 与
  // 'B,C' 两个键——后者是前者的尾子序列，画出来是重复的线。当且仅当更长
  // 的那条覆盖了较短那条的**全部**线路时才丢弃短的：此时长段在短段涉及
  // 的每一条线路上都完整覆盖了短段，短段不携带任何额外信息。
  // 反过来（长段线路更少）两条都保留——它们的 routeKeys 不同，对图例
  // 来说是两回事，合并会谎报「这几条线都共用这一整段」。
  final keys = sequenceClusters.keys.toList();
  final redundant = <String>{};
  for (final shortKey in keys) {
    final shortSeq = sequenceClusters[shortKey]!;
    final shortRoutes = sequenceRoutes[shortKey]!;
    for (final longKey in keys) {
      if (longKey == shortKey) continue;
      final longSeq = sequenceClusters[longKey]!;
      if (longSeq.length <= shortSeq.length) continue;
      if (!_containsRun(longSeq, shortSeq)) continue;
      if (!shortRoutes.every(sequenceRoutes[longKey]!.contains)) continue;
      redundant.add(shortKey);
      break;
    }
  }

  final result = <SharedSegment>[];
  for (final entry in sequenceClusters.entries) {
    if (redundant.contains(entry.key)) continue;
    final clusterSeq = entry.value;
    final routeIndexes = sequenceRoutes[entry.key]!.toList()..sort();
    result.add(
      SharedSegment(
        stops: [for (final clusterId in clusterSeq) sharedStops[sharedIndexById[clusterId]!]],
        routeKeys: [for (final r in routeIndexes) routes[r].key],
      ),
    );
  }
  return result;
}

/// [haystack] 里是否有一段**连续**元素与 [needle] 完全相同。
///
/// 用于判定「较短共线段是否是较长共线段的一部分」。
bool _containsRun(List<int> haystack, List<int> needle) {
  if (needle.isEmpty || needle.length > haystack.length) return false;
  for (var start = 0; start + needle.length <= haystack.length; start++) {
    var matched = true;
    for (var i = 0; i < needle.length; i++) {
      if (haystack[start + i] != needle[i]) {
        matched = false;
        break;
      }
    }
    if (matched) return true;
  }
  return false;
}

/// 两点是否近到可以当成同一站（**只看距离，不看站名**）。
///
/// 单独暴露是为了让 UI 能解释「为什么这两站算一个」——点击共站时显示
/// 各线路给的坐标与间距。站名判定见 [normalizeStopName]。
bool withinSharedStopTolerance(GeoPoint a, GeoPoint b) =>
    distanceMeters(a, b) <= sharedStopToleranceMeters;
