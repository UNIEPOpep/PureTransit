// 新鲜度胶囊。`docs/UI-DESIGN.md` §3.2「新鲜度」。
//
// 它只做一件事：把「这份数据几秒前的」翻译成一个用户可以一眼扫过的胶囊。
// 三种状态来自 [FreshnessPolicy]：新鲜（不显示）、陈旧（显示数据时间）、
// 以及「本次刷新失败但保留了旧值」（显示旧值时间 + 可在别处重试）。
//
// 为什么不做成 `Text(ageText)` 直接摆在卡片里：陈旧与否会随秒数变化，
// 而页面本身按 15–30 秒轮询，用户在两次刷新之间看到的相对时间是不动的。
// 所以这里用 `AnimatedSwitcher` 让文案变化时有一个短促的交叉淡入，避免
// 数字「跳」一下（`§7.3` 的减弱动画下自动退化为瞬时切换）。

import 'package:flutter/material.dart';

import '../../../design_system/foundation/vocabulary.dart';
import '../../../design_system/primitives/bus_chip.dart';
import 'freshness_policy.dart';

/// 新鲜度胶囊。
class FreshnessPill extends StatelessWidget {
  const FreshnessPill({
    required this.computedAt,
    required this.now,
    this.policy = FreshnessPolicy.realtime,
    this.refreshFailed = false,
    super.key,
  });

  /// 数据的时间戳。ETA 用 `computedAt`，车辆用 `observedAt`
  /// （**两者不得互换**，`§3.2`）。
  final DateTime computedAt;

  /// 当前时刻。由调用方的 `Clock` 给出，不在组件内部读系统时钟 ——
  /// 否则测试无法控制时间。
  final DateTime now;

  /// 用哪一档阈值。
  final FreshnessPolicy policy;

  /// 本次刷新是否失败（失败但保留了旧值）。
  final bool refreshFailed;

  @override
  Widget build(BuildContext context) {
    final bool stale = policy.isStale(computedAt, now);
    // 新鲜且没失败 → 什么都不显示。画一个「刚刚」的胶囊只会占地方，
    // 而且它每 15 秒都在，反而让真正的陈旧提示失去分量。
    if (!stale && !refreshFailed) return const SizedBox.shrink();

    final String text = refreshFailed
        ? '刷新失败 · ${policy.ageText(computedAt, now)}'
        : policy.ageText(computedAt, now);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: BusBadge(
        key: ValueKey<String>(text),
        label: text,
        tone: refreshFailed ? Tone.danger : Tone.warn,
        size: Size.small,
      ),
    );
  }
}
