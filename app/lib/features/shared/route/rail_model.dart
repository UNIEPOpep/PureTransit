// 站序轨线的显示模型与装配。`docs/UI-DESIGN.md` §4.2「纵向轨线」/ §6.4。
//
// 为什么这是个**纯函数层**：轨线里最容易出错的三件事都不是画图问题，而是
// 数据判断问题 ——
//
// 1. 车辆该画在哪：上游给的是「距下一站多少米」，要换算成区间内的比例。
//    比例越界（负数、> 1、区间长度算不出来）时必须降级为「所在区间未知位置」，
//    **不得**把车辆画到站点外面去，也不得编一个精确位置（R2）。
// 2. 超过 5 分钟的观测不再是实时位置（`docs/DATA-CONTRACT.md` §7.2）：
//    位置必须消失并说明原因，而不是继续画一个灰色的车。
// 3. 车号与 ETA 卡两栏的匹配：只有 `busNumber` **精确**相等才挂 ①/②，
//    匹配不到就不做联动，也不猜（§4.2「匹配不到就不做联动」）。
//
// 这三条都是「能不能算」的问题，所以放在纯 Dart 里断言；Widget 只负责画。
//
// 纯 Dart：不 import `flutter/*`、`dart:ui`。

import 'dart:math' as math;

import '../../../core/coord/gcj02.dart';
import '../../../domain/entities/arrival_estimate.dart';
import '../../../domain/entities/metro_link.dart';
import '../../../domain/entities/road_traffic.dart';
import '../../../domain/entities/stop.dart';
import '../../../domain/entities/stop_eta.dart';
import '../../../domain/entities/vehicle.dart';

/// 车辆在轨线上的位置。
sealed class RailVehiclePlacement {
  const RailVehiclePlacement();
}

/// 停在某个站点上（已到站）。
final class RailAtStop extends RailVehiclePlacement {
  const RailAtStop(this.stationIndex);

  /// 0 基站序。
  final int stationIndex;
}

/// 落在 [fromIndex] 与 [fromIndex + 1] 之间的区间里。
final class RailInSegment extends RailVehiclePlacement {
  const RailInSegment({required this.fromIndex, required this.ratio});

  /// 区间起点（0 基站序）。
  final int fromIndex;

  /// 距起点的比例，`[0, 1]`。0 = 贴在前一站，1 = 贴在下一站。
  final double ratio;
}

/// 知道在哪个区间，但不知道区间内位置（画在区间中点并声明是示意）。
final class RailUnknownInSegment extends RailVehiclePlacement {
  const RailUnknownInSegment(this.fromIndex);

  /// 区间起点（0 基站序）。
  final int fromIndex;
}

/// 轨线上的一个站点。
final class RailStation {
  const RailStation({
    required this.index,
    required this.sequence,
    required this.name,
    required this.isBoarding,
    this.etaLabel,
    this.metroLinks = const <MetroLink>[],
  });

  /// 0 基站序（与 `StopEta.stationIndex` 同口径）。
  final int index;

  /// 1 基站序（展示用，与 `STATIONORDER` 同口径）。
  final int sequence;

  /// 上游原始站名，**不规范化**（「头桥②」原样显示）。
  final String name;

  /// 是否当前候车站。
  final bool isBoarding;

  /// 该站的 ETA 短文案（如 `6 分钟`），`null` 表示不显示。
  final String? etaLabel;

  /// 该站接驳的地铁线（0..n 条）。空 = 这一站不接地铁，或这一版包没有接驳
  /// 数据 —— 两者都不画换乘标志，**不编一个空标志**（R2）。
  ///
  /// 数据来自 CMD=103 的 `StationRelatedRouteName[]`，不是按站名或坐标猜的
  /// （实测「贵州大学」公交站与地铁 3 号线相距 720 m，同名不同址）。
  final List<MetroLink> metroLinks;

  /// 是否有地铁换乘。
  bool get hasMetro => metroLinks.isNotEmpty;

  /// 读屏文案。候选车站要说「当前候车站」，其余只报站序与站名（§4.2 末段）。
  String get semanticLabel {
    final String base = isBoarding ? '第 $sequence 站 $name，当前候车站' : '第 $sequence 站 $name';
    if (metroLinks.isEmpty) {
      return base;
    }
    // 换乘信息必须念出来：视觉上有颜色块，读屏用户只能靠这句。
    final String metro = metroLinks.map((MetroLink l) => l.metroLine).join('、');
    return '$base，可换乘$metro';
  }
}

/// 轨线上的一辆车。
final class RailVehicle {
  const RailVehicle({
    required this.busNumber,
    required this.placement,
    required this.hasPassedBoarding,
    required this.semanticLabel,
    this.etaRank,
    this.placementNote,
  });

  /// 车号，保留前导零。
  final String busNumber;

  /// 位置。`null` = **不显示位置**（过期或区间无法确定），原因见 [placementNote]。
  final RailVehiclePlacement? placement;

  /// 位置为空时的说明，如「位置已过期（5 分钟前）」。
  final String? placementNote;

  /// 与 ETA 卡两栏的联动序号（1 或 2）。`null` = 没匹配上，不联动。
  final int? etaRank;

  /// 是否已经开过候车站（显示为弱化样式）。
  final bool hasPassedBoarding;

  /// 读屏整句，如「248路车辆贵A1234，下一班，位于喷水池与市西路之间」。
  final String semanticLabel;

  @override
  String toString() => 'RailVehicle($busNumber, rank: $etaRank, passed: $hasPassedBoarding)';
}

/// 轨线模型。
final class RailModel {
  RailModel({
    required List<RailStation> stations,
    required List<RailVehicle> vehicles,
    required this.boardingIndex,
    this.traffic,
  }) : stations = List<RailStation>.unmodifiable(stations),
       vehicles = List<RailVehicle>.unmodifiable(vehicles);

  /// 站点序列（按站序升序）。
  final List<RailStation> stations;

  /// 车辆，按上游顺序。
  final List<RailVehicle> vehicles;

  /// 候车站在 [stations] 里的 0 基索引；`null` = 尚未选定候车站。
  final int? boardingIndex;

  /// 逐段实时路况，**已对齐到这条方向的站数**；`null` = 路况未知。
  ///
  /// 为什么不在解析点对齐：网络层只拿到 `LINENAME` + `DIRECTION`，不知道站数，
  /// 猜一个站数会把红色画到错误的路段上（`docs/DATA-CONTRACT.md` §2.4.6
  /// 规则 3）。对齐必须发生在知道站表的这一层。
  final RoadTrafficSegments? traffic;

  /// 第 [index] 段（站 [index] → 站 [index+1]）的路况。
  ///
  /// 没有路况时返回 [RoadTraffic.unknown]，**不是** [RoadTraffic.smooth]：
  /// 默认绿色等于告诉用户「全线畅通」（R2）。
  RoadTraffic trafficAt(int index) => traffic?.at(index) ?? RoadTraffic.unknown;

  /// 是否有任何一段路况是已知的。
  bool get hasAnyTraffic => traffic?.hasKnown ?? false;

  /// 是否有任何可展示的车辆位置。
  bool get hasAnyPlacement => vehicles.any((RailVehicle v) => v.placement != null);

  /// 上游段（候车站之前）与下游段的分界：候车站索引。
  ///
  /// 画线时 `index <= boardingIndex` 用墨色实线，之后的用 `railPassive`
  /// （§4.2「上游段（来车方向）用墨色实线 3dp」）。没选候车站时整条都是下游。
  bool isUpstreamOfBoarding(int index) => switch (boardingIndex) {
    final int boarding => index <= boarding,
    null => false,
  };
}

/// 车辆超过这个时长就不再作为实时位置展示（`docs/DATA-CONTRACT.md` §7.2）。
const Duration railVehiclePositionMaxAge = Duration(minutes: 5);

/// 装配轨线模型。
///
/// [stops] 是线路该方向的站表；[boardingIndex] 是 0 基候车站索引（`null` 表示
/// 还没选）；[boardingEta] 只用来做车号与 ①/② 的匹配；[vehicles] 是本次观测；
/// [now] 用来判断观测是否过期；[etaLabels] 是站点行右侧的短文案。
RailModel buildRailModel({
  required List<Stop> stops,
  required int? boardingIndex,
  required DateTime now,
  String routeName = '',
  StopEta? boardingEta,
  List<Vehicle> vehicles = const <Vehicle>[],
  Map<int, String> etaLabels = const <int, String>{},
  Map<int, List<MetroLink>> metroLinks = const <int, List<MetroLink>>{},
  RoadTrafficSegments? traffic,
}) {
  final bool hasBoarding =
      boardingIndex != null && boardingIndex >= 0 && boardingIndex < stops.length;

  final List<RailStation> stations = <RailStation>[
    for (int i = 0; i < stops.length; i++)
      RailStation(
        index: i,
        // 站表里 `Stop.sequence` 可能缺失（上游某些命令不给），此时用 1 基下标
        // —— 但这是**展示序号**，不是上游事实，所以只在确实缺时兜底。
        sequence: stops[i].sequence ?? (i + 1),
        name: stops[i].name,
        isBoarding: hasBoarding && i == boardingIndex,
        etaLabel: etaLabels[i],
        // 按 1 基站序查接驳（`metro_links.station_sequence` 与 `Stop.sequence`
        // 同口径）。站表缺 `sequence` 时用 1 基下标兜底，与上面同源。
        metroLinks: metroLinks[stops[i].sequence ?? (i + 1)] ?? const <MetroLink>[],
      ),
  ];

  // 车号 → ①/②。只认精确相等；`null` 车号不参与（`null == null` 不是匹配）。
  //
  // 序号取**在 ETA 列表里的原始位置**（0 基 +1），不是「第几个非空车号」：
  // 若 ① 是空车号、② 是 A2，那 A2 必须挂 ②。压掉空位会让序号与卡片上
  // 看到的两栏错位，用户会以为是另一辆车。
  final Map<String, int> ranks = <String, int>{};
  if (boardingEta != null) {
    final List<ArrivalEstimate> estimates = boardingEta.estimates;
    for (int i = 0; i < estimates.length && i < 2; i++) {
      if (estimates[i].busNumber case final String number) {
        ranks.putIfAbsent(number, () => i + 1);
      }
    }
  }

  final List<RailVehicle> railVehicles = <RailVehicle>[
    for (final Vehicle vehicle in vehicles)
      _vehicleOf(
        vehicle,
        stops: stops,
        boardingIndex: hasBoarding ? boardingIndex : null,
        ranks: ranks,
        now: now,
        routeName: routeName,
      ),
  ];

  return RailModel(
    stations: stations,
    vehicles: railVehicles,
    boardingIndex: hasBoarding ? boardingIndex : null,
    // 对齐到**这条方向**的站数。对不上就丢弃（画灰），不截断不补尾 ——
    // 上游另一方向的段数与被错位的一格都会把红段画到错误区间
    // （`docs/DATA-CONTRACT.md` §2.4.6 规则 3）。
    traffic: traffic?.alignedTo(stops.length),
  );
}

RailVehicle _vehicleOf(
  Vehicle vehicle, {
  required List<Stop> stops,
  required int? boardingIndex,
  required Map<String, int> ranks,
  required DateTime now,
  required String routeName,
}) {
  final int? rank = ranks[vehicle.busNumber];
  final Duration age = now.difference(vehicle.observedAt);

  // 第 1 步：过期就不给位置。保留车辆与线路信息，但位置必须消失
  // （`docs/DATA-CONTRACT.md` §7.2：> 5 分钟不得作为实时位置展示）。
  if (age > railVehiclePositionMaxAge) {
    return RailVehicle(
      busNumber: vehicle.busNumber,
      placement: null,
      placementNote: '位置已过期（${age.inMinutes} 分钟前）',
      etaRank: rank,
      hasPassedBoarding: false,
      semanticLabel: _vehicleSentence(routeName, vehicle, rank: rank, placement: null),
    );
  }

  final int? index = vehicle.stationIndex;
  // 第 2 步：没有站序或越界 → 不知道在哪，不当成「在首站」。
  if (index == null || index < 0 || index >= stops.length) {
    return RailVehicle(
      busNumber: vehicle.busNumber,
      placement: null,
      placementNote: '所在区间未知',
      etaRank: rank,
      hasPassedBoarding: false,
      semanticLabel: _vehicleSentence(routeName, vehicle, rank: rank, placement: null),
    );
  }

  final bool passed = boardingIndex != null && index > boardingIndex;

  // 第 3 步：已到站 → 画在站点上。
  if (vehicle.status == VehicleStatus.arrived) {
    final RailVehiclePlacement placement = RailAtStop(index);
    return RailVehicle(
      busNumber: vehicle.busNumber,
      placement: placement,
      etaRank: rank,
      hasPassedBoarding: passed,
      semanticLabel: _vehicleSentence(
        routeName,
        vehicle,
        rank: rank,
        placement: placement,
        stops: stops,
      ),
    );
  }

  // 第 4 步：在途 → 尝试按「距下一站多少米 / 区间长度」插值。
  // 上游 `index` 是**正驶向的下一站**（`docs/DATA-CONTRACT.md` §2.4.2，2026-12-15
  // 实测修正），所以车所在区间是 [index-1, index]。此前按「刚离开的站」取
  // [index, index+1]，车图标整体偏后一段（用户：「地图上在 2、3 站之间，横轴上
  // 跑到 3、4 之间」）。
  // `index == 0` 时没有上一站，区间无法确定 → 未知。
  if (index <= 0) {
    return RailVehicle(
      busNumber: vehicle.busNumber,
      placement: null,
      placementNote: '已在首站附近，区间无法确定',
      etaRank: rank,
      hasPassedBoarding: passed,
      semanticLabel: _vehicleSentence(routeName, vehicle, rank: rank, placement: null),
    );
  }

  final int fromIndex = index - 1;
  final double? ratio = _segmentRatio(
    vehicle: vehicle,
    from: stops[fromIndex].position,
    to: stops[index].position,
  );
  final RailVehiclePlacement placement = ratio == null
      ? RailUnknownInSegment(fromIndex)
      : RailInSegment(fromIndex: fromIndex, ratio: ratio);

  return RailVehicle(
    busNumber: vehicle.busNumber,
    placement: placement,
    etaRank: rank,
    hasPassedBoarding: passed,
    semanticLabel: _vehicleSentence(
      routeName,
      vehicle,
      rank: rank,
      placement: placement,
      stops: stops,
    ),
  );
}

/// 车辆在区间 [from, to] 内的比例。
///
/// 用**车辆真实坐标在 from→to 直线上的投影**，而不是
/// 「`busToStationNiheDistance` ÷ 两站直线距离」。
///
/// 后者单位不一致：`busToStationNiheDistance` 是上游拟合出来的**沿路里程**，
/// 而两站之间是**弦长**。弯路上两者能差一倍（实测 100 路「喷水池→云岩广场」
/// 直线 480 m、沿路 900 m），比例算出来必然偏 —— 车图标在横轴上的位置就与
/// 实际位置和 ETA 数显对不上（2026-12-14 用户第 4 条）。
///
/// 投影法两边都是同一个几何量，不混单位；车辆真实坐标本来就在手，不需要
/// 再用一个二手里程去反推。
///
/// 只有**三条同时成立**才返回比值（`§4.2`）：区间长度为正、投影比值有限、
/// 比值落在 `[0, 1]`。任何一条不成立都返回 `null` → 调用方降级为「未知位置」，
/// 绝不裁剪成 0 或 1 —— 把一辆已经开过站的画在站上就是撒谎（R2）。
///
/// 额外一条：车辆离这条直线的垂直距离超过区间长度的一半时也返回 `null`。
/// 那说明上游给的坐标和这条线路不在一条走廊上（数据错位），投影比值没有
/// 意义，画上去比不画更误导。
double? _segmentRatio({required Vehicle vehicle, required GeoPoint from, required GeoPoint to}) {
  // 等距圆柱近似：在几百米尺度上足够，且不需要引入三角函数以外的依赖。
  // 经度按区间中纬度的 cos 缩放，才能让「1 度经度」与「1 度纬度」同尺度。
  final double lat0 = (from.latitude + to.latitude) / 2;
  final double kx = math.cos(lat0 * math.pi / 180);
  if (!kx.isFinite || kx <= 0) return null;

  final double ax = from.longitude * kx;
  final double ay = from.latitude;
  final double bx = to.longitude * kx;
  final double by = to.latitude;
  final double dx = bx - ax;
  final double dy = by - ay;
  final double len2 = dx * dx + dy * dy;
  if (!len2.isFinite || len2 <= 0) return null;

  final double vx = vehicle.position.longitude * kx - ax;
  final double vy = vehicle.position.latitude - ay;

  final double ratio = (vx * dx + vy * dy) / len2;
  if (!ratio.isFinite) return null;

  // 垂直偏移（投影点到车辆的距离）过大 → 这辆车不在本区间走廊上。
  final double perpendicular = (vx * dy - vy * dx).abs() / math.sqrt(len2);
  if (!perpendicular.isFinite || perpendicular > math.sqrt(len2) / 2) return null;

  // 站口容差：车辆贴站时，上游给的点常常刚越过站心（比值为 1.00x）或还没
  // 完全离开上一站（-0.0x）。旧实现把这些直接判成「区间未知」，于是车从小
  // 站跳到两站正中间 —— 正是用户 2026-12-15 第 5 条说的「非常近的时候错位」。
  //
  // 用**米**给容差，不用固定比例：一段 3 km 的郊区区间上 0.01 就是 30 m，
  // 而一段 80 m 的站间小段上 0.01 只有 0.8 m。容差取
  // [segmentEndpointToleranceMeters]，与站台自身的落客区尺度同量级。
  final double lengthMeters = math.sqrt(len2) * _metersPerDegree;
  final double toleranceRatio = _metersPerDegree.isFinite && lengthMeters > 0
      ? segmentEndpointToleranceMeters / lengthMeters
      : 0;
  if (ratio < -toleranceRatio || ratio > 1 + toleranceRatio) return null;

  return ratio.clamp(0, 1);
}

/// 区间端点容差（米）。见 [_segmentRatio]。
///
/// 30 m 是「车已经停在站台边」的尺度：贵阳的港湾式站台加上斑马线，
/// 车身到站心很少超过这个数。再大就会把「刚过站」当成「到站」。
const double segmentEndpointToleranceMeters = 30;

/// 1 度（经度按 cos 缩放后的大圆尺度）≈ 多少米。
///
/// 等距圆柱近似下纬度 1 度 ≈ 111 320 m；`_segmentRatio` 已把经度缩放到与
/// 纬度同尺度，所以这里只需要一个常数。
const double _metersPerDegree = 111320;

/// 车辆读屏整句（§4.2「读屏语义」）。
String _vehicleSentence(
  String routeName,
  Vehicle vehicle, {
  required int? rank,
  required RailVehiclePlacement? placement,
  List<Stop>? stops,
}) {
  final String prefix = routeName.isEmpty ? '' : '$routeName';
  final String bus = '车辆${vehicle.busNumber}';
  final String rankText = switch (rank) {
    1 => '下一班',
    2 => '再下一班',
    _ => '',
  };
  final String where = switch (placement) {
    RailAtStop(:final int stationIndex) =>
      stops != null && stationIndex < stops.length ? '已到 ${stops[stationIndex].name}' : '已到站',
    RailInSegment(:final int fromIndex) =>
      stops != null && fromIndex + 1 < stops.length
          ? '位于 ${stops[fromIndex].name} 与 ${stops[fromIndex + 1].name} 之间'
          : '区间位置未知',
    // 知道在哪个区间但不知道区间内位置：图上画在中点只是示意，
    // 读屏必须说出来，否则用户会以为那是实测位置（R2）。
    RailUnknownInSegment(:final int fromIndex) =>
      stops != null && fromIndex + 1 < stops.length
          ? '位于 ${stops[fromIndex].name} 与 ${stops[fromIndex + 1].name} 之间，区间内位置未知'
          : '区间位置未知',
    null => '位置未知',
  };
  return <String>['$prefix$bus', if (rankText.isNotEmpty) rankText, where].join('，');
}
