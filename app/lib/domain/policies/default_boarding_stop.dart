// 默认候车站的选择规则（`docs/UI-DESIGN.md` §4.2「默认候车站」第 2 条）。
//
// 规则原文：
//   2. 否则，定位在 1.5km 内时选该方向上最近且有可靠坐标的站；
//      候选并列或超过阈值时不自动猜测。
//
// 为什么单独抽成一个纯函数而不是塞进页面：
//
// 1. 这段逻辑最容易悄悄违反 R2 —— 「选一个最近站」写错成「选第一个站」，
//    用户看到的到站时间就是别人那站的。纯函数可以在 Dart VM 里把
//    「并列 / 超阈值 / 坐标不可靠 / 无定位」四种边界逐个钉死。
// 2. `app_root.dart` 是组合根，已经很长；再塞一段带循环和容差判断的
//    选址逻辑，就没法单独测了。
//
// 纯 Dart：不 import `flutter/*`、`drift`（AGENTS.md R3）。

import '../../core/coord/distance.dart';
import '../../core/coord/gcj02.dart';
import '../entities/stop.dart';

/// 自动选站的半径上限（米）。`docs/UI-DESIGN.md` §4.2 第 2 条：1.5km。
const double defaultBoardingRadiusMeters = 1500;

/// 两个候选「并列」的判定容差（米）。
///
/// 完全相等的浮点距离几乎不会出现，但 1 米以内的差在 GPS 精度下没有意义：
/// 若把 0.4 米之差当成「更近」，等于用一个随机噪声决定用户等哪一站。
/// 与共站判定同源的 50 m 太大（会吞掉真正相邻的两个站），取 5 m ——
/// 只吸收噪声，不改变用户能感知的选址结果。
const double defaultBoardingTieMeters = 5;

/// 坐标是否为「可靠」的站点坐标。
///
/// 判定标准只有一条：**不是 (0, 0)**。那是上游缺坐标时的占位值，代表
/// 「不知道在哪」，不是几内亚湾。内置包实测 14983 个站零个 (0, 0)，
/// 但这个函数存在是为了让「包被裁剪过 / 上游某次少给了坐标」时不会
/// 把 0,0 当成贵阳的站算进距离（R2）。
///
/// 注意：**不能用距离上限来代替这条判断**。(0, 0) 距贵阳约 1.1 万公里，
/// 确实会被 1.5km 阈值挡掉，但那是巧合而非规则；换一个城市就会失效。
bool hasReliableStopPosition(Stop stop) {
  final GeoPoint position = stop.position;
  return !(position.latitude == 0 && position.longitude == 0);
}

/// 一次默认候车站判定的结果。
///
/// 三种结果分开表达，因为界面文案不同：
/// - 选中了 → 直接用；
/// - 没定位 / 太远 → 「点选下方站点查看到站预测」；
/// - 并列 → 同样不选，但**原因不同**（是「有好几个一样近的」而不是
///   「附近没有站」），日志与测试要能分辨。
sealed class DefaultBoarding {
  const DefaultBoarding();
}

/// 选出了唯一的候车站。[index] 是 0 基站序。
final class DefaultBoardingChosen extends DefaultBoarding {
  const DefaultBoardingChosen(this.index, this.distanceMeters);

  final int index;
  final double distanceMeters;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DefaultBoardingChosen &&
          other.index == index &&
          other.distanceMeters == distanceMeters);

  @override
  int get hashCode => Object.hash(index, distanceMeters);

  @override
  String toString() => 'DefaultBoardingChosen($index, ${distanceMeters.toStringAsFixed(1)}m)';
}

/// 没有定位，或最近的站也超出半径。
final class DefaultBoardingNoCandidate extends DefaultBoarding {
  const DefaultBoardingNoCandidate();

  @override
  String toString() => 'DefaultBoardingNoCandidate()';
}

/// 半径内有多个站一样近，不替用户猜。
final class DefaultBoardingAmbiguous extends DefaultBoarding {
  const DefaultBoardingAmbiguous(this.distanceMeters);

  /// 那几个并列候选的距离（米），供日志与测试说明「为什么没选」。
  final double distanceMeters;

  @override
  String toString() => 'DefaultBoardingAmbiguous(${distanceMeters.toStringAsFixed(1)}m)';
}

/// 按 §4.2 第 2 条给出默认候车站。
///
/// [position] 为 `null` 表示还没有定位结果 —— 此时**不猜**，返回
/// [DefaultBoardingNoCandidate]，页面照规则 3 显示「点选下方站点」。
///
/// 只在 [stops] 里选：这是**该方向**的站表，另一方向的同名站不在候选内
/// （否则用户会被安排去对面等车）。
DefaultBoarding resolveDefaultBoarding({
  required List<Stop> stops,
  required GeoPoint? position,
  double radiusMeters = defaultBoardingRadiusMeters,
  double tieMeters = defaultBoardingTieMeters,
}) {
  if (position == null || stops.isEmpty) {
    return const DefaultBoardingNoCandidate();
  }

  int bestIndex = -1;
  double bestDistance = double.infinity;
  int tieCount = 0;

  for (int i = 0; i < stops.length; i += 1) {
    final Stop stop = stops[i];
    // (0, 0) 是上游缺坐标的占位值，不是几内亚湾。内置包实测 14983 站零个
    // (0, 0)，但包被裁剪或上游少给时不能把它当贵阳的站算距离（R2）。
    if (!hasReliableStopPosition(stop)) continue;
    final double meters = distanceMeters(position, stop.position);
    if (meters > radiusMeters) continue;
    if (meters < bestDistance - tieMeters) {
      bestDistance = meters;
      bestIndex = i;
      tieCount = 1;
    } else if ((meters - bestDistance).abs() <= tieMeters) {
      tieCount += 1;
    }
  }

  if (bestIndex < 0) return const DefaultBoardingNoCandidate();
  if (tieCount > 1) return DefaultBoardingAmbiguous(bestDistance);
  return DefaultBoardingChosen(bestIndex, bestDistance);
}
