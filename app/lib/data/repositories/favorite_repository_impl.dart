// 收藏仓储的 Drift 实现。
//
// 这一层薄到几乎只是转发：真正的 SQL 在 [FavoritesDao] 里，异常折叠成
// [Failure] 也在那里做。**不要为了「看起来有实现」在这里再包一层 try/catch** ——
// 重复折叠会让同一次失败被记两次日志，且第二层拿到的已经是 `Failure` 而不是
// 原始异常，`Failure.fromException` 只会把字符串化的消息再脱敏一遍，丢栈。

import '../../domain/entities/favorite.dart';
import '../../domain/repositories/favorite_repository.dart';
import '../local/favorites_dao.dart';

/// 用本地库实现 [FavoriteRepository]。
final class FavoriteRepositoryImpl implements FavoriteRepository {
  const FavoriteRepositoryImpl(this._dao);

  final FavoritesDao _dao;

  @override
  Future<List<Favorite>> listAll() => _dao.listAll();

  @override
  Future<bool> isFavorite(FavoriteKey key) => _dao.isFavorite(key);

  @override
  Future<Favorite> add(Favorite favorite) => _dao.add(favorite);

  @override
  Future<void> remove(FavoriteKey key) => _dao.remove(key);

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) => _dao.updateSortOrders(orders);
}
