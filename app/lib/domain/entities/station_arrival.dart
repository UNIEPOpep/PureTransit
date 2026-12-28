/// 一「支」车对某个站的到站信息，来自 CMD=104 的 `routeOnStationRTimeInfoList[]`。
///
/// 这是**上游原始数值的类型化载体**，不含任何展示文案与时间估算：
/// 多少站、多少分钟都原样带过来，怎么变成 `ArrivalEstimate` 由
/// `domain/policies/station_eta_assembly.dart` 决定。
///
/// 为什么不在这里直接给 `ArrivalEstimate`：因为上游的 `-1` 是
/// 「车停在始发站等待发车」，不是「0 分钟」，也不是「未知」
/// （`docs/DATA-CONTRACT.md:223-246`）。把它当 0 分钟就是在编造数字
/// （AGENTS.md R2）。类型上必须能把「等待发车」与「还有 N 站」分开，
/// 所以这里保留 [busToStationCount] 的原值。
library;

/// 单辆车对单站的到站信息。
final class StationArrival {
  const StationArrival({
    required this.stationIndex,
    required this.busNumber,
    required this.busToStationCount,
    required this.busToStationMinutes,
    this.busToStationMeters,
    this.busToStationTips,
  });

  /// 站序，**0 基**，与请求里的 `STATIONORDER`（1 基）差 1。
  ///
  /// 上游这个字段是字符串（`"10"`），解析层已转成 int；
  /// 这里不保留字符串形态，因为全项目内部一律用 0 基 int
  /// （`docs/DATA-CONTRACT.md:178`）。
  final int stationIndex;

  /// 车牌号。`null` = 上游没给这个字段（未知）；空串 = 上游明确给了
  /// 字段但值为空（等待发车时实测全为空，`docs/DATA-CONTRACT.md` §2.4.4）。
  ///
  /// 两者不是一回事，不能把缺失折叠成 `''`（R2：未知不得伪装成已知）。
  final String? busNumber;

  /// 还有几站：`-1` 等待发车 / `0` 已到站 / `>= 1` 还有 N 站。
  final int busToStationCount;

  /// 上游给的分钟数（`busToStationTime`，浮点，例如 `4.0`）。
  ///
  /// **不得拿 `busToStationTimeTips` 反解**：实测它恒比本字段大 1
  /// （`4.0` → `"5分钟"`），是「提示文案」不是数据
  /// （`docs/DATA-CONTRACT.md:221`）。
  final double busToStationMinutes;

  /// 预计到站距离，取自上游 `busToStationDistance`，**单位 = 米**
  /// （`docs/DATA-CONTRACT.md:231`，int）。
  ///
  /// `null` 表示上游没给或给的不是整数 —— **不得**由
  /// [busToStationMinutes] 或 [busToStationCount] 反推（AGENTS.md R2）。
  /// `count == -1`（等待发车）时上游会给 `0`，那个 `0` 没有意义，聚合层会
  /// 把它归成 `null`（`docs/ETA.md` §2.4）。
  final int? busToStationMeters;

  /// 上游 `busToStationTips` 原样文案，可为 null。
  ///
  /// **只用来做三态判定的旁证，不得反解成数值**：实测它恒比
  /// [busToStationMinutes] 大 1（`4.0` → `"5分钟"`，`docs/DATA-CONTRACT.md:221`）。
  /// 唯一有信息量的是 `"等待发车"` 与 `"已过末班时刻"` 这两种非数值文案 ——
  /// 两者的 `busToStationCount` 都是 `-1`，但前者是「还没发车」，
  /// 后者是「今天跑完了」，UI 该给不同的话（`docs/ETA.md` §5.3）。
  final String? busToStationTips;

  /// 是否处于「车在始发站等待发车」状态。
  bool get isWaitingToDepart => busToStationCount == -1;

  /// 是否已到站。
  bool get hasArrived => busToStationCount == 0;

  @override
  String toString() =>
      'StationArrival(idx=$stationIndex, bus=$busNumber, '
      'count=$busToStationCount, min=$busToStationMinutes)';
}
