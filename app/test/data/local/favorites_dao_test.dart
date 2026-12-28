/// `FavoritesDao` 的行为测试：唯一键语义、幂等、排序、毫秒时间。
///
/// 跑法见 `docs/ai/TASKS.md` T1.10：本机沙箱跑不了 `flutter test`，用
/// `tools/run_app_tests.sh` 里的 shim runner。这个文件需要原生 sqlite3，
/// 已登记在 `tools/gen_test_runners.py` 的 `NEEDS_SQLITE` 里。
///
/// 这个文件守的是「收藏是本地不可再生的用户数据」那一条（`docs/PRODUCT.md`）：
/// 同一样东西收藏两次必须还是一条，不同方向必须是两条，取消不存在的收藏
/// 不能报错，收藏时间不能被截断到秒。
library;

import 'package:drift/drift.dart' show QueryRow, Value;
import 'package:drift/native.dart';
// 必须起别名：Drift 为 `Favorites` 表生成的行类也叫 `Favorite`，
// 裸写会和 `domain/entities/favorite.dart` 的实体撞名（`ambiguous_import`）。
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:puretransit/data/local/favorites_dao.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:test/test.dart';

void main() {
  late db.AppDatabase database;
  late FavoritesDao dao;

  setUp(() {
    database = db.AppDatabase(NativeDatabase.memory());
    dao = FavoritesDao(database);
  });

  tearDown(() async {
    await database.close();
  });

  Favorite stopFavorite({String targetId = 's1', String displayName = '头桥', DateTime? at}) {
    return Favorite(
      id: Favorite.notPersistedId,
      key: FavoriteKey(kind: FavoriteKind.stop, targetId: targetId),
      displayName: displayName,
      createdAt: at ?? DateTime.utc(2026, 11, 1, 8),
    );
  }

  Favorite directionFavorite({
    String targetId = 'r1',
    String routeName = '3路',
    Direction direction = Direction.upper,
    DateTime? at,
  }) {
    return Favorite(
      id: Favorite.notPersistedId,
      key: FavoriteKey(kind: FavoriteKind.direction, targetId: targetId, direction: direction),
      displayName: routeName,
      createdAt: at ?? DateTime.utc(2026, 11, 1, 8),
    );
  }

  Future<int> rowCount() async {
    final QueryRow row = await database
        .customSelect('SELECT COUNT(*) AS n FROM favorites')
        .getSingle();
    return row.read<int>('n');
  }

  group('FavoritesDao 新增', () {
    test('add 返回落库后的记录，带真实 id 与 createdAt', () async {
      final Favorite stored = await dao.add(stopFavorite());

      expect(stored.isPersisted, isTrue);
      expect(stored.id, isNot(Favorite.notPersistedId));
      expect(stored.key, stopFavorite().key);
      expect(stored.displayName, '头桥');
      expect(stored.createdAt, DateTime.utc(2026, 11, 1, 8));
    });

    test('add 幂等：同一目标收藏两次仍是一行', () async {
      final Favorite first = await dao.add(stopFavorite());
      final Favorite second = await dao.add(stopFavorite());

      expect(second.id, first.id);
      expect(await rowCount(), 1);
    });

    test('add 不覆盖展示名快照（已存在则原样返回）', () async {
      final Favorite first = await dao.add(stopFavorite(displayName: '头桥②'));
      final Favorite second = await dao.add(stopFavorite(displayName: '头桥'));

      expect(second.id, first.id);
      expect(second.displayName, '头桥②');
    });

    test('同一 targetId 的上下行是两条不同收藏', () async {
      final Favorite up = await dao.add(directionFavorite(direction: Direction.upper));
      final Favorite down = await dao.add(directionFavorite(direction: Direction.down));

      expect(up.id, isNot(down.id));
      expect(await rowCount(), 2);
      expect(up.key.direction, Direction.upper);
      expect(down.key.direction, Direction.down);
    });

    test('站点收藏（方向为 NULL）重复插入被表达式唯一索引挡住', () async {
      // 不走 DAO：DAO 的幂等会先查到已有行，测不出索引本身。
      // SQLite 的 UNIQUE 把两个 NULL 当不同值，`favorites_identity` 里的
      // `COALESCE(route_direction, '')` 才让它真的挡住。
      Future<void> insertNullDirection() {
        return database
            .into(database.favorites)
            .insert(
              db.FavoritesCompanion.insert(
                kind: 'stop',
                targetId: 's1',
                displayName: '头桥',
                routeDirection: const Value<String?>(null),
                createdAtMs: DateTime.utc(2026, 11, 1).millisecondsSinceEpoch,
              ),
            );
      }

      await insertNullDirection();
      await expectLater(insertNullDirection(), throwsA(anything));
      expect(await rowCount(), 1);
    });
  });

  group('FavoritesDao 查询', () {
    test('isFavorite 反映当前状态', () async {
      expect(await dao.isFavorite(stopFavorite().key), isFalse);

      await dao.add(stopFavorite());

      expect(await dao.isFavorite(stopFavorite().key), isTrue);
      // 同一个 targetId、不同种类，不算同一条收藏。
      expect(
        await dao.isFavorite(const FavoriteKey(kind: FavoriteKind.stop, targetId: 's2')),
        isFalse,
      );
    });

    test('listAll 按持久化顺序升序，新收藏追加到末尾', () async {
      // v4 之前这里是「按收藏时间倒序，最近的在最前」：加一条就顶到最上面。
      // D2 引入 `sort_order` 后规则反过来了 —— 新收藏 `sortOrder = max + 1`
      // 追加到末尾（`docs/UI-DESIGN.md` 收藏排序 · 新收藏），否则用户
      // 辛苦拖好的顺序会被下一次收藏挤乱。
      //
      // 注意这里刻意用**乱序的时间**添加：old 最早、new 最晚，若排序仍看
      // createdAt，结果会是 [new, mid, old]；只有按 sortOrder 才会是
      // [old, new, mid]。
      await dao.add(stopFavorite(targetId: 'old', at: DateTime.utc(2026, 10, 1)));
      await dao.add(stopFavorite(targetId: 'new', at: DateTime.utc(2026, 11, 9)));
      await dao.add(stopFavorite(targetId: 'mid', at: DateTime.utc(2026, 11, 1)));

      final List<Favorite> all = await dao.listAll();

      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['old', 'new', 'mid']);
      expect(all.map((Favorite f) => f.sortOrder).toList(), <int?>[0, 1, 2]);
    });

    test('listAll 尊重被改写的顺序：改 sortOrder 后列表跟着变', () async {
      // 拖拽落位走的就是这条路径（重写 0..n-1 后重新读取）。若 DAO 仍按
      // createdAt 排，拖动会被静默撤销，而且没有任何报错。
      await dao.add(stopFavorite(targetId: 'a', at: DateTime.utc(2026, 10, 1)));
      await dao.add(stopFavorite(targetId: 'b', at: DateTime.utc(2026, 10, 2)));
      await dao.add(stopFavorite(targetId: 'c', at: DateTime.utc(2026, 10, 3)));

      // 用户把 a 拖到最后：等价于重写为 c=0, b=1, a=2。
      await database.customStatement("UPDATE favorites SET sort_order = 2 WHERE target_id = 'a'");
      await database.customStatement("UPDATE favorites SET sort_order = 0 WHERE target_id = 'c'");
      await database.customStatement("UPDATE favorites SET sort_order = 1 WHERE target_id = 'b'");

      final List<Favorite> all = await dao.listAll();

      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['c', 'b', 'a']);
    });

    test('删除收藏不重排：留下间隙，剩余顺序不变', () async {
      // D2：删除后允许间隙，下一次拖动才统一重写。若这里做压缩重排，
      // 就会与「拖动才重写」的约定冲突，并在并发 add 时插出重复序号。
      final Favorite a = await dao.add(stopFavorite(targetId: 'a'));
      await dao.add(stopFavorite(targetId: 'b'));
      final Favorite c = await dao.add(stopFavorite(targetId: 'c'));

      await dao.remove(c.key);
      final List<Favorite> rest = await dao.listAll();

      expect(rest.map((Favorite f) => f.key.targetId).toList(), <String>['a', 'b']);
      expect(rest.map((Favorite f) => f.sortOrder).toList(), <int?>[0, 1]);
      expect(a.sortOrder, 0);
    });

    test('新收藏取 max + 1：删过中间项也不会插回已删除的位置', () async {
      // a=0, b=1, c=2 之后删掉 b，max 仍是 2，新收藏必须是 3 而不是 1。
      // 若取 count 或「第一个空位」，新收藏会插到 c 前面 —— 用户看到的是
      // 「刚收藏的东西跑到旧收藏中间」。
      await dao.add(stopFavorite(targetId: 'a'));
      final Favorite b = await dao.add(stopFavorite(targetId: 'b'));
      await dao.add(stopFavorite(targetId: 'c'));
      await dao.remove(b.key);

      final Favorite fresh = await dao.add(stopFavorite(targetId: 'd'));
      final List<Favorite> all = await dao.listAll();

      expect(fresh.sortOrder, 3);
      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['a', 'c', 'd']);
      expect(all.map((Favorite f) => f.sortOrder).toList(), <int?>[0, 2, 3]);
    });

    test('重复收藏保持幂等，且不改变原有位置', () async {
      // 已收藏的东西再点一次收藏，必须还是一条、还在原位（`docs/PRODUCT.md`
      // 的「收藏是本地不可再生的用户数据」）。若 add 无条件追加，
      // 重复点击会把它顶到末尾并浪费一个序号。
      await dao.add(stopFavorite(targetId: 'a'));
      await dao.add(stopFavorite(targetId: 'b'));
      final Favorite again = await dao.add(stopFavorite(targetId: 'a', displayName: '改过的名字'));

      final List<Favorite> all = await dao.listAll();

      expect(all.length, 2);
      expect(all.map((Favorite f) => f.key.targetId).toList(), <String>['a', 'b']);
      expect(all.map((Favorite f) => f.sortOrder).toList(), <int?>[0, 1]);
      expect(again.sortOrder, 0);
      expect(again.displayName, '头桥');
    });

    test('listAll 空表返回空列表（不是 null）', () async {
      expect(await dao.listAll(), isEmpty);
    });

    test('收藏时间是毫秒精度，不被截断到秒', () async {
      final DateTime precise = DateTime.utc(2026, 11, 9, 12, 34, 56, 789);

      await dao.add(stopFavorite(at: precise));
      final Favorite loaded = (await dao.listAll()).single;

      expect(loaded.createdAt, precise);
      expect(loaded.createdAt.millisecond, 789);
    });

    test('读回来的记录保留方向枚举，站点收藏方向为 null', () async {
      await dao.add(directionFavorite(direction: Direction.down));
      await dao.add(stopFavorite(targetId: 's9'));

      final List<Favorite> all = await dao.listAll();
      final Favorite directionRow = all.firstWhere(
        (Favorite f) => f.key.kind == FavoriteKind.direction,
      );
      final Favorite stopRow = all.firstWhere((Favorite f) => f.key.kind == FavoriteKind.stop);

      expect(directionRow.key.direction, Direction.down);
      expect(stopRow.key.direction, isNull);
    });
  });

  group('FavoritesDao 取消', () {
    test('remove 之后 isFavorite 为 false 且列表里没有它', () async {
      final Favorite stored = await dao.add(stopFavorite());

      await dao.remove(stored.key);

      expect(await dao.isFavorite(stored.key), isFalse);
      expect(await dao.listAll(), isEmpty);
    });

    test('remove 不存在的收藏是幂等的，不抛', () async {
      await dao.remove(stopFavorite(targetId: 'never').key);

      expect(await dao.listAll(), isEmpty);
    });

    test('取消方向收藏不影响同 targetId 的另一个方向', () async {
      final Favorite up = await dao.add(directionFavorite(direction: Direction.upper));
      await dao.add(directionFavorite(direction: Direction.down));

      await dao.remove(up.key);

      final List<Favorite> rest = await dao.listAll();
      expect(rest.length, 1);
      expect(rest.single.key.direction, Direction.down);
    });

    test('取消站点收藏不影响同 targetId 的方向收藏', () async {
      await dao.add(stopFavorite(targetId: 'x'));
      await dao.add(directionFavorite(targetId: 'x'));

      await dao.remove(const FavoriteKey(kind: FavoriteKind.stop, targetId: 'x'));

      final List<Favorite> rest = await dao.listAll();
      expect(rest.length, 1);
      expect(rest.single.key.kind, FavoriteKind.direction);
    });
  });

  group('焦点站站序（v3）', () {
    _stationSequenceGroup(
      () => db.AppDatabase(NativeDatabase.memory()),
      (db.AppDatabase database) => database.close(),
    );
  });
}

// ---------------------------------------------------------------------------
// v3：焦点站站序（`FavoriteKey.stationSequence`）
// ---------------------------------------------------------------------------
//
// 这一组守的是「同一方向的站 1 与站 5 是两条不同行程」：用户在一中上车和在
// 终点上车等的是完全不同的两班车。少判这一维时的表现是**第二站收藏覆盖掉
// 第一站**，而且 insert 静默成功 —— 用户只会发现「我明明收藏了两站」。

void _stationSequenceGroup(db.AppDatabase Function() open, void Function(db.AppDatabase) close) {
  Favorite stationFavorite(
    String lineId,
    Direction direction,
    int sequence, {
    String displayName = '3路',
  }) {
    return Favorite(
      id: Favorite.notPersistedId,
      key: FavoriteKey(
        kind: FavoriteKind.direction,
        targetId: lineId,
        direction: direction,
        stationSequence: sequence,
      ),
      displayName: displayName,
      createdAt: DateTime.utc(2026, 11, 16, 9),
    );
  }

  test('同一方向不同站序是两条收藏（不是覆盖）', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    await dao.add(stationFavorite('3路', Direction.upper, 1));
    await dao.add(stationFavorite('3路', Direction.upper, 5));

    final all = await dao.listAll();
    expect(all, hasLength(2));
    expect(all.map((f) => f.key.stationSequence).toSet(), {1, 5});
  });

  test('同方向同站序重复收藏是幂等的（仍是一条）', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    await dao.add(stationFavorite('3路', Direction.upper, 5));
    await dao.add(stationFavorite('3路', Direction.upper, 5));

    expect(await dao.listAll(), hasLength(1));
  });

  test('同站序但不同方向是两条收藏', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    await dao.add(stationFavorite('3路', Direction.upper, 5));
    await dao.add(stationFavorite('3路', Direction.down, 5));

    expect(await dao.listAll(), hasLength(2));
  });

  test('isFavorite 按站序区分：收藏了第 5 站不等于收藏了第 7 站', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    await dao.add(stationFavorite('3路', Direction.upper, 5));

    expect(
      await dao.isFavorite(
        const FavoriteKey(
          kind: FavoriteKind.direction,
          targetId: '3路',
          direction: Direction.upper,
          stationSequence: 5,
        ),
      ),
      isTrue,
    );
    // 这一条是重点：若唯一键漏了站序，这里会返回 true，用户把焦点移到
    // 第 7 站时星标还亮着，点一下反而删掉了第 5 站那条。
    expect(
      await dao.isFavorite(
        const FavoriteKey(
          kind: FavoriteKind.direction,
          targetId: '3路',
          direction: Direction.upper,
          stationSequence: 7,
        ),
      ),
      isFalse,
    );
  });

  test('remove 只删指定站序，另一站保留', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    await dao.add(stationFavorite('3路', Direction.upper, 1));
    await dao.add(stationFavorite('3路', Direction.upper, 5));
    await dao.remove(
      const FavoriteKey(
        kind: FavoriteKind.direction,
        targetId: '3路',
        direction: Direction.upper,
        stationSequence: 1,
      ),
    );

    final all = await dao.listAll();
    expect(all, hasLength(1));
    expect(all.single.key.stationSequence, 5);
  });

  test('没有站序的收藏与有站序的收藏可以并存（null ≠ 首站）', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    // 没有站序：收藏时地图上还没点过站。
    await dao.add(
      Favorite(
        id: Favorite.notPersistedId,
        key: const FavoriteKey(
          kind: FavoriteKind.direction,
          targetId: '3路',
          direction: Direction.upper,
        ),
        displayName: '3路',
        createdAt: DateTime.utc(2026, 11, 16, 9),
      ),
    );
    // 有站序：站序 1。
    await dao.add(stationFavorite('3路', Direction.upper, 1));

    final all = await dao.listAll();
    expect(all, hasLength(2), reason: 'null 站序与站序 1 是两个不同的键');
    expect(all.map((f) => f.key.stationSequence).toSet(), {null, 1});
  });

  test('站序经过数据库往返不丢（不是 0、不被截断）', () async {
    final database = open();
    addTearDown(() => close(database));
    final dao = FavoritesDao(database);

    await dao.add(stationFavorite('1路', Direction.upper, 20));
    final all = await dao.listAll();
    expect(all.single.key.stationSequence, 20);
  });
}
