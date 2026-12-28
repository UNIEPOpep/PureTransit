/// 线路名的显示形态。规则见 `docs/DATA-CONTRACT.md` §2.6.1。
///
/// 纯 Dart：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

/// 与上游管道 `display_line()` 完全等价的显示名换算。
///
/// 上游源码（`docs/DATA-CONTRACT.md` §2.6.1）：
///
/// ```python
/// def display_line(line):
///     m = re.fullmatch(r"([A-Za-z]*\d+)路", line)
///     return m.group(1) if m else line
/// ```
///
/// 三个必须守住的点：
///
/// 1. **`fullmatch`，不是 `search`**。只认「若干 ASCII 字母 + 若干数字 + `路`」
///    且占满整个字符串：`3路`→`3`、`K3路`→`K3`、`13路`→`13`；
///    而 `开阳1路`、`夜间1路`、`1路区间` 一律原样返回 —— 它们不是纯编号。
/// 2. **只用于展示**。请求参数 `LINENAME` / `KEYWORD` 仍用带「路」的原名
///    （`docs/DATA-CONTRACT.md` §2.6「这只是**显示**用」）。
/// 3. **幂等**。`displayLine('3')` 仍是 `'3'`（没有「路」可去），所以同一函数
///    也能规范化用户输入的关键词 —— 搜索结果过滤正依赖这一点。
String displayLine(String line) {
  final RegExpMatch? match = _numberedLine.firstMatch(line);
  if (match == null || match.start != 0 || match.end != line.length) {
    return line;
  }
  return match.group(1)!;
}

/// `[A-Za-z]*` + `[0-9]+` + `路`，并用首尾锚点复刻 `fullmatch` 的「占满全文」。
///
/// 不用 `\d`：Dart 的 `\d` 语义随 Unicode 开关变化，而 Python 的 `\d` 在
/// 未加 `re.ASCII` 时匹配全 Unicode 数字。上游实际数据里没有阿拉伯-印度数字，
/// 但把 `[0-9]` 写死才能保证「同一个 3路 换个编码还是同一个 3路」。
final RegExp _numberedLine = RegExp(r'^([A-Za-z]*[0-9]+)路$');
