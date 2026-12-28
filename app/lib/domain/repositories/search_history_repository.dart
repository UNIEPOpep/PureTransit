// 搜索历史的读写（`docs/UI-DESIGN.md` §4.5「空输入：显示最近 20 条历史记录」）。
//
// 存 `app_prefs` 一行 JSON，而不是建一张表：这份数据是「最近打过的几个词」，
// 没有查询需求、没有跨表关联，为它加一张表只会多一次迁移。
//
// 纯 Dart 接口，实现在 `data/local/`。
library;

abstract interface class SearchHistoryRepository {
  /// 最近的历史，最近打的在前，最多 [maxEntries] 条。
  Future<List<String>> recent();

  /// 记一条。已经在列表里就提到最前（不产生重复），返回更新后的列表。
  Future<List<String>> record(String query);

  /// 删一条，返回更新后的列表。
  Future<List<String>> remove(String query);

  /// 全清。
  Future<void> clear();

  /// 上限。§4.5 写的是 20 条。
  static const int maxEntries = 20;
}
