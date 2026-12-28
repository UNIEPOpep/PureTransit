// 重置离线数据（`docs/UI-DESIGN.md` §4.7「重置离线数据（需二次确认）」）。
//
// 这条路径只在启动失败页出现，平时没人走到，所以必须靠测试钉死两件事：
// ① 包数据真的清空了；② 用户数据一条没动。
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/drift.dart' show Batch;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/local/catalog_dao.dart';

AppDatabase _open() => AppDatabase(NativeDatabase.memory());

Future<void> _seedCatalog(AppDatabase db) async {
  await db.batch((Batch batch) {
    batch.insert(db.routes, RoutesCompanion.insert(id: 'r1', name: '1路', displayName: '1'));
    batch.insert(db.stops, StopsCompanion.insert(id: 's1', name: '火车站', lat: 26.5, lng: 106.6));
    batch.insert(
      db.routeDirections,
      RouteDirectionsCompanion.insert(routeId: 'r1', direction: 'upper', stopCount: 1),
    );
    batch.insert(
      db.routeStops,
      RouteStopsCompanion.insert(routeId: 'r1', direction: 'upper', stopId: 's1', sequence: 1),
    );
    batch.insert(
      db.punctualityBuckets,
      PunctualityBucketsCompanion.insert(
        line: '1路',
        direction: 'upper',
        period: '06:00-10:00',
        samples: 42,
        onTimeRatio: const Value<double?>(0.81),
      ),
    );
    batch.insert(
      db.attendanceDays,
      AttendanceDaysCompanion.insert(
        line: '1路',
        direction: 'upper',
        date: '2026-10-01',
        vehicles: 12,
        observations: 340,
      ),
    );
    batch.insert(
      db.attendanceSummaries,
      AttendanceSummariesCompanion.insert(
        line: '1路',
        direction: 'upper',
        medianVehiclesPerDay: const Value<int?>(12),
      ),
    );
    batch.insert(
      db.metroLinks,
      MetroLinksCompanion.insert(
        routeId: 'r1',
        direction: 'upper',
        stationSequence: 1,
        metroLine: '3号线',
        metroColor: const Value<String>('f11b04'),
      ),
    );
    batch.insert(
      db.packMeta,
      PackMetaCompanion.insert(
        version: 'v1',
        generatedAtMs: 1,
        signature: 'sig',
        fileCount: 3,
        importedAtMs: 2,
        isActive: const Value<bool>(true),
      ),
    );
  });
}

Future<void> _seedUserData(AppDatabase db) async {
  await db.batch((Batch batch) {
    batch.insert(
      db.favorites,
      FavoritesCompanion.insert(
        kind: 'direction',
        targetId: 'r1',
        displayName: '1路 上行',
        createdAtMs: 1000,
        sortOrder: const Value<int>(0),
      ),
    );
    batch.insert(
      db.compareEntries,
      CompareEntriesCompanion.insert(routeId: 'r2', direction: 'upper', slot: 0, addedAtMs: 1000),
    );
    batch.insert(db.appPrefs, AppPrefsCompanion.insert(key: 'theme.mode', value: 'dark'));
    batch.insert(
      db.etaHistory,
      EtaHistoryCompanion.insert(
        lineName: '1路',
        direction: 'upper',
        stopName: '火车站',
        predictedArrivalAtMs: 1000,
        model: 'upstream',
        recordedAtMs: 1,
      ),
    );
  });
}

void main() {
  late AppDatabase db;
  late CatalogDao dao;

  setUp(() {
    db = _open();
    dao = CatalogDao(db);
  });

  tearDown(() async => db.close());

  test('重置后目录、统计、pack_meta 全空', () async {
    await _seedCatalog(db);
    expect((await db.select(db.routes).get()).length, 1);

    await dao.resetPackData();

    expect(await db.select(db.routes).get(), isEmpty);
    expect(await db.select(db.stops).get(), isEmpty);
    expect(await db.select(db.routeDirections).get(), isEmpty);
    expect(await db.select(db.routeStops).get(), isEmpty);
    expect(await db.select(db.punctualityBuckets).get(), isEmpty);
    expect(await db.select(db.attendanceDays).get(), isEmpty);
    expect(await db.select(db.attendanceSummaries).get(), isEmpty);
    expect(await db.select(db.metroLinks).get(), isEmpty, reason: '地铁接驳属于包数据，要清');
    expect(await db.select(db.packMeta).get(), isEmpty);
    expect(await dao.activePackVersion(), isNull);
  });

  test('重置不删用户收藏、对比、偏好与 ETA 观测', () async {
    await _seedCatalog(db);
    await _seedUserData(db);

    await dao.resetPackData();

    expect((await db.select(db.favorites).get()).length, 1, reason: '收藏必须保留');
    expect((await db.select(db.compareEntries).get()).length, 1, reason: '对比必须保留');
    final List<AppPref> prefs = await db.select(db.appPrefs).get();
    expect(prefs.single.key, 'theme.mode');
    expect((await db.select(db.etaHistory).get()).length, 1, reason: '个人 ETA 观测必须保留');
  });

  test('空库上重置是幂等的，不抛', () async {
    await dao.resetPackData();
    await dao.resetPackData();

    expect(await db.select(db.routes).get(), isEmpty);
  });

  test('重置后可以重新装包并读出线路', () async {
    await _seedCatalog(db);
    await dao.resetPackData();
    await _seedCatalog(db);

    expect(await dao.activePackVersion(), 'v1');
    final CatalogSnapshot snapshot = await dao.loadDirections();
    expect(snapshot.directions.length, 1);
  });
}
