/// 线路方向。术语见 `docs/GLOSSARY.md`，字段语义见 `docs/DATA-CONTRACT.md` §2.6。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

/// 一条线路的两个方向。
///
/// 取值来自上游 `upperOrDown` / 请求参数 `DIRECTION`。**它不代表地理方向**：
/// `docs/GLOSSARY.md:125` 写得很明确——「`upperOrDown` 是上游的编号，
/// **不代表地理方向**。3 路的『上行』可能是往南」。
///
/// 因此任何需要「往哪边走」的地方只能用坐标算，不得从本枚举推断朝向
/// （AGENTS.md R2：不得把未知包装成已知）。
enum Direction {
  /// 上游 `DIRECTION == "1"`（`app/lib/data/mygolbs/client.dart:63` 的注释：
  /// `"1"` 上行、`"2"` 下行）。
  upper,

  /// 上游 `DIRECTION == "2"`。
  down,
}
