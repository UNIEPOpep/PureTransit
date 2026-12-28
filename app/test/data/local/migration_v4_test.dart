/// `favorites` / `compare_entries` / `app_prefs` 的 v3 → v4 迁移测试。
///
/// 为什么要单独测：迁移只对**已经装在用户手机上**的库生效，其它测试都用
/// `NativeDatabase.memory()` 现建库走 `onCreate`，永远碰不到 `onUpgrade`。
/// 也就是说「迁移写错了」在别处一条测试都抓不到，只会在真实用户升级后炸。
///
/// 这里用 Drift 官方的 schema 导出 + `SchemaVerifier`（`docs/UI-DESIGN.md`
/// §8 第 2 步明确要求）：`drift_schemas/drift_schema_v3.json` 是**未改动的
/// v3 源码**导出的现场，`test/generated_migrations/` 由它生成。用旧快照造库，
/// 再让当前的 `AppDatabase` 升级，才能同时验证「旧数据还在」和「新 schema
/// 与生成代码一致」。
///
/// 守四件事：
/// 1. `sort_order` 按 `created_at_ms DESC, id ASC` 连续回填 0..n-1；
///    旧首页顺序 C/B/A **不得**被反转成 A/B/C。
/// 2. 同毫秒的旧收藏按**数据库 id 升序**定序（设计明确要求 id ASC，
///    而 `domain/policies/favorite_order.dart` 历史上用的是 id DESC —— 这条
///    测试与 `favorite_order_test.dart` 一起把差异钉死）。
/// 3. 旧收藏一条不丢，唯一索引仍然在拦重复。
/// 4. 同一版本新增的 `compare_entries` / `app_prefs` 建出来了。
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

  /// 在 v3 现场里插一条收藏（绕过生成代码，直接写 SQL）。
  ///
  /// 不走 `DatabaseAtV3` 的 companion：那需要 `--data-classes` 生成配套类，
  /// 而这里只要「旧库长这样」这一个事实，SQL 最直白也最不容易随生成代码漂移。
  void insertV3Favorite(
    sqlite3.Database raw, {
    required int id,
    required String kind,
    required String targetId,
    required String displayName,
    String? direction,
    int? stationSequence,
    required int createdAtMs,
  }) {
    raw.execute(
      'INSERT INTO favorites (id, kind, target_id, display_name, '
      'route_direction, station_sequence, created_at_ms) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      <Object?>[id, kind, targetId, displayName, direction, stationSequence, createdAtMs],
    );
  }

  /// 造一个 v3 库、按需插数据，再跑真实迁移并校验 schema。
  Future<db.AppDatabase> migrateFromV3(void Function(sqlite3.Database raw) seed) async {
    final schema = await verifier.schemaAt(3);
    seed(schema.rawDatabase);

    final database = db.AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(database, database.schemaVersion);
    opened.add(database);
    return database;
  }

  group('v3 → v4 favorites.sort_order', () {
    test('空收藏表：迁移后列存在且没有行', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {});

      final dao = FavoritesDao(database);
      expect(await dao.listAll(), isEmpty);
    });

    test('不同时间的旧收藏按 created_at_ms DESC 回填，C/B/A 不反转', () async {
      // A 最早、C 最晚。旧首页按「最近收藏在最上面」显示为 C / B / A，
      // 迁移必须把 C 放在 sort_order 0，而不是把列表翻过来。
      final database = await migrateFromV3((sqlite3.Database raw) {
        insertV3Favorite(
          raw,
          id: 1,
          kind: 'stop',
          targetId: 'a',
          displayName: 'A 站',
          createdAtMs: 1000,
        );
        insertV3Favorite(
          raw,
          id: 2,
          kind: 'stop',
          targetId: 'b',
          displayName: 'B 站',
          createdAtMs: 2000,
        );
        insertV3Favorite(
          raw,
          id: 3,
          kind: 'stop',
          targetId: 'c',
          displayName: 'C 站',
          createdAtMs: 3000,
        );
      });

      final List<Favorite> all = await FavoritesDao(database).listAll();

      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>[
        'c',
        'b',
        'a',
      ], reason: '迁移不得把旧首页顺序 C/B/A 反转成 A/B/C');
      expect(all.map((Favorite f) => f.sortOrder).toList(), <int>[0, 1, 2]);
    });

    test('同一毫秒的旧收藏按 id 升序定序（设计要求的稳定顺序）', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {
        // 故意乱序插入，且 id 与插入顺序相反，避免「恰好按 rowid 顺序」蒙对。
        insertV3Favorite(
          raw,
          id: 7,
          kind: 'stop',
          targetId: 'seven',
          displayName: '7 号',
          createdAtMs: 5000,
        );
        insertV3Favorite(
          raw,
          id: 3,
          kind: 'stop',
          targetId: 'three',
          displayName: '3 号',
          createdAtMs: 5000,
        );
        insertV3Favorite(
          raw,
          id: 5,
          kind: 'stop',
          targetId: 'five',
          displayName: '5 号',
          createdAtMs: 5000,
        );
      });

      final List<Favorite> all = await FavoritesDao(database).listAll();

      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>[
        'three',
        'five',
        'seven',
      ], reason: 'createdAt 相同按 id 升序：3 < 5 < 7');
      expect(all.map((Favorite f) => f.sortOrder).toList(), <int>[0, 1, 2]);
    });

    test('旧数据一条不丢：方向、站序、展示名都原样保留', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {
        insertV3Favorite(
          raw,
          id: 1,
          kind: 'stop',
          targetId: 's1',
          displayName: '头桥',
          createdAtMs: 1700000001000,
        );
        insertV3Favorite(
          raw,
          id: 2,
          kind: 'direction',
          targetId: '3路',
          displayName: '3路 · 第 5 站',
          direction: 'upper',
          stationSequence: 5,
          createdAtMs: 1700000002000,
        );
        insertV3Favorite(
          raw,
          id: 3,
          kind: 'direction',
          targetId: '3路',
          displayName: '3路',
          direction: 'down',
          createdAtMs: 1700000003000,
        );
      });

      final List<Favorite> all = await FavoritesDao(database).listAll();
      expect(all, hasLength(3));

      final Favorite directionFavorite = all.firstWhere(
        (Favorite f) => f.key.kind == FavoriteKind.direction && f.key.direction == Direction.upper,
      );
      expect(directionFavorite.key.stationSequence, 5);
      expect(directionFavorite.displayName, '3路 · 第 5 站');
      expect(directionFavorite.createdAt.millisecondsSinceEpoch, 1700000002000);

      // 未知站序仍然是 null，不能被迁移填成 0（AGENTS.md R2）。
      final Favorite noSequence = all.firstWhere(
        (Favorite f) => f.key.kind == FavoriteKind.direction && f.key.direction == Direction.down,
      );
      expect(noSequence.key.stationSequence, isNull);
    });

    test('迁移后唯一索引仍然在拦重复：同方向不同站可共存，同站不能重复', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {
        insertV3Favorite(
          raw,
          id: 1,
          kind: 'direction',
          targetId: '3路',
          displayName: '3路 · 第 1 站',
          direction: 'upper',
          stationSequence: 1,
          createdAtMs: 1000,
        );
      });

      final dao = FavoritesDao(database);

      // 同一方向的另一个站：是另一条行程，必须能存进去。
      await dao.add(
        Favorite(
          id: Favorite.notPersistedId,
          key: const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
            stationSequence: 5,
          ),
          displayName: '3路 · 第 5 站',
          createdAt: DateTime.utc(2026, 11, 1, 9),
        ),
      );

      // 完全相同的键：幂等，不新增行。
      final Favorite again = await dao.add(
        Favorite(
          id: Favorite.notPersistedId,
          key: const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
            stationSequence: 1,
          ),
          displayName: '3路 · 第 1 站',
          createdAt: DateTime.utc(2026, 11, 1, 10),
        ),
      );
      expect(again.key.stationSequence, 1);

      final List<Favorite> all = await dao.listAll();
      expect(all, hasLength(2), reason: '同方向两个站是两条，重复收藏还是一条');
    });

    test('迁移后新增收藏排在末尾（sort_order = max + 1）', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {
        insertV3Favorite(
          raw,
          id: 1,
          kind: 'stop',
          targetId: 'old',
          displayName: '旧收藏',
          createdAtMs: 1000,
        );
      });

      final dao = FavoritesDao(database);
      final Favorite added = await dao.add(
        Favorite(
          id: Favorite.notPersistedId,
          key: const FavoriteKey(kind: FavoriteKind.stop, targetId: 'new'),
          displayName: '新收藏',
          createdAt: DateTime.utc(2026, 11, 2),
        ),
      );

      expect(added.sortOrder, 1, reason: '旧收藏占了 0，新的追加到 1');
      final List<Favorite> all = await dao.listAll();
      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['old', 'new']);
    });

    test('列表尊重持久化顺序：sort_order 优先于 created_at', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {
        insertV3Favorite(
          raw,
          id: 1,
          kind: 'stop',
          targetId: 'a',
          displayName: 'A 站',
          createdAtMs: 1000,
        );
        insertV3Favorite(
          raw,
          id: 2,
          kind: 'stop',
          targetId: 'b',
          displayName: 'B 站',
          createdAtMs: 2000,
        );
      });

      // 用户把 A 拖到最前。若读取时仍按 created_at 排，这次拖动会被静默撤销。
      await database.customStatement('UPDATE favorites SET sort_order = 1 WHERE target_id = ?', [
        'a',
      ]);
      await database.customStatement('UPDATE favorites SET sort_order = 0 WHERE target_id = ?', [
        'b',
      ]);

      final List<Favorite> all = await FavoritesDao(database).listAll();
      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['b', 'a']);
    });
  });

  group('v3 → v4 新增表', () {
    test('compare_entries 与 app_prefs 已建出，且旧库其它表没被动过', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {
        insertV3Favorite(
          raw,
          id: 1,
          kind: 'stop',
          targetId: 's1',
          displayName: '头桥',
          createdAtMs: 1000,
        );
      });

      final List<QueryRow> rows = await database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            'AND name NOT LIKE ?',
            variables: const <Variable<String>>[Variable<String>('sqlite_%')],
          )
          .get();
      final Set<String> names = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(names, containsAll(<String>['compare_entries', 'app_prefs']));
      // 旧表一张都不能丢。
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
        ]),
      );
    });

    test('compare_entries 的列与设计一致', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database
          .customSelect('PRAGMA table_info(compare_entries)')
          .get();
      final Set<String> columns = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(
        columns,
        containsAll(<String>[
          'route_id',
          'direction',
          'slot',
          'color_variant',
          'visible',
          'added_at_ms',
        ]),
      );
    });

    test('app_prefs 是 key-value 表', () async {
      final database = await migrateFromV3((sqlite3.Database raw) {});

      final List<QueryRow> rows = await database.customSelect('PRAGMA table_info(app_prefs)').get();
      final Set<String> columns = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(columns, containsAll(<String>['key', 'value']));
    });
  });
}
