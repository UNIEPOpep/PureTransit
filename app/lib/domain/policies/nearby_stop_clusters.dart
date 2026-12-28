// 附近列表的站簇合并（用户 2026-12-13 第 10 条）。
//
// 上游 CMD=106 把**每个站台**当一条记录返回：同一条路的本向与对向站台
// 名字相同、坐标差几十米，于是「附近」会出现两行「明珠大道」，更大走廊上
// 甚至三五行。用户原话：「一个站有两个（本向、对向）甚至更多站台，为什么
// 不能切换对向/其它站台？」
//
// 合并口径与 [StopTransferIndex] 的共站判定**完全一致**：规范化站名相同
// **且**相距 ≤ 50 m（`docs/MAP.md` §4.4）。两处若漂开，首页会说「同一站」、
// 站点详情却拆成两个站台，页面互相打脸。
//
// 纯 Dart：不 import `flutter/*`（AGENTS.md R3）。

import '../../core/coord/distance.dart';
import '../entities/nearby_stop.dart';
import 'shared_routes.dart' show normalizeStopName, sharedStopToleranceMeters;

/// 一个站簇：附近列表的一行。
///
/// [members] 是簇内全部站台记录（含代表）；[representative] 是离用户最近的
/// 一条（距离、坐标都取它）。合并后 `members.length == 1` 的簇不需要任何
/// 「切换」UI —— 单站台站与多站台站长得一样才是对的。
final class NearbyStopGroup {
  const NearbyStopGroup({required this.representative, required this.members});

  /// 离用户最近的站台记录。卡片上的站名与距离取它。
  final NearbyStop representative;

  /// 簇内全部站台（含代表，按距离升序）。`>= 2` 时卡片标「N 个站台」。
  final List<NearbyStop> members;

  /// 簇里所有站台 id（点进详情整簇带走，`coLocatedStopIds` 同思路）。
  List<String> get memberIds => <String>[for (final NearbyStop m in members) m.stop.id];

  int get platformCount => members.length;
}

/// 把附近站点列表合并成站簇。输入须按距离升序（`parseNearbyStops` 的产物）。
///
/// 输出也按距离升序（代表的距离）。实现是稳定的：同一输入顺序产生同一
/// 输出顺序，不依赖 Map 迭代序。
///
/// **上游没给的坐标不猜**：缺坐标的条目（106 已在解析层跳过）不会到这里；
/// 名字规范化后为空的条目（例如整名只是括号注记）无法比较，**各自成簇** ——
/// 不合并它们是「不知道」，不是「确认不同站」（R2）。
List<NearbyStopGroup> groupNearbyStops(List<NearbyStop> stops) {
  final List<NearbyStopGroup> groups = <NearbyStopGroup>[];
  // 已建簇的代表站。新记录只与**已有簇的代表**比较，不与簇内其它成员比：
  // 簇内成员彼此可能超过 50 m（本向与对向站台常隔一条马路），但它们都
  // 距代表 ≤ 50 m（代表是簇里离用户最近的那条，马路对面的站台离用户更远
  // 而不是更近）。链式传递会把整条走廊的站台卷进一个簇。
  final List<_Seed> seeds = <_Seed>[];

  for (final NearbyStop candidate in stops) {
    final String normalized = normalizeStopName(candidate.stop.name);
    if (normalized.isEmpty) {
      groups.add(NearbyStopGroup(representative: candidate, members: <NearbyStop>[candidate]));
      continue;
    }

    _Seed? matched;
    for (final _Seed seed in seeds) {
      if (seed.normalized != normalized) continue;
      if (distanceMeters(seed.representative.stop.position, candidate.stop.position) <=
          sharedStopToleranceMeters) {
        matched = seed;
        break;
      }
    }

    if (matched == null) {
      final NearbyStopGroup group = NearbyStopGroup(
        representative: candidate,
        members: <NearbyStop>[candidate],
      );
      final _Seed seed = _Seed(normalized: normalized, representative: candidate)..group = group;
      seeds.add(seed);
      groups.add(group);
    } else {
      // 输入按距离升序，所以簇内追加天然有序；代表始终是最先（最近）那条。
      matched.group.members.add(candidate);
    }
  }

  return List<NearbyStopGroup>.unmodifiable(groups);
}

final class _Seed {
  _Seed({required this.normalized, required this.representative});

  final String normalized;
  final NearbyStop representative;
  final List<NearbyStop> members = <NearbyStop>[];

  /// 指回输出的簇：合并新成员时改的是**输出里的**那个 `NearbyStopGroup`
  /// 持有的列表，不在这里另存一份（两份列表会漂开）。
  late final NearbyStopGroup group;
}
