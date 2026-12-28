/// `metro_links` 的 v6 → v7 迁移测试。
///
/// 为什么要单独测：迁移只对**已经装在用户手机上**的库生效，其它测试都用
/// `NativeDatabase.memory()` 现建库走 `onCreate`，永远碰不到 `onUpgrade`。
/// 「迁移写错了」在别处一条测试都抓不到，只会在真实用户升级后炸。
///
/// 用 Drift 官方的 schema 导出 + `SchemaVerifier`：`drift_schemas/drift_schema_v6.json`
/// 是**未改动的 v6 源码**导出的现场，`test/generated_migrations/schema_v6.dart`
/// 由它生成。用旧快照造库，再让当前的 `AppDatabase` 升级，才能同时验证
/// 「旧数据还在」和「新 schema 与生成代码一致」。
///
/// v7 只**新建一张表** `metro_links`，没有改任何老表。因此守的是五件事：
/// 1. 空库升级成功，`metro_links` 建出来了（含全部列）；
/// 2. 老库的用户数据（收藏、对比、线路目录）**一行不丢**；
/// 3. 新表初始为空 —— 老包里没有接驳数据，升上来也不该凭空冒出换乘标志（R2）；
/// 4. 唯一主键 `(route_id, direction, station_sequence, metro_line)` 真的生效，
///    重复插入被拒（不是「写了 primaryKey 就以为有约束」）；
/// 5. 外键 `route_id → routes.id` 级联：删线路时接驳行跟着走，不留孤儿。
///
/// 数据来源是 CMD=103 的 `StationRelatedRouteName[]`（`docs/PROTOCOL.md` §3.4）；
/// `station_sequence` 是 **1 基站序**（与 `route_stops.sequence` 同口径），
/// 不是响应里的 0 基 `stationindex` —— 这条规则由打包侧换算，客户端只存 1 基。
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

  /// 在 v6 现场里插一条线路（绕过生成代码，直接写 SQL）。
  void insertV6Route(sqlite3.Database raw, {required String id, required String name}) {
    raw.execute(
      'INSERT INTO routes (id, name, display_name, first_last, id_is_fallback) '
      'VALUES (?, ?, ?, ?, ?)',
      <Object?>[id, name, name.replaceAll('路', ''), null, 0],
    );
  }

  /// 在 v6 现场里插一条收藏（验证「用户数据不丢」用）。
  void insertV6Favorite(sqlite3.Database raw, {required int id, required String targetId}) {
    raw.execute(
      'INSERT INTO favorites (id, kind, target_id, display_name, '
      'route_direction, station_sequence, created_at_ms, sort_order) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[id, 'route', targetId, targetId.replaceAll('路', ''), 'upper', 3, 1700000000000, 0],
    );
  }

  /// 造一个 v6 库、按需插数据，再跑真实迁移并校验 schema。
  Future<db.AppDatabase> migrateFromV6(void Function(sqlite3.Database raw) seed) async {
    final schema = await verifier.schemaAt(6);
    seed(schema.rawDatabase);

    final database = db.AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(database, database.schemaVersion);
    opened.add(database);
    return database;
  }

  group('v6 → v7 metro_links 地铁接驳', () {
    test('空库升级：迁移成功，metro_links 为空', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {});

      final List<db.MetroLink> rows = await database.select(database.metroLinks).get();
      expect(rows, isEmpty, reason: '升级不该凭空造出接驳行（R2）');
    });

    test('五列都建出来了', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database
          .customSelect('PRAGMA table_info(metro_links)')
          .get();
      final Set<String> columns = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(
        columns,
        containsAll(<String>[
          'route_id',
          'direction',
          'station_sequence',
          'metro_line',
          'metro_color',
        ]),
      );
    });

    test('旧用户数据一条不丢（收藏仍在，接驳表为空）', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {
        insertV6Route(raw, id: '248路', name: '248路');
        insertV6Favorite(raw, id: 7, targetId: '248路');
      });

      final List<db.Favorite> favorites = await database.select(database.favorites).get();
      expect(favorites.single.targetId, '248路');
      expect(favorites.single.stationSequence, 3);

      final List<db.MetroLink> links = await database.select(database.metroLinks).get();
      expect(links, isEmpty, reason: '老库里没有接驳数据，升级后也不该有');
    });

    test('可以写入接驳行，读回的 1 基站序与线色原样保留', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {
        insertV6Route(raw, id: '248路', name: '248路');
      });

      await database
          .into(database.metroLinks)
          .insert(
            db.MetroLinksCompanion.insert(
              routeId: '248路',
              direction: 'upper',
              stationSequence: 44,
              metroLine: '3号线',
              metroColor: const Value<String>('f11b04'),
            ),
          );

      final List<db.MetroLink> rows = await database.select(database.metroLinks).get();
      expect(rows.single.stationSequence, 44);
      expect(rows.single.metroLine, '3号线');
      expect(rows.single.metroColor, 'f11b04');
    });

    test('同一站可接两条地铁（主键含 metro_line，两条都能存）', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {
        insertV6Route(raw, id: '100路', name: '100路');
      });

      // 「喷水池」实测同时接 1 号线与 2 号线（CMD=103 同 stationindex 两条记录）。
      await database.batch((Batch batch) {
        batch.insertAll(database.metroLinks, <db.MetroLinksCompanion>[
          db.MetroLinksCompanion.insert(
            routeId: '100路',
            direction: 'upper',
            stationSequence: 33,
            metroLine: '1号线',
            metroColor: const Value<String>('39c547'),
          ),
          db.MetroLinksCompanion.insert(
            routeId: '100路',
            direction: 'upper',
            stationSequence: 33,
            metroLine: '2号线',
            metroColor: const Value<String>('220eb9'),
          ),
        ]);
      });

      final List<db.MetroLink> rows = await database.select(database.metroLinks).get();
      expect(rows.length, 2);
      expect(rows.map((db.MetroLink r) => r.metroLine).toSet(), <String>{'1号线', '2号线'});
    });

    test('唯一主键生效：同一条接驳重复插入被拒', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {
        insertV6Route(raw, id: '248路', name: '248路');
      });

      final db.MetroLinksCompanion link = db.MetroLinksCompanion.insert(
        routeId: '248路',
        direction: 'upper',
        stationSequence: 44,
        metroLine: '3号线',
        metroColor: const Value<String>('f11b04'),
      );
      await database.into(database.metroLinks).insert(link);

      await expectLater(
        database.into(database.metroLinks).insert(link),
        throwsA(isA<sqlite3.SqliteException>()),
        reason: '主键 (route_id, direction, station_sequence, metro_line) 必须真的拦重复',
      );
    });

    test('外键级联：删线路，接驳行跟着删，不留孤儿', () async {
      final db.AppDatabase database = await migrateFromV6((sqlite3.Database raw) {
        insertV6Route(raw, id: '248路', name: '248路');
      });

      await database
          .into(database.metroLinks)
          .insert(
            db.MetroLinksCompanion.insert(
              routeId: '248路',
              direction: 'upper',
              stationSequence: 44,
              metroLine: '3号线',
              metroColor: const Value<String>('f11b04'),
            ),
          );

      await (database.delete(database.routes)..where((t) => t.id.equals('248路'))).go();

      final List<db.MetroLink> rows = await database.select(database.metroLinks).get();
      expect(rows, isEmpty, reason: 'onDelete: cascade 应带走接驳行');
    });
  });
}
