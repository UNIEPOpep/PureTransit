// 站序轨线。`docs/UI-DESIGN.md` §4.2 / D6。
//
// 职责边界：本组件只负责**画**。位置换算、过期判定、车号联动全部在
// `rail_model.dart` 的纯函数里完成并有单测；这里拿到的 [RailModel] 已经是
// 结论。这样画错线不会和数据判断错混在一起排查。
//
// 只接收显示模型（§6.4「领域复合组件只接收显示模型」），不 import `data/`。
//
// 朝向默认**横向**（D6：「正常字号默认横向」）。纵向不是「更好的样子」，而是
// 大字/读屏下的降级形态：横向的站名是竖排单字，字号一大就撑破列宽，所以
// 强制纵向。什么时候强制、用户选过的记不记得住，全部在
// `rail_orientation.dart` 的纯函数里决定，本文件不自己判断。

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/design_system.dart';
import '../../../domain/entities/metro_link.dart';
import '../../../domain/entities/road_traffic.dart';
import 'rail_model.dart';
import 'rail_orientation.dart';

// 朝向枚举只有一个出口：决策层（`rail_orientation.dart`）定义，这里 re-export
// 给既有调用点。两份枚举迟早会在某次改动里对不上。
export 'rail_orientation.dart' show RailOrientation;

/// 站序轨线。
///
/// [onStopTap] 用于切换候车站；[onStopLongPress] 用于打开该站的收藏菜单。
/// 两者都为 null 时站点行不可点（但仍可读屏读出站名）。
class RouteRail extends StatelessWidget {
  const RouteRail({
    required this.model,
    this.orientation = RailOrientation.horizontal,
    this.onStopTap,
    this.onStopLongPress,
    super.key,
  });

  /// 显示模型。
  final RailModel model;

  /// 朝向。默认横向（D6）。
  final RailOrientation orientation;

  /// 点站点行。参数是 **0 基站序**。
  final ValueChanged<int>? onStopTap;

  /// 长按站点行。参数是 **0 基站序**。
  final ValueChanged<int>? onStopLongPress;

  @override
  Widget build(BuildContext context) {
    if (model.stations.isEmpty) {
      // 空站表不是「加载中」，是「这条线路方向没有站点数据」。不画骨架，
      // 因为骨架会让人以为马上有内容。
      return const BusEmpty(
        icon: Icon(Icons.route_outlined),
        title: '没有站点数据',
        description: '该方向的站序尚未获取到，稍后重试。',
      );
    }
    return switch (orientation) {
      RailOrientation.vertical => _VerticalRail(
        model: model,
        onStopTap: _tapWithFeedback,
        onStopLongPress: onStopLongPress,
      ),
      RailOrientation.horizontal => LayoutBuilder(
        builder: (context, constraints) => _HorizontalRail(
          viewportWidth: constraints.maxWidth,
          model: model,
          onStopTap: _tapWithFeedback,
          onStopLongPress: onStopLongPress,
        ),
      ),
    };
  }

  /// 点站切换候车站时给一次选择触感（`docs/UI-DESIGN.md` §4.2「交互」）。
  ///
  /// 触感落在**这一层**而不是各个绘制组件里：横向和纵向两种轨线都要有，
  /// 各写一份迟早只剩一种有。长按不加触感 —— 长按本身会有系统级的重按反馈，
  /// 再叠一次会让人以为点错了。
  ///
  /// 失败不处理：触感不是数据，设备没有振动马达时 `HapticFeedback` 静默走空，
  /// 这不是错误（R10 要求的是「不得静默失败」，不是「不得调用可能无效果的系统能力」）。
  void _tapWithFeedback(int index) {
    unawaited(HapticFeedback.selectionClick());
    onStopTap?.call(index);
  }
}

class _VerticalRail extends StatelessWidget {
  const _VerticalRail({required this.model, this.onStopTap, this.onStopLongPress});

  final RailModel model;
  final ValueChanged<int>? onStopTap;
  final ValueChanged<int>? onStopLongPress;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < model.stations.length; i++)
          _StationRow(
            station: model.stations[i],
            isFirst: i == 0,
            isLast: i == model.stations.length - 1,
            upperTraffic: i == 0 ? RoadTraffic.unknown : model.trafficAt(i - 1),
            lowerTraffic: i == model.stations.length - 1 ? RoadTraffic.unknown : model.trafficAt(i),
            vehicles: _vehiclesInRow(i),
            // 上一行与下一行的车辆画在区间里：区间 [i, i+1] 的车挂在
            // 第 i 行底下（视觉上正好在两根站点圆点之间）。
            segmentVehicles: _vehiclesInSegment(i),
            // 位置不可用的车（过期 / 区间未知）不画在轨线上，但**必须**在
            // 某一行出现并说明原因 —— 否则「位置消失」会连车一起消失，
            // 用户会以为这班车不存在了（§4.2 / DATA-CONTRACT §7.2）。
            // 统一挂在候车站那一行，没有候车站时挂首行。
            unplacedVehicles: i == (model.boardingIndex ?? 0)
                ? _unplacedVehicles
                : const <RailVehicle>[],
            onTap: onStopTap == null ? null : () => onStopTap!(i),
            onLongPress: onStopLongPress == null ? null : () => onStopLongPress!(i),
          ),
      ],
    );
  }

  /// 有车但位置不可用（过期 / 区间未知 / 站序越界）。
  List<RailVehicle> get _unplacedVehicles => <RailVehicle>[
    for (final RailVehicle vehicle in model.vehicles)
      if (vehicle.placement == null) vehicle,
  ];

  /// 正好停在站上的车。
  List<RailVehicle> _vehiclesInRow(int index) => <RailVehicle>[
    for (final RailVehicle vehicle in model.vehicles)
      if (vehicle.placement case RailAtStop(:final int stationIndex) when stationIndex == index)
        vehicle,
  ];

  /// 落在 [index, index+1] 区间里的车。
  List<(RailVehicle, double?)> _vehiclesInSegment(int index) => <(RailVehicle, double?)>[
    for (final RailVehicle vehicle in model.vehicles)
      if (vehicle.placement case final RailVehiclePlacement placement
          when _segmentIndex(placement) == index)
        (vehicle, _segmentRatio(placement)),
  ];

  static int? _segmentIndex(RailVehiclePlacement placement) => switch (placement) {
    RailInSegment(:final int fromIndex) => fromIndex,
    RailUnknownInSegment(:final int fromIndex) => fromIndex,
    RailAtStop() => null,
  };

  static double? _segmentRatio(RailVehiclePlacement placement) => switch (placement) {
    // 区间内位置未知时画在中点并**不宣称**精确（读屏已说明）。
    RailInSegment(:final double ratio) => ratio,
    RailUnknownInSegment() => null,
    RailAtStop() => null,
  };
}

class _StationRow extends StatelessWidget {
  const _StationRow({
    required this.station,
    required this.isFirst,
    required this.isLast,
    required this.upperTraffic,
    required this.lowerTraffic,
    required this.vehicles,
    required this.segmentVehicles,
    required this.unplacedVehicles,
    this.onTap,
    this.onLongPress,
  });

  final RailStation station;
  final bool isFirst;
  final bool isLast;

  /// 这一站**上方**那一段的路况（第 i-1 站 → 第 i 站）。首站无意义。
  final RoadTraffic upperTraffic;

  /// 这一站**下方**那一段的路况（第 i 站 → 第 i+1 站）。末站无意义。
  final RoadTraffic lowerTraffic;
  final List<RailVehicle> vehicles;
  final List<(RailVehicle, double?)> segmentVehicles;
  final List<RailVehicle> unplacedVehicles;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final AppTypography type = context.type;
    final RailTrafficColors trafficColors = RailTrafficColors.from(colors);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          label: station.semanticLabel,
          button: onTap != null || onLongPress != null,
          // 合并站名时也排除了内部按钮的动作，须把它们交给同一个读屏节点。
          onTap: onTap,
          onLongPress: onLongPress,
          excludeSemantics: true,
          child: BusPressable(
            onTap: onTap,
            onLongPress: onLongPress,
            semanticLabel: station.semanticLabel,
            child: SizedBox(
              height: AppSizes.minTouchTarget,
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 28,
                    child: CustomPaint(
                      painter: _RailMarkerPainter(
                        dotColor: station.isBoarding ? colors.ink : colors.surface,
                        ringColor: station.isBoarding ? colors.ink : colors.borderStrong,
                        fillColor: station.isBoarding ? colors.ink : colors.surface,
                        upperLineColor: trafficColors.of(upperTraffic),
                        lowerLineColor: trafficColors.of(lowerTraffic),
                        isFirst: isFirst,
                        isLast: isLast,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      station.name,
                      style: station.isBoarding ? type.railStopActive : type.railStop,
                      // 纵向轨线一行一套站名，容得下整名；不再单行截断
                      // （用户 2026-12-11：「站点你打省略号给谁看？」）。
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (station.etaLabel case final String label) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    Text(label, style: type.caption),
                  ],
                  // 地铁换乘标志（掌上公交的样式：站名后跟官方线色小方块）。
                  // 最多画 2 条，再多会把整行挤爆；第 3 条起由读屏文案兜底
                  // （`semanticLabel` 里已列出全部可换乘线）。
                  if (station.metroLinks.isNotEmpty) ...<Widget>[
                    const SizedBox(width: AppSpacing.xs),
                    Wrap(
                      spacing: 2,
                      runSpacing: 2,
                      children: <Widget>[
                        for (final MetroLink metro in station.metroLinks.take(2))
                          MetroBadge(metroLine: metro.metroLine, hexColor: metro.metroColor),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (segmentVehicles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final (RailVehicle vehicle, double? ratio) in segmentVehicles)
                  _SegmentVehicle(vehicle: vehicle, ratio: ratio),
              ],
            ),
          ),
        if (vehicles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final RailVehicle vehicle in vehicles) _AtStopVehicle(vehicle: vehicle),
              ],
            ),
          ),
        if (unplacedVehicles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final RailVehicle vehicle in unplacedVehicles)
                  _UnplacedVehicle(vehicle: vehicle),
              ],
            ),
          ),
      ],
    );
  }
}

/// 站上的车辆标记：一个小圆 + 车号。
/// 轨线上的车辆标记：一个小车图标。
///
/// **为什么不是车号文字**（2026-12-11 真机修）：车号是 8 个字符的串
/// （`贵A12345`），几辆车挨在一起就把整行占满、站名被挤掉；而「这辆车在哪」
/// 本来靠**位置**读（挂在哪个站上、落在哪个区间），车号对「还要等多久」没有
/// 帮助。车号挪进 [Tooltip]：长按能看到，平时不占版面。
///
/// 车号为空时**不画 Tooltip**：`Tooltip(message: '')` 长按会弹一个白框，
/// 比没有更糟。上游确实可能不给车号（`docs/DATA-CONTRACT.md` §6.1）。
class _VehicleGlyph extends StatelessWidget {
  const _VehicleGlyph({required this.vehicle});

  final RailVehicle vehicle;

  static const double _iconSize = 18;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    // 开过候车站的车用弱化色，与父级的 Opacity 叠加也不至于看不见。
    final Color color = vehicle.hasPassedBoarding ? colors.textSecondary : colors.textPrimary;
    final Icon glyph = Icon(Icons.directions_bus, size: _iconSize, color: color);
    final String number = vehicle.busNumber;
    if (number.isEmpty) {
      return glyph;
    }
    return Tooltip(message: number, child: glyph);
  }
}

class _AtStopVehicle extends StatelessWidget {
  const _AtStopVehicle({required this.vehicle});

  final RailVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Semantics(
        label: vehicle.semanticLabel,
        excludeSemantics: true,
        child: Opacity(
          // 已经开过候车站的车弱化，表示「这班你不用等了」。
          opacity: vehicle.hasPassedBoarding ? 0.45 : 1,
          child: Row(
            children: <Widget>[
              _RankChip(rank: vehicle.etaRank),
              const SizedBox(width: AppSpacing.xs),
              _VehicleGlyph(vehicle: vehicle),
            ],
          ),
        ),
      ),
    );
  }
}

/// 区间里的车辆标记：一条竖向短线段画在区间比例位置。
class _SegmentVehicle extends StatelessWidget {
  const _SegmentVehicle({required this.vehicle, required this.ratio});

  final RailVehicle vehicle;

  /// `null` = 区间内位置未知，画在中点。
  final double? ratio;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Semantics(
        label: vehicle.semanticLabel,
        excludeSemantics: true,
        child: Opacity(
          opacity: vehicle.hasPassedBoarding ? 0.45 : 1,
          child: Row(
            children: <Widget>[
              _RankChip(rank: vehicle.etaRank),
              const SizedBox(width: AppSpacing.xs),
              _VehicleGlyph(vehicle: vehicle),
              if (ratio == null) ...<Widget>[
                const SizedBox(width: AppSpacing.xs),
                Text('位置示意', style: context.type.caption),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 有车辆但位置不可用。**不能省略这一行**：只让车消失而不说明原因，
/// 用户无从判断是「车开走了」还是「数据断了」。
class _UnplacedVehicle extends StatelessWidget {
  const _UnplacedVehicle({required this.vehicle});

  final RailVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Semantics(
        label: vehicle.semanticLabel,
        excludeSemantics: true,
        child: Row(
          children: <Widget>[
            _RankChip(rank: vehicle.etaRank),
            const SizedBox(width: AppSpacing.xs),
            Text(
              vehicle.busNumber == '' ? '位置不可用' : '${vehicle.busNumber} · 位置不可用',
              style: context.type.caption.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// ①/② 与 ETA 两栏联动。没有序号时不占位（§4.2「匹配不到就不做联动」）。
class _RankChip extends StatelessWidget {
  const _RankChip({required this.rank});

  final int? rank;

  @override
  Widget build(BuildContext context) {
    return switch (rank) {
      1 => const BusBadge(label: '①', tone: Tone.neutral, size: Size.small),
      2 => const BusBadge(label: '②', tone: Tone.neutral, size: Size.small),
      _ => const SizedBox.shrink(),
    };
  }
}

/// 横向轨线（D6 的默认形态）。`docs/UI-DESIGN.md` §4.2 的图：
///
/// ```
///      [① A1234]     [② 5678]
/// ──●──›──●──›──●──›──◎═══●┄┄●┄┄
///   9    10    11    12   13  14
///   大   喷    市    明
///   营   水    西    秀  候车中
///   路   池    路    宾馆
/// ```
///
/// 与纵向版的差别不只是旋转：横向要在一屏里同时给出**站序、站名、车辆位置、
/// 上游/下游分界**，所以每个站点列是「圆点 + 站序 + 竖排站名」三层，车辆挂在
/// 圆点上方（站上）或两个圆点之间（区间里）。
///
/// 为什么站名竖排：横向空间有限，横排站名会被省略号截断成「大…」，而站名
/// 恰恰是用户用来确认「是不是这站」的信息。竖排每字一行，窄列也能读全。
class _HorizontalRail extends StatefulWidget {
  const _HorizontalRail({
    required this.viewportWidth,
    required this.model,
    this.onStopTap,
    this.onStopLongPress,
  });

  final double viewportWidth;
  final RailModel model;
  final ValueChanged<int>? onStopTap;
  final ValueChanged<int>? onStopLongPress;

  @override
  State<_HorizontalRail> createState() => _HorizontalRailState();
}

class _HorizontalRailState extends State<_HorizontalRail> {
  // 首次进入已有候车站时，首帧就落在该站，不等下一次换站或从起点滑过来。
  // 同方向刷新复用控制器，不从页面缓存恢复其它方向的偏移。
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _offsetFor(widget.model.boardingIndex, widget.viewportWidth),
    keepScrollOffset: false,
  );

  double _offsetFor(int? index, double viewport) {
    if (index == null) return 0;
    final double width =
        widget.model.stations.length * _columnWidth + 2 * horizontalRailContentInset;
    if (width <= viewport) return 0;
    return (horizontalRailCenterX(index, _columnWidth) - viewport / 2).clamp(0.0, width - viewport);
  }

  @override
  void didUpdateWidget(covariant _HorizontalRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final int? next = widget.model.boardingIndex;
    final int? previous = oldWidget.model.boardingIndex;
    if (next != null && next != previous) {
      // 等这一帧布局完成再滚：`_scroll` 还没 attach 时 `hasClients` 为 false，
      // 直接 jumpTo 会抛。
      WidgetsBinding.instance.addPostFrameCallback((_) => _centerOn(next));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 把第 [index] 站滚到视口中线。
  ///
  /// 不做「滚到刚好可见」：刚好可见时该站贴在最边上，站名是竖排的，
  /// 贴边会只剩半列可读。居中还能顺带看到前后各一站，用户能确认自己点对了。
  void _centerOn(int index) {
    if (!mounted || widget.model.boardingIndex != index || !_scroll.hasClients) return;
    _scroll.animateTo(
      _offsetFor(index, _scroll.position.viewportDimension),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  /// 横向内容宽度：每站一列，列宽固定，站点多了横向滚动。
  ///
  /// 固定列宽而不是 `IntrinsicWidth`：后者要在每一帧做一次 O(站数) 的布局
  /// 计算，383 站的线路会明显卡；而且站名长度差异极大（「市政府」vs
  /// 「贵阳北站①站台(BRT)」），自适应会让圆点间距忽大忽小，反而看不出等距。
  ///
  /// 2026-12-13 由 64 加到 72：地铁换乘标志改成贴在站名**右侧**以后，
  /// 一列里要并排放「竖排站名（约 16dp）+ 标志（约 44dp）」，64dp 会把
  /// 标志挤到站名下面换行，又变回原来那种散落的排法。
  static const double _columnWidth = 72;

  @override
  Widget build(BuildContext context) {
    final RailModel model = widget.model;
    final AppColors colors = context.colors;
    final double contentWidth = model.stations.length * _columnWidth;
    // 位置不可用的车（过期 / 区间未知 / 站序越界）**必须**有一行说明：
    // 只让车消失而不说原因，用户会以为这班车不存在了（§4.2 / DATA-CONTRACT §7.2）。
    final List<RailVehicle> unplaced = <RailVehicle>[
      for (final RailVehicle vehicle in model.vehicles)
        if (vehicle.placement == null) vehicle,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: _railHeight(context),
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: horizontalRailContentInset),
            child: SizedBox(
              width: contentWidth,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  // 底层：整条轨道线 + 圆点。画在一张 canvas 上，避免每个站点
                  // 各自画一段导致连接处出现 1px 缝。
                  Positioned.fill(
                    left: -horizontalRailContentInset,
                    child: CustomPaint(
                      painter: _HorizontalRailPainter(
                        stationCount: model.stations.length,
                        columnWidth: _columnWidth,
                        boardingIndex: model.boardingIndex,
                        traffic: model.traffic,
                        trafficColors: RailTrafficColors.from(colors),
                        boardingColor: colors.ink,
                        surfaceColor: colors.surface,
                        borderColor: colors.borderStrong,
                      ),
                    ),
                  ),
                  // 站点列：站序 + 竖排站名 + 点击区。左内边距抵消滚动容器的
                  // 水平 padding，让第 0 列的圆心正好落在 `_columnWidth / 2`。
                  //
                  // `crossAxisAlignment: start` 是必需的：每一列的内容高度不同
                  // （站名长短、有无地铁标志），默认的 center 会让各列按自身高度
                  // 居中 —— 站在同一条轨道上，站名却高低起伏（2026-12-12 用户
                  // 原话「高低起伏的，你要做什么？为什么人家不会？」）。顶对齐后
                  // 圆点那一行常驻同一 y，站名一律从同一个基线往下长。
                  Positioned.fill(
                    left: -horizontalRailContentInset,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (int i = 0; i < model.stations.length; i++)
                          _HorizontalStationColumn(
                            // 测试要能按站读数这一列的文字（站序 + 竖排字素），
                            // 逐字竖排后 `find.text(完整站名)` 不再命中任何控件。
                            key: railStationColumnKey(i),
                            index: i,
                            station: model.stations[i],
                            width: _columnWidth,
                            onTap: widget.onStopTap == null ? null : () => widget.onStopTap!(i),
                            onLongPress: widget.onStopLongPress == null
                                ? null
                                : () => widget.onStopLongPress!(i),
                          ),
                      ],
                    ),
                  ),
                  // 车辆标记：**按真实位置叠在轨线上**，而不是钉在某一列的列顶。
                  //
                  // 2026-12-11 真机缺陷：原来的做法是「把车标签塞进有车那一列的
                  // 顶部 18dp 槽」，于是车永远停在列顶、和它所在的两站中间对不上
                  // （用户原话「错位的车辆图标」）；而且区间里的车（`RailInSegment`）
                  // 在横向轨线上**根本没画**。
                  // 现在：站上的车放在该站圆点正上方，区间里的车按 `ratio` 落在
                  // 两站圆心之间的插值位置 —— 与纵向版 `_SegmentVehicle` 同一口径。
                  for (final (RailVehicle vehicle, double x) in _vehicleMarkers())
                    Positioned(
                      // x 对应车本身的中心，不能把旁边的 ETA 排名也算进去。
                      left: x - horizontalRailContentInset - _VehicleGlyph._iconSize / 2,
                      top: 0,
                      child: _HorizontalVehicleTag(vehicle: vehicle),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (unplaced.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sm, top: AppSpacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final RailVehicle vehicle in unplaced) _UnplacedVehicle(vehicle: vehicle),
              ],
            ),
          ),
      ],
    );
  }

  /// 轨线总高：车辆标签 + 圆点 + 站序 + ETA 文案 + 站名（竖排占几行）。
  ///
  /// 站名高度**按本模型里最长站名实算**：写死一个值迟早被长站名撑出
  /// `RenderFlex overflow`；反过来，全是「市政府」这种短站名的线路不该白占
  /// 两三行高度。
  ///
  /// 竖排自 2026-12-13 起**单列**（见 `verticalNameGlyphs`），行数 = 字素数，
  /// 上限 [maxVerticalRailRows]。这里按同一套规则算行数，否则算出来的高度和
  /// 实际渲染对不上（长站名会被撑出 `RenderFlex overflow`）。
  double _railHeight(BuildContext context) {
    final double scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    int nameLines = 1;
    for (final RailStation station in widget.model.stations) {
      final int lines = verticalNameGlyphs(station.name).length;
      if (lines > nameLines) {
        nameLines = lines;
      }
    }
    // 地铁换乘标志现在**贴在站名右侧**（掌上公交的做法），与站名同一行、
    // 不再占站名下方的独立行高 —— 所以这里不加 metroLines 的高度。
    // 唯一要多留的是「站名 + 标志」那一行里标志比字宽：列宽 64dp 里
    // 站名一列约 16dp，标志约 44dp，两者并排仍放得下。
    return 18 + 18 + 18 + 16 + nameLines * 18 * scale.clamp(1.0, 1.3) + AppSpacing.md;
  }

  /// 每个可定位的车辆 → 它在轨线横轴上的坐标（栈局部坐标，与 painter 同口径）。
  ///
  /// - 站上（`RailAtStop`）：该站圆心 `centerX(index)`。同站多车时左右各让一点，
  ///   免得图标叠成一坨。
  /// - 区间内（`RailInSegment`）：在相邻两圆心之间按 `ratio` 线性插值。
  /// - 区间内位置未知（`RailUnknownInSegment`）：画在区间中点，但读屏文案已说明
  ///   是示意（与纵向版一致，不假装精确）。
  ///
  /// 过期 / 区间越界的车 `placement == null`，不在这里出现 —— 它们由下方
  /// `unplaced` 说明行承担（R2：不把「不知道」画成一个看似精确的位置）。
  List<(RailVehicle, double)> _vehicleMarkers() {
    final List<(RailVehicle, double)> markers = <(RailVehicle, double)>[];
    // 同站多车时的横向错位量（一半列宽以内）。
    const double sameStationStep = 14;
    final Map<int, int> perStationCount = <int, int>{};
    double centerX(int index) => horizontalRailCenterX(index, _columnWidth);
    for (final RailVehicle vehicle in widget.model.vehicles) {
      switch (vehicle.placement) {
        case RailAtStop(:final int stationIndex):
          if (stationIndex < 0 || stationIndex >= widget.model.stations.length) {
            continue;
          }
          final int nth = perStationCount[stationIndex] ?? 0;
          perStationCount[stationIndex] = nth + 1;
          // 0 → 居中；1 → 左让半步；2 → 右让半步；再多按同一模式继续。
          final double offset = nth == 0
              ? 0
              : (nth.isOdd ? -1 : 1) * ((nth + 1) ~/ 2).toDouble() * sameStationStep;
          markers.add((vehicle, centerX(stationIndex) + offset));
        case RailInSegment(:final int fromIndex, :final double ratio):
          if (fromIndex < 0 || fromIndex + 1 >= widget.model.stations.length) {
            continue;
          }
          final double from = centerX(fromIndex);
          final double to = centerX(fromIndex + 1);
          markers.add((vehicle, from + ratio.clamp(0.0, 1.0) * (to - from)));
        case RailUnknownInSegment(:final int fromIndex):
          if (fromIndex < 0 || fromIndex + 1 >= widget.model.stations.length) {
            continue;
          }
          markers.add((vehicle, (centerX(fromIndex) + centerX(fromIndex + 1)) / 2));
        case null:
          break;
      }
    }
    return markers;
  }
}

/// 横向轨线里的一站：车辆标签（上）+ 站序 + 竖排站名。
class _HorizontalStationColumn extends StatelessWidget {
  const _HorizontalStationColumn({
    required this.index,
    required this.station,
    required this.width,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  /// 本列的 0 基站序（只用于给子控件生成稳定 key）。
  final int index;
  final RailStation station;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final AppTypography type = context.type;
    // 站名**逐字竖排**（用户 2026-12-12：「站名给我改成逐字竖排」）。
    // 掌上公交与 trackr 的横向轨线都是竖排单字，横排折行会让相邻两站的站名
    // 在视觉上连成一片，看不出哪几个字属于哪一站。
    //
    // 单列到底、超长省略中间（见 `verticalNameGlyphs`）。读屏文案用的是完整
    // 站名，不受省略影响。
    final List<String> glyphs = verticalNameGlyphs(station.name);
    return SizedBox(
      width: width,
      child: Semantics(
        label: station.semanticLabel,
        button: onTap != null || onLongPress != null,
        // 只读一次完整站名，同时保留换站与长按操作。
        onTap: onTap,
        onLongPress: onLongPress,
        excludeSemantics: true,
        child: BusPressable(
          onTap: onTap,
          onLongPress: onLongPress,
          semanticLabel: station.semanticLabel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // 车辆标记区：**留空占位**。真正的车辆标记由父级 Stack 按真实
              // 位置（站上 / 区间比例处）叠画 —— 不再钉在某一列列顶，否则
              // 区间里的车会显示在错误的站上方（2026-12-11 真机缺陷）。
              const SizedBox(height: 18),
              // 圆点由 painter 画在这 18dp 区域的正中（`_centerY = 18 + 9`）。
              const SizedBox(height: 18),
              Text(
                '${station.sequence}',
                key: railStationSequenceKey(index),
                style: type.railStop.copyWith(
                  color: station.isBoarding ? context.colors.ink : context.colors.textMuted,
                ),
              ),
              // ETA 短文案（如「6 分钟」）。横向也必须显示：用户看轨线就是为了
              // 知道「还有几站/几分钟」，只给站名等于把结论拿掉。
              if (station.etaLabel case final String eta)
                Text(eta, maxLines: 1, overflow: TextOverflow.clip, style: type.caption),
              const SizedBox(height: AppSpacing.xs),
              // 站名 + 地铁换乘标志**同一行并排**（掌上公交的做法，用户
              // 2026-12-13：「地铁标志贴站名右侧」）。
              //
              // 之前标志挂在站名下方，于是「轨道甘荫塘站」的 3 号线红块落在
              // 第 6 行、相邻「甘荫塘（广东…医院）」没有标志 —— 整排看下来
              // 标志是散落的，读者对不上它属于哪一站。并排之后标志永远紧贴
              // 自己那一站的站名，扫一眼就知道哪站能换乘。
              //
              // 站名一列（`mainAxisSize.min`），标志列在右侧；用
              // `crossAxisAlignment.start` 让标志从站名第一行开始，而不是
              // 垂直居中到一个 10 行的长站名中间。
              //
              // 标志**不占横向宽**（2026-12-13 真机缺陷）：先前它参与 Row 的
              // 居中计算，于是带换乘标志的站，站名整体被向左挤半枚徽标，而
              // 上方的站序数字仍居中在列宽正中 —— 一行里数字压在站名右边半
              // 个字上，看着就是没对齐。改成零宽占位 + 向右溢出绘制后，Row
              // 只剩站名，站名、站序、ETA 三者共用同一条中轴。
              Row(
                key: railStationNameKey(index),
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final String glyph in glyphs)
                        // 括号类符号在竖排里要旋转 90°（见 [verticalRotatedGlyphs]）：
                        // 不旋转的「（」在竖列里像个朝左的月牙，读不出是括号。
                        verticalRotatedGlyphs.contains(glyph)
                            ? RotatedBox(
                                quarterTurns: 1,
                                child: Text(
                                  glyph,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: station.isBoarding ? type.railStopActive : type.railStop,
                                ),
                              )
                            : Text(
                                glyph,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                style: station.isBoarding ? type.railStopActive : type.railStop,
                              ),
                    ],
                  ),
                  if (station.metroLinks.isNotEmpty)
                    SizedBox(
                      // 宽高都钉 0：`OverflowBox` 会按父约束把**自身**撑到最大，
                      // 在 `mainAxisSize.min` 的 Column 里纵向约束是无限的，只钉
                      // 宽度会让它高度取到 infinity，直接报
                      // `BOTTOM OVERFLOWED BY Infinity PIXELS`（真机 2026-12-13 16:03）。
                      width: 0,
                      height: 0,
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        // 宽度不限（徽标要横向画到列外），**高度必须给有限值**：
                        // 传 `double.infinity` 会让内层 Column 在无限高约束下
                        // 报 `BOTTOM OVERFLOWED BY Infinity PIXELS`，整条轨线
                        // 的画布一起塌掉（真机 2026-12-13 19:03 实测）。
                        minWidth: 0,
                        maxWidth: double.infinity,
                        minHeight: 0,
                        maxHeight: 120,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              for (final MetroLink metro in station.metroLinks.take(2))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: MetroBadge(
                                    metroLine: metro.metroLine,
                                    hexColor: metro.metroColor,
                                    // 站名逐字竖排，徽标同名竖排（用户 2026-12-13）。
                                    vertical: true,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 横向轨线上的车辆小标签：①/② + 小车图标。
///
/// **不再画车号**（2026-12-11 真机修）：列宽只有 56dp，8 个字符的车号只能
/// 截成 `…2345`，而截断后的后缀既认不出车、又把站点列挤窄。车号进
/// [_VehicleGlyph] 的 Tooltip。
class _HorizontalVehicleTag extends StatelessWidget {
  const _HorizontalVehicleTag({required this.vehicle});

  final RailVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: vehicle.hasPassedBoarding ? 0.45 : 1,
      // 只有车图标参与布局。排名从图标左侧向外排，字号变化也不挤动车辆。
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          _VehicleGlyph(vehicle: vehicle),
          if (vehicle.etaRank != null)
            Positioned(
              right: _VehicleGlyph._iconSize + 1,
              top: 0,
              child: _RankChip(rank: vehicle.etaRank),
            ),
        ],
      ),
    );
  }
}

/// 横向轨道线 + 圆点的 painter。
///
/// 为什么整条线画在一张 canvas 上：逐列画会因为浮点取整在连接处留 1px 缝，
/// 383 站时会看到一串虚线。一次画完就没有接缝。
/// 横向轨线区间箭头的两条线段：从 `(x, centerY)` 向右指出的「›」。
///
/// 抽成纯函数是**为了能测**（修 2026-12-11 用户 m15418 第 4 条「箭头方向
/// 不对」时踩的坑）：原来两条线是 `(x-arm, y-arm) → (x, y)` 与
/// `(x, y) → (x+arm, y-arm)`，两条都往上收，合起来是个朝下的「v」，
/// 在横向轨线上完全看不出往哪开。断言尖点在两条线尾的**右侧**即可钉住方向，
/// 不必上真机看图。
List<(Offset, Offset)> horizontalRailArrowSegments(double x, double centerY, {double arm = 3}) {
  return <(Offset, Offset)>[
    (Offset(x - arm, centerY - arm), Offset(x + arm, centerY)),
    (Offset(x + arm, centerY), Offset(x - arm, centerY + arm)),
  ];
}

/// 横向轨线第 [index] 站那一列的 widget key。
///
/// 站名改成逐字竖排以后，一列里是 N 个单字 `Text`，完整站名不再是任何一个
/// 控件的 `data`；测试与排障都只能按列读，所以给列一个稳定 key。
Key railStationColumnKey(int index) => ValueKey<String>('rail-station-$index');

/// 同一列里只包住**竖排字素**的那个 Column 的 key。
///
/// 逐字竖排后一列里同时有站序、ETA 文案、N 个单字、地铁标志；想知道「这一列
/// 的站名」，必须能只读名字那几个 `Text`。
Key railStationNameKey(int index) => ValueKey<String>('rail-station-name-$index');

/// 同一列里 1 基站序那个 `Text` 的 key。
///
/// 站名竖排以后，站名里的「1」与站序「1」在 widget 树里是两段同文案的
/// `Text`，`find.text('1')` 会命中两个；站序是**机读**数据，必须能单独取到。
Key railStationSequenceKey(int index) => ValueKey<String>('rail-station-seq-$index');

/// 横向轨线里第 [index] 站的圆心横坐标（**站点列坐标系**）。
///
/// painter 画圆点、`_vehicleMarkers()` 放车图标、`_HorizontalStationColumn`
/// 排站名，三者必须用同一个原点，否则会像 2026-12-12 真机那样：站名在 x=96、
/// 车图标在 x=104，用户一眼就看出「错位」。
///
/// 抽成顶层纯函数是为了能直接断言数值，不必上真机量像素。
double horizontalRailCenterX(int index, double columnWidth) =>
    index * columnWidth + columnWidth / 2;

/// 横向轨线站名竖排时最多几行。
///
/// 站名多长都不该由它决定整条轨线多高。实测包内 2756 个不同站名：≤6 字占
/// 74%、≤9 字占 95%，最长 21 字（「数博大道云博路南（北京积水潭医院贵州
/// 医院）」）。一列到底的话，21 字 = 21 行 × 18dp = 378dp，一节轨线吃掉半屏。
///
/// **不分列**（2026-12-13 用户：「学掌上公交」）：掌上公交的站名是一列到底，
/// 长站名往屏幕下方延伸，读者从上往下念一个字一个字地过。之前为了压高度
/// 做过「7 行换列、最多 3 列」，但中文竖排是多列**从右往左**读的，用户一眼
/// 扫过去会把两列交错念成「花心溪②行分政站中」——压高度的代价是把站名念错。
///
/// 所以改成：**一列 + 超出就在中间省略**（[verticalNameGlyphs]），
/// 高度上限由 10 行钉死（180dp），头尾都保留。
const int maxVerticalRailRows = 10;

/// 竖排里需要旋转 90° 才站得住的成对符号。
///
/// 竖排中文的括号是**旋转**的（`（` 变成开口朝上的弧），不是换一个字形。
/// 不旋转的话「（广东…医院）」在竖列里看起来像两个朝左朝右的月牙，读者会
/// 以为站名里混进了别的符号（用户 2026-12-13：「还有括号方向」）。
const Set<String> verticalRotatedGlyphs = <String>{
  '(',
  ')',
  '（',
  '）',
  '[',
  ']',
  '【',
  '】',
  '「',
  '」',
};

/// 把站名切成竖排的**单列**字素，过长时省略中间、保留头尾。
///
/// 必须按**字素簇**切而不是 `split('')`：包内有「①」这类组合字符与
/// 「(BRT)」这种括号，按 UTF-16 code unit 切会把代理对拆成两个乱码方块。
///
/// 省略规则（用户 2026-12-13：「省略中间不能省略一头一尾」）：
/// 超过 [maxRows] 个字时，前 `ceil((maxRows-1)/2)` 个字 + `…` + 剩下的尾字。
/// 21 字站名收成 10 行：前 5 个字 + `…` + 后 4 个字。
/// **不截断成前缀加省略号** —— 站名末尾常是「（XX医院）」这种限定语，
/// 砍掉尾巴会让人把「甘荫塘（广东中医院）」认成「甘荫塘」。
List<String> verticalNameGlyphs(String name, {int maxRows = maxVerticalRailRows}) {
  final List<String> glyphs = name.characters.toList();
  if (glyphs.length <= maxRows) {
    return glyphs;
  }
  final int head = (maxRows - 1 + 1) ~/ 2;
  final int tail = maxRows - 1 - head;
  return <String>[...glyphs.take(head), '…', ...glyphs.skip(glyphs.length - tail)];
}

/// 路况 → 轨道颜色的映射。`docs/DATA-CONTRACT.md` §2.4.6。
///
/// 轨道段颜色表示**这一段路的通行状况**，与品牌色无关（用户 2026-12-12：
/// 「品牌色你妈，绿色是路况，堵车的时候相应的一段就会变红」）。
/// `unknown` 用 `railPassive` 而不是绿：没有路况数据时画绿等于宣称畅通（R2）。
final class RailTrafficColors {
  const RailTrafficColors({
    required this.smooth,
    required this.slow,
    required this.congested,
    required this.unknown,
  });

  factory RailTrafficColors.from(AppColors colors) => RailTrafficColors(
    smooth: colors.go,
    // 缓行用**专用亮橙**而不是 `colors.warn`：`warn` 是文字色（压到 `#9A5000`
    // 才够 4.5:1），套在 10dp 色带上就是棕色（2026-12-14 用户第 5 条：
    // 「橘色你怎么搞成棕色了？」）。色带只需 3:1，见 `RawColors.rawOrange600`。
    slow: colors.trafficSlow,
    congested: colors.danger,
    unknown: colors.railPassive,
  );

  final Color smooth;
  final Color slow;
  final Color congested;
  final Color unknown;

  Color of(RoadTraffic traffic) => switch (traffic) {
    RoadTraffic.smooth => smooth,
    RoadTraffic.slow => slow,
    RoadTraffic.congested => congested,
    RoadTraffic.unknown => unknown,
  };

  @override
  bool operator ==(Object other) =>
      other is RailTrafficColors &&
      other.smooth == smooth &&
      other.slow == slow &&
      other.congested == congested &&
      other.unknown == unknown;

  @override
  int get hashCode => Object.hash(smooth, slow, congested, unknown);
}

/// 每一段轨道该用什么颜色。段数 = 站数 − 1，与 `speedlist` 同口径
/// （`docs/DATA-CONTRACT.md` §2.4.6）。
///
/// 抽成顶层纯函数是为了能直接断言「哪一段是什么颜色」，不必上真机读像素；
/// painter 只负责把它画出来。**没有路况时给 unknown 色（灰），不给绿** ——
/// 画绿等于宣称畅通（R2）。
List<Color> railSegmentColors({
  required int stationCount,
  required RoadTrafficSegments? traffic,
  required RailTrafficColors colors,
}) {
  // 再对齐一次：调用方（`buildRailModel`）已经对齐过，但这个函数是公开的
  // 纯函数，将来有人直接喂原始段数时不能把红段画到不存在的区间上。
  final RoadTrafficSegments? aligned = traffic?.alignedTo(stationCount);
  return <Color>[
    for (int i = 0; i < stationCount - 1; i++) colors.of(aligned?.at(i) ?? RoadTraffic.unknown),
  ];
}

/// 横向轨线内容相对滚动容器视口的左移量。
///
/// 滚动容器有 `AppSpacing.sm` 的水平内边距（第一列/最后一列不贴边），站点列
/// 用 `left: -[horizontalRailContentInset]` 抵消它，好让第 0 列圆心落在
/// `columnWidth / 2`。painter 与车辆标记**也必须**抵消同一个量 —— 漏了就是
/// 8dp 的错位。
const double horizontalRailContentInset = AppSpacing.sm;

class _HorizontalRailPainter extends CustomPainter {
  const _HorizontalRailPainter({
    required this.stationCount,
    required this.columnWidth,
    required this.boardingIndex,
    required this.traffic,
    required this.trafficColors,
    required this.boardingColor,
    required this.surfaceColor,
    required this.borderColor,
  });

  final int stationCount;
  final double columnWidth;
  final int? boardingIndex;

  /// 逐段路况。`null` = 这一轮没拿到路况，整条轨道画 `unknown` 色（灰）。
  final RoadTrafficSegments? traffic;
  final RailTrafficColors trafficColors;

  /// 候车站圆点与站序用的品牌色。只用在圆点上，**不用在轨道段上**。
  final Color boardingColor;
  final Color surfaceColor;
  final Color borderColor;

  /// 圆点圆心距列顶的距离：车辆标签 18 + 圆点半径。
  static const double _centerY = 18 + 9;

  @override
  void paint(Canvas canvas, ui.Size size) {
    if (stationCount == 0) return;

    double centerX(int index) => horizontalRailCenterX(index, columnWidth);

    // 主干：**每一段单独按路况上色的宽色带**（`docs/DATA-CONTRACT.md` §2.4.6）。
    // 段 i 是第 i 站到第 i+1 站之间；与候车站前后无关 —— 路况是路的属性，
    // 不是「我关心的区间」的属性。没有路况时整条画 unknown 灰，不画绿。
    //
    // 2026-12-13 由 3dp 细线改成 10dp 色带（用户：「学掌上公交」）：细线上
    // 绿/橙/红的差别只有一两个像素宽，一屏扫过去看不出来；色带把路况填满
    // 整条带宽，颜色本身就是信息。用 `strokeCap.butt` 逐段首尾相接，
    // 不留圆头缝隙。
    final Paint segment = Paint()
      ..strokeWidth = AppStrokes.railBand
      ..strokeCap = StrokeCap.butt;
    final List<Color> segmentColors = railSegmentColors(
      stationCount: stationCount,
      traffic: traffic,
      colors: trafficColors,
    );
    for (int i = 0; i < segmentColors.length; i++) {
      segment.color = segmentColors[i];
      canvas.drawLine(Offset(centerX(i), _centerY), Offset(centerX(i + 1), _centerY), segment);
    }

    // 区间中点画 ›（方向箭头），指向**右**（上游 → 下游）。
    //
    // 改成**白色**压在色带上（掌上公交的做法）：原来用 `borderColor` 灰箭头，
    // 细线时代还能看清，换成彩带以后灰箭头被底色吃掉。白色在绿/橙/红三种
    // 底上都够亮，且不会被误读成一段路况 —— 路况是底色，箭头只表示方向。
    final Paint arrow = Paint()
      ..color = surfaceColor
      ..strokeWidth = AppStrokes.railBandArrow
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (int i = 0; i < stationCount - 1; i++) {
      final double x = (centerX(i) + centerX(i + 1)) / 2;
      for (final (Offset from, Offset to) in horizontalRailArrowSegments(x, _centerY, arm: 2.5)) {
        canvas.drawLine(from, to, arrow);
      }
    }

    // 圆点：**只有候车站画环**（主题色外环 + 白心），普通站不画任何标记
    // （掌上公交的做法，用户 2026-12-13：「其他站就学掌上公交不要环了」）。
    //
    // 原来每个站都画一圈灰环，43 站就是 43 个圆圈，色带被切成一段一段；
    // 去掉普通站的环之后，色带是连续的，候车站是唯一被圈出来的那一个。
    //
    // 圆点**不用**路况色 —— 路况属于段，抹到点上会让人以为某一站堵
    // （§2.4.6 规则①）。
    if (boardingIndex != null && boardingIndex! >= 0 && boardingIndex! < stationCount) {
      const double outer = AppSizes.stopRingOuter / 2;
      const double inner = AppSizes.stopRingInner / 2;
      final Offset center = Offset(centerX(boardingIndex!), _centerY);
      // 外圈先用底色垫一层，让主题色环从色带上「浮」起来（色带可能是绿/橙/红，
      // 直接压一个靛蓝环会糊在底色里）。垫层半径比外环大 2dp。
      canvas.drawCircle(center, outer + 2, Paint()..color = surfaceColor);
      canvas.drawCircle(center, outer, Paint()..color = boardingColor);
      canvas.drawCircle(center, inner, Paint()..color = surfaceColor);
    }
  }

  @override
  bool shouldRepaint(_HorizontalRailPainter old) =>
      old.stationCount != stationCount ||
      old.columnWidth != columnWidth ||
      old.boardingIndex != boardingIndex ||
      old.traffic != traffic ||
      old.trafficColors != trafficColors ||
      old.boardingColor != boardingColor ||
      old.surfaceColor != surfaceColor ||
      old.borderColor != borderColor;
}

/// 站点圆点 + 上下连线。用一个 painter 画完，避免行高变化时圆点和线错位。
class _RailMarkerPainter extends CustomPainter {
  const _RailMarkerPainter({
    required this.dotColor,
    required this.ringColor,
    required this.fillColor,
    required this.upperLineColor,
    required this.lowerLineColor,
    required this.isFirst,
    required this.isLast,
  });

  final Color dotColor;
  final Color ringColor;
  final Color fillColor;

  /// 上半段（上一站 → 本站）与下半段（本站 → 下一站）各用自己的路况色。
  final Color upperLineColor;
  final Color lowerLineColor;
  final bool isFirst;
  final bool isLast;

  @override
  void paint(Canvas canvas, ui.Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;

    // 连线：首站不画上半段，末站不画下半段。上下两段可能颜色不同
    // （前一段畅通、后一段拥堵），所以各用各的 Paint。
    final Paint line = Paint()
      ..strokeWidth = AppStrokes.rail
      ..strokeCap = StrokeCap.round;
    if (!isFirst) {
      canvas.drawLine(Offset(cx, 0), Offset(cx, cy), line..color = upperLineColor);
    }
    if (!isLast) {
      canvas.drawLine(Offset(cx, cy), Offset(cx, size.height), line..color = lowerLineColor);
    }

    // 候车站：实心墨色 + 外环；普通站：白底 + 描边。直径按 §5.4 的
    // 外环 18 / 内环 10 换算成半径。
    const double outer = AppSizes.stopRingOuter / 2;
    const double inner = AppSizes.stopRingInner / 2;
    canvas.drawCircle(Offset(cx, cy), outer, Paint()..color = ringColor);
    canvas.drawCircle(Offset(cx, cy), inner, Paint()..color = fillColor);
  }

  @override
  bool shouldRepaint(_RailMarkerPainter old) =>
      old.dotColor != dotColor ||
      old.ringColor != ringColor ||
      old.fillColor != fillColor ||
      old.upperLineColor != upperLineColor ||
      old.lowerLineColor != lowerLineColor ||
      old.isFirst != isFirst ||
      old.isLast != isLast;
}
