/// `route_polylines` 的 v4 → v5 迁移测试。
///
/// 为什么要单独测：迁移只对**已经装在用户手机上**的库生效，其它测试都用
/// `NativeDatabase.memory()` 现建库走 `onCreate`，永远碰不到 `onUpgrade`。
/// 「迁移写错了」在别处一条测试都抓不到，只会在真实用户升级后炸。
///
/// 用 Drift 官方的 schema 导出 + `SchemaVerifier`：`drift_schemas/drift_schema_v4.json`
/// 是**未改动的 v4 源码**导出的现场，`test/generated_migrations/schema_v4.dart`
/// 由它生成。用旧快照造库，再让当前的 `AppDatabase` 升级，才能同时验证
/// 「旧数据还在」和「新 schema 与生成代码一致」。
///
/// v5 只**新增一张表**，没有改任何老列。因此这里守的和 v4 不同：
/// 1. 老表一列不少、一行不丢（收藏、对比、偏好、静态包投影全在）；
/// 2. `route_polylines` 建出来了，列与设计一致；
/// 3. 主键是 `(route_id, direction)` —— 同一条线路上下行是**两条**不同折线；
/// 4. 空库升级不会因为新表的外键而失败（`route_id` 引用 `routes(id)`）。
///
/// 第 4 条是真实风险：`route_polylines` 带 `onDelete: cascade` 外键，
/// 若 `beforeOpen` 的 `PRAGMA foreign_keys` 在迁移期间是开着的，插数据顺序
/// 错了会直接抛。空库这条用例把「升级本身会不会炸」单独钉死。
library;

import 'package:drift/drift.dart' hide isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:puretransit/data/local/favorites_dao.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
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

  /// 在 v4 现场里插一条线路 + 一条收藏（绕过生成代码，直接写 SQL）。
  ///
  /// 不走 `DatabaseAtV4` 的 companion：那需要 `--data-classes` 生成配套类，
  /// 而这里只要「旧库长这样」这一个事实，SQL 最直白也最不容易随生成代码漂移。
  void insertV4Favorite(
    sqlite3.Database raw, {
    required int id,
    required String kind,
    required String targetId,
    required String displayName,
    String? direction,
    int? stationSequence,
    required int createdAtMs,
    int sortOrder = 0,
  }) {
    raw.execute(
      'INSERT INTO favorites (id, kind, target_id, display_name, '
      'route_direction, station_sequence, created_at_ms, sort_order) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        id,
        kind,
        targetId,
        displayName,
        direction,
        stationSequence,
        createdAtMs,
        sortOrder,
      ],
    );
  }

  /// 造一个 v4 库、按需插数据，再跑真实迁移并校验 schema。
  Future<db.AppDatabase> migrateFromV4(void Function(sqlite3.Database raw) seed) async {
    final schema = await verifier.schemaAt(4);
    seed(schema.rawDatabase);

    final database = db.AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(database, database.schemaVersion);
    opened.add(database);
    return database;
  }

  group('v4 → v5 route_polylines', () {
    test('空库升级：迁移成功，新表存在且为空', () async {
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {});

      final List<db.RoutePolyline> rows = await database.select(database.routePolylines).get();
      expect(rows, isEmpty, reason: '新表在升级后必须是空表，不能凭空造线');
    });

    test('route_polylines 的列与设计一致', () async {
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database
          .customSelect('PRAGMA table_info(route_polylines)')
          .get();
      final Set<String> columns = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(columns, containsAll(<String>['route_id', 'direction', 'encoded', 'point_count']));
    });

    test('主键是 (route_id, direction)：同线路上下行可以各存一条', () async {
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {});

      await database
          .into(database.routes)
          .insert(
            db.RoutesCompanion.insert(
              id: '229路',
              name: '229路',
              displayName: '229',
              idIsFallback: const Value<bool>(false),
            ),
          );

      await database
          .into(database.routePolylines)
          .insert(
            db.RoutePolylinesCompanion.insert(
              routeId: '229路',
              direction: 'upper',
              encoded: 'aaaa',
              pointCount: 2,
            ),
          );
      // 同一个 route_id 的第二条：只靠 route_id 做键会在这里炸。
      await database
          .into(database.routePolylines)
          .insert(
            db.RoutePolylinesCompanion.insert(
              routeId: '229路',
              direction: 'down',
              encoded: 'bbbb',
              pointCount: 3,
            ),
          );

      final List<db.RoutePolyline> rows = await database.select(database.routePolylines).get();
      // 排序在这里做：这条用例只关心「两条都进去了、键没冲突」，
      // SQL 排序是另一个被测对象，不该混进来。
      expect(rows.map((db.RoutePolyline r) => r.direction).toList()..sort(), <String>[
        'down',
        'upper',
      ]);
    });

    test('旧收藏一条不丢：数据、方向、站序、sort_order 全部原样保留', () async {
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {
        insertV4Favorite(
          raw,
          id: 1,
          kind: 'stop',
          targetId: 's1',
          displayName: '头桥',
          createdAtMs: 1700000001000,
          sortOrder: 0,
        );
        insertV4Favorite(
          raw,
          id: 2,
          kind: 'direction',
          targetId: '3路',
          displayName: '3路 · 第 5 站',
          direction: 'upper',
          stationSequence: 5,
          createdAtMs: 1700000002000,
          sortOrder: 1,
        );
        insertV4Favorite(
          raw,
          id: 3,
          kind: 'direction',
          targetId: '3路',
          displayName: '3路',
          direction: 'down',
          createdAtMs: 1700000003000,
          sortOrder: 2,
        );
      });

      final List<Favorite> all = await FavoritesDao(database).listAll();
      expect(all, hasLength(3), reason: 'v5 只加表，不许碰收藏');

      // 顺序来自 sort_order，不是 created_at 重算出来的。
      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['s1', '3路', '3路']);
      expect(all.map((Favorite f) => f.sortOrder).toList(), <int>[0, 1, 2]);

      final Favorite withSeq = all.firstWhere(
        (Favorite f) =>
            f.key.kind == FavoriteKind.direction &&
            f.key.direction == Direction.upper &&
            f.key.stationSequence == 5,
      );
      expect(withSeq.displayName, '3路 · 第 5 站');
      expect(withSeq.createdAt.millisecondsSinceEpoch, 1700000002000);

      // 未知站序仍然是 null，迁移不得把它填成 0（AGENTS.md R2）。
      final Favorite noSeq = all.firstWhere(
        (Favorite f) => f.key.kind == FavoriteKind.direction && f.key.direction == Direction.down,
      );
      expect(noSeq.key.stationSequence, isNull);
    });

    test('对比集合的持久化字段原样保留', () async {
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {
        raw.execute(
          'INSERT INTO routes (id, name, display_name, id_is_fallback) VALUES (?, ?, ?, ?)',
          <Object?>['229路', '229路', '229', 0],
        );
        raw.execute(
          'INSERT INTO compare_entries '
          '(route_id, direction, slot, color_variant, visible, added_at_ms) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          <Object?>['229路', 'upper', 0, 2, 1, 1700000000000],
        );
      });

      final List<db.CompareEntry> rows = await database.select(database.compareEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.routeId, '229路');
      expect(rows.single.direction, 'upper');
      expect(rows.single.slot, 0);
      expect(rows.single.colorVariant, 2);
      expect(rows.single.visible, isTrue);
      expect(rows.single.addedAtMs, 1700000000000);
    });

    test('老表一张不少：升级前后 sqlite_master 的表集合只增不减', () async {
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE ?",
            variables: const <Variable<String>>[Variable<String>('sqlite_%')],
          )
          .get();
      final Set<String> names = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(names, contains('route_polylines'));
      expect(
        names,
        containsAll(<String>[
          'routes',
          'route_directions',
          'stops',
          'route_stops',
          'favorites',
          'vehicle_cache',
          'eta_history',
          'pack_meta',
          'punctuality_buckets',
          'attendance_days',
          'attendance_summaries',
          'compare_entries',
          'app_prefs',
        ]),
      );
    });

    test('空 encoded 能插进去但读取侧要当「没有折线」——这条只钉住存储层不拦', () async {
      // 说明：`encoded` 是 NOT NULL，但在 SQLite 里空串是合法值。真正的
      // 「空串不许入库」由导入侧（`staticpack_importer._readPolylines`）拦，
      // 因为**入库路径只有导入与迁移**，而迁移不会写这张新表。
      // 这条用例记录的是这个分层决定：约束放在导入侧而不是 CHECK 约束，
      // 是为了让测试能直接造出「空串行」来验证读取侧的诚实降级。
      final db.AppDatabase database = await migrateFromV4((sqlite3.Database raw) {});

      await database
          .into(database.routes)
          .insert(
            db.RoutesCompanion.insert(
              id: '229路',
              name: '229路',
              displayName: '229',
              idIsFallback: const Value<bool>(false),
            ),
          );

      await database.customStatement(
        'INSERT INTO route_polylines (route_id, direction, encoded, point_count) '
        'VALUES (?, ?, ?, ?)',
        <Object?>['229路', 'upper', '', 0],
      );

      final List<db.RoutePolyline> rows = await database.select(database.routePolylines).get();
      expect(rows.single.encoded, isEmpty);
      expect(rows.single.pointCount, 0);
    });
  });
}
