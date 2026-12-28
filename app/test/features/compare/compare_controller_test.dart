/// `CompareController` 的行为测试：5 条上限、隐藏不删除、落盘失败回滚。
library;

import 'dart:async';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/compare_route.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/repositories/compare_repository.dart';
import 'package:puretransit/features/compare/compare_controller.dart';
import 'package:test/test.dart';

void main() {
  late _FakeCompareRepository repository;
  late CompareController controller;

  setUp(() {
    repository = _FakeCompareRepository();
    controller = CompareController(repository: repository);
  });

  tearDown(() => controller.dispose());

  CompareRoute route(String id, {Direction direction = Direction.upper, int addedAtMs = 0}) {
    return CompareRoute(routeId: id, direction: direction, slot: 0, addedAtMs: addedAtMs);
  }

  test('空表读回空', () async {
    await controller.load();
    expect(controller.routes, isEmpty);
    expect(controller.hasLoaded, isTrue);
  });

  test('读库失败时带回 Failure 且 hasLoaded 为 true', () async {
    repository.listFailure = Failure.of(ErrorCodes.dbQueryFailed);
    await controller.load();
    expect(controller.lastFailure, isNotNull);
    expect(controller.hasLoaded, isTrue);
  });

  test('add 依次排槽位 0..n-1', () async {
    await controller.add(route('248'));
    await controller.add(route('27'));
    await controller.add(route('1'));

    expect(controller.routes.map((CompareRoute r) => r.slot).toList(), <int>[0, 1, 2]);
    expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>[
      '248',
      '27',
      '1',
    ]);
  });

  test('重复添加返回 duplicate 且不新增', () async {
    await controller.add(route('248'));
    final CompareAddResult result = await controller.add(route('248'));
    expect(result, CompareAddResult.duplicate);
    expect(controller.routes, hasLength(1));
  });

  test('目录方向与原名条目在队列内去重，隐藏不腾槽，反向仍可添加', () async {
    RouteDirection line(Direction side) => RouteDirection(
      route: const Route(id: 'r-248', name: '248路', displayName: '248'),
      direction: side,
      stops: const [],
    );
    final old = controller.add(route('248路').copyWith(visible: false));
    final same = controller.addDirection(line(Direction.upper));
    expect(await old, CompareAddResult.added);
    expect(await same, CompareAddResult.duplicate);
    expect(repository.replaceCalls, 1);
    expect(await controller.addDirection(line(Direction.down)), CompareAddResult.added);
    expect(controller.visibleRoutes.single.routeId, 'r-248');
    expect(controller.routes.first.visible, isFalse);
  });

  test('同线路另一方向算不同条目', () async {
    await controller.add(route('248'));
    final CompareAddResult result = await controller.add(route('248', direction: Direction.down));
    expect(result, CompareAddResult.added);
    expect(controller.routes, hasLength(2));
  });

  test('第 6 条被拒绝，返回 full 且仍是 5 条', () async {
    for (var i = 0; i < maxCompareRoutes; i += 1) {
      expect(await controller.add(route('r$i')), CompareAddResult.added);
    }
    expect(controller.isFull, isTrue);

    final CompareAddResult result = await controller.add(route('overflow'));
    expect(result, CompareAddResult.full);
    expect(controller.routes, hasLength(maxCompareRoutes));
    expect(
      controller.contains(
        const RouteDirectionKey(routeName: 'overflow', direction: Direction.upper),
      ),
      isFalse,
    );
  });

  test('切换可见性不删条目，visibleRoutes 里会消失', () async {
    await controller.add(route('248'));
    await controller.add(route('27'));

    await controller.toggleVisible(
      const RouteDirectionKey(routeName: '248', direction: Direction.upper),
    );

    expect(controller.routes, hasLength(2));
    expect(controller.routes.first.visible, isFalse);
    expect(controller.visibleRoutes.map((CompareRoute r) => r.routeId).toList(), <String>['27']);
  });

  test('再切一次恢复可见', () async {
    await controller.add(route('248'));
    const RouteDirectionKey key = RouteDirectionKey(routeName: '248', direction: Direction.upper);
    await controller.toggleVisible(key);
    await controller.toggleVisible(key);
    expect(controller.routes.single.visible, isTrue);
  });

  test('remove 后剩余条目重新编号成 0..n-1', () async {
    await controller.add(route('a'));
    await controller.add(route('b'));
    await controller.add(route('c'));

    await controller.remove(const RouteDirectionKey(routeName: 'b', direction: Direction.upper));

    expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>['a', 'c']);
    expect(controller.routes.map((CompareRoute r) => r.slot).toList(), <int>[0, 1]);
  });

  test('移除后再加回到末尾而不是填空隙', () async {
    await controller.add(route('a'));
    await controller.add(route('b'));
    await controller.remove(const RouteDirectionKey(routeName: 'a', direction: Direction.upper));
    await controller.add(route('c'));

    expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>['b', 'c']);
    expect(controller.routes.last.slot, 1);
  });

  test('reorder 按传入顺序重写槽位', () async {
    await controller.add(route('a'));
    await controller.add(route('b'));
    final List<CompareRoute> reversed = controller.routes.reversed.toList();

    await controller.reorder(reversed);

    expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>['b', 'a']);
    expect(controller.routes.map((CompareRoute r) => r.slot).toList(), <int>[0, 1]);
  });

  group('撤销移除（✕ 后弹的撤销 Toast）', () {
    test('放回原下标，不是追加到末尾', () async {
      await controller.add(route('a'));
      await controller.add(route('b'));
      await controller.add(route('c'));

      final CompareRoute removed = controller.routes[1];
      await controller.remove(removed.key);
      expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>['a', 'c']);

      await controller.restore(removed, 1);

      expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>[
        'a',
        'b',
        'c',
      ], reason: '撤销必须回到原位；追加到末尾等于没撤干净');
      expect(controller.routes.map((CompareRoute r) => r.slot).toList(), <int>[0, 1, 2]);
    });

    test('撤销后编号连续（不留空隙）', () async {
      await controller.add(route('a'));
      await controller.add(route('b'));
      final CompareRoute removed = controller.routes.first;
      await controller.remove(removed.key);
      await controller.restore(removed, 0);

      expect(controller.routes.map((CompareRoute r) => r.slot).toList(), <int>[0, 1]);
    });

    test('已经存在的条目不再重复插入（重复点撤销）', () async {
      await controller.add(route('a'));
      await controller.add(route('b'));
      final CompareRoute existing = controller.routes.first;

      await controller.restore(existing, 1);

      expect(controller.routes, hasLength(2));
      expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>['a', 'b']);
    });

    test('下标越界时钳到合法范围，不抛', () async {
      await controller.add(route('a'));
      final CompareRoute removed = controller.routes.single;
      await controller.remove(removed.key);

      await controller.restore(removed, 99);
      expect(controller.routes.single.routeId, 'a');

      await controller.remove(removed.key);
      await controller.restore(removed, -3);
      expect(controller.routes.single.routeId, 'a');
    });

    test('撤销也是整表落盘（重启后看到的是撤销后的样子）', () async {
      await controller.add(route('a'));
      await controller.add(route('b'));
      final CompareRoute removed = controller.routes.last;
      await controller.remove(removed.key);
      final int before = repository.replaceCalls;

      await controller.restore(removed, 1);

      expect(repository.replaceCalls, before + 1);
      expect(repository.saved.map((CompareRoute r) => r.routeId).toList(), <String>['a', 'b']);
    });
  });

  test('clear 清空', () async {
    await controller.add(route('a'));
    await controller.clear();
    expect(controller.routes, isEmpty);
    expect(repository.saved, isEmpty);
  });

  test('落盘失败时回滚内存并带回 Failure，不向页面报告添加成功', () async {
    await controller.add(route('a'));
    repository.replaceFailure = Failure.of(ErrorCodes.dbQueryFailed);

    final CompareAddResult result = await controller.add(route('b'));

    expect(controller.routes, hasLength(1));
    expect(controller.routes.single.routeId, 'a');
    expect(controller.lastFailure, isNotNull);
    expect(result, CompareAddResult.failed);
    repository.replaceFailure = null;
    expect(await controller.add(route('b')), CompareAddResult.added);
    expect(repository.saved.last.routeId, 'b');
    expect(controller.lastFailure, isNull);
  });

  test('撤销期间其它方向已占满五条，不能恢复出第六条', () async {
    await controller.add(route('a'));
    final removed = controller.routes.single;
    await controller.remove(removed.key);
    for (int i = 0; i < maxCompareRoutes; i++) {
      await controller.add(route('r$i'));
    }
    expect(await controller.restore(removed, 0), CompareAddResult.full);
    expect(controller.contains(removed.key), isFalse);
    expect(repository.saved, hasLength(maxCompareRoutes));
  });

  test('每次改动都整表落盘（replaceAll），不是逐条写', () async {
    await controller.add(route('a'));
    await controller.add(route('b'));
    expect(repository.replaceCalls, 2);
    expect(repository.saved.map((CompareRoute r) => r.routeId).toList(), <String>['a', 'b']);
  });

  test('较早的移除失败不会回滚掉其后已成功的清空（并发写入按顺序落盘）', () async {
    await controller.add(route('a'));
    await controller.add(route('b'));

    // 移除 a 的写入挂起；清空排在其后。等 a 失败时清空已经成功。
    final Completer<void> removeGate = Completer<void>();
    repository.gates.add(removeGate.future);
    repository.failOnCalls.add(repository.replaceCalls + 1);
    final Future<void> removing = controller.remove(
      const RouteDirectionKey(routeName: 'a', direction: Direction.upper),
    );
    final Future<void> clearing = controller.clear();
    await Future<void>.delayed(Duration.zero);
    // 串行：移除的写入（第 3 次）挂起中，清空的写入（第 4 次）还没发出。
    expect(repository.replaceCalls, 3);
    removeGate.complete();
    await Future.wait(<Future<void>>[removing, clearing]);
    expect(repository.replaceCalls, 4);

    expect(controller.routes, isEmpty);
    expect(repository.saved, isEmpty);
    // 失败发生在较早的移除上；其后清空成功，lastFailure 反映最近一次结果。
    expect(controller.lastFailure, isNull);
  });

  test('并发 add 按到达顺序串行，后一个基于前一个的结果决定 duplicate/full', () async {
    final Completer<void> firstGate = Completer<void>();
    repository.gates.add(firstGate.future);
    final Future<CompareAddResult> first = controller.add(route('a'));
    final Future<CompareAddResult> second = controller.add(route('a'));
    await Future<void>.delayed(Duration.zero);
    expect(repository.replaceCalls, 1);
    firstGate.complete();
    expect(await first, CompareAddResult.added);
    expect(await second, CompareAddResult.duplicate);
    expect(controller.routes.map((CompareRoute r) => r.routeId).toList(), <String>['a']);
  });
}

final class _FakeCompareRepository implements CompareRepository {
  List<CompareRoute> saved = <CompareRoute>[];
  Failure? listFailure;
  Failure? replaceFailure;
  int replaceCalls = 0;

  /// 每次 `replaceAll` 依次等待这些 future；用来制造可控的写入顺序。
  final List<Future<void>> gates = <Future<void>>[];

  /// 第 N 次（1 基）`replaceAll` 失败。
  final Set<int> failOnCalls = <int>{};

  @override
  Future<List<CompareRoute>> listAll() async {
    final Failure? failure = listFailure;
    if (failure != null) throw failure;
    return saved;
  }

  @override
  Future<void> replaceAll(List<CompareRoute> routes) async {
    replaceCalls += 1;
    final int call = replaceCalls;
    if (gates.isNotEmpty) {
      await gates.removeAt(0);
    }
    if (failOnCalls.contains(call)) {
      throw Failure.of(ErrorCodes.dbQueryFailed);
    }
    final Failure? failure = replaceFailure;
    if (failure != null) throw failure;
    saved = <CompareRoute>[...routes];
  }

  @override
  Future<void> upsert(CompareRoute route) async {
    saved = <CompareRoute>[...saved.where((CompareRoute r) => r.key != route.key), route];
  }

  @override
  Future<void> remove(RouteDirectionKey key) async {
    saved = <CompareRoute>[...saved.where((CompareRoute r) => r.key != key)];
  }

  @override
  Future<void> clear() async {
    saved = <CompareRoute>[];
  }
}
