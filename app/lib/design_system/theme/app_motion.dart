/// 动效主题。`docs/UI-DESIGN.md` §7.1 与 §7.3。
///
/// 核心是**减弱动画**：系统设置里开了「移除动画」时，弹簧与位移必须瞬时
/// 完成，状态切换与页面转场只留 100ms 淡变，骨架屏不脉动。这件事不能靠
/// 每个调用方自己读 `MediaQuery`——总有一个会忘，而忘了的后果是「用户关了
/// 动画，这个页面还在弹」。
///
/// 所以 `AppMotion.of(context)` 是唯一入口，它已经读完 `MediaQuery` 并给出
/// 该用哪套时长/曲线。
library;

import 'package:flutter/widgets.dart';

import '../tokens/curves.dart';
import '../tokens/durations.dart';
import '../tokens/springs.dart';

/// 一套动效参数。
final class AppMotion {
  const AppMotion({
    required this.fast,
    required this.base,
    required this.slow,
    required this.exit,
    required this.standard,
    required this.enter,
    required this.exitCurve,
    required this.emphasized,
    required this.springCrisp,
    required this.springBouncy,
    required this.springTrack,
  });

  /// 从 `BuildContext` 取，自动处理减弱动画。
  ///
  /// 为什么不缓存：`disableAnimations` 可以在运行时改变（用户在设置里切），
  /// `MediaQuery` 变了就会重建，缓存反而会拿到旧值。
  factory AppMotion.of(BuildContext context) {
    final bool reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) return reducedMotion;
    return normal;
  }

  /// 正常动效。
  static const AppMotion normal = AppMotion(
    fast: AppDurations.fast,
    base: AppDurations.base,
    slow: AppDurations.slow,
    exit: AppDurations.exit,
    standard: AppCurves.standard,
    enter: AppCurves.enter,
    exitCurve: AppCurves.exit,
    emphasized: AppCurves.emphasized,
    springCrisp: AppSprings.springCrisp,
    springBouncy: AppSprings.springBouncy,
    springTrack: AppSprings.springTrack,
  );

  /// 减弱动效。
  ///
  /// 所有时长压到 100ms 淡变（§7.3）。弹簧参数保留——因为 §7.3 说的是
  /// 「弹簧与位移**瞬时**完成」，瞬时由时长 0 表达，而 `SpringDescription`
  /// 本身不带时长；调用方在 `reduceMotion` 为真时应直接跳变而非跑弹簧，
  /// 这里的 `spring*` 只是不让调用方拿不到值。
  static const AppMotion reducedMotion = AppMotion(
    fast: AppDurations.reducedMotion,
    base: AppDurations.reducedMotion,
    slow: AppDurations.reducedMotion,
    exit: AppDurations.reducedMotion,
    standard: AppCurves.standard,
    enter: AppCurves.enter,
    exitCurve: AppCurves.exit,
    emphasized: AppCurves.emphasized,
    springCrisp: AppSprings.springCrisp,
    springBouncy: AppSprings.springBouncy,
    springTrack: AppSprings.springTrack,
  );

  /// 150ms。
  final Duration fast;

  /// 250ms。
  final Duration base;

  /// 350ms。
  final Duration slow;

  /// 180ms。
  final Duration exit;

  /// 默认曲线。
  final Curve standard;

  /// 入场曲线。
  final Curve enter;

  /// 离场曲线。
  final Curve exitCurve;

  /// 强调曲线。
  final Curve emphasized;

  /// 吸附/选中/让位。
  final SpringDescription springCrisp;

  /// 换向/收藏星。
  final SpringDescription springBouncy;

  /// 车辆推进（无过冲）。
  final SpringDescription springTrack;

  /// 是否处于减弱动画状态。
  ///
  /// 判断依据是「时长是否被压到同一档」，而不是再读一次 `MediaQuery`——
  /// 这样即使有人手工构造了 `AppMotion`，也能正确回答。
  bool get isReduced => fast == AppDurations.reducedMotion && base == fast;
}
