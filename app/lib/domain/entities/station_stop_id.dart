// 站点 id 的编解码。
//
// 为什么需要编解码而不是直接把上游 id 传下去：上游 `CMD=103` 的 `stationId`
// 实测**全是 `0`**（`docs/DATA-CONTRACT.md` §2.5），拿它当主键会把一条线路上的
// 所有站合并成一个。所以本站点用 `线路名:方向上:站序` 合成稳定 id —— 这个
// 三元组正好就是上游唯一认的定位方式（`STATIONORDER`）。
//
// 同一套编码在两处产生，必须逐字一致，否则「收藏的站」与「包里的站」会被当成
// 两个不同的站：
//   - Dart 侧：`data/mygolbs/parsers/route_stations.dart`（`$keyPrefix:$order`）
//   - Python 侧：`pipeline/mygolbs_pipeline/catalog.py`（`f"{line}:{direction}:{order}"`）
//
// `steps` 是站序，**1 基**，与上游 `STATIONORDER` 对齐；而 `EtaTarget.stationIndex`
// 是 **0 基**。两者差 1 是上游自己的规矩（`index` 0 基、`STATIONORDER` 1 基），
// 本文件是唯一做这个换算的地方。

/// 解析出的站点身份。
final class StationStopId {
  const StationStopId({required this.line, required this.directionParam, required this.sequence});

  /// 线路原名，带「路」（请求参数用这个）。
  final String line;

  /// 上游 `DIRECTION` 字符串（`"1"` / `"2"`）。
  ///
  /// 用字符串而不是 `Direction` 枚举：本文件在 `core`-ish 的位置，导入
  /// `domain/entities/direction.dart` 会让它多一层依赖；而调用方拿到字符串后
  /// 走 `directionFromUpstream()` 转换，转换失败就是 `null`（不猜方向）。
  final String directionParam;

  /// 站序，**1 基**（与上游 `STATIONORDER` 一致）。
  final int sequence;

  /// ETA 用的 0 基站序。
  int get stationIndex => sequence - 1;

  @override
  String toString() => 'StationStopId($line/$directionParam#$sequence)';
}

/// 编码成站点 id。`sequence` 必须 ≥ 1，否则返回 `null` —— 0 基站序混进来
/// 是最容易发生的一类错，宁可不给 id 也不给一个会被解析成 `-1` 的 id。
String? encodeStationStopId({
  required String line,
  required String directionParam,
  required int sequence,
}) {
  if (line.isEmpty || directionParam.isEmpty || sequence < 1) {
    return null;
  }
  return '$line:$directionParam:$sequence';
}

/// 解析站点 id。格式不对返回 `null`，**不猜**。
///
/// 只认 `线路:方向:站序` 三段且站序为正整数。线路名本身可能含 `:` 吗？
/// 上游线路名是「3路」「观山湖1路」这类，不含 `:`；真要含了，从右侧切分
/// 仍然安全（线路名在左、方向与站序在右）。
StationStopId? parseStationStopId(String raw) {
  final int lastColon = raw.lastIndexOf(':');
  if (lastColon <= 0 || lastColon == raw.length - 1) {
    return null;
  }
  final int secondLastColon = raw.lastIndexOf(':', lastColon - 1);
  if (secondLastColon <= 0) {
    return null;
  }
  final String line = raw.substring(0, secondLastColon);
  final String directionParam = raw.substring(secondLastColon + 1, lastColon);
  // 空线路名或空方向必须拒掉：`1路::7` 从字符串上调子串完全合法，但它对应的
  // 方向参数 `""` 不可能匹配上游任何一个 `DIRECTION`，放过去只会在下游变成
  // 一条永远查不到的东西（R2：宁可判无效，不要留一个「看起来能用」的值）。
  if (line.isEmpty || directionParam.isEmpty) {
    return null;
  }
  final int? sequence = int.tryParse(raw.substring(lastColon + 1));
  if (sequence == null || sequence < 1) {
    return null;
  }
  return StationStopId(line: line, directionParam: directionParam, sequence: sequence);
}
