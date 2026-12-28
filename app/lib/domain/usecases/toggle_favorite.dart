/// 收藏 / 取消收藏一个目标。
///
/// 为什么要有这层用例而不是 UI 直接调仓储：收藏有两个仓储方法
/// （`isFavorite` 与 `add` / `remove`），「按当前状态决定加还是删」
/// 这个判断放 UI 里会散落到每个按钮，而它恰恰是**必须一致**的规则
/// （`docs/ARCHITECTURE.md:68` 把 `ToggleFavorite` 列在 `domain/usecases/`）。
library;

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../entities/favorite.dart';
import '../repositories/favorite_repository.dart';

/// 一次收藏切换的结果。
///
/// 返回「变成了什么状态」而不是 `void`：UI 要据此决定提示文案与图标，
/// 让它再查一次 `isFavorite` 会多一次数据库读、且中间可能被别的路径改掉
/// （两次读之间没有任何事务保证）。
final class ToggleFavoriteResult {
  const ToggleFavoriteResult({required this.favorite, required this.added});

  /// 切换后的记录。取消收藏时是被删掉的那条（[added] 为 false）。
  final Favorite favorite;

  /// true = 这次是新增收藏，false = 这次是取消收藏。
  final bool added;
}

/// 收藏切换用例。
final class ToggleFavorite {
  const ToggleFavorite(this._repository);

  final FavoriteRepository _repository;

  /// 切换 [favorite] 的收藏状态。
  ///
  /// [favorite] 必须带 [FavoriteKey]；`id` 与 `createdAt` 在新增时由实现
  /// 决定（[Favorite.notPersistedId] 表示「还没落库」）。取消收藏只用到
  /// [favorite.key]。
  ///
  /// 失败时抛 [Failure]（`dbQueryFailed`），**不返回「切换成功」的假象**
  /// （R2）。仓储本身幂等，所以并发下重复调用不会抛唯一约束冲突。
  Future<ToggleFavoriteResult> call(Favorite favorite) async {
    // `targetId` 是空串时不可能匹配到任何目标：`routes.id` / `stops.id`
    // 都不会是空串（`data/local/tables.dart`）。放过它会写进一条
    // 永远点不开的收藏，属于「把无效数据当有效」。
    if (favorite.key.targetId.trim().isEmpty) {
      throw Failure.of(ErrorCodes.inputEmptyQuery, hint: '收藏目标缺少标识，无法收藏');
    }

    final bool exists = await _repository.isFavorite(favorite.key);
    if (exists) {
      await _repository.remove(favorite.key);
      return ToggleFavoriteResult(favorite: favorite, added: false);
    }

    final Favorite stored = await _repository.add(favorite);
    return ToggleFavoriteResult(favorite: stored, added: true);
  }
}
