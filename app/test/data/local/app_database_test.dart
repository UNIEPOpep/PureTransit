/// `AppDatabase` 的结构测试：建库、表齐全、外键真的生效、毫秒时间不被截断。
///
/// 跑法（`docs/ai/TASKS.md` T1.7）：
/// ```
/// cd app
/// dart run build_runner build --delete-conflicting-outputs
/// flutter test test/data/local/
/// ```
///
/// 两个前提：
/// 1. `app_database.g.dart` 必须先由 `build_runner` 生成。没生成时这个文件编译不过，
///    报的错是「找不到 `_$AppDatabase`」，属于预期，不是代码写错了。
/// 2. 测试用 `NativeDatabase.memory()`，**不碰** `drift_flutter` / `path_provider`，
///    所以不需要平台插件。它只需要一个能加载的 sqlite3 动态库；Windows 上若报
///    `Failed to load dynamic library 'sqlite3.dll'`，把 sqlite3.dll 放到
///    `app/` 目录或 PATH 里即可（这不是代码问题，是测试进程缺原生库）。
library;

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:puretransit/data/local/app_database.dart';
// 表类（`Routes` 等）不在 `app_database.dart` 的导出里，where 回调要直接引用。
import 'package:puretransit/data/local/tables.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase', () {
    test('schemaVersion: 等于 8', () {
      // v2 加了静态包统计的三张表（T5.2，ARCHITECTURE.md §6.2 / §6.3）；
      // v3 给 `favorites` 加了 `station_sequence`（收藏时地图焦点站，1 基），
      // 唯一键与表达式唯一索引也跟着带上这一列 —— 同一方向的不同站是两条
      // 不同行程，少放这一列会让第二站收藏覆盖第一站；
      // v4 给 `favorites` 加了 `sort_order`（可拖拽排序，D2），并新增
      // `compare_entries`（对比集合持久化）与 `app_prefs`（通用偏好，D7）；
      // v5 新增 `route_polylines`（线路走向折线，编码串，让地图能贴着道路画，
      // 见 `docs/UI-DESIGN.md` §8 第 5 步与 `docs/DATA-CONTRACT.md` §4.4）；
      // v6 给 `route_directions` 加了首末班三列（首/末/段数，方向级）；
      // v7 新增 `metro_links`（公交站 ↔ 地铁站接驳，轨线挂换乘标志）；
      // v8 新增 `route_fares`（线路方向票价，来自 CMD=103 的 `commonts`，
      // 见 `docs/PROTOCOL.md` §3.5）。
      //
      // 这条断言的作用是**提醒**：改表后忘了递增版本号，用户升级时
      // `onUpgrade` 根本不会跑（drift 只在版本号不同时迁移），新列永远不存在。
      expect(db.schemaVersion, 8);
    });

    test('onCreate: 建出全部 16 张表', () async {
      final List<QueryRow> rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            'AND name NOT LIKE ?',
            variables: const [Variable<String>('sqlite_%')],
          )
          .get();
      final Set<String> names = rows.map((QueryRow r) => r.read<String>('name')).toSet();

      expect(
        names,
        containsAll(<String>[
          'routes',
          'route_directions',
          'stops',
          'route_stops',
          'route_polylines',
          'metro_links',
          'route_fares',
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

    test('beforeOpen: 外键约束已打开', () async {
      // SQLite 每个连接的外键开关默认是关的；`beforeOpen` 里那句
      // `PRAGMA foreign_keys = ON` 如果没执行，这里会是 0，
      // 而级联删除会静默失效（删线路留下孤儿站序）。
      final List<QueryRow> rows = await db.customSelect('PRAGMA foreign_keys').get();
      expect(rows.single.read<int>('foreign_keys'), 1);
    });

    test('routes: routeId 缺失时用线路名兜底并留下标记', () async {
      await db
          .into(db.routes)
          .insert(
            RoutesCompanion.insert(
              id: '3路',
              name: '3路',
              displayName: '3',
              idIsFallback: const Value<bool>(true),
            ),
          );

      final Route row = await db.select(db.routes).getSingle();
      expect(row.id, '3路');
      expect(row.idIsFallback, isTrue);
      // 上游没给首末班时存 null，不填空串也不填假时间（AGENTS.md R2）。
      expect(row.firstLast, isNull);
    });

    test('route_stops: 删线路级联删站序', () async {
      await db
          .into(db.routes)
          .insert(RoutesCompanion.insert(id: 'r1', name: '1路', displayName: '1'));
      await db
          .into(db.stops)
          .insert(StopsCompanion.insert(id: 's1', name: '火车站', lat: 26.57, lng: 106.71));
      await db
          .into(db.routeStops)
          .insert(
            RouteStopsCompanion.insert(
              routeId: 'r1',
              direction: 'upper',
              stopId: 's1',
              sequence: 1,
            ),
          );

      expect(await db.select(db.routeStops).get(), hasLength(1));

      await (db.delete(db.routes)..where((Routes t) => t.id.equals('r1'))).go();

      // 级联没生效时这里会剩 1 行——那正是 `PRAGMA foreign_keys` 忘开的症状。
      expect(await db.select(db.routeStops).get(), isEmpty);
    });

    test('favorites: createdAtMs 可写可读且不被截断', () async {
      const int createdAtMs = 1793484127997;

      await db
          .into(db.favorites)
          .insert(
            FavoritesCompanion.insert(
              kind: 'route',
              targetId: 'r1',
              displayName: '1路',
              createdAtMs: createdAtMs,
            ),
          );

      final Favorite row = await db.select(db.favorites).getSingle();
      // 用了 drift 的 `dateTime()` 会按秒存，这里就会变成 ...4127000（丢 3 位）。
      expect(row.createdAtMs, createdAtMs);
      expect(row.routeDirection, isNull);
    });

    test('favorites: 同 kind+targetId+routeDirection 不能重复', () async {
      FavoritesCompanion favorite() => FavoritesCompanion.insert(
        kind: 'stop',
        targetId: 's1',
        displayName: '火车站',
        createdAtMs: 1793484127997,
      );

      await db.into(db.favorites).insert(favorite());

      await expectLater(
        db.into(db.favorites).insert(favorite()),
        throwsA(anything),
        reason: '重复收藏同一个站点应当被唯一键挡下',
      );
    });

    test('vehicle_cache: 缺失距离是 null 不是 0 米', () async {
      await db
          .into(db.vehicleCache)
          .insert(
            VehicleCacheCompanion.insert(
              lineName: '1路',
              direction: 'upper',
              busNumber: '004657',
              status: 'moving',
              statusTypeRaw: '2',
              lat: 26.57,
              lng: 106.71,
              observedAtMs: 1793484127997,
              fetchedAtMs: 1793484128000,
            ),
          );

      final VehicleCacheData row = await db.select(db.vehicleCache).getSingle();
      // 车牌前导零必须原样保留，不能被当成数字。
      expect(row.busNumber, '004657');
      // 上游没给距离 → null。写 0 会让 UI 显示「距离 0 米」这种假事实。
      expect(row.distanceToNextStopM, isNull);
    });

    test('eta_history: 未观测到的行允许 observed/deviation 为 null', () async {
      await db
          .into(db.etaHistory)
          .insert(
            EtaHistoryCompanion.insert(
              lineName: '1路',
              direction: 'upper',
              stopName: '火车站',
              predictedArrivalAtMs: 1793484180000,
              model: 'upstream',
              recordedAtMs: 1793484127997,
            ),
          );

      final EtaHistoryData row = await db.select(db.etaHistory).getSingle();
      expect(row.predictedEtaSeconds, isNull);
      expect(row.observedArrivalAtMs, isNull);
      expect(row.deviationSeconds, isNull);
    });
  });
}
