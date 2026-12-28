// 对比表的 DAO。见 `lib/domain/repositories/compare_repository.dart` 的契约。
//
// 为什么重排走 `replaceAll` 的事务而不是逐条 `update slot`：拖动松手只有一次
// 落盘，半途失败必须整体回滚，否则会出现「两条线路共用同一个 slot」的中间态，
// 下次启动的排序就变成未定义了。

import 'package:drift/drift.dart';

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/compare_route.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/repositories/compare_repository.dart';
import 'app_database.dart' as db;

/// `CompareEntries` 表的读写。
final class CompareDao implements CompareRepository {
  CompareDao(this._db);

  final db.AppDatabase _db;

  @override
  Future<List<CompareRoute>> listAll() async {
    try {
      final List<db.CompareEntry> rows =
          await (_db.select(_db.compareEntries)..orderBy([
                (t) => OrderingTerm(expression: t.slot, mode: OrderingMode.asc),
                (t) => OrderingTerm(expression: t.addedAtMs, mode: OrderingMode.asc),
                (t) => OrderingTerm(expression: t.routeId, mode: OrderingMode.asc),
              ]))
              .get();
      return rows.map(_toRoute).toList(growable: false);
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  @override
  Future<void> replaceAll(List<CompareRoute> routes) async {
    try {
      await _db.transaction(() async {
        await _db.delete(_db.compareEntries).go();
        for (final CompareRoute route in routes) {
          await _db.into(_db.compareEntries).insert(_toCompanion(route));
        }
      });
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  @override
  Future<void> upsert(CompareRoute route) async {
    try {
      await _db
          .into(_db.compareEntries)
          .insert(_toCompanion(route), mode: InsertMode.insertOrReplace);
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  @override
  Future<void> remove(RouteDirectionKey key) async {
    try {
      await (_db.delete(
            _db.compareEntries,
          )..where((t) => t.routeId.equals(key.routeName) & t.direction.equals(key.direction.name)))
          .go();
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _db.delete(_db.compareEntries).go();
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  static db.CompareEntriesCompanion _toCompanion(CompareRoute route) {
    return db.CompareEntriesCompanion.insert(
      routeId: route.routeId,
      direction: route.direction.name,
      slot: route.slot,
      colorVariant: Value<int>(route.colorVariant),
      visible: Value<bool>(route.visible),
      addedAtMs: route.addedAtMs,
    );
  }

  static CompareRoute _toRoute(db.CompareEntry row) {
    return CompareRoute(
      routeId: row.routeId,
      direction: _directionOf(row.direction),
      slot: row.slot,
      colorVariant: row.colorVariant,
      visible: row.visible,
      addedAtMs: row.addedAtMs,
    );
  }

  /// 库里存的是枚举名（`upper` / `down`）。未知值不猜方向 —— 抛错让上层
  /// 显式失败，而不是悄悄变成上行（R2）。
  static Direction _directionOf(String raw) {
    for (final Direction direction in Direction.values) {
      if (direction.name == raw) return direction;
    }
    throw StateError('compare_entries 里有未知方向：$raw');
  }
}
