/// 到站预测模型。字段语义、不变式与置信等级见 `docs/ETA.md` §2–§4；
/// 术语见 `docs/GLOSSARY.md`（`:48` 到站预测、`:50` 置信度、`:52` 置信区间）。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../../core/log/log.dart';
import '../policies/service_window.dart';

/// 置信等级。判定规则见 `docs/ETA.md` §3.1，UI 呈现对照见 §3.2。
enum Confidence {
  /// 上游点估计无本地校准时也属这一档。UI 用「约」标记，不凭置信度推断样本量。
  ///
  /// **红线（`docs/ETA.md:147`）：此级别不得显示小数精度。**
  low,

  /// 上游点估计 + 历史偏差分布，样本量 `>= 30`。UI：显示数字 + 区间。
  ///
  /// 门槛 30 出自 ADR-0012 的量化分析（低于 30 分位数估计不稳定）。
  medium,

  /// 多源交叉验证且一致。UI：显示数字 + 区间，无保留标注。
  high,

  /// 无法给出预测。UI：「暂无预测」，**不显示任何数字**。
  unavailable,
}

/// 预测依据。见 `docs/ETA.md` §4。
///
/// MVP 只实现 [upstreamPoint] 与 [none]，[calibrated] / [fused] 为二期预留：
/// 枚举值先占位，**不要**在没有实现的情况下返回它们（AGENTS.md R2）。
enum EtaBasis {
  /// 上游点估计原样透传。MVP 唯一可用的依据。
  upstreamPoint,

  /// 上游 + 历史偏差校准。需要静态包或本地样本。
  calibrated,

  /// 多源融合（上游 + 政府数据 + 车来了）。二期。
  fused,

  /// 无依据：给不出预测时的占位。
  none,
}

/// 一次到站预测。见 `docs/ETA.md` §2。
///
/// `p10` / `p50` / `p90` 不是统计学意义上的严格分位，是产品意义上的
/// 「好运 / 中位 / 霉运」（`docs/GLOSSARY.md:52`）：用户要回答的是
/// 「现在出门还是再等 5 分钟」，需要的是最坏情况，不是一个点。
///
/// 三条不变式（`docs/ETA.md` §2.1）在本构造器强制：
///
/// 1. `p10 <= p50 <= p90`：debug 下断言失败；release 下降级为三者相等并记录；
/// 2. 全部 `>= Duration.zero`：钳到 0；
/// 3. `basis == upstreamPoint` 时 `p50` 应与 [upstreamRaw] 一致：
///    不一致只记录，以 `p50` 为准。
final class ArrivalEstimate {
  /// 构造并强制不变式。绝大多数调用走这里。
  ///
  /// 负数时长会被钳到 `Duration.zero`（不变式 2）；顺序被破坏时 debug 断言
  /// 失败、release 降级为 `p10 = p50 = p90 = p50`（不变式 1）。
  factory ArrivalEstimate({
    required Duration p10,
    required Duration p50,
    required Duration p90,
    required Confidence confidence,
    required EtaBasis basis,
    int? sampleSize,
    required DateTime computedAt,
    num? upstreamRaw,
    int? stopsAway,
    int? metersAway,
    String? busNumber,
  }) {
    var lower = _clampToZero(p10);
    final middle = _clampToZero(p50);
    var upper = _clampToZero(p90);

    if (lower > middle || middle > upper) {
      // debug：这里抛出，调用方立刻知道模型被喂了坏数据。
      assert(
        false,
        'ArrivalEstimate 不变式被破坏：要求 p10 <= p50 <= p90，'
        '实际 p10=$p10, p50=$p50, p90=$p90（docs/ETA.md §2.1）',
      );
      // release：assert 是空操作，按 §2.1 降级为单点并记录。
      log.w('ArrivalEstimate 不变式被破坏，release 下降级为 p10=p50=p90（docs/ETA.md §2.1）', name: 'eta');
      lower = middle;
      upper = middle;
    }

    if (basis == EtaBasis.upstreamPoint && upstreamRaw != null && upstreamRaw != middle.inMinutes) {
      // 不变式 3：只记录，以 p50 为准，不改写任何值。
      log.w(
        'upstreamRaw 与 p50 不一致（上游客数 vs 整分钟），以 p50 为准'
        '（docs/ETA.md §2.1）',
        name: 'eta',
      );
    }

    return ArrivalEstimate._(
      p10: lower,
      p50: middle,
      p90: upper,
      confidence: confidence,
      basis: basis,
      sampleSize: sampleSize,
      computedAt: computedAt,
      upstreamRaw: upstreamRaw,
      stopsAway: _sanitizeStopsAway(stopsAway),
      metersAway: _sanitizeMetersAway(metersAway),
      busNumber: _sanitizeBusNumber(busNumber),
    );
  }

  /// 无预测：三个时长都用 `Duration.zero` 占位，`confidence = unavailable`、
  /// `basis = none`（`docs/ETA.md` §1.3、§5.3）。
  ///
  /// 占位的 `Duration.zero` **不是**「车马上到」，UI 必须走
  /// [Confidence.unavailable] 分支显示「暂无预测」。把这种情况画成 0 分钟
  /// 就是在编造数据（AGENTS.md R2）。
  factory ArrivalEstimate.unavailable({required DateTime computedAt}) => ArrivalEstimate(
    p10: Duration.zero,
    p50: Duration.zero,
    p90: Duration.zero,
    confidence: Confidence.unavailable,
    basis: EtaBasis.none,
    computedAt: computedAt,
  );

  const ArrivalEstimate._({
    required this.p10,
    required this.p50,
    required this.p90,
    required this.confidence,
    required this.basis,
    this.sampleSize,
    required this.computedAt,
    this.upstreamRaw,
    this.stopsAway,
    this.metersAway,
    this.busNumber,
  });

  /// 乐观下界（10 分位）。
  final Duration p10;

  /// 中位数。UI 上展示的那个数字。
  final Duration p50;

  /// 悲观上界（90 分位）。
  final Duration p90;

  /// 置信等级。UI 呈现映射见 [presentationOf]。
  final Confidence confidence;

  /// 预测依据。
  final EtaBasis basis;

  /// 参与计算的样本量。`null` 表示**未知**，不是 0（AGENTS.md R2）。
  final int? sampleSize;

  /// 计算时刻，用本地时钟（`Clock.now()`）。
  final DateTime computedAt;

  /// 上游原始值（MVP 下是 `busToStationTime` 的分钟数），仅用于调试与
  /// 不变式 3 的一致性检查，**不得**参与展示。
  final num? upstreamRaw;

  /// 距离本站还有几站。取自上游 `busToStationCount`，语义见 `docs/ETA.md` §2.3。
  ///
  /// `0` 表示**已经到站**，是一个确定的事实，UI 要显示「已到站」；
  /// `null` 表示上游没给（含「等待发车」的 `-1`），UI 不显示站数。
  /// 二者不得同形呈现（AGENTS.md R2）。
  final int? stopsAway;

  /// 距本站还有多少米。取自上游 `busToStationDistance`（int，单位米，
  /// `docs/DATA-CONTRACT.md:231`），语义见 `docs/ETA.md` §2.4。
  ///
  /// `0` 与 [hasArrived] 同义（车已到站）；`null` 表示上游没给或那个
  /// `0` 没有意义（等待发车）。**不得**由分钟数或站数反推（AGENTS.md R2）。
  final int? metersAway;

  /// 车号，取自上游 `busNumber`。`null` = 上游没给，UI 不显示车号胶囊。
  final String? busNumber;

  /// 是否已到站（`stopsAway == 0`）。`null` 时返回 `false` ——
  /// 「不知道」不能当作「已到站」。
  bool get hasArrived => stopsAway == 0;

  /// 是否给出了可展示的预测。`false` 时 UI 只显示「暂无预测」。
  bool get isAvailable => confidence != Confidence.unavailable;

  Duration get _range => p90 - p10;

  /// `sampleSize >= 30` 才能判 `medium`（`docs/ETA.md` §3.1）。样本量未知时
  /// 不算「足」——不知道就不能假定足（AGENTS.md R2）。
  bool get hasEnoughSamples {
    final size = sampleSize;
    return size != null && size >= confidenceSampleThreshold;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ArrivalEstimate &&
          other.p10 == p10 &&
          other.p50 == p50 &&
          other.p90 == p90 &&
          other.confidence == confidence &&
          other.basis == basis &&
          other.sampleSize == sampleSize &&
          other.computedAt == computedAt &&
          other.upstreamRaw == upstreamRaw &&
          other.stopsAway == stopsAway &&
          other.metersAway == metersAway &&
          other.busNumber == busNumber);

  @override
  int get hashCode => Object.hash(
    p10,
    p50,
    p90,
    confidence,
    basis,
    sampleSize,
    computedAt,
    upstreamRaw,
    stopsAway,
    metersAway,
    busNumber,
  );

  @override
  String toString() =>
      'ArrivalEstimate(${p10.inMinutes}-${p50.inMinutes}-${p90.inMinutes} 分钟, '
      '${confidence.name}, ${basis.name}, n: $sampleSize, '
      'stopsAway: $stopsAway, meters: $metersAway, bus: $busNumber)';
}

/// 上游 `busToStationCount` → `stopsAway` 的归一化（`docs/ETA.md` §2.3）。
///
/// `-1` 是「等待发车」的哨兵值，`< -1` 是脏数据：两者都归一成 `null`
/// （不知道），**不得**当成 0 站或负数站数流到 UI。
int? _sanitizeStopsAway(int? raw) {
  if (raw == null || raw < 0) return null;
  return raw;
}

/// 距离归一化：负数与 `0` 都按「没给」处理。
///
/// `0` 有两种来源，都不能当「距本站 0 米」展示：
/// - `count == 0`（已到站）—— 那一刻的事实是「车到了」，UI 用
///   `stopsText == '已到站'` 表达，再写一句「0 米」是同一句话说两遍；
/// - `count == -1`（等待发车）—— 车还在始发场站，那个 `0` 是占位值。
///
/// 所以这里统一归 null，由 UI 决定「只写已到站」。见 `docs/ETA.md` §2.4。
int? _sanitizeMetersAway(int? raw) {
  if (raw == null || raw <= 0) return null;
  return raw;
}

/// 车号归一化：空白串按「没给」处理（部分车次 `busNumber` 是空串）。
String? _sanitizeBusNumber(String? raw) {
  if (raw == null) return null;
  final String trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// 判 `medium` 所需的样本量下限（`docs/ETA.md` §3.1，出自 ADR-0012）。
const int confidenceSampleThreshold = 30;

/// UI 呈现对照表的一行（`docs/ETA.md` §3.2）。
final class EtaPresentation {
  const EtaPresentation({required this.headline, required this.note});

  /// 主文案，如 `约 3 分钟`、`3 分钟（2–5）`、`暂无预测`。
  final String headline;

  /// 说明文字。空串表示这一档不加说明（`high` / `medium`）。
  final String note;

  /// 是否有说明文字可显示。
  bool get hasNote => note.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EtaPresentation && other.headline == headline && other.note == note);

  @override
  int get hashCode => Object.hash(headline, note);

  @override
  String toString() => 'EtaPresentation($headline${note.isEmpty ? '' : ' / $note'})';
}

/// 按 `docs/ETA.md` §3.2 的表格生成 UI 文案。
///
/// 这张表是产品底线的一部分：`low` 只能给粗粒度（**不得出现小数**），
/// `unavailable` 只能给「暂无预测」，不许折算成 0 分钟。
EtaPresentation presentationOf(
  ArrivalEstimate estimate, {
  ServiceWindow service = ServiceWindow.unknown,
}) {
  // 不足一分钟时给「小于 1 分钟」而不是「0 分钟」（`docs/ETA.md` §3.2）：
  // `p50` 为 `Duration.zero` 有两种完全不同的来路 —— 上游说「已到站 / 即将到站」
  // （`busToStationCount` 为 0 或 1），或者上游根本没给（`count == -1`，那种情况
  // 走 `unavailable`，到不了这里）。前者写「0 分钟」读起来像「没有数据」，
  // 与 `docs/PRODUCT.md:50` 「不显示「0 分钟」」的意图相悖。
  // 判据是「取整后为 0」而不是「不足 60 秒」：59 秒取整是 1 分钟，
  // 写「约 1 分钟」既诚实又符合 §3.2 的取整规则（`docs/ETA.md` §3.2）。
  final bool roundsToZero = _wholeMinutes(estimate.p50) == 0 && !estimate.p50.isNegative;
  switch (estimate.confidence) {
    case Confidence.high:
      if (roundsToZero) {
        return const EtaPresentation(headline: '小于 1 分钟', note: '');
      }
      return EtaPresentation(headline: '${_wholeMinutes(estimate.p50)} 分钟', note: '');
    case Confidence.medium:
      // `–` 是 en dash（U+2013），与 `docs/ETA.md` §3.2 的表格逐字符一致。
      // 下界也是 0 时不给区间，否则会写出「小于 1 分钟（0–1）」这种自相矛盾。
      if (roundsToZero) {
        return const EtaPresentation(headline: '小于 1 分钟', note: '');
      }
      return EtaPresentation(
        headline:
            '${_wholeMinutes(estimate.p50)} 分钟'
            '（${_wholeMinutes(estimate.p10)}\u2013${_wholeMinutes(estimate.p90)}）',
        note: '',
      );
    case Confidence.low:
      // 低置信度不等于样本不足：上游点估计没有用本地历史样本。
      final n = estimate.sampleSize;
      final insufficient =
          estimate.basis == EtaBasis.calibrated &&
          n != null &&
          n >= 0 &&
          n < confidenceSampleThreshold;
      return EtaPresentation(
        headline: roundsToZero ? '约 1 分钟内' : '约 ${_wholeMinutes(estimate.p50)} 分钟',
        note: insufficient ? '估算，样本不足' : '',
      );
    case Confidence.unavailable:
      // 说明文字不能说满：末班之后上游照样返回空车队，写「车辆在途」就是
      // 在 23 点告诉用户「有车在路上」（`docs/ETA.md` §5.3）。调用方知道
      // 该方向是否还在运营时段时传 `service`，不知道就按 `unknown` 给中性话术。
      return EtaPresentation(
        headline: '暂无预测',
        note: switch (service) {
          ServiceWindow.inService => '车辆在途但无预测数据',
          ServiceWindow.closed => '今日班次已结束',
          ServiceWindow.unknown => '暂无实时车辆数据',
        },
      );
  }
}

/// 区间宽度（`p90 - p10`）。单点估计时为 `Duration.zero`。
Duration etaRangeOf(ArrivalEstimate estimate) => estimate._range;

Duration _clampToZero(Duration value) => value.isNegative ? Duration.zero : value;

/// 整分钟。`low` 不得显示小数（`docs/ETA.md:147`），因此一律取整。
int _wholeMinutes(Duration value) => (value.inSeconds / Duration.secondsPerMinute).round();
