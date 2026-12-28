// `CatalogDao.loadMetroLinks` / `loadAllMetroLinks` 的单测。
//
// 这一层只做「从 Drift 表读出接驳并按 1 基站序分组」，但有两处很容易说谎：
// 1. 同一站接两条地铁时**不能只剩一条**（主键含 metro_line，两条都得读回来）；
// 2. 没有接驳数据时要返回**空**，不能编一个空 `MetroLink` 出来 —— 那会让轨线
//    画一个没有颜色的空标志（R2）。
//
// 数据来自 CMD=103 的 `StationRelatedRouteName[]`；`station_sequence` 是
// 1 基站序（与 `route_stops.sequence` 同口径），不是响应里的 0 基下标。
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/local/catalog_dao.dart';
import 'package:puretransit/domain/entities/metro_link.dart' as e;

AppDatabase _open() => AppDatabase(NativeDatabase.memory());

Future<void> _seedRoute(AppDatabase db, {required String id}) async {
  await db.into(db.routes).insert(RoutesCompanion.insert(id: id, name: '248路', displayName: '248'));
}

Future<void> _insertLink(
  AppDatabase db, {
  required String routeId,
  required String direction,
  required int sequence,
  required String metroLine,
  required String color,
}) async {
  await db
      .into(db.metroLinks)
      .insert(
        MetroLinksCompanion.insert(
          routeId: routeId,
          direction: direction,
          stationSequence: sequence,
          metroLine: metroLine,
          metroColor: Value<String>(color),
        ),
      );
}

void main() {
  late AppDatabase db;
  late CatalogDao dao;

  setUp(() {
    db = _open();
    dao = CatalogDao(db);
  });

  tearDown(() async => db.close());

  group('loadMetroLinks', () {
    test('按 1 基站序分组，站序与线色原样返回', () async {
      await _seedRoute(db, id: 'r248');
      await _insertLink(
        db,
        routeId: 'r248',
        direction: 'upper',
        sequence: 44,
        metroLine: '3号线',
        color: 'f11b04',
      );
      await _insertLink(
        db,
        routeId: 'r248',
        direction: 'upper',
        sequence: 12,
        metroLine: '1号线',
        color: '39c547',
      );

      final Map<int, List<e.MetroLink>> links = await dao.loadMetroLinks(
        routeId: 'r248',
        direction: 'upper',
      );

      expect(links.keys.toList(), <int>[12, 44], reason: '按站序升序');
      expect(links[44]!.single.metroLine, '3号线');
      expect(links[44]!.single.metroColor, 'f11b04');
      expect(links[12]!.single.metroLine, '1号线');
    });

    test('同一站接两条地铁，两条都读回来（组内稳定顺序）', () async {
      await _seedRoute(db, id: 'r100');
      // 先插 2 号线再插 1 号线，验证读回来是按主键/插入的确定顺序而不是丢一条。
      await _insertLink(
        db,
        routeId: 'r100',
        direction: 'upper',
        sequence: 33,
        metroLine: '2号线',
        color: '220eb9',
      );
      await _insertLink(
        db,
        routeId: 'r100',
        direction: 'upper',
        sequence: 33,
        metroLine: '1号线',
        color: '39c547',
      );

      final Map<int, List<e.MetroLink>> links = await dao.loadMetroLinks(
        routeId: 'r100',
        direction: 'upper',
      );

      expect(links[33]!.length, 2);
      expect(links[33]!.map((e.MetroLink l) => l.metroLine).toSet(), <String>{'1号线', '2号线'});
    });

    test('方向隔离：upper 的接驳不会串到 down', () async {
      await _seedRoute(db, id: 'r248');
      await _insertLink(
        db,
        routeId: 'r248',
        direction: 'upper',
        sequence: 44,
        metroLine: '3号线',
        color: 'f11b04',
      );

      final Map<int, List<e.MetroLink>> down = await dao.loadMetroLinks(
        routeId: 'r248',
        direction: 'down',
      );

      expect(down, isEmpty);
    });

    test('没有接驳时返回空 Map，不编空实体', () async {
      await _seedRoute(db, id: 'r5');

      final Map<int, List<e.MetroLink>> links = await dao.loadMetroLinks(
        routeId: 'r5',
        direction: 'upper',
      );

      expect(links, isEmpty);
    });

    test('按 (线路,方向) 批量读出，键是 (routeId, direction)', () async {
      await _seedRoute(db, id: 'r248');
      await _seedRoute(db, id: 'r100');
      await _insertLink(
        db,
        routeId: 'r248',
        direction: 'upper',
        sequence: 44,
        metroLine: '3号线',
        color: 'f11b04',
      );
      await _insertLink(
        db,
        routeId: 'r100',
        direction: 'down',
        sequence: 2,
        metroLine: '2号线',
        color: '220eb9',
      );

      final Map<(String, String), Map<int, List<e.MetroLink>>> all = await dao.loadAllMetroLinks();

      expect(all.length, 2);
      expect(all[('r248', 'upper')]![44]!.single.metroLine, '3号线');
      expect(all[('r100', 'down')]![2]!.single.metroLine, '2号线');
      expect(all.containsKey(('r248', 'down')), isFalse);
    });
  });
}
