// 附近的一张站点卡（trackr 式）。
//
// 真机对照（2026-12-11 用户 m17337）：trackr 的附近每站是一张**独立圆角卡**
// —— 浅底、四周留白、站名与距离在卡内第一行、经停线路徽标在第二行，
// 点整张卡进站点详情。本项目原来是一条通栏裸行，只有一条分隔线：
// 在浅色页面底上读起来像「一张长列表」，扫读时找不到每站的边界。
//
// 为什么抽成公开组件而不是留在 `nearby_tab.dart` 里做私有类：
// 首页（`home_feed.dart`）与面板（`home_panel.dart`）都要这一种排布，
// 而两者都**不该**为了画一张卡把整个 `NearbyTab` 的状态机拖进来。
//
// 数据缺失的口径（R2）：
// - `routeNames == null` 表示「宿主没有线路目录」，**不画**徽标行；
//   画「0 条线路」是把「不知道」写成「没有」。
// - `routeNames` 为空列表是「查过了，这条站没有线路」，同样不画徽标行
//   （画空 Wrap 只会留一段无意义留白）。

import 'package:flutter/material.dart';

// `design_system` 的 `Size` 是按钮尺寸枚举，与 `dart:ui` 的几何 `Size` 同名。
// `flutter/material.dart` 已经把几何 `Size` 引进来，这里把枚举改名使用。
import '../../../design_system/design_system.dart' hide Size;
import '../../../design_system/design_system.dart' as ds show Size;
import '../../../domain/entities/direction.dart';
import '../../../domain/entities/route_direction_key.dart';
import '../../../domain/entities/stop_eta.dart';
import '../../../domain/policies/stop_transfers.dart';
import '../eta/eta_formatter.dart';
import '../route/direction_label.dart';
import '../route/route_badge.dart';
import 'nearby_eta_controller.dart';

/// 附近的一张站点卡。
class NearbyStopCard extends StatelessWidget {
  const NearbyStopCard({
    required this.name,
    required this.distanceMeters,
    required this.routeNames,
    this.platformCount = 1,
    this.servings = const <PlatformServing>[],
    this.etas = const <String, NearbyEtaState>{},
    this.expanded = false,
    this.onToggle,
    this.onTap,
    this.onOpenRoute,
    super.key,
  });

  /// 这个站台上各线路停靠的方向（`StopTransferIndex.platformServings`）。
  ///
  /// 用户 2026-12-13 第 10 条：「一个站有两个（本向、对向）甚至更多站台，
  /// 为什么不能切换对向/其它站台？」组内 `directions.length > 1` 的那些线路
  /// 会在徽标下方多出一行「248路 · 方向 X / 方向 Y」，点方向直接进那条线。
  final List<PlatformServing> servings;

  /// 点某个方向：带着**本站的站名**进那条线路的详情页。`null` 时方向行不可点。
  ///
  /// 站名由卡片自己带出去（上游 106 的站名可能带「①」这类分站标记），
  /// 上层只负责把它换算成站序。
  final void Function(String routeName, Direction direction, String stopName)? onOpenRoute;

  /// 每条线路方向此刻的 ETA（`NearbyEtaController.states`，键同
  /// `NearbyEtaTarget.key`）。
  ///
  /// 空表 = 还没有任何结果（或没有线路目录）。缺席的键一律不画 ——
  /// 附近一张卡里可能有十几个方向，全画「查询中」会把卡片变成噪声。
  /// 上游没给的数字**不填占位**（R2）：没拿到就当没有。
  final Map<String, NearbyEtaState> etas;

  /// 展开状态由附近列表按站点保存。未提供开关的独立卡片仍直接展示内容。
  final bool expanded;
  final VoidCallback? onToggle;

  /// 站名（上游原文，不截断成省略号：站名是用户判断「是不是这一站」的唯一依据）。
  final String name;

  /// 距你的直线距离，米。
  final int distanceMeters;

  /// 经停线路名（按目录顺序）。`null` = 没有线路目录，查不到。
  final List<String>? routeNames;

  /// 这一行背后的站台数（本向/对向/更多，用户 2026-12-13 第 10 条）。
  ///
  /// `1` = 单站台，不画任何「站台」提示；`>= 2` 时在站名旁标「N 个站台」，
  /// 告诉用户点进去能看到全部方向的站台（详情页按站台分组）。
  final int platformCount;

  /// 点整张卡。`null` 时卡片不可点 —— 传空实现会让「点了没反应」像页面坏了。
  final VoidCallback? onTap;

  /// 徽标最多显示几个，其余折成「+N」。
  static const int maxBadges = 5;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final List<String>? named = routeNames;
    final List<String> shown = named == null
        ? const <String>[]
        : named.take(maxBadges).toList(growable: false);
    final int hidden = named == null ? 0 : named.length - shown.length;
    // 展开时一起显示所有可用方向，不能让某条线路的回包决定另一条线路的可见性。
    final canToggle = onToggle != null && servings.any((s) => s.directions.isNotEmpty);
    final showDetails = canToggle
        ? expanded
        : etas.isNotEmpty || servings.any((s) => s.isBidirectional);
    final List<PlatformServing> directional = showDetails
        ? <PlatformServing>[
            for (final PlatformServing serving in servings)
              if (serving.directions.isNotEmpty) serving,
          ]
        : const <PlatformServing>[];

    return BusPressable(
      onTap: onTap,
      semanticLabel: <String>[
        name,
        '距你 $distanceMeters 米',
        if (platformCount > 1) '$platformCount 个站台',
        if (named != null) '经停 ${named.length} 条线路：${named.join('、')}',
        if (onTap != null) '查看经停线路',
      ].join('，'),
      borderRadius: AppRadiiShape.allMd,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        decoration: BoxDecoration(
          // `surfaceMuted` 是「次级容器」语义（§5.1），在 `bg` 上略深一档，
          // 正是 trackr 那张卡的关系。用 `surface`（纯白）会与页面底同色，
          // 卡边就看不出来了。
          color: colors.surfaceMuted,
          borderRadius: AppRadiiShape.allMd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        name,
                        style: context.type.bodyStrong.copyWith(color: colors.textPrimary),
                      ),
                      if (platformCount > 1)
                        BusBadge(
                          label: '$platformCount 个站台',
                          tone: Tone.neutral,
                          size: ds.Size.small,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '$distanceMeters 米',
                  style: context.type.caption.copyWith(color: colors.textMuted),
                ),
                if (canToggle) ...[
                  const SizedBox(width: AppSpacing.xs),
                  BusPressable(
                    semanticLabel: '${expanded ? '收起' : '展开'}$name的线路',
                    excludeSemantics: true,
                    onTap: onToggle,
                    child: Text(
                      expanded ? '收起' : '展开',
                      style: context.type.label.copyWith(color: colors.ink),
                    ),
                  ),
                ],
              ],
            ),
            // 徽标行**只在没有方向行时**才画（2026-12-15 用户：「你不觉得这很多余吗？」
            // —— 方向行里每条线路已经带了自己的 `RouteBadge`，再在上面铺一排
            // 同样的徽标就是把同一批线路名写两遍）。
            //
            // 两者信息量并不对等：徽标行只能说「这些线停这站」，方向行还说
            // 「往哪开」并且可点。所以有方向行时以方向行为准，徽标行整体让位；
            // 没有方向行（附近一行只查到线路名、或整张卡的线路都是单向）时
            // 徽标行仍是唯一的线路清单，保留。
            if (directional.isEmpty && shown.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              // 用 Wrap 而不是 Row：真机 360dp 宽、5 个徽标加「+N」实测溢出
              // 105 px（`RenderFlex overflowed`）。设计稿要的是「最多 5 个 + N」，
              // 没说必须挤在一行 —— 挤不下时折到第二行，比截掉半个徽标都更可读。
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  for (final String routeName in shown)
                    RouteBadge(routeName: routeName, compact: true),
                  if (hidden > 0)
                    Text('+$hidden', style: context.type.caption.copyWith(color: colors.textMuted)),
                ],
              ),
            ],
            // 方向行（用户第 10 条 + 2026-12-15 第 3 条）：**每条线路都摊**，
            // 不再只摊双方向的 —— 一半有一半没有会让人以为界面坏了。
            if (directional.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              for (final PlatformServing serving in directional)
                _DirectionLine(
                  serving: serving,
                  stopName: name,
                  onOpenRoute: onOpenRoute,
                  etas: etas,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 一行「248路 往 X / 往 Y」：同一站台上一条线路的两个方向。
class _DirectionLine extends StatelessWidget {
  const _DirectionLine({
    required this.serving,
    required this.stopName,
    required this.onOpenRoute,
    required this.etas,
  });

  final PlatformServing serving;
  final String stopName;
  final void Function(String routeName, Direction direction, String stopName)? onOpenRoute;
  final Map<String, NearbyEtaState> etas;

  /// 这一方向此刻的 ETA 文案（`6 分钟` / `小于 1 分钟` / `等待发车` /
  /// `暂无预测`），没有就 `null`。
  ///
  /// **只认 `available` 与 `notDeparted`/`noPrediction` 这三类真实答案**：
  /// 还没查回来（`NearbyEtaPending`）与查失败（`NearbyEtaFailed`）都返回
  /// `null` —— 卡片上画「查询中」会让十几条方向行一起闪字，画「暂无预测」
  /// 则把「我不知道」说成「没有车」（R2）。失败原因在站点详情页说。
  String? _etaTextFor(Direction direction) {
    final int index = serving.directions.indexOf(direction);
    if (index < 0 || index >= serving.stationIndexes.length) return null;
    final int stationIndex = serving.stationIndexes[index];
    if (stationIndex < 0) return null;
    final NearbyEtaState? state =
        etas['${RouteDirectionKey(routeName: serving.routeName, direction: direction).value}#$stationIndex'];
    if (state is! NearbyEtaKnown) return null;
    final StopEta eta = state.eta;
    if (eta.estimates.isNotEmpty) {
      // 复用 `docs/ETA.md` §3.2 的取整与置信度规则，这里不自己拼分钟数
      //（`formatEtaUnit` 是纯函数，文案与配色档位都由它定）。
      return formatEtaUnit(eta.estimates.first).headline;
    }
    return switch (eta.availability) {
      // 「等待发车」不是「没有数据」：上游此时 hasReal 仍为 1（R2）。
      EtaAvailability.notDeparted => '等待发车',
      EtaAvailability.noPrediction => '暂无预测',
      EtaAvailability.available => null,
    };
  }

  /// 方向文案用终点站名（`direction_label.dart`）：106 的站台记录只给站名与
  /// 坐标，所以两个方向的终点站从站表末站取。上游没给终点站时退回
  /// 「方向未知」—— 不编一个「上行/下行」（R2）。
  ///
  /// 行内用**紧凑档**「往 X」而不是「方向 X」：真机 2026-12-14 一张卡里
  /// 两条「方向 长江路地铁站」各占一行，把卡片撑到 230dp 且读起来像两段
  /// 独立内容；改成「往 X」后同一行放得下两个方向，徽标与方向的关系也更清楚。
  String _labelOf(Direction direction) {
    final int index = serving.directions.indexOf(direction);
    if (index < 0 || index >= serving.terminuses.length) {
      return directionTowardShortLabel(null);
    }
    return directionTowardShortLabel(serving.terminuses[index]);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final bool canOpen = onOpenRoute != null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        // 顶端对齐而不是居中：两个方向的文案都长时 `Wrap` 会各占一行，
        // 居中会让线路徽标落在两行**中间**（真机 2026-12-14：看起来像
        // 「方向 洛平公交枢纽」浮在徽标上面、徽标自己单独一行）。
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          RouteBadge(routeName: serving.routeName, compact: true),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            // `LayoutBuilder` + `ConstrainedBox`：`Wrap` 给子项的宽度约束是
            // **无界**的，所以里面那个 `Row(mainAxisSize: min)` 里的 `Text`
            // 永远「放得下」，长终点站名（实测「龙里新客运站（龙里北…」）
            // 就一路撑到卡片外 —— 真机 2026-12-15 报 `RIGHT OVERFLOWED BY 25
            // PIXELS`。把每个方向的可用宽度钉到本行的剩余宽度，`Flexible`
            // 才真的会去省略。
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                return Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: <Widget>[
                    for (final Direction direction in serving.directions)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                        child: BusPressable(
                          semanticLabel: canOpen
                              ? '${serving.routeName} ${_labelOf(direction)}，查看这条线路'
                              : '${serving.routeName} ${_labelOf(direction)}',
                          onTap: canOpen && onOpenRoute != null
                              ? () => onOpenRoute!(serving.routeName, direction, stopName)
                              : null,
                          borderRadius: AppRadiiShape.allSm,
                          // 行内次级操作：`minSize` 取 0，高度由 padding 决定。
                          // 默认的 48 会让「一个方向一行」的两个方向各占 48dp，
                          // 真机 2026-12-14 一张卡被撑到 230dp，看起来像排版坏了。
                          minSize: 0,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    _labelOf(direction),
                                    // 终点站名可以很长（「贵阳北站④站台下客点」）。
                                    // 一行放不下就省略 —— 点进去能看到完整站表，
                                    // 而撑破卡片会把整张卡的排版都毁掉。
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.caption.copyWith(
                                      color: canOpen ? colors.ink : colors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (_etaTextFor(direction) case final String eta) ...<Widget>[
                                  const SizedBox(width: AppSpacing.xs),
                                  // 多方向并排时让时间略强于方向，但小于站名。
                                  Text(
                                    eta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.label.copyWith(
                                      fontFeatures: context.type.caption.fontFeatures,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ],
                                if (canOpen) ...<Widget>[
                                  const SizedBox(width: 2),
                                  Icon(Icons.chevron_right, size: 14, color: colors.ink),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
