// 换向时的候车站匹配（`docs/UI-DESIGN.md` §4.2「换向」）。
//
// 为什么不能直接把 `seq` 带过去：站序在上下行之间**没有等价关系**。环线首尾
// 同名、同名多候选、反向根本不经过本站，这三种情况下把上行第 12 站当成下行
// 第 12 站，就是在编一条用户没见过的换乘路径（AGENTS.md R2）。
//
// 所以这里按**站点身份**匹配：先同名，再比坐标；证据不足（多候选、缺坐标、
// 超过 500 m）时把候选交给用户选，不替他猜。
//
// 纯函数，不碰网络与状态，测试可以直接钉死每条分支。
library;

import 'dart:math' as math;

import '../../../core/coord/gcj02.dart';
import '../../../domain/entities/route_direction.dart';
import '../../../domain/entities/stop.dart';
import '../../../domain/policies/shared_routes.dart' show sameStationRadiusMeters;

/// 一个候车站。
final class SwitchCandidate {
  const SwitchCandidate({required this.index, required this.stop});

  /// 在目标方向里的 0 基索引。
  final int index;

  final Stop stop;
}

/// 为什么要把候选交给用户选。
enum SwitchChoiceReason {
  /// 同名站不止一个（环线首尾同名、同名单站台）。
  ambiguousName,

  /// 唯一的同名候选没有坐标，无法确认是不是同一站。
  missingCoordinate,

  /// 最近的同名/近坐标候选超过 [sameStationRadiusMeters]。
  tooFar,
}

/// 换向结果。
sealed class DirectionSwitchDecision {
  const DirectionSwitchDecision();
}

/// 可以直接切到 [stationIndex]。
final class SwitchDirect extends DirectionSwitchDecision {
  const SwitchDirect({required this.stationIndex, required this.usedNearestFallback});

  final int stationIndex;

  /// 反向没有同名站，是按坐标挑的最近站 —— 界面上必须写明「已选最近站」，
  /// 不能让用户以为这就是原来的那个站。
  final bool usedNearestFallback;
}

/// 证据不足，让用户从 [candidates] 里选。
final class SwitchNeedsChoice extends DirectionSwitchDecision {
  SwitchNeedsChoice({required this.reason, required List<SwitchCandidate> candidates})
    : candidates = List<SwitchCandidate>.unmodifiable(candidates);

  final SwitchChoiceReason reason;
  final List<SwitchCandidate> candidates;
}

/// 反向压根没有可用的站（没有站点，或全都没有坐标）。
final class SwitchWithoutStation extends DirectionSwitchDecision {
  const SwitchWithoutStation();
}

/// 换向时给 [from] 方向第 [stationIndex] 站找 [to] 方向里的对应站。
///
/// [stationIndex] 为 `null`（还没选候车站）时直接 `SwitchWithoutStation`：
/// 没有站要匹配，就不该顺手给一个。
DirectionSwitchDecision switchStationTo({
  required RouteDirection from,
  required int? stationIndex,
  required RouteDirection to,
}) {
  if (to.stops.isEmpty) {
    return const SwitchWithoutStation();
  }
  if (stationIndex == null || stationIndex < 0 || stationIndex >= from.stops.length) {
    return const SwitchWithoutStation();
  }

  final Stop current = from.stops[stationIndex];
  final String wanted = _normalize(current.name);
  final bool currentHasCoordinate = _hasCoordinate(current.position);

  final List<SwitchCandidate> sameName = <SwitchCandidate>[
    for (int i = 0; i < to.stops.length; i++)
      if (_normalize(to.stops[i].name) == wanted) SwitchCandidate(index: i, stop: to.stops[i]),
  ];

  if (sameName.length > 1) {
    // 环线首尾同名、同名单站台：让用户点一下，别猜。
    return SwitchNeedsChoice(reason: SwitchChoiceReason.ambiguousName, candidates: sameName);
  }

  if (sameName.length == 1) {
    final Stop only = sameName.single.stop;
    if (!_hasCoordinate(only.position)) {
      return SwitchNeedsChoice(reason: SwitchChoiceReason.missingCoordinate, candidates: sameName);
    }
    if (currentHasCoordinate) {
      final double meters = distanceMeters(current.position, only.position);
      if (meters > sameStationRadiusMeters) {
        // 同名但隔得太远 —— 同名不同址，不能宣称是对侧站。
        return SwitchNeedsChoice(reason: SwitchChoiceReason.tooFar, candidates: sameName);
      }
    }
    // 当前站缺坐标时无法否定同名候选，按同名接受（同名是上游给的证据）。
    return SwitchDirect(stationIndex: sameName.single.index, usedNearestFallback: false);
  }

  // 反向没有同名站：退一步按坐标找最近的。
  if (!currentHasCoordinate) {
    return const SwitchWithoutStation();
  }
  SwitchCandidate? nearest;
  double nearestMeters = double.infinity;
  bool anyWithCoordinate = false;
  for (int i = 0; i < to.stops.length; i++) {
    final Stop stop = to.stops[i];
    if (!_hasCoordinate(stop.position)) {
      continue;
    }
    anyWithCoordinate = true;
    final double meters = distanceMeters(current.position, stop.position);
    if (meters < nearestMeters) {
      nearestMeters = meters;
      nearest = SwitchCandidate(index: i, stop: stop);
    }
  }
  if (nearest == null || !anyWithCoordinate) {
    return const SwitchWithoutStation();
  }
  if (nearestMeters > sameStationRadiusMeters) {
    // 最近的也超过阈值：不替用户认这个站，让他自己挑。
    return SwitchNeedsChoice(
      reason: SwitchChoiceReason.tooFar,
      candidates: <SwitchCandidate>[
        for (int i = 0; i < to.stops.length; i++)
          if (_hasCoordinate(to.stops[i].position)) SwitchCandidate(index: i, stop: to.stops[i]),
      ],
    );
  }
  return SwitchDirect(stationIndex: nearest.index, usedNearestFallback: true);
}

/// 上游站名规范化，只用于**比较**，不用于展示（`docs/MAP.md` §4.4）。
///
/// 去掉站名后的站台序号（`②`、`(2)`）与空白：同一个物理站台的编号不该
/// 让「是不是同一站」判断失败。
String _normalize(String name) {
  return name
      .replaceAll(RegExp(r'[①②③④⑤⑥⑦⑧⑨⑩]'), '')
      .replaceAll(RegExp(r'[(（]\s*\d+\s*[)）]'), '')
      .replaceAll(RegExp(r'\s+'), '')
      .trim();
}

/// 上游没给坐标时是 `(0, 0)`（`docs/DATA-CONTRACT.md` §6.1 的占位约定）。
bool _hasCoordinate(GeoPoint point) => !(point.latitude == 0 && point.longitude == 0);

/// 两个 GCJ-02 点之间的近似地面距离（米）。
///
/// 用等距圆柱投影 + 该纬度下每度的米数，误差在城区几百米量级上小于 0.1%。
/// 换向只拿它跟 500 m 比大小，不需要大地线精度 —— 引一个 geodesy 依赖来算
/// 这个距离不值得。
double distanceMeters(GeoPoint a, GeoPoint b) {
  const double metersPerDegreeLatitude = 111_320;
  final double meanLatitude = (a.latitude + b.latitude) / 2;
  final double metersPerDegreeLongitude =
      metersPerDegreeLatitude * math.cos(meanLatitude * math.pi / 180);
  final double dy = (a.latitude - b.latitude) * metersPerDegreeLatitude;
  final double dx = (a.longitude - b.longitude) * metersPerDegreeLongitude;
  return math.sqrt(dx * dx + dy * dy);
}
