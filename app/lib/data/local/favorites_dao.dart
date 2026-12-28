// 收藏表的 DAO。
//
// 只做「表 ↔ 值对象」的搬运与唯一键语义，不放业务判断（排序策略在仓储层，
// 页面语义在 usecase 层）。
//
// 为什么单独一个 DAO 而不是把 SQL 塞进 features：收藏是本地不可再生的用户数据，
// 所有读写都必须经过同一处唯一键定义（种类 + 目标 id + 方向），否则
// `favorites_identity` 那个表达式唯一索引就白建了（见 `app_database.dart` 的 onCreate）。
//
// 为什么给 `app_database.dart` 起别名：Drift 为 `Favorites` 表生成的行类名字
// 也叫 `Favorite`，与本文件要返回的领域实体 `Favorite`（`domain/entities/favorite.dart`）
// 完全同名。不加别名时裸写 `Favorite` 会 `ambiguous_import`，而且更危险的是
// 一旦解析到生成的行类，DAO 就会把「库的行」当「域实体」交给上层 ——
// 上层拿到的是 `kind`/`targetId` 两个裸字符串而不是 `FavoriteKind`/`FavoriteKey`，
// 编译照样通过，语义已经错了。别名让两者在源码里**不可能**混起来。

import 'package:drift/drift.dart';

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/favorite.dart';
import 'app_database.dart' as db;

/// `Favorites` 表的读写。
///
/// 所有方法失败时抛 [Failure]（`DB_QUERY_FAILED`），**不**返回空列表冒充结果（R2）。
final class FavoritesDao {
  FavoritesDao(this._db);

  final db.AppDatabase _db;

  /// 全部收藏，按 `sort_order` 升序（用户排出来的顺序）。
  ///
  /// 第二关键字 `created_at_ms DESC, id ASC` 与迁移回填规则一致：正常情况
  /// `sort_order` 已经唯一，走不到这里；只有库被外部改过（两行同序）时
  /// 才靠它给出确定顺序，免得列表每次刷新都换位。
  Future<List<Favorite>> listAll() async {
    try {
      final List<db.Favorite> rows =
          await (_db.select(_db.favorites)..orderBy([
                (t) => OrderingTerm(expression: t.sortOrder, mode: OrderingMode.asc),
                (t) => OrderingTerm(expression: t.createdAtMs, mode: OrderingMode.desc),
                (t) => OrderingTerm(expression: t.id, mode: OrderingMode.asc),
              ]))
              .get();
      return rows.map(_toFavorite).toList(growable: false);
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  /// 是否已收藏。
  Future<bool> isFavorite(FavoriteKey key) async => await _find(key) != null;

  /// 收藏。已存在则原样返回既有记录（幂等），不抛唯一约束冲突。
  Future<Favorite> add(Favorite favorite) async {
    try {
      final Favorite? existing = await _find(favorite.key);
      if (existing != null) {
        return existing;
      }
      // 「取 max + 1」与插入必须在同一个事务里：分两步做时，两个并发 add
      // 会读到同一个 max，插出两行同序的收藏，而 sort_order 没有唯一约束
      // （拖拽重写顺序时允许短暂重复）。同序的后果是列表顺序不确定。
      final (int id, int sortOrder) = await _db.transaction(() async {
        final QueryRow maxRow = await _db
            .customSelect('SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM favorites')
            .getSingle();
        final int next = maxRow.read<int>('max_order') + 1;
        final int insertedId = await _db
            .into(_db.favorites)
            .insert(
              db.FavoritesCompanion.insert(
                kind: favorite.key.kind.name,
                targetId: favorite.key.targetId,
                displayName: favorite.displayName,
                routeDirection: Value<String?>(favorite.key.direction?.name),
                stationSequence: Value<int?>(favorite.key.stationSequence),
                createdAtMs: favorite.createdAt.millisecondsSinceEpoch,
                sortOrder: Value<int>(next),
              ),
            );
        return (insertedId, next);
      });
      return Favorite(
        id: id,
        key: favorite.key,
        displayName: favorite.displayName,
        createdAt: favorite.createdAt,
        sortOrder: sortOrder,
      );
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      // 并发插入撞上唯一索引时，既有多半已经写进去了：再查一次，查到就当幂等成功。
      final Favorite? raced = await _findQuietly(favorite.key);
      if (raced != null) {
        return raced;
      }
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  /// 取消收藏。不存在则什么都不做（幂等）。
  Future<void> remove(FavoriteKey key) async {
    try {
      await (_db.delete(_db.favorites)..where((t) => _whereKey(t, key))).go();
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  /// 一次性重写多条 `sort_order`（单事务）。
  ///
  /// 只更新已存在的行：传进来的键若已被别处删掉（页面还拿着旧列表），跳过
  /// 而不是插入一条残缺记录 —— 拖动重排不该把删掉的收藏复活。
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {
    if (orders.isEmpty) return;
    try {
      await _db.transaction(() async {
        for (final MapEntry<FavoriteKey, int> entry in orders.entries) {
          await (_db.update(_db.favorites)..where((t) => _whereKey(t, entry.key))).write(
            db.FavoritesCompanion(sortOrder: Value<int>(entry.value)),
          );
        }
      });
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  Future<Favorite?> _find(FavoriteKey key) async {
    try {
      final db.Favorite? row = await (_db.select(
        _db.favorites,
      )..where((t) => _whereKey(t, key))).getSingleOrNull();
      return row == null ? null : _toFavorite(row);
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  Future<Favorite?> _findQuietly(FavoriteKey key) async {
    try {
      final db.Favorite? row = await (_db.select(
        _db.favorites,
      )..where((t) => _whereKey(t, key))).getSingleOrNull();
      return row == null ? null : _toFavorite(row);
    } catch (_) {
      // 显式忽略：这条只为「撞了唯一索引，看看到底写进去没有」。
      // 真查不出来就由调用方抛原始的 insert 异常，不在这里掩盖（R10）。
      return null;
    }
  }

  /// 库里的行 → 领域实体。
  ///
  /// `kind` / `route_direction` 在库里是裸字符串（TEXT 列，Drift 不会替我们
  /// 校验枚举）。读到表外取值说明数据被外部改过或版本回滚过，这里**抛**
  /// 而不是回落成 `stop` / `upper`：猜一个值会让用户收藏的东西静默变成别的东西（R2）。
  Favorite _toFavorite(db.Favorite row) {
    try {
      return Favorite(
        id: row.id,
        key: FavoriteKey(
          kind: FavoriteKind.values.byName(row.kind),
          targetId: row.targetId,
          direction: row.routeDirection == null
              ? null
              : Direction.values.byName(row.routeDirection as String),
          stationSequence: row.stationSequence,
        ),
        displayName: row.displayName,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAtMs, isUtc: true),
        sortOrder: row.sortOrder,
      );
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  /// 唯一键判定，与 `Favorites` 表的 `uniqueKeys` 及表达式唯一索引逐项一致。
  ///
  /// `route_direction` 与 `station_sequence` 为 NULL 时用 `isNull()` 而不是
  /// `equals('')` / `equals(0)`：列里存的就是 NULL，空串与 0 都是别的值
  /// （R2，见 `app_database.dart` 的 onCreate 注释）。
  Expression<bool> _whereKey(db.$FavoritesTable t, FavoriteKey key) {
    final Direction? direction = key.direction;
    final int? sequence = key.stationSequence;
    return t.kind.equals(key.kind.name) &
        t.targetId.equals(key.targetId) &
        (direction == null ? t.routeDirection.isNull() : t.routeDirection.equals(direction.name)) &
        (sequence == null ? t.stationSequence.isNull() : t.stationSequence.equals(sequence));
  }
}
