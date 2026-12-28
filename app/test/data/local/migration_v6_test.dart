/// `route_directions` 的 v5 → v6 迁移测试。
///
/// 为什么要单独测：迁移只对**已经装在用户手机上**的库生效，其它测试都用
/// `NativeDatabase.memory()` 现建库走 `onCreate`，永远碰不到 `onUpgrade`。
/// 「迁移写错了」在别处一条测试都抓不到，只会在真实用户升级后炸。
///
/// 用 Drift 官方的 schema 导出 + `SchemaVerifier`：`drift_schemas/drift_schema_v5.json`
/// 是**未改动的 v5 源码**导出的现场，`test/generated_migrations/schema_v5.dart`
/// 由它生成。用旧快照造库，再让当前的 `AppDatabase` 升级，才能同时验证
/// 「旧数据还在」和「新 schema 与生成代码一致」。
///
/// v6 只给 `route_directions` **加三列**，没有新建表也没有改老列。因此守的
/// 是四件事：
/// 1. 老列与老数据一列不少、一行不丢（站序、站数原样保留）；
/// 2. 三列都建出来了，且**第一列的默认值不说话**：`first_time` / `last_time`
///    是 NULL（不是 `00:00`），`segment_count` 是 0（不是 1）。这是 R2 的
///    落点 —— 老库里确实没有首末班，填一个时间等于编事实；
/// 3. 首末班是**方向**属性：同一线路的 upper 与 down 可以各存各的，
///    写一个不会盖掉另一个（实测 308 条双方向线路里 175 条两方向不同）；
/// 4. 空库升级不会因为新列而失败。
library;

import 'package:drift/drift.dart' hide isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:sqlite3/sqlite3.dart' as sqlite3;
import 'package:test/test.dart';

import '../../generated_migrations/schema.dart';

void main() {
  late SchemaVerifier verifier;

  /// 每个用例开出来的库，统一在这里关。
  ///
  /// 不用 `addTearDown`：本机跑测试走的是 `tool/_testshim/lib/test.dart` 的
  /// 手写 shim（`package:test` 在沙箱里起不来，见 `tools/run_app_tests.sh` 头注），
  /// 它没有实现 `addTearDown`。顶层 `tearDown` 在 shim 与真 `package:test`
  /// 下语义一致：作用于本文件的所有用例。
  final List<db.AppDatabase> opened = <db.AppDatabase>[];

  setUp(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  tearDown(() async {
    for (final db.AppDatabase database in opened) {
      await database.close();
    }
    opened.clear();
  });

  /// 在 v5 现场里插一条线路（绕过生成代码，直接写 SQL）。
  ///
  /// 不走 `DatabaseAtV5` 的 companion：那需要 `--data-classes` 生成配套类，
  /// 而这里只要「旧库长这样」这一个事实，SQL 最直白也最不容易随生成代码漂移。
  void insertV5Route(sqlite3.Database raw, {required String id, required String name}) {
    raw.execute(
      'INSERT INTO routes (id, name, display_name, first_last, id_is_fallback) '
      'VALUES (?, ?, ?, ?, ?)',
      <Object?>[id, name, name.replaceAll('路', ''), null, 0],
    );
  }

  void insertV5Direction(
    sqlite3.Database raw, {
    required String routeId,
    required String direction,
    required int stopCount,
  }) {
    raw.execute(
      'INSERT INTO route_directions (route_id, direction, stop_count) VALUES (?, ?, ?)',
      <Object?>[routeId, direction, stopCount],
    );
  }

  /// 造一个 v5 库、按需插数据，再跑真实迁移并校验 schema。
  Future<db.AppDatabase> migrateFromV5(void Function(sqlite3.Database raw) seed) async {
    final schema = await verifier.schemaAt(5);
    seed(schema.rawDatabase);

    final database = db.AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(database, database.schemaVersion);
    opened.add(database);
    return database;
  }

  group('v5 → v6 route_directions 首末班', () {
    test('空库升级：迁移成功，route_directions 为空', () async {
      final db.AppDatabase database = await migrateFromV5((sqlite3.Database raw) {});

      final List<db.RouteDirection> rows = await database.select(database.routeDirections).get();
      expect(rows, isEmpty, reason: '升级不该凭空造出方向行');
    });

    test('三列都建出来了', () async {
      final db.AppDatabase database = await migrateFromV5((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database
          .customSelect('PRAGMA table_info(route_directions)')
          .get();
      final Set<String> columns = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(columns, containsAll(<String>['first_time', 'last_time', 'segment_count']));
    });

    test('旧方向行一条不丢，且新列是「不知道」而不是编出来的时间', () async {
      final db.AppDatabase database = await migrateFromV5((sqlite3.Database raw) {
        insertV5Route(raw, id: '229路', name: '229路');
        insertV5Direction(raw, routeId: '229路', direction: 'upper', stopCount: 41);
        insertV5Direction(raw, routeId: '229路', direction: 'down', stopCount: 39);
      });

      final List<db.RouteDirection> rows = await database.select(database.routeDirections).get()
        ..sort((db.RouteDirection a, db.RouteDirection b) => a.direction.compareTo(b.direction));

      expect(rows.map((db.RouteDirection r) => r.direction), <String>['down', 'upper']);
      expect(rows.map((db.RouteDirection r) => r.stopCount), <int>[39, 41]);

      // R2 的落点：老库里没有首末班，升级后必须是 NULL / 0。
      // 填 `00:00` 会让界面显示「首 00:00 · 末 00:00」，用户照着走不到车。
      for (final db.RouteDirection row in rows) {
        expect(row.firstTime, isNull, reason: '首班时间不得用默认值顶替');
        expect(row.lastTime, isNull, reason: '末班时间不得用默认值顶替');
        expect(row.segmentCount, 0, reason: '0 = 没带分段信息，1 会把未知说成已知');
      }
    });

    test('首末班按方向存：上下行各写各的，互不覆盖', () async {
      final db.AppDatabase database = await migrateFromV5((sqlite3.Database raw) {
        insertV5Route(raw, id: 'B272路', name: 'B272路');
        insertV5Direction(raw, routeId: 'B272路', direction: 'upper', stopCount: 30);
        insertV5Direction(raw, routeId: 'B272路', direction: 'down', stopCount: 28);
      });

      // 实测数据：B272 上行 07:40-20:00、下行 08:00-19:00。这两个值必须能
      // 同时存在——若首末班挂在 routes 表（线路级），后写的一条会盖掉前一条，
      // 另一个方向就显示错的班次。
      await (database.update(
        database.routeDirections,
      )..where((t) => t.routeId.equals('B272路') & t.direction.equals('upper'))).write(
        const db.RouteDirectionsCompanion(
          firstTime: Value<String?>('07:40'),
          lastTime: Value<String?>('20:00'),
          segmentCount: Value<int>(1),
        ),
      );
      await (database.update(
        database.routeDirections,
      )..where((t) => t.routeId.equals('B272路') & t.direction.equals('down'))).write(
        const db.RouteDirectionsCompanion(
          firstTime: Value<String?>('08:00'),
          lastTime: Value<String?>('19:00'),
          segmentCount: Value<int>(1),
        ),
      );

      final List<db.RouteDirection> rows = await database.select(database.routeDirections).get()
        ..sort((db.RouteDirection a, db.RouteDirection b) => a.direction.compareTo(b.direction));

      expect(rows.length, 2);
      expect(rows[0].direction, 'down');
      expect(rows[0].firstTime, '08:00');
      expect(rows[0].lastTime, '19:00');
      expect(rows[1].direction, 'upper');
      expect(rows[1].firstTime, '07:40');
      expect(rows[1].lastTime, '20:00');
    });

    test('分段数能表达「早晚两段」', () async {
      final db.AppDatabase database = await migrateFromV5((sqlite3.Database raw) {
        insertV5Route(raw, id: '60路', name: '60路');
        insertV5Direction(raw, routeId: '60路', direction: 'upper', stopCount: 12);
      });

      // 实测：`60·高铁快车` 早 06:40-07:00、晚 15:30-16:50，是两段。
      // 只存首末班（06:40 / 16:50）会让人以为全天都在跑。
      await database
          .update(database.routeDirections)
          .write(
            const db.RouteDirectionsCompanion(
              firstTime: Value<String?>('06:40'),
              lastTime: Value<String?>('16:50'),
              segmentCount: Value<int>(2),
            ),
          );

      final db.RouteDirection row = (await database.select(database.routeDirections).get()).single;
      expect(row.segmentCount, 2);
      expect(row.firstTime, '06:40');
      expect(row.lastTime, '16:50');
    });

    test('老收藏与对比数据在这次升级里一条不动', () async {
      final db.AppDatabase database = await migrateFromV5((sqlite3.Database raw) {
        raw.execute(
          'INSERT INTO favorites (id, kind, target_id, display_name, '
          'route_direction, station_sequence, created_at_ms, sort_order) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          <Object?>[7, 'route', '248路', '248', 'upper', 3, 1700000000000, 0],
        );
        raw.execute(
          'INSERT INTO compare_entries (route_id, direction, slot, color_variant, '
          'visible, added_at_ms) VALUES (?, ?, ?, ?, ?, ?)',
          <Object?>['248路', 'upper', 0, 0, 1, 1700000000000],
        );
      });

      final List<db.Favorite> favorites = await database.select(database.favorites).get();
      final List<db.CompareEntry> compares = await database.select(database.compareEntries).get();

      expect(favorites.single.targetId, '248路');
      expect(favorites.single.stationSequence, 3);
      expect(compares.single.routeId, '248路');
      expect(compares.single.visible, isTrue);
    });
  });
}
