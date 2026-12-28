// 「附近这些站，每条线路方向各要查哪一站的 ETA」的纯逻辑。
//
// 为什么是纯函数：上游 `CMD=104` 一次只能问**一个线路方向 + 一个候车站**
//（`docs/DATA-CONTRACT.md` §2.4.4），所以「附近全部线路都显示 ETA」在请求
// 形状上就是一张 `(线路方向, 站序)` 的清单。清单怎么排、要不要跳过、
// 同一站同一线要不要去重，全是可以直接单测的规则，不该埋在控制器里。
//
// **排序就是优先级**：附近站点已按距离升序（`nearby_stops_result` 的契约），
// 这里保持那个顺序 —— 控制器按顺序逐条发请求，离用户最近的站最先亮起来。
// 一分钟内只放行约 60 次请求（`core/net/rate_limiter.dart` 的令牌桶默认
// 1 请求/秒），把「最近的一站」排在前面，用户才能立刻看到有用的数字。
//
// 纯 Dart：不 import `flutter/*`（AGENTS.md R3）。

import '../entities/direction.dart';
import '../entities/route_direction_key.dart';
import 'nearby_stop_clusters.dart';
import 'stop_transfers.dart';

/// 一条待查的 ETA：某条线路的某个方向，在某个站台上的那一站。
///
/// [stationIndex] **必须 ≥ 0**（0 基）：`-1` 是「这条线经停本站但站表对不上」
///（`PlatformServing.stationIndexes` 的契约），那种情况不带目标 ——
/// 拿 -1 去请求上游会答非所问，编一个邻近序号顶替更是造假（R2）。
final class NearbyEtaTarget {
  const NearbyEtaTarget({
    required this.directionKey,
    required this.direction,
    required this.stationIndex,
    required this.stopId,
    required this.stopName,
  });

  /// 请求用的线路方向键（`(线路名, 方向)`）。
  final RouteDirectionKey directionKey;

  /// 方向本身（界面要按它找到自己的那一行）。
  final Direction direction;

  /// 该方向站表里这一站的 0 基站序。
  final int stationIndex;

  /// 这个 ETA 属于哪个附近站台（`Stop.id`）。
  ///
  /// 同一线路方向可能经停附近两个站，那是两个不同的 ETA，都要查 ——
  /// 所以去重键必须带上站台，不能只用 `directionKey`。
  final String stopId;

  /// 站台名（读屏与调试用，不参与判等）。
  final String stopName;

  /// 去重键：同一线路方向 + 同一站 = 同一次请求。
  String get key => '${directionKey.value}#$stationIndex';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NearbyEtaTarget &&
          other.directionKey == directionKey &&
          other.direction == direction &&
          other.stationIndex == stationIndex &&
          other.stopId == stopId);

  @override
  int get hashCode => Object.hash(directionKey, direction, stationIndex, stopId);

  @override
  String toString() => 'NearbyEtaTarget(${directionKey.value}#$stationIndex @ $stopName)';
}

/// 把「附近的站簇」摊成待查 ETA 清单。
///
/// 规则：
/// - 按站簇顺序（离用户由近到远）、簇内按线路名顺序产出 —— 保持确定性，
///   否则每秒回来的结果会让卡片里的行跳来跳去；
/// - 站序 `< 0` 的条目直接跳过（见 [NearbyEtaTarget.stationIndex]）；
/// - 同一 `(线路方向, 站)` 只出现一次（上游没有批量接口，重复请求纯属浪费
///   配额，而令牌桶是全局共享的，浪费的是全 App 的额度）。
///
/// [transfers] 为 `null`（宿主没有线路目录）时返回空表 —— 空表表示
/// 「不知道有哪些线路」，调用方不得据此画「没有线路」。
List<NearbyEtaTarget> nearbyEtaTargets({
  required List<NearbyStopGroup> groups,
  required StopTransferIndex? transfers,
}) {
  final StopTransferIndex? index = transfers;
  if (index == null || groups.isEmpty) return const <NearbyEtaTarget>[];

  final List<NearbyEtaTarget> targets = <NearbyEtaTarget>[];
  final Set<String> seen = <String>{};
  for (final NearbyStopGroup group in groups) {
    final String stopId = group.representative.stop.id;
    final String stopName = group.representative.stop.name;
    for (final PlatformServing serving in index.platformServings(group.representative.stop)) {
      // `stationIndexes` 与 `directions` 同序；缺省为空表（构造方没算），
      // 此时按「站序未知」处理，与 `-1` 同等。
      for (int i = 0; i < serving.directions.length; i += 1) {
        final int stationIndex = i < serving.stationIndexes.length ? serving.stationIndexes[i] : -1;
        if (stationIndex < 0) continue;
        final Direction direction = serving.directions[i];
        final NearbyEtaTarget target = NearbyEtaTarget(
          directionKey: RouteDirectionKey(routeName: serving.routeName, direction: direction),
          direction: direction,
          stationIndex: stationIndex,
          stopId: stopId,
          stopName: stopName,
        );
        if (!seen.add(target.key)) continue;
        targets.add(target);
      }
    }
  }
  return List<NearbyEtaTarget>.unmodifiable(targets);
}
