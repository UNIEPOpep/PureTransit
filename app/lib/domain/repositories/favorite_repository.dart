// 收藏仓储接口。
//
// 纯 Dart，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
// 实现放 `data/repositories/favorite_repository_impl.dart`（Drift）。

import '../entities/favorite.dart';

/// 收藏的读写入口。
///
/// 只列 UI 真正需要的四个动作。刻意不做 `updateFavorite`：收藏没有可编辑字段
/// （展示名是快照，改它等于改历史），要改名就先取消再收藏。
abstract interface class FavoriteRepository {
  /// 全部收藏，按收藏时间倒序（最近收藏在最上面）。
  ///
  /// 读失败抛 [Failure]（`dbQueryFailed`），**不得返回空列表冒充「没有收藏」**（R2）。
  Future<List<Favorite>> listAll();

  /// 是否已收藏。
  ///
  /// 与 [toggle] 用同一个唯一键语义（种类 + 目标 id + 方向）。
  Future<bool> isFavorite(FavoriteKey key);

  /// 收藏。已存在则什么都不做（幂等），不抛唯一约束冲突。
  ///
  /// 返回落库后的记录（带真实 [Favorite.id] 与 [Favorite.createdAt]）。
  Future<Favorite> add(Favorite favorite);

  /// 取消收藏。不存在则什么都不做（幂等）。
  Future<void> remove(FavoriteKey key);

  /// 一次性重写多条收藏的 `sort_order`（拖动松手时整表落盘）。
  ///
  /// 必须在一个事务里完成：中途失败留下「两条同序」的中间态，下次启动的
  /// 顺序就变成未定义（`docs/UI-DESIGN.md` §4.1 收藏排序 D2）。
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders);
}
