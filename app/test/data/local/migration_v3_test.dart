/// `favorites` 表的 v2 → 最新版迁移测试（v3 的 `station_sequence` 列与唯一索引重建）。
///
/// **注意**：`AppDatabase` 总是升到 `schemaVersion` 的最新值，v4 之后这里
/// 跑的是 v2 → v4。本文件只断言 v3 那一跳带来的行为（站序列存在、旧行
/// 还在、索引带上了站序），v4 的 `sort_order` 回填由
/// `migration_v4_test.dart` 用 schema 快照覆盖 —— 两者分工不同，不重复。
///
/// 为什么要单独测这一条：迁移只对**已经装在用户手机上**的库生效，而所有其它
/// 测试都用 `NativeDatabase.memory()` 现建库 —— 现建库走的是 `onCreate`，
/// 永远碰不到 `onUpgrade`。也就是说「迁移写错了」这件事，在别处一条测试都
/// 抓不到，只会在真实用户升级 App 之后炸。
///
/// 具体守两件事：
/// 1. 老的收藏记录**不丢**，升级后 `station_sequence` 为 NULL；
/// 2. 唯一索引真的重建了（旧的表达式索引不含站序，若被 `CREATE UNIQUE INDEX
///    IF NOT EXISTS` 静默跳过，升级后仍然会把两站收藏压成一条）。
library;

import 'dart:io';

// `hide isNull`：drift 与 matcher 都导出 `isNull`，不隐藏会 ambiguous_import。
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:test/test.dart';

/// v2 时代的 `favorites` 建表语句。
///
/// 与 v2 的生成器输出一致：没有 `station_sequence` 列，唯一索引是三元
/// （`kind, target_id, COALESCE(route_direction, '')`）。
/// 真实 v2 用户库的表集合（13 张业务表）。
///
/// **为什么不再是「只建 favorites 一张表」**：v6 的迁移要
/// `ALTER TABLE route_directions ADD COLUMN first_time`，而 v1 就存在的
/// 静态包表在真实用户库里是齐的。旧版这里只建了 `favorites`，于是
/// v2 → v6 的整条链一跑到 v6 就 `no such table: route_directions` ——
/// 那是**假现场**造成的假失败，不是迁移的缺陷。
///
/// 下面的 DDL 逐字取自 `drift_schemas/drift_schema_v3.json` 实例化出的
/// `sqlite_master`，只把 v3 才加的 `favorites.station_sequence` 去掉
/// （v2 → v3 的唯一变化就是这一列），并补上 `onCreate` 里用
/// `customStatement` 建的表达式唯一索引（drift 快照不含自建索引）。
const List<String> _v2Statements = <String>[
  'CREATE TABLE "routes" ("id" TEXT NOT NULL, "name" TEXT NOT NULL, '
      '"display_name" TEXT NOT NULL, "first_last" TEXT NULL, '
      '"id_is_fallback" INTEGER NOT NULL DEFAULT 0 '
      'CHECK (id_is_fallback IN (0, 1)), PRIMARY KEY(id))',
  'CREATE TABLE "route_directions" ("route_id" TEXT NOT NULL '
      'REFERENCES routes(id)ON DELETE CASCADE, "direction" TEXT NOT NULL, '
      '"stop_count" INTEGER NOT NULL, PRIMARY KEY(route_id, direction))',
  'CREATE TABLE "stops" ("id" TEXT NOT NULL, "name" TEXT NOT NULL, '
      '"lat" REAL NOT NULL, "lng" REAL NOT NULL, PRIMARY KEY(id))',
  'CREATE TABLE "route_stops" ("route_id" TEXT NOT NULL '
      'REFERENCES routes(id)ON DELETE CASCADE, "direction" TEXT NOT NULL, '
      '"stop_id" TEXT NOT NULL REFERENCES stops(id) ON DELETE CASCADE, '
      '"sequence" INTEGER NOT NULL, PRIMARY KEY(route_id, direction, sequence))',
  'CREATE TABLE "favorites" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"kind" TEXT NOT NULL, "target_id" TEXT NOT NULL, '
      '"display_name" TEXT NOT NULL, "route_direction" TEXT NULL, '
      '"created_at_ms" INTEGER NOT NULL, '
      'UNIQUE(kind, target_id, route_direction))',
  'CREATE UNIQUE INDEX favorites_identity ON favorites '
      "(kind, target_id, COALESCE(route_direction, ''))",
  'CREATE TABLE "vehicle_cache" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"line_name" TEXT NOT NULL, "direction" TEXT NOT NULL, '
      '"bus_number" TEXT NOT NULL, "status" TEXT NOT NULL, '
      '"status_type_raw" TEXT NOT NULL, "lat" REAL NOT NULL, "lng" REAL NOT NULL, '
      '"focus_station_name" TEXT NULL, "distance_to_next_stop_m" REAL NULL, '
      '"heading_degrees" REAL NULL, "station_index" INTEGER NULL, '
      '"bus_type" TEXT NULL, "observed_at_ms" INTEGER NOT NULL, '
      '"fetched_at_ms" INTEGER NOT NULL, '
      'UNIQUE(line_name, direction, bus_number))',
  'CREATE TABLE "eta_history" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"line_name" TEXT NOT NULL, "direction" TEXT NOT NULL, '
      '"stop_name" TEXT NOT NULL, "predicted_arrival_at_ms" INTEGER NOT NULL, '
      '"predicted_eta_seconds" INTEGER NULL, "model" TEXT NOT NULL, '
      '"observed_arrival_at_ms" INTEGER NULL, "deviation_seconds" INTEGER NULL, '
      '"recorded_at_ms" INTEGER NOT NULL)',
  'CREATE TABLE "pack_meta" ("version" TEXT NOT NULL, '
      '"generated_at_ms" INTEGER NOT NULL, "coverage_from_ms" INTEGER NULL, '
      '"coverage_to_ms" INTEGER NULL, "signature" TEXT NOT NULL, '
      '"file_count" INTEGER NOT NULL, "imported_at_ms" INTEGER NOT NULL, '
      '"is_active" INTEGER NOT NULL DEFAULT 0 CHECK (is_active IN (0, 1)), '
      'PRIMARY KEY(version))',
  'CREATE TABLE "punctuality_buckets" ("line" TEXT NOT NULL, '
      '"direction" TEXT NOT NULL, "period" TEXT NOT NULL, '
      '"samples" INTEGER NOT NULL, '
      '"undecided_samples" INTEGER NOT NULL DEFAULT 0, '
      '"unmatched_samples" INTEGER NOT NULL DEFAULT 0, '
      '"ambiguous_samples" INTEGER NOT NULL DEFAULT 0, '
      '"on_time_ratio" REAL NULL, "median_deviation_seconds" INTEGER NULL, '
      '"p90_deviation_seconds" INTEGER NULL, '
      'PRIMARY KEY(line, direction, period))',
  'CREATE TABLE "attendance_days" ("line" TEXT NOT NULL, '
      '"direction" TEXT NOT NULL, "date" TEXT NOT NULL, '
      '"vehicles" INTEGER NOT NULL, "observations" INTEGER NOT NULL, '
      'PRIMARY KEY(line, direction, date))',
  'CREATE TABLE "attendance_summaries" ("line" TEXT NOT NULL, '
      '"direction" TEXT NOT NULL, "median_vehicles_per_day" INTEGER NULL, '
      'PRIMARY KEY(line, direction))',
];

void main() {
  late Directory workdir;
  late File file;

  setUp(() {
    // 不用 `Directory.systemTemp`：本机沙箱把 AppData 下的临时目录挡住了，
    // 而普通 `mkdir` 在仓库内是可用的（`0o700` 那套 DACL 陷阱只影响
    // `mkdir(mode: 0o700)`，见 `pipeline/tests/conftest.py` 的同款注释）。
    workdir = Directory('test/tmp/migration_v3')..createSync(recursive: true);
    file = File('${workdir.path}/v2.sqlite');
    if (file.existsSync()) {
      file.deleteSync();
    }
  });

  tearDown(() {
    if (workdir.existsSync()) {
      workdir.deleteSync(recursive: true);
    }
  });

  /// 造一个「v2 用户库」：三表结构 + 两条收藏 + `user_version = 2`。
  Future<void> createV2Database() async {
    // 直接用 drift 的 SQL 通道造一个「旧版本库」，不经过 `AppDatabase` ——
    // 一旦经过它，drift 会立刻把库升到最新版，就造不出 v2 的现场了。
    final NativeDatabase executor = NativeDatabase(file);
    await executor.ensureOpen(_RawUser());
    for (final String statement in _v2Statements) {
      await executor.runCustom(statement, const <Variable<Object>>[]);
    }
    await executor.runCustom(
      'INSERT INTO favorites (kind, target_id, display_name, route_direction, created_at_ms) '
      "VALUES ('direction', '3路', '3路', 'upper', 1700000000000)",
      const <Variable<Object>>[],
    );
    await executor.runCustom(
      'INSERT INTO favorites (kind, target_id, display_name, route_direction, created_at_ms) '
      "VALUES ('stop', 's1', '头桥', NULL, 1700000001000)",
      const <Variable<Object>>[],
    );
    await executor.runCustom('PRAGMA user_version = 2', const <Variable<Object>>[]);
    await executor.close();
  }

  group('favorites v2 → v3', () {
    test('迁移后旧收藏还在，station_sequence 为 NULL', () async {
      await createV2Database();

      final db.AppDatabase database = db.AppDatabase(NativeDatabase(file));
      addTearDown(database.close);

      final List<db.Favorite> rows = await database.select(database.favorites).get();
      expect(rows, hasLength(2), reason: '两条旧收藏必须都留下来');
      expect(rows.map((db.Favorite f) => f.targetId).toSet(), {'3路', 's1'});
      for (final db.Favorite row in rows) {
        expect(row.stationSequence, isNull, reason: 'v2 的收藏没有站序，迁移不能编一个（0 或 1 都是编的）');
      }
    });

    test('迁移后 user_version 变成最新版（不是停在 3）', () async {
      await createV2Database();

      final db.AppDatabase database = db.AppDatabase(NativeDatabase(file));
      addTearDown(database.close);

      // 触发一次真实查询，确保 beforeOpen 与迁移都跑完。
      await database.select(database.favorites).get();
      final List<QueryRow> rows = await database.customSelect('PRAGMA user_version').get();

      // 这条原本写死 3。它的意图是「迁移真的推进了版本号」——写死 3 会让
      // 每次加 schema 版本都得改这个文件，且改的时候很容易顺手把
      // `expect(..., 3)` 改成 `expect(..., 4)` 而漏掉真正的回归点。
      // 现在对齐到 `AppDatabase.schemaVersion`：版本号一旦落后于代码，
      // `onUpgrade` 根本不会跑，这里立刻红。
      expect(rows.single.read<int>('user_version'), database.schemaVersion);
      // 再钉一次「必须跨过起始版本 3」。这里用 `greaterThan(3)` 而不是写死
      // 当前版本号：写死会让每次加 schema 版本都得改这行，而改了也证明不了
      // 任何东西（`schemaVersion` 那条已经覆盖了「跟代码一致」）。
      // 这条留下来是为了防「迁移把版本号写回起始值」这种回归。
      expect(rows.single.read<int>('user_version'), greaterThan(3));
    });

    test('迁移重建了唯一索引：升级后能同时存同一方向的两站', () async {
      await createV2Database();

      final db.AppDatabase database = db.AppDatabase(NativeDatabase(file));
      addTearDown(database.close);

      // 先确认迁移完成（读一下旧行）。
      await database.select(database.favorites).get();

      // 旧索引不含站序，若迁移里 `CREATE UNIQUE INDEX IF NOT EXISTS` 被
      // 静默跳过，这两条 insert 里第二条会抛唯一约束冲突。
      await database
          .into(database.favorites)
          .insert(
            db.FavoritesCompanion.insert(
              kind: 'direction',
              targetId: '3路',
              displayName: '3路 · 第 1 站',
              routeDirection: const Value<String?>('upper'),
              stationSequence: const Value<int?>(1),
              createdAtMs: 1700000002000,
            ),
          );
      await database
          .into(database.favorites)
          .insert(
            db.FavoritesCompanion.insert(
              kind: 'direction',
              targetId: '3路',
              displayName: '3路 · 第 5 站',
              routeDirection: const Value<String?>('upper'),
              stationSequence: const Value<int?>(5),
              createdAtMs: 1700000003000,
            ),
          );

      final List<db.Favorite> rows = await database.select(database.favorites).get();
      expect(rows, hasLength(4), reason: '两条旧收藏 + 两条新收藏');
      expect(
        rows
            .where((db.Favorite f) => f.kind == 'direction')
            .map((db.Favorite f) => f.stationSequence)
            .toSet(),
        {null, 1, 5},
      );
    });

    test('迁移后同一方向同一站序仍然只能有一条（新索引真的在拦）', () async {
      await createV2Database();

      final db.AppDatabase database = db.AppDatabase(NativeDatabase(file));
      addTearDown(database.close);
      await database.select(database.favorites).get();

      Future<void> insertStation5() => database
          .into(database.favorites)
          .insert(
            db.FavoritesCompanion.insert(
              kind: 'direction',
              targetId: '3路',
              displayName: '3路 · 第 5 站',
              routeDirection: const Value<String?>('upper'),
              stationSequence: const Value<int?>(5),
              createdAtMs: 1700000004000,
            ),
          );

      await insertStation5();
      await expectLater(
        insertStation5(),
        throwsA(anything),
        reason: '同一 (kind, targetId, direction, stationSequence) 是同一个键',
      );
    });
  });
}

/// 只为让 `LazyDatabase.ensureOpen` 有东西可传：这里不需要 drift 的迁移，
/// 也不读任何表结构。方法体保持最小实现，避免误导后来的人以为它在做事。
final class _RawUser extends QueryExecutorUser {
  @override
  int get schemaVersion => 2;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) async {}
}
