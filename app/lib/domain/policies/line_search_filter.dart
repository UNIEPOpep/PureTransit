/// 线路搜索的二次精确过滤。语义见 `docs/DATA-CONTRACT.md` §2.6.2。
///
/// 纯 Dart：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
///
/// 为什么必须有这个文件：上游的线路搜索是**子串包含匹配**，返回顺序也不可信
/// （实测 `KEYWORD=1` 里 `11路` 排在 `1路` 前）。`CMD=119` 用 `KEY=3路` 会同时
/// 返回 `13路`、`23路`、`703路`……
///
/// 直接按上游顺序展示就是把「上游猜的」当成「用户要的」（R2）。
/// 但全部丢弃也不对：用户搜 `3` 想找 `13路` 时，只给他一条 `3路` 等于逼他
/// 再输一遍。`DATA-CONTRACT.md` §2.6.2（2026-11-16 变更）因此要求
/// **按匹配等级排名展示**：`3路` 一定在最上面，其余按等级与号码排在后面。
library;

/// 数字型查询的判定：字母前缀 + 数字，如 `3`、`K3`、`253`。
///
/// 不用 `\d`：Dart 的 `\d` 跟随 Unicode 开关，写死 `[0-9]` 才能保证
/// 「3路」在任何 SDK 上都被当成同一条线路（与 `route_display.dart` 一致）。
final RegExp _numericQuery = RegExp(r'^[A-Za-z]*[0-9]+$');

/// 线路名的前导数字 token，如 `3路` → `3`、`K3路` → `K3`、`253路大站快车` → `253`。
///
/// 注意它**不是** `displayLine`：`displayLine` 要求整串匹配
/// （`253路大站快车` 原样返回），而这里只取前导 token —— 后者才能
/// 让 `253` 同时命中 `253路` 与 `253路大站快车`（`T3.1` 的验收口径）。
///
/// 名字带 `Pattern` 后缀是为了不与 [LineQuery._leadingToken] 字段撞名 ——
/// 同名字段会遮蔽库级私有变量，`firstMatch` 会被解析到 `String?` 上。
final RegExp _leadingTokenPattern = RegExp(r'^([A-Za-z]*[0-9]+)路');

/// 一次已规范化的线路查询。
///
/// 规范化只做三件事：trim、去尾随「路」、小写。**不改动任何线路数据**。
final class LineQuery {
  const LineQuery._(this.raw, this._normalized, this._leadingToken);

  /// 把用户输入变成查询。返回 `null` 表示输入为空（调用方应报
  /// `ErrorCodes.inputEmptyQuery`，不要拿空查询去发请求）。
  static LineQuery? parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    // `3路` 与 `3` 是同一个查询：用户既可能贴上游原名，也可能只打数字。
    // 去掉尾随「路」只影响判定方式，不影响展示 —— 展示用的是 [raw]。
    var normalized = trimmed;
    if (normalized.length > 1 && normalized.endsWith('路')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    final numeric = _numericQuery.hasMatch(normalized);
    return LineQuery._(
      trimmed,
      normalized.toLowerCase(),
      numeric ? normalized.toLowerCase() : null,
    );
  }

  /// 用户原始输入（已 trim），用于回显。
  final String raw;

  final String _normalized;

  /// 非 `null` 表示这是数字型查询，必须走「前导 token 相等」。
  final String? _leadingToken;

  /// 是否数字型查询（等号匹配）。非数字型走子串包含。
  bool get isNumeric => _leadingToken != null;

  /// 这条线路名与本次查询的匹配等级。`null` 表示完全不相干，不展示。
  ///
  /// 等级数字越小越靠前（`docs/DATA-CONTRACT.md` §2.6.2）：
  /// - [LineMatch.exact] `3` → `3路`（号码 token 整串相等）
  /// - [LineMatch.prefix] `3` → `3路大站快车`（号码 token 以查询开头但更长）
  /// - [LineMatch.contains] `3` → `13路`、`253路`（号码 token 里含查询）
  /// - [LineMatch.name] 非数字型查询的名字子串命中，如 `花溪` → `花溪13路`
  ///
  /// 为什么 prefix 单独一档：`3` 搜 `3路` 与 `31路` 都是「以 3 开头」，但用户
  /// 打 `3` 时八成要 `3路`；把它们排在同一档会让 `31路` 与 `3路` 抢位置。
  ///
  /// 非数字型查询只有 [LineMatch.name] 一档（名字子串包含）：这类查询没有
  /// 号码可比，硬造等级只会让排序看起来有依据、实际没有。
  LineMatch? matchOf(String lineName) {
    final String lower = lineName.toLowerCase();
    final String? token = _leadingToken;
    if (token == null) {
      return lower.contains(_normalized) ? LineMatch.name : null;
    }
    final RegExpMatch? match = _leadingTokenPattern.firstMatch(lineName);
    if (match == null) {
      // 名字没有前导数字 token（`花溪13路`、`G2(甜蜜社区专线二)`）。
      // 数字型查询看它的号码是否含查询 —— `花溪13路` 里的 `13` 确实含 `3`，
      // 用户搜 `3` 时把它列在最后是合理的。
      final String? digits = _digitsOf(lower);
      if (digits == null || !digits.contains(token)) {
        return null;
      }
      return LineMatch.contains;
    }
    final String candidate = match.group(1)!.toLowerCase();
    if (candidate == token) {
      return LineMatch.exact;
    }
    if (candidate.startsWith(token)) {
      return LineMatch.prefix;
    }
    if (candidate.contains(token)) {
      return LineMatch.contains;
    }
    return null;
  }

  /// 线路名是否会被展示（任一等级都算）。
  bool matches(String lineName) => matchOf(lineName) != null;

  /// 从线路名里抽出**全部**数字，用于非标准命名的排名。
  ///
  /// `花溪13路` → `13`；`G2(甜蜜社区专线二)` → `2`。取第一段连续数字：
  /// 这类名字里的第二段数字通常不是线路号（专线编号、年份等）。
  static String? _digitsOf(String lower) {
    final RegExpMatch? digits = RegExp(r'[0-9]+').firstMatch(lower);
    return digits?.group(0);
  }
}

/// 一次查询与一条线路名的匹配等级。数字越小越靠前，见 [LineQuery.matchOf]。
///
/// 用 `enum` 的声明顺序当排序权重：`index` 直接参与比较，新增等级时只要
/// 按「越靠前越精确」的顺序插进声明即可，不用再维护一张权重表。
enum LineMatch {
  /// 号码 token 与查询整串相等：`3` → `3路`。
  exact,

  /// 号码 token 以查询开头但更长：`3` → `31路`、`3` → `3路大站快车`。
  prefix,

  /// 号码 token 里含查询但不在开头：`3` → `13路`、`3` → `253路`。
  contains,

  /// 非数字型查询的名字子串命中：`花溪` → `花溪13路`。
  name,
}

/// 便捷入口：`query` 为空返回 `false`（空查询不该匹配任何线路）。
bool lineMatchesQuery(String lineName, String query) {
  final parsed = LineQuery.parse(query);
  return parsed != null && parsed.matches(lineName);
}

/// 按 `DATA-CONTRACT.md` §2.6.2 的规则给搜索结果排名。
///
/// 返回一个新列表，**不改动入参**；无关的线路已被剔除。
///
/// 排序键（依次比较）：
/// 1. 匹配等级 [LineMatch]；
/// 2. **纯数字线路在前**（`3路` 排在 `K3路` 之前）—— 用户打数字时，
///    纯数字线是更可能的意图；
/// 3. 号码数值升序（`3路` < `13路` < `23路` < `103路`；按数值不按字典序，
///    否则 `103路` 会排在 `13路` 前面）；
/// 4. 名字字典序，保证同号码不同形态（`3路` / `3路大站快车`）顺序稳定。
///
/// 第 2 条不适用于非数字型查询：`花溪`、`K3` 这类查询里「纯数字优先」没有
/// 意义（它们本来就带字母），此时所有命中都同属 [LineMatch.name]。
List<T> rankLineMatches<T>(List<T> entries, String query, {required String Function(T) nameOf}) {
  final LineQuery? parsed = LineQuery.parse(query);
  if (parsed == null) {
    return <T>[];
  }
  final ranked = <_Ranked<T>>[];
  for (final T entry in entries) {
    final LineMatch? level = parsed.matchOf(nameOf(entry));
    if (level == null) {
      continue;
    }
    ranked.add(_Ranked<T>(entry, level, nameOf(entry)));
  }
  ranked.sort(_compareRanked);
  return <T>[for (final _Ranked<T> row in ranked) row.entry];
}

/// 排名比较。抽出来是为了让 `sort` 的 `compare` 保持纯函数、可单测。
int _compareRanked<T>(_Ranked<T> a, _Ranked<T> b) {
  final int byLevel = a.level.index.compareTo(b.level.index);
  if (byLevel != 0) {
    return byLevel;
  }
  // 只在数字型查询下比较「纯数字优先」与数值；非数字型查询没有号码语义。
  if (a.level != LineMatch.name) {
    final bool aPlain = a.isPlainNumber;
    final bool bPlain = b.isPlainNumber;
    if (aPlain != bPlain) {
      return aPlain ? -1 : 1;
    }
    final int? aNumber = a.number;
    final int? bNumber = b.number;
    if (aNumber != null && bNumber != null && aNumber != bNumber) {
      return aNumber.compareTo(bNumber);
    }
  }
  return a.name.compareTo(b.name);
}

/// 一条待排名的线路，连同算好的排序键。
///
/// 排序键在构造时算一次：`sort` 的 `compare` 会被调用 O(n log n) 次，
/// 每次重跑正则会把 828 条线路的排序变成明显的卡顿。
final class _Ranked<T> {
  _Ranked(this.entry, this.level, this.name)
    : isPlainNumber = _plainNumberPattern.hasMatch(name),
      number = _numberOf(name);

  final T entry;
  final LineMatch level;
  final String name;

  /// 名字的号码 token 是否**纯数字**（无字母前缀）：`3路` 是，`K3路` 不是。
  ///
  /// 判定用整串是否符合 `^[0-9]+路…`，不能用 `_plainNumberPattern` 只看
  /// 前导 token —— 那会把 `K3路` 也算成纯数字。
  final bool isPlainNumber;

  /// 号码 token 的数值。`K3` → 3；无号码时 `null`（排在有序的那批后面）。
  final int? number;

  static final RegExp _plainNumberPattern = RegExp(r'^[0-9]+路');

  static int? _numberOf(String name) {
    final RegExpMatch? match = RegExp(r'[0-9]+').firstMatch(name);
    if (match == null) {
      return null;
    }
    return int.tryParse(match.group(0)!);
  }
}
