/// 线路搜索结果。语义见 `docs/DATA-CONTRACT.md` §2.6.2。
///
/// 纯 Dart 值对象：不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
library;

import '../../core/error/failure.dart';
import 'line_entry.dart';

/// 线路搜索的三态结果。
///
/// 为什么不是 `List<LineEntry>`：搜索会失败，而失败必须能携带 [Failure]
/// （R10 禁止静默失败）。返回裸列表时调用方无法区分「搜到了 0 条」和
/// 「请求失败了」，只能靠 `null` 或空列表猜 —— 那就是把未知包装成已知（R2）。
sealed class LineSearchResult {
  const LineSearchResult();
}

/// 搜索成功。[entries] 可能为空 —— 空结果是正常答案，不是错误。
final class LineSearchSuccess extends LineSearchResult {
  LineSearchSuccess({required this.query, required this.rawCount, required List<LineEntry> entries})
    : entries = List<LineEntry>.unmodifiable(entries);

  /// 用户输入的原始关键词（已 trim，未规范化）。
  final String query;

  /// 上游返回了多少条（去重后的线路数），**未经精确过滤**。
  ///
  /// 留着它是为了让「过滤掉了多少条」可核对：搜「3」时上游给 473 条线路、
  /// 精确匹配只剩 1 条。只报 1 条会让人以为上游本来就很准，而真实情况是
  /// 上游做了包含匹配，客户端剔掉了 472 条（`DATA-CONTRACT.md` §2.6.2）。
  final int rawCount;

  /// 精确过滤后的线路，顺序沿用上游首次出现的顺序。
  final List<LineEntry> entries;

  @override
  String toString() => 'LineSearchSuccess($query, raw: $rawCount, kept: ${entries.length})';
}

/// 搜索失败。[failure] 已在构造时脱敏（见 `core/error/failure.dart`）。
final class LineSearchError extends LineSearchResult {
  const LineSearchError(this.failure);

  final Failure failure;

  @override
  String toString() => 'LineSearchError(${failure.code})';
}
