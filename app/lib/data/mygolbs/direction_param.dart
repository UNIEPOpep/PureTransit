/// 上游 `DIRECTION` 参数的取值换算。
///
/// 纯 Dart，不 import `flutter/*`（AGENTS.md R3）。放在 `data/` 而不是 `domain/`，
/// 因为 `"1"` / `"2"` 是**上游协议的编码**，不是我们的领域概念：领域里只有
/// [Direction.upper] / [Direction.down]，一旦把 `"1"` 写进实体，上层就会有人
/// 拿它当业务值比较（`docs/DATA-CONTRACT.md` §2.4.1）。
library;

import '../../domain/entities/direction.dart';

/// 把 [Direction] 换成长度 1 的上游 `DIRECTION` 字符串。
///
/// - [Direction.upper] → `"1"`
/// - [Direction.down] → `"2"`
///
/// 依据：`app/lib/data/mygolbs/client.dart` 的 `fetchRealtimeVehicles` 文档与
/// `DATA-CONTRACT.md` §2.4.1 的实测（`upperOrDown` 是字符串 `"1"` / `"2"`，
/// 不是数字也不是 `upper`/`down` 字面量）。
///
/// **不要**写成 `direction.index + 1`：枚举顺序哪天被调整，这里会静默变成
/// 上行下行互换 —— 那种错误在 UI 上表现为「车都往反方向开」，不报错。
String upstreamDirection(Direction direction) => switch (direction) {
  Direction.upper => '1',
  Direction.down => '2',
};

/// 上游 `DIRECTION` 字符串解析回 [Direction]。
///
/// 无法识别的值返回 `null`，**不要猜成 `upper`**（R2：上游给了新编码时，
/// 猜错方向比拒绝解析更难排查）。
Direction? directionFromUpstream(String? raw) => switch (raw?.trim()) {
  '1' => Direction.upper,
  '2' => Direction.down,
  _ => null,
};
