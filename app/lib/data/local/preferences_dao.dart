// `PreferencesRepository` 的 Drift 实现，落 `app_prefs` 表。
//
// 这张表与 `favorites.sort_order`、`compare_entries` 在同一次 v3 → v4 迁移里
// 建出来（`docs/UI-DESIGN.md` §4.6「偏好存储」、§8 第 2 步的 D2/D7）。
// 迁移测试证明表建出来了，本文件负责证明它能当偏好存储用。

import 'package:drift/drift.dart' show InsertMode;

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/repositories/preferences_repository.dart';
import 'app_database.dart' as db;

/// 偏好存储。
///
/// 失败一律抛 [Failure]（`DB_QUERY_FAILED`），**不**把读失败折叠成「没设置过」
/// （AGENTS.md R2 / R10）：设置页据此显示「读取失败」，而不是悄悄退回默认值
/// 再把用户的深色偏好冲掉。
final class PreferencesDao implements PreferencesRepository {
  PreferencesDao(this._db);

  final db.AppDatabase _db;

  @override
  Future<String?> read(String key) async {
    try {
      final db.AppPref? row = await (_db.select(
        _db.appPrefs,
      )..where((db.$AppPrefsTable table) => table.key.equals(key))).getSingleOrNull();
      return row?.value;
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    try {
      if (value == null) {
        // 删除而不是写空串：`tables.dart` 的 `AppPrefs` 注释写明
        // 「没设置过」与「设置成空」是两件事。
        await (_db.delete(
          _db.appPrefs,
        )..where((db.$AppPrefsTable table) => table.key.equals(key))).go();
        return;
      }
      await _db
          .into(_db.appPrefs)
          .insert(
            db.AppPrefsCompanion.insert(key: key, value: value),
            // 同一个键重复写是覆盖，不是第二行（主键就是 `key`）。
            mode: InsertMode.insertOrReplace,
          );
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  @override
  Future<Map<String, String>> readAll() async {
    try {
      final List<db.AppPref> rows = await _db.select(_db.appPrefs).get();
      // 不排序：调用方要的是按 key 取值，顺序没有语义。做成 map 顺便保证
      // 同一个键不会出现两次（主键已保证，这里只是接口形状更直接）。
      return <String, String>{for (final db.AppPref row in rows) row.key: row.value};
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }
}
