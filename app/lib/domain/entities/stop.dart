/// 站点实体。字段语义见 `docs/DATA-CONTRACT.md` §5.3，术语见 `docs/GLOSSARY.md`。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../../core/coord/gcj02.dart';

/// 一条线路方向上的一个站点。
///
/// 同名的两站**不是同一个 [Stop]**：上游在不同线路里给的 `id` 不同，坐标也
/// 可能相差几十米（同名不同址在贵阳存在，见 `docs/MAP.md` §4.4）。判定
/// 「是不是同一站」是 `RouteLayerManager` 的事，不是本类型的事——本类型只
/// 如实保存上游给的一条记录（AGENTS.md R2）。
final class Stop {
  const Stop({required this.id, required this.name, required this.position, this.sequence});

  /// 上游站 id。**可能为空串**（部分命令不返回 id，见 `docs/DATA-CONTRACT.md` §2.9）。
  final String id;

  /// 上游原始站名，**不做任何规范化**。
  ///
  /// 形如 `头桥`、`头桥②`、`头桥(东)`（`docs/MAP.md` §4.4）。规范化只在比较
  /// 站名时做，展示用的一律是原始名——把 `头桥②` 显示成 `头桥` 会让用户
  /// 以为坐错站。
  final String name;

  /// 站点坐标，**GCJ-02**（AGENTS.md R9，`docs/DATA-CONTRACT.md` §6.1）。
  final GeoPoint position;

  /// 该站在本线路方向中的序号，**1 基**（`docs/GLOSSARY.md:17`）。
  ///
  /// 与 CMD=104 返回里的 `stationIndex`（0 基）不是一回事，别混。
  /// 缺失时为 `null`，**不用 0 或下标顶替**（R2）。
  final int? sequence;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Stop &&
          other.id == id &&
          other.name == name &&
          other.position == position &&
          other.sequence == sequence);

  @override
  int get hashCode => Object.hash(id, name, position, sequence);

  /// 坐标不进 `toString()`：日志里坐标只保留 3 位小数（`docs/ERRORS.md` §4.3）。
  @override
  String toString() => 'Stop($id, $name, seq: $sequence)';
}
