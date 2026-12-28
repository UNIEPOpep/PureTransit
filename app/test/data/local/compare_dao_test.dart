/// `CompareDao` 的行为测试：槽位顺序、隐藏不删除、整表覆盖的原子性。
///
/// 迁移测试只证明 `compare_entries` 表建出来了（`migration_v4_test.dart`），
/// 不证明读写语义对。对比表是用户手工排出来的状态，读错一次就是「我排好的
/// 顺序又乱了」，所以这里逐条钉住。
library;

import 'package:drift/native.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:puretransit/data/local/compare_dao.dart';
import 'package:puretransit/domain/entities/compare_route.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:test/test.dart';

void main() {
  late db.AppDatabase database;
  late CompareDao dao;

  setUp(() {
    database = db.AppDatabase(NativeDatabase.memory());
    dao = CompareDao(database);
  });

  tearDown(() async {
    await database.close();
  });

  CompareRoute route(
    String id, {
    Direction direction = Direction.upper,
    int slot = 0,
    bool visible = true,
    int colorVariant = 0,
    int addedAtMs = 0,
  }) {
    return CompareRoute(
      routeId: id,
      direction: direction,
      slot: slot,
      visible: visible,
      colorVariant: colorVariant,
      addedAtMs: addedAtMs,
    );
  }

  test('空表读回空列表', () async {
    expect(await dao.listAll(), isEmpty);
  });

  test('读回顺序按 slot 升序，不看写入顺序', () async {
    await dao.upsert(route('c', slot: 2));
    await dao.upsert(route('a', slot: 0));
    await dao.upsert(route('b', slot: 1));

    expect((await dao.listAll()).map((CompareRoute r) => r.routeId).toList(), <String>[
      'a',
      'b',
      'c',
    ]);
  });

  test('同一线路的两个方向是两条，互不覆盖', () async {
    await dao.upsert(route('248', direction: Direction.upper, slot: 0));
    await dao.upsert(route('248', direction: Direction.down, slot: 1));

    final List<CompareRoute> rows = await dao.listAll();
    expect(rows, hasLength(2));
    expect(rows.map((CompareRoute r) => r.direction).toSet(), Direction.values.toSet());
  });

  test('重复写同一条是更新而不是新增', () async {
    await dao.upsert(route('248', slot: 0));
    await dao.upsert(route('248', slot: 0, colorVariant: 3, visible: false));

    final List<CompareRoute> rows = await dao.listAll();
    expect(rows, hasLength(1));
    expect(rows.single.colorVariant, 3);
    expect(rows.single.visible, isFalse);
  });

  test('隐藏不删除：visible=false 仍然读得到', () async {
    await dao.upsert(route('248', visible: false));
    final List<CompareRoute> rows = await dao.listAll();
    expect(rows, hasLength(1));
    expect(rows.single.visible, isFalse);
  });

  test('remove 按 routeId + direction 只删一条', () async {
    await dao.upsert(route('248', direction: Direction.upper, slot: 0));
    await dao.upsert(route('248', direction: Direction.down, slot: 1));

    await dao.remove(const RouteDirectionKey(routeName: '248', direction: Direction.upper));

    final List<CompareRoute> rows = await dao.listAll();
    expect(rows, hasLength(1));
    expect(rows.single.direction, Direction.down);
  });

  test('remove 不存在的条目是幂等空操作', () async {
    await dao.upsert(route('248'));
    await dao.remove(const RouteDirectionKey(routeName: '999', direction: Direction.upper));
    expect(await dao.listAll(), hasLength(1));
  });

  test('clear 清空全部', () async {
    await dao.upsert(route('248', slot: 0));
    await dao.upsert(route('27', slot: 1));
    await dao.clear();
    expect(await dao.listAll(), isEmpty);
  });

  test('replaceAll 整表覆盖，旧条目一条不留', () async {
    await dao.upsert(route('old1', slot: 0));
    await dao.upsert(route('old2', slot: 1));

    await dao.replaceAll(<CompareRoute>[route('new1', slot: 0)]);

    expect((await dao.listAll()).map((CompareRoute r) => r.routeId).toList(), <String>['new1']);
  });

  test('replaceAll 保留传入的槽位与可见性', () async {
    await dao.replaceAll(<CompareRoute>[
      route('b', slot: 0, colorVariant: 2, visible: false, addedAtMs: 100),
      route('a', slot: 1, colorVariant: 0, visible: true, addedAtMs: 200),
    ]);

    final List<CompareRoute> rows = await dao.listAll();
    expect(rows.map((CompareRoute r) => r.routeId).toList(), <String>['b', 'a']);
    expect(rows.first.visible, isFalse);
    expect(rows.first.colorVariant, 2);
    expect(rows.first.addedAtMs, 100);
  });

  test('replaceAll 传空列表等于清空', () async {
    await dao.upsert(route('248'));
    await dao.replaceAll(const <CompareRoute>[]);
    expect(await dao.listAll(), isEmpty);
  });
}
