/// 脱敏。所有 `Failure.raw` 必须经过这里，见 `docs/ERRORS.md` §4 与 AGENTS.md R6。
///
/// 四件事：抹掉 host、抹掉非白名单 query value、抹掉像密钥的长十六进制串、
/// 把坐标舍到 3 位小数。
/// **保留路径与 query key** —— 排查时要能知道请求了哪个 CMD，value 才是敏感的。
library;

/// 单条原始信息的最大长度。超过则截断，见 `docs/ERRORS.md` §4.3。
///
/// 2 KB 是权衡：够看清上游返回的错误体，又不至于把整个班次表塞进 `raw`。
const int maxRawLength = 2048;

final RegExp _urlPattern = RegExp(r'''https?://[^\s"'<>]+''');

/// 像密钥的长十六进制串：32 位 MD5、40 位 SHA-1、64 位 SHA-256 都在内。
///
/// 两侧断言是必需的：`0.00669342162296594323` 的小数部分本身是一串 23 位
/// 十六进制字符，没有 `(?<![\d.])` 就会被整段换成 `<REDACTED_HEX>`，
/// 坐标规则根本没机会跑（见 `docs/ERRORS.md` §4.3）。
final RegExp _longHexPattern = RegExp(r'(?<![\d.])\b[0-9a-fA-F]{16,}\b(?![\d.])');
final RegExp _secretParamPattern = RegExp(
  r'(tk|key|token|appkey|sign|secret|password)=[^\s&"]+',
  caseSensitive: false,
);

/// 坐标舍入：小数点后 ≥4 位的数只留 3 位。见 `docs/ERRORS.md` §4.3。
///
/// 三个断言缺一不可：
/// - `(?<![\d.])` 排除「小数中间段」。没有它，`0.00669342162296594323`
///   的尾巴会被当成坐标截成 `0.006693421622965`，把常量改坏。
/// - `-?` 允许南纬西经。
/// - `(?![\d])` 排除更长的数被截半（`26.64701234` 若只匹配前段会留下残渣）。
final RegExp _coordinatePattern = RegExp(r'(?<![\d.])-?\d{1,3}\.\d{4,}(?![\d])');

/// 坐标保留的小数位数。3 位 ≈ 100 m，够定位到街区，不足以定位到人。
const int coordinateDecimals = 3;

/// 需要在 URL 里保留 value 的 query key。见 `docs/ERRORS.md` §4.2。
///
/// 封闭集合：`cmd` 的值是 1–3 位整数，不含身份信息，却是定位接口的唯一线索。
/// 新增接口时漏配的后果只是「多抹一个 value」，不是「多泄漏一个 value」。
const Set<String> _valueWhitelist = <String>{'cmd'};

/// 对一段文本做脱敏，并按需截断。
///
/// [input] 任意原始文本（异常消息、上游响应体、URL）。
/// 返回可直接展示的字符串；永不为 `null`，空输入返回空串。
String redact(String input) {
  if (input.isEmpty) {
    return input;
  }

  final redacted = input
      .replaceAllMapped(_urlPattern, (match) => _redactUrl(match[0] ?? ''))
      .replaceAll(_longHexPattern, '<REDACTED_HEX>')
      .replaceAllMapped(_secretParamPattern, (match) => '${match[1]}=<REDACTED>')
      // 坐标必须在 URL 之后：URL 里的经纬度已随 host/query 一起处理过，
      // 先跑坐标规则只会把 `<host-redacted>` 之类的产物再切一遍。
      .replaceAllMapped(_coordinatePattern, (match) => _roundCoordinate(match[0] ?? ''));

  return _truncate(redacted);
}

/// 把一个「小数点后 ≥4 位」的字面量截到 [coordinateDecimals] 位。
///
/// 用四舍五入而非直接裁字符：`26.6479` 应得 `26.648`，截断会得 `26.647`，
/// 后者在 100 m 量级上差了整整一格，会让两次相邻采样看起来相同。
String _roundCoordinate(String literal) {
  final value = double.tryParse(literal);
  if (value == null) {
    return literal;
  }
  return value.toStringAsFixed(coordinateDecimals);
}

/// 只脱敏 URL，不截断。供需要保留完整 URL 结构的场景单独调用。
String redactUrl(String url) =>
    url.replaceAllMapped(_urlPattern, (match) => _redactUrl(match[0] ?? ''));

/// 把 `scheme://<host>/<script>?cmd=104&tk=abc`
/// 变成 `<host-redacted>/<script>?cmd=104&tk=<REDACTED>`。
///
/// 这里刻意用占位符而不是真实上游域名与协议：R1 禁止完整域名出现在
/// 注释、日志、资源文件里，文档注释同样算；写死协议头也会被
/// `.github/workflows/ci.yml` 的红线检查拦下。
///
/// 规则见 `docs/ERRORS.md` §4.2：保留路径、保留 query key，移除 host 与 value。
String _redactUrl(String raw) {
  final Uri? uri = Uri.tryParse(raw);
  if (uri == null) {
    // 解析不了就不是一个真 URL，整段抹掉，避免把疑似域名漏出去。
    return '<host-redacted>';
  }

  final path = uri.path.isEmpty ? '/' : uri.path;

  if (uri.queryParameters.isEmpty) {
    return '<host-redacted>$path';
  }

  // 用 queryParametersAll 而非 queryParameters：后者会丢掉重复 key，
  // 而上游可能出现 `cmd=104&cmd=106` 这种拼接错误，丢掉就查不出问题。
  final keptParams = <String>[];
  for (final entry in uri.queryParametersAll.entries) {
    final keepValue = _valueWhitelist.contains(entry.key);
    for (final value in entry.value) {
      keptParams.add(keepValue ? '${entry.key}=$value' : '${entry.key}=<REDACTED>');
    }
  }

  return '<host-redacted>$path?${keptParams.join('&')}';
}

/// 超长截断。见 `docs/ERRORS.md` §4.3：>2 KB 截到 2 KB + `…[truncated]`。
String _truncate(String input) {
  if (input.length <= maxRawLength) {
    return input;
  }
  return '${input.substring(0, maxRawLength)}…[truncated]';
}
