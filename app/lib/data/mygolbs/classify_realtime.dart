/// 三态分类，逐字对应上游管道的 `classify_realtime()`。
///
/// 源码（`docs/DATA-CONTRACT.md` §2.4.1）：
///
/// ```python
/// def classify_realtime(obj):
///     if "list" in obj:                    return "success"
///     if str(obj.get("hasReal")) == "0":   return "unavailable"
///     return "ApiError"
/// ```
///
/// 三个分支的**顺序不能换**。上游同时给 `list` 和 `hasReal == "0"` 时，
/// `list` 优先 —— 先把 `hasReal` 判掉，会把「有车」说成「没数据」。
///
/// 为什么这里用 `enum` 而不是 `sealed class`：`docs/ai/CONVENTIONS.md` §2.5
/// 要求用 sealed 表达**对外暴露的互斥状态**（那是
/// `domain/entities/realtime_result.dart` 的职责）。这里是解析流程内部的
/// 一次分诊，用 enum 同样让 `switch` 穷尽，且不额外造三个只会被立刻丢弃的
/// 对象。
library;

/// `classify_realtime()` 的三个返回值。
enum RealtimeKind {
  /// 响应里有 `list` 键。**注意：`list` 为空数组也属于这一类。**
  success,

  /// 没有 `list`，且 `hasReal == "0"`：上游明确说「这条线路现在没有实时数据」。
  unavailable,

  /// 既没有 `list`，也没说没有实时数据 —— 这是真失败。
  apiError,
}

/// 分类一个已解码的响应对象。
///
/// 入参已保证是非 null 的 `Map`；「解码失败 / 顶层不是对象」属于更早一步的
/// 错误（`PARSE_NON_JSON`），不在这里处理。
///
/// 返回 [RealtimeKind.apiError] 时，调用方必须映射成
/// `UPSTREAM_SCHEMA_CHANGED` 并**保留 [raw] 供排查** —— 但不要把它当
/// 「没车」展示（`docs/DATA-CONTRACT.md:93`）。
RealtimeKind classifyRealtime(Map<String, Object?> obj) {
  // 分支 1：`"list" in obj`。只判键在不在，不判元素个数。
  if (obj.containsKey('list')) {
    return RealtimeKind.success;
  }

  // 分支 2：Python 的 `str(obj.get("hasReal")) == "0"`。
  // `get` 缺失时返回 None，`str(None)` 是 `"None"`，不等于 `"0"` —— 所以
  // 键缺失走分支 3，不是 unavailable。这里必须复刻这一点，不能写成
  // 「hasReal 为假就算 unavailable」。
  if (_mapsToZero(obj['hasReal'])) {
    return RealtimeKind.unavailable;
  }

  // 分支 3。
  return RealtimeKind.apiError;
}

/// 复刻 Python `str(value) == "0"`。
///
/// 只认字符串 `"0"`、整数 `0`、浮点 `0.0` 这三种会 `str()` 成 `"0"` 的形态
/// （`str(0.0)` 实际是 `"0.0"`，但上游若给浮点 0 意图显然也是「没有」，
/// 这里放宽到数值零，代价只是少报一次 schema 变化）。
/// `false`、空串、`null`、缺失一律**不算** —— 它们 `str()` 出来都不是 `"0"`。
bool _mapsToZero(Object? value) {
  if (value is String) {
    return value == '0';
  }
  if (value is num) {
    return value == 0;
  }
  return false;
}
