/// 逐路段实时路况。语义见 `docs/DATA-CONTRACT.md` §2.4.6。
///
/// 这一个值对象只回答一个问题：**第 i 站到第 i+1 站之间那一段堵不堵**。
/// 它刻意不携带具体车速 —— 上游的 `speed` 是自己算的估计值，客户端只用来
/// 上色，展示数值会让人误以为那是实测车速（§2.4.6 规则 4）。
///
/// 纯 Dart：不 import `flutter/*`、`dart:ui`、`drift`（AGENTS.md R3）。
library;

/// 路段的三档路况，对应上游 `speedlist[i].co`。
///
/// 上游只给这三种字符串；未记录过的值一律 [unknown]，**不得**当成
/// [smooth]（R2：默认绿色会让人以为全线畅通）。
enum RoadTraffic {
  /// `co == "green"`：实测 `speed >= 450`（米/分钟）。
  smooth,

  /// `co == "orange"`：实测 `300 <= speed < 450`。
  slow,

  /// `co == "red"`：实测 `speed < 300`。拥堵。
  congested,

  /// 上游给了未记录过的 `co`，或该段没有数据。
  ///
  /// UI 必须画成中性灰（不是绿色），并在读屏文案里说「路况未知」。
  unknown;

  /// 上游 `co` 字符串 → 枚举。大小写不敏感（上游实测全小写，但不赌）。
  static RoadTraffic fromCo(String? co) {
    switch (co?.trim().toLowerCase()) {
      case 'green':
        return smooth;
      case 'orange':
        return slow;
      case 'red':
        return congested;
      default:
        return unknown;
    }
  }

  /// 读屏用的一词描述。
  String get label => switch (this) {
    smooth => '畅通',
    slow => '缓行',
    congested => '拥堵',
    unknown => '路况未知',
  };
}

/// 一条线路某个方向的逐段路况。
///
/// **能不能用要求长度恰好等于站数 − 1**（§2.4.6 规则 3：错位一格就会把第 3
/// 段的红色画到第 4 段上）。但校验**不在这里做**，因为解析点（网络层）只拿到
/// `LINENAME` + `DIRECTION`，不知道站数；真正知道站数的是装配轨线的纯函数层。
/// 所以这里只忠实保存解析结果，由调用方用 [alignedTo] 判定能不能用 ——
/// 合不上就返回 `null`，绝不在解析点猜一个站数。
///
/// 不可变值对象：不持有 `speed` 数值，只持有档位。
final class RoadTrafficSegments {
  RoadTrafficSegments._(this._segments);

  final List<RoadTraffic> _segments;

  /// 路段数 = 站数 − 1。
  int get segmentCount => _segments.length;

  /// 这段路的路况。[index] 是 0 基的**段**下标（= `route_stops.sequence - 1`）。
  ///
  /// 越界返回 [RoadTraffic.unknown]，不抛 —— 轨线在窗口缩放时可能算到边界，
  /// 那时少画一段比崩掉好。
  RoadTraffic at(int index) {
    if (index < 0 || index >= _segments.length) {
      return RoadTraffic.unknown;
    }
    return _segments[index];
  }

  /// 是否有任何一段是已知路况。全是 [RoadTraffic.unknown] 时 UI 应整条画灰。
  bool get hasKnown => _segments.any((RoadTraffic s) => s != RoadTraffic.unknown);

  /// 对齐到 [stationCount] 个站的这条方向；对不上就返回 `null`。
  ///
  /// `null` 的含义是「**这份路况不属于这一版站表**」，调用方必须按未知处理
  /// （画灰、说「路况未知」），不得截断或补尾（§2.4.6 规则 3）。
  RoadTrafficSegments? alignedTo(int stationCount) {
    final int expected = stationCount - 1;
    if (expected <= 0 || _segments.length != expected) {
      return null;
    }
    return this;
  }

  /// 从原始 `speedlist` 解码出的未对齐结果（不校验站数）。
  ///
  /// 返回 `null` 只在两种情形：不是数组、或数组里有一个元素不是对象。
  /// 长度不合规**不在这里判**，交给 [alignedTo]，因为解析点不知道站数。
  static RoadTrafficSegments? fromRaw(Object? raw) {
    if (raw is! List) {
      return null;
    }
    final List<RoadTraffic> segments = <RoadTraffic>[];
    for (final Object? item in raw) {
      if (item is! Map) {
        // 有一个元素形状不对就整条丢弃：局部可信比整条不可信更危险，
        // 因为 UI 会把未知段画成灰色而让相邻段的颜色看起来有依据。
        return null;
      }
      segments.add(RoadTraffic.fromCo(item['co'] is String ? item['co'] as String : null));
    }
    return RoadTrafficSegments._(List<RoadTraffic>.unmodifiable(segments));
  }

  @override
  String toString() => 'RoadTrafficSegments(${_segments.length}: ${_segments.join(",")})';
}

/// 便捷入口：解析 `speedlist` **并**按 [stationCount] 对齐。
///
/// 适合已经知道站数的调用方（轨线装配层、测试）。知道站数的场合用它，
/// 不知道（网络层）就用 [RoadTrafficSegments.fromRaw] + 事后的 `alignedTo`。
///
/// 长度对不上、类型不对、为空、站数 ≤ 1 → 一律返回 `null`（＝路况未知）。
RoadTrafficSegments? parseRoadTraffic(Object? raw, {required int stationCount}) {
  return RoadTrafficSegments.fromRaw(raw)?.alignedTo(stationCount);
}
