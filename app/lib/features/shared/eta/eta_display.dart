// 单班 ETA 的显示组件。`docs/UI-DESIGN.md` §3.2 / §6.1 的 `shared/eta/`。
//
// 排版严格按 §5.3 的字阶：分钟数用 `etaHero`（首页大字）/ `etaInline`（行内），
// 站数用 `etaStops`，车号用 `caption`。**这里不写任何 fontSize 字面量** ——
// §6.2 规则 5 禁止，且 `architecture_test.dart` 会扫。

import 'package:flutter/material.dart';

import '../../../design_system/foundation/vocabulary.dart';
import '../../../design_system/primitives/bus_chip.dart';
import '../../../design_system/theme/theme_context.dart';
import '../../../design_system/tokens/spacing.dart';
import 'eta_formatter.dart';

/// 单班 ETA 的展示尺寸。
enum EtaDisplaySize {
  /// 首页收藏卡：40dp 大字（`etaHero`）+ 单位 + 站数/车号。
  hero,

  /// 线路详情顶部：20dp 行内（`etaInline`）。
  inline,

  /// 站点详情列表行：13dp 紧凑（`label`）。
  compact,
}

/// 把 [EtaUnitDisplay] 画出来。
///
/// 刻意**没有** `showStops` / `showBus` 这类布尔开关（§6.4 禁止布尔开关式
/// 参数）：要不要站数由 [EtaUnitDisplay.stopsText] 是否为 `null` 决定，
/// 那是数据层已经判过的事实。
class EtaDisplay extends StatelessWidget {
  const EtaDisplay({
    required this.display,
    this.size = EtaDisplaySize.hero,
    this.indicator,
    super.key,
  });

  /// 显示模型（`formatEtaUnit` 的产物）。
  final EtaUnitDisplay display;

  /// 尺寸。
  final EtaDisplaySize size;

  /// 车号前面那点东西（如一个小圆点/车图标）。`null` 就不画。
  final Widget? indicator;

  @override
  Widget build(BuildContext context) {
    final Color valueColor = switch (display.tone) {
      EtaTone.imminent => context.colors.go,
      EtaTone.neutral => context.colors.textPrimary,
      EtaTone.muted => context.colors.textSecondary,
    };

    return Semantics(
      label: display.semanticLabel,
      // 关掉子节点语义：否则读屏会把「6」「分钟」「3」「站」逐段念一遍，
      // 而上面已经给了一句完整的人话。
      excludeSemantics: true,
      child: switch (size) {
        EtaDisplaySize.hero => _hero(context, valueColor),
        EtaDisplaySize.inline => _inline(context, valueColor),
        EtaDisplaySize.compact => _compact(context, valueColor),
      },
    );
  }

  Widget _hero(BuildContext context, Color valueColor) {
    // 大字**不许被截成「约 1 分…」**（用户 2026-12-11 真机截图指出）。
    // `etaHero` 是 40sp，双班卡每列只有半屏宽，「约 12 分钟」这种 6 个字符
    // 的主文案放不下，`maxLines: 1 + ellipsis` 会把结论砍掉一半。这里改成
    // 按可用宽度等比缩小（`BoxFit.scaleDown`）：能放下就用原字号，放不下就
    // 缩到刚好完整显示，**永不出现省略号**。缩放上限由 `docs/UI-DESIGN.md`
    // §5.3「etaHero 缩放上限 1.5×」约束的是系统字号放大，这里只往下缩。
    final TextStyle heroStyle = context.type.etaHero.copyWith(color: valueColor);
    return Row(
      // 放弃 baseline 对齐：`FittedBox` 不报告基线，`baseline` 会断言失败。
      // 改成底对齐，视觉上仍是「大字压底线、单位贴右上」。
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(display.headline, style: heroStyle),
          ),
        ),
        if (display.rangeText != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          Text(
            display.rangeText ?? '',
            style: context.type.etaStops.copyWith(
              color: display.tone == EtaTone.imminent
                  ? context.colors.go
                  : context.colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _inline(BuildContext context, Color valueColor) {
    return Text(
      display.headline,
      style: context.type.etaInline.copyWith(color: valueColor),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _compact(BuildContext context, Color valueColor) {
    return Text(
      display.headline,
      style: context.type.label.copyWith(color: valueColor),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// ETA 下方的辅助信息行：站数 + 车号 + 说明。
///
/// 全部为 `null` 时返回 `SizedBox.shrink()` —— 绝不渲染一个空的行高。
class EtaMetaLine extends StatelessWidget {
  const EtaMetaLine({required this.display, this.trailing, this.includeStops = true, super.key});

  /// 显示模型。
  final EtaUnitDisplay display;

  /// 是否在这一行里画站数。
  ///
  /// 默认画（站点详情、单列卡都靠它）。`EtaPairCard` 传 `false`：设计稿
  /// （`docs/UI-DESIGN.md` §4.2）把站数放在分钟**上面**当主数据，卡片自己
  /// 画那一行，这里再画就成了同一件事说两遍。
  ///
  /// 这不是「用布尔开关表达状态」——状态只有一个（display 是什么就是什么），
  /// 这里选的是同一份数据的排版位置。
  final bool includeStops;

  /// 右侧附加（如「重试」胶囊）。`null` 就不占位。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bool hasStops = includeStops && display.stopsText != null;
    // 距离与站数同属「车还有多远」，`includeStops == false` 时一起交给
    // 卡片自己画（`EtaPairCard._Column` 已经把它们拼成一行）。
    final bool hasDistance = includeStops && display.distanceText != null;
    final bool hasBus = display.busNumber != null;
    final bool hasNote = display.note != null;
    if (!hasStops && !hasDistance && !hasBus && !hasNote && trailing == null) {
      return const SizedBox.shrink();
    }
    // 用 `Wrap` 而不是一行 `Row`：车号 + 「估算，样本不足」徽标加起来比
    // 半屏宽，`Row` + `Flexible` 会把车号压成 `0…`（真机 2026-12-11
    // 248路详情页实拍）。车号是「这辆车是谁」的唯一标识，被截掉等于没有
    // （`docs/DATA-CONTRACT.md` §127 车号必须按字符串原样保留）。`Wrap`
    // 放不下时换行，不截断任何一段。
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              if (hasStops || hasDistance)
                Text(
                  <String>[
                    if (hasStops) display.stopsText ?? '',
                    if (hasDistance) display.distanceText ?? '',
                  ].join(' · '),
                  style: context.type.etaStops,
                ),
              if (hasBus) Text(display.busNumber ?? '', style: context.type.caption),
              if (hasNote) BusBadge(label: display.note ?? '', tone: Tone.warn),
            ],
          ),
        ),
        if (trailing != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          trailing ?? const SizedBox.shrink(),
        ],
      ],
    );
  }
}
