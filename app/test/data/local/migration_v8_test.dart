/// `route_fares` 的 v7 → v8 迁移测试。
///
/// 为什么要单独测：迁移只对**已经装在用户手机上**的库生效，其它测试都用
/// `NativeDatabase.memory()` 现建库走 `onCreate`，永远碰不到 `onUpgrade`。
/// 「迁移写错了」在别处一条测试都抓不到，只会在真实用户升级后炸。
///
/// 用 Drift 官方的 schema 导出 + `SchemaVerifier`（`docs/UI-DESIGN.md` §8
/// 第 2 步要求的那套机制）：`drift_schemas/drift_schema_v7.json` 是**未改动的
/// v7 源码**导出的现场，`test/generated_migrations/schema_v7.dart` 由它生成。
/// 用旧快照造库，再让当前的 `AppDatabase` 升级，才能同时验证「旧数据还在」
/// 和「新 schema 与生成代码一致」。
///
/// v8 只**新建一张表** `route_fares`，没有改任何老表。因此守的是五件事：
/// 1. 空库升级成功，`route_fares` 建出来了（含全部列）；
/// 2. 老库的用户数据（收藏、对比、偏好、线路目录、地铁接驳）**一行不丢**；
/// 3. 新表初始为空 —— 老包里没有票价数据，升上来也不该凭空冒出「2 元」（R2）；
/// 4. 主键 `(route_id, direction)` 真的生效，重复插入被拒；
/// 5. 外键 `route_id → routes.id` 级联：删线路时票价行跟着走，不留孤儿。
///
/// 数据来源是 CMD=103 的 `commonts` 第 0 段（`docs/PROTOCOL.md` §3.5）。
/// `fare_yuan` 可空且 **NULL 才是「认不出」的唯一表达** —— 写 0 会被读成
/// 「查到了且免费」，写 2 会被读成「全城统一两块」，都是编造。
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

  /// 在 v7 现场里插一条线路（绕过生成代码，直接写 SQL）。
  void insertV7Route(sqlite3.Database raw, {required String id, required String name}) {
    raw.execute(
      'INSERT INTO routes (id, name, display_name, first_last, id_is_fallback) '
      'VALUES (?, ?, ?, ?, ?)',
      <Object?>[id, name, name.replaceAll('路', ''), null, 0],
    );
  }

  /// 在 v7 现场里插一条收藏（验证「用户数据不丢」用）。
  void insertV7Favorite(sqlite3.Database raw, {required int id, required String targetId}) {
    raw.execute(
      'INSERT INTO favorites (id, kind, target_id, display_name, '
      'route_direction, station_sequence, created_at_ms, sort_order) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[id, 'route', targetId, targetId.replaceAll('路', ''), 'upper', 3, 1700000000000, 7],
    );
  }

  /// 在 v7 现场里插一条地铁接驳（验证「v7 的表没被动过」用）。
  void insertV7MetroLink(sqlite3.Database raw, {required String routeId}) {
    raw.execute(
      'INSERT INTO metro_links (route_id, direction, station_sequence, metro_line, metro_color) '
      'VALUES (?, ?, ?, ?, ?)',
      <Object?>[routeId, 'upper', 44, '3号线', 'f11b04'],
    );
  }

  /// 造一个 v7 库、按需插数据，再跑真实迁移并校验 schema。
  Future<db.AppDatabase> migrateFromV7(void Function(sqlite3.Database raw) seed) async {
    final schema = await verifier.schemaAt(7);
    seed(schema.rawDatabase);

    final database = db.AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(database, database.schemaVersion);
    opened.add(database);
    return database;
  }

  group('v7 → v8 route_fares 票价', () {
    test('空库升级：迁移成功，route_fares 为空', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {});

      final List<db.RouteFare> rows = await database.select(database.routeFares).get();
      expect(rows, isEmpty, reason: '升级不该凭空造出票价行（R2）');
    });

    test('四列都建出来了', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database
          .customSelect('PRAGMA table_info(route_fares)')
          .get();
      final Set<String> columns = rows.map((QueryRow r) => r.read<String>('name')).toSet();
      expect(columns, <String>{'route_id', 'direction', 'fare_yuan', 'fare_raw'});
    });

    test('fare_yuan 与 fare_raw 都可空/带默认，老包升级后是 NULL 而非 0', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {
        insertV7Route(raw, id: '248路', name: '248路');
      });

      // 只写主键 + 方向：另两列由默认值补。用生成的 companion 走真实插入路径，
      // 这样「列上没有 NOT NULL 兜底」这件事才会真的暴露出来。
      await database
          .into(database.routeFares)
          .insert(
            db.RouteFaresCompanion.insert(
              routeId: '248路',
              direction: 'upper',
              fareYuan: const Value<double?>(null),
            ),
          );

      final db.RouteFare row = await database.select(database.routeFares).getSingle();
      expect(row.fareYuan, isNull, reason: '认不出票价必须是 NULL，不能是 0 元（R2）');
      expect(row.fareRaw, '', reason: 'fare_raw 的默认值是空串');
    });

    test('旧数据一条不丢：收藏、地铁接驳、线路目录都还在', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {
        insertV7Route(raw, id: '248路', name: '248路');
        insertV7Favorite(raw, id: 1, targetId: '248路');
        insertV7MetroLink(raw, routeId: '248路');
      });

      final List<db.Favorite> favorites = await database.select(database.favorites).get();
      expect(favorites.single.id, 1);
      expect(favorites.single.stationSequence, 3, reason: '站序语义在迁移中不得改变');
      expect(favorites.single.sortOrder, 7, reason: 'v3→v4 回填的顺序不得被 v8 重置');

      final List<db.MetroLink> links = await database.select(database.metroLinks).get();
      expect(links.single.metroLine, '3号线');

      final List<db.Route> routes = await database.select(database.routes).get();
      expect(routes.single.id, '248路');
    });

    test('主键 (route_id, direction) 真的拦重复', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {
        insertV7Route(raw, id: '248路', name: '248路');
      });

      final db.RouteFaresCompanion fare = db.RouteFaresCompanion.insert(
        routeId: '248路',
        direction: 'upper',
        fareYuan: const Value<double?>(2),
      );
      await database.into(database.routeFares).insert(fare);

      await expectLater(
        database.into(database.routeFares).insert(fare),
        throwsA(isA<sqlite3.SqliteException>()),
        reason: '主键 (route_id, direction) 必须真的拦重复',
      );
    });

    test('同一线路的两个方向是两行，互不覆盖', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {
        insertV7Route(raw, id: '248路', name: '248路');
      });

      await database
          .into(database.routeFares)
          .insert(
            db.RouteFaresCompanion.insert(
              routeId: '248路',
              direction: 'upper',
              fareYuan: const Value<double?>(2),
            ),
          );
      await database
          .into(database.routeFares)
          .insert(
            db.RouteFaresCompanion.insert(
              routeId: '248路',
              direction: 'down',
              fareYuan: const Value<double?>(2.5),
            ),
          );

      final List<db.RouteFare> rows = await database.select(database.routeFares).get();
      expect(rows.length, 2);
      expect(rows.map((db.RouteFare r) => r.fareYuan).toList()..sort(), <double?>[2, 2.5]);
    });

    test('外键级联：删线路，票价行跟着删，不留孤儿', () async {
      final db.AppDatabase database = await migrateFromV7((sqlite3.Database raw) {
        insertV7Route(raw, id: '248路', name: '248路');
      });

      await database
          .into(database.routeFares)
          .insert(
            db.RouteFaresCompanion.insert(
              routeId: '248路',
              direction: 'upper',
              fareYuan: const Value<double?>(2),
            ),
          );

      await (database.delete(database.routes)..where((t) => t.id.equals('248路'))).go();

      final List<db.RouteFare> rows = await database.select(database.routeFares).get();
      expect(rows, isEmpty, reason: 'onDelete: cascade 应带走票价行');
    });
  });
}
