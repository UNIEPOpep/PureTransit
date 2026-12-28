// 首末班文案。`docs/UI-DESIGN.md` §4.3「线路概况」的纯函数层。
//
// 为什么从 `route_detail_page.dart` 的私有 `_splitFirstLast` 提到共享层：
// 线路详情页的 AppBar 与分析页的概况子页要说同一件事，两个私有实现早晚
// 会漂移（一个改了分隔符表、另一个没改），而这里的分隔符表是从上游实际
// 返回值里整理出来的规则，不是页面各自的偏好。
//
// **拆不了就原样显示**：`firstLast` 是上游自由文本（`DATA-CONTRACT.md`
// §2.5 只写「首末班时间」，没规定格式）。遇到 `全天运营` 这种，把它显示成
// 「首 全 · 末 天」就是把未知包装成已知（AGENTS.md R2）。三段的情况同理：
// 挑首尾两段等于猜哪两段是首末班，这里一律返回 null 让调用方走原文兜底。
//
// 纯 Dart：不 import `flutter/*`（纯函数层要能在纯 Dart VM 里断言）。

/// 分隔首末两段的分隔符。
///
/// 三种破折号都要收：上游同一个字段在不同线路里出现过 `-`、`—`（长破折号）
/// 与 `~`；`–`（en dash）是排版软件把 `-` 自动替换的常见结果。写出这条
/// 名单而不是用「非数字非冒号」，是因为后者会把 `06:20 至 23:00` 也拆开，
/// 而「至」这种中文连接词我们**没有**实测过，不能假设它可靠。
final RegExp _separator = RegExp(r'\s*[-–—~]\s*');

/// 首末班的两段。拆不出来时整体返回 `null`。
typedef FirstLastParts = ({String first, String last});

/// 把 `firstLast` 原文拆成首班与末班。
///
/// 返回 `null` 表示「这不是我们认得的首末班格式」——调用方应原样显示原文，
/// 不要拼一个结构化的假结论。
FirstLastParts? parseFirstLast(String? raw) {
  if (raw == null) return null;
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final List<String> parts = trimmed.split(_separator);
  if (parts.length != 2) return null;
  final String first = parts[0].trim();
  final String last = parts[1].trim();
  if (first.isEmpty || last.isEmpty) return null;
  return (first: first, last: last);
}

/// 首末班的展示文案。
///
/// - 能拆：`首 06:20 · 末 23:00`
/// - 拆不了但原文存在：原样返回原文（不加工）
/// - 原文为空或 null：返回 `null`，由调用方说「未知」，不要在这里编一个空串
String? firstLastLabel(String? raw) {
  final FirstLastParts? parts = parseFirstLast(raw);
  if (parts != null) return '首 ${parts.first} · 末 ${parts.last}';
  if (raw == null) return null;
  final String trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}
