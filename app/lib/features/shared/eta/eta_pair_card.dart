// 双班 ETA 卡。`docs/UI-DESIGN.md` §6.4。
//
// 只接受显示模型 [EtaPairModel]，不碰 domain 实体 —— 这样它能在
// golden 测试里用构造出来的假数据摆满各种状态，而不必先造上游响应。
//
// 设计文档对「不许伪造双班」有硬要求（§4 P1）：整线收藏或没选候车站的收藏
// 只能显示提示语，**不得**画两个灰着的「暂无预测」蒙混 —— 那看起来像
// 「车刚好都没了」，与「你还没选站」是两件不同的事（R2）。这个约束由
// [EtaPairModel.notConfigured] 这个构造器表达，而不是一个 `showPlaceholder`
// 布尔开关（§6.4 禁止布尔开关式参数）。

import 'package:flutter/material.dart';

import '../../../design_system/primitives/bus_card.dart';
import '../../../design_system/theme/theme_context.dart';
import '../../../design_system/tokens/spacing.dart';
import 'eta_display.dart';
import 'eta_formatter.dart';

/// 双班卡的整卡状态。与「两列都有值」互斥，故用 sealed 表达（§6.4）。
sealed class EtaPairModel {
  const EtaPairModel();
}

/// 正常状态：第一列必有，第二列可有（只有一班车时）。
final class EtaPairColumns extends EtaPairModel {
  const EtaPairColumns({required this.first, this.second});

  /// 下一班。
  final EtaUnitDisplay first;

  /// 再下一班；`null` 表示当前只预测到一班。
  final EtaUnitDisplay? second;
}

/// 未配置状态：整线收藏，或收藏了方向但没选候车站。
///
/// [message] 是给用户看的下一步提示（如「点击选择方向/候车站」）。
final class EtaPairNotConfigured extends EtaPairModel {
  const EtaPairNotConfigured({required this.message});

  /// 提示语。
  final String message;
}

/// 加载中：只在**第一次**加载时用。已有旧值时应当继续显示旧值 + 失败提示，
/// 而不是退回骨架屏（§3.2「不因一次失败立即改成陈旧」）。
final class EtaPairLoading extends EtaPairModel {
  const EtaPairLoading();
}

/// 双班 ETA 卡。
class EtaPairCard extends StatelessWidget {
  const EtaPairCard({required this.model, this.header, this.onTap, this.trailing, super.key});

  /// 显示模型。
  final EtaPairModel model;

  /// 卡片头部（如线路号徽标 + 站名）。
  final Widget? header;

  /// 点击整卡。
  final VoidCallback? onTap;

  /// 头部右侧（如刷新状态点）。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Widget body = switch (model) {
      EtaPairColumns(:final EtaUnitDisplay first, :final EtaUnitDisplay? second) => _columns(
        context,
        first,
        second,
      ),
      EtaPairNotConfigured(:final String message) => _notConfigured(context, message),
      EtaPairLoading() => _loading(context),
    };

    return BusCard(
      onTap: onTap,
      header: header == null && trailing == null
          ? null
          : Row(
              children: <Widget>[
                if (header != null) Expanded(child: header!) else const Spacer(),
                if (trailing != null) trailing!,
              ],
            ),
      body: body,
    );
  }

  Widget _columns(BuildContext context, EtaUnitDisplay first, EtaUnitDisplay? second) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: _Column(display: first)),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: second == null
              // 只有一班时不画占位框：空的一半会让人以为「第二班数据丢了」。
              ? const SizedBox.shrink()
              : _Column(display: second),
        ),
      ],
    );
  }

  Widget _notConfigured(BuildContext context, String message) {
    return Row(
      children: <Widget>[
        Icon(Icons.touch_app_outlined, size: 20, color: context.colors.textMuted),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(message, style: context.type.body)),
      ],
    );
  }

  Widget _loading(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: context.colors.textMuted),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text('正在获取', style: context.type.body.copyWith(color: context.colors.textSecondary)),
      ],
    );
  }
}

/// 一列 ETA：站数与距离在上、分钟在下、车号与说明垫底。
///
/// 2026-12-13 按用户要求去掉「下一班 / 再下一班」这两个标题并把主数字从
/// `etaHero`（32pt）降到 `etaInline`（20pt）：
///
/// - 掌上公交的线路页两列都不写「下一班」——左右位置本身就说明了先后，
///   标题只是把同一句话说两遍，还各占一行高度；
/// - 32pt 的「约 13 分钟」在真机上比线路名大四倍，是整屏最响的东西，
///   而用户打开线路页最想问的是「还有几站」，分钟只是它的换算结果。
///   两列并排时 20pt 仍明显重于正文，主次靠**位置**（第一列在前）区分，
///   不靠字号堆。
class _Column extends StatelessWidget {
  const _Column({required this.display});

  final EtaUnitDisplay display;

  @override
  Widget build(BuildContext context) {
    // 两行等重（掌上公交线路页的分法）：
    //   第一行 `6 站`         —— 「车还有多远」的直接答案，粗体、带档位色；
    //   第二行 `约 13 分钟 · 4.7 公里` —— 它的换算结果，常规灰字。
    // 第三行只放车号与确有依据的补充说明；上游点估计没有样本徽标。
    //
    // 之前把「站数 · 距离」拼一行、分钟单独用 `etaHero` 放大，是拿字号给
    // 换算结果加重，反而压掉了直接答案。
    final Color stopsColor = switch (display.tone) {
      EtaTone.imminent => context.colors.go,
      EtaTone.neutral => context.colors.textPrimary,
      EtaTone.muted => context.colors.textSecondary,
    };
    final String detail = <String>[
      display.headline,
      if (display.distanceText case final String distance) distance,
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (display.stopsText case final String stops)
          Text(stops, style: context.type.etaStops.copyWith(color: stopsColor)),
        Text(
          detail,
          style: context.type.caption.copyWith(color: context.colors.textSecondary),
          maxLines: 2,
        ),
        if (display.busNumber != null || display.note != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          EtaMetaLine(display: display, includeStops: false),
        ],
      ],
    );
  }
}
