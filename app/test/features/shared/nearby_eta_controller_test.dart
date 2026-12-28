// 附近 ETA 渐进加载的规则（`docs/UI-DESIGN.md` §4.1）。
//
// 这里钉住的是三件容易在真机上出问题的事：
// 1. **顺序**：近站先提交，但慢回包不能拖住后站。
// 2. **新旧轮次**：用户重新定位后上一轮的答复不能盖到新一轮的卡片上。
// 3. **失败不冒充已知**：查失败的方向不画，也不当成「暂无预测」（R2）。

import 'dart:async';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/policies/nearby_eta_targets.dart';
import 'package:puretransit/domain/policies/nearby_stop_clusters.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/features/shared/nearby/nearby_eta_controller.dart';
import 'package:test/test.dart';

/// 可控的 ETA 仓储：每个 `(线路方向, 站序)` 的答复由测试决定，
/// 还能让某一条挂在 `Completer` 上，用来观察跨站并发与逐条呈现。
final class _FakeEtaRepository implements EtaRepository {
  _FakeEtaRepository();

  /// 按调用顺序记录请求，供断言「谁先谁后」。
  final List<(String, int)> calls = <(String, int)>[];

  /// `(线路方向值, 站序) → 答复`。返回 `null` 表示「这一站不属于该方向」。
  final Map<String, StopEta?> answers = <String, StopEta?>{};

  /// `(线路方向值, 站序) → 该条要抛的失败`。
  final Map<String, Failure> errors = <String, Failure>{};

  /// 非空时，命中的请求要等这个 completer 才返回。
  final Map<String, Completer<void>> gates = <String, Completer<void>>{};

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    final String key = '${directionKey.routeName}/${directionKey.direction.name}#$stationIndex';
    calls.add((directionKey.routeName, stationIndex));
    final Completer<void>? gate = gates[key];
    if (gate != null) await gate.future;
    final Failure? failure = errors[key];
    if (failure != null) throw failure;
    return answers[key];
  }
}

/// 造一个 `available` 的站点预测：`minutes` 分钟后到。
StopEta _eta(int stationIndex, int minutes) {
  return StopEta(
    stationIndex: stationIndex,
    estimates: <ArrivalEstimate>[
      ArrivalEstimate(
        p10: Duration(minutes: minutes),
        p50: Duration(minutes: minutes),
        p90: Duration(minutes: minutes),
        confidence: Confidence.high,
        basis: EtaBasis.upstreamPoint,
        computedAt: DateTime.utc(2026, 12, 19, 4),
      ),
    ],
    availability: EtaAvailability.available,
  );
}

NearbyEtaTarget _target(String route, Direction dir, int index, String stopId) {
  return NearbyEtaTarget(
    directionKey: RouteDirectionKey(routeName: route, direction: dir),
    direction: dir,
    stationIndex: index,
    stopId: stopId,
    stopName: '站$stopId',
  );
}

String _key(String route, Direction dir, int index) => '$route/${dir.name}#$index';

void main() {
  group('NearbyEtaController', () {
    test('近站先提交，慢回包不拦住后站先显示', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      // 两个站各一条方向；第一个站被闸门卡住。
      repo.gates[_key('202路', Direction.down, 0)] = Completer<void>();
      repo.answers[_key('202路', Direction.down, 0)] = _eta(0, 3);
      repo.answers[_key('248路', Direction.down, 1)] = _eta(1, 8);

      final Future<void> loading = controller.load(<NearbyEtaTarget>[
        _target('202路', Direction.down, 0, 's1'),
        _target('248路', Direction.down, 1, 's2'),
      ]);
      await pumpEventQueue();

      expect(controller.isLoading, isTrue);
      expect(controller.total, 2);
      expect(repo.calls, <(String, int)>[('202路', 0), ('248路', 1)]);
      expect(controller.completed, 1);
      expect(controller.states[_key('202路', Direction.down, 0)], isA<NearbyEtaPending>());
      expect(controller.states[_key('248路', Direction.down, 1)], isA<NearbyEtaKnown>());

      repo.gates[_key('202路', Direction.down, 0)]?.complete();
      await loading;

      expect(repo.calls.map(((String, int) c) => c.$2), <int>[0, 1]);
      expect(controller.isLoading, isFalse);
      expect(controller.states.values.whereType<NearbyEtaKnown>().length, 2);
    });

    test('别名站台与在途重载不重复查，相邻站序仍分别请求', () async {
      final repo = _FakeEtaRepository();
      final controller = NearbyEtaController(getEtaForStops: GetEtaForStops(repo));
      addTearDown(controller.dispose);
      final gate = Completer<void>();
      repo.gates[_key('248路', Direction.down, 1)] = gate;
      repo.answers[_key('248路', Direction.down, 1)] = _eta(1, 2);
      repo.answers[_key('248路', Direction.down, 2)] = _eta(2, 4);
      final targets = [
        _target('248路', Direction.down, 1, 'a'),
        _target('248路', Direction.down, 1, 'a2'),
        _target('248路', Direction.down, 2, 'b'),
      ];
      final first = controller.load(targets);
      await pumpEventQueue();
      final second = controller.load(targets.reversed.toList());
      gate.complete();
      await Future.wait([first, second]);
      expect(repo.calls, [('248路', 1), ('248路', 2)]);
      expect(controller.completed, 2);
      expect(controller.total, 2);
      await controller.load(targets);
      expect(repo.calls, hasLength(4), reason: '新一轮刷新不能永久复用旧数字');
    });

    test('拿到的数字按方向键存起来，界面按同一把键取', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      repo.answers[_key('248路', Direction.down, 3)] = _eta(3, 5);

      await controller.load(<NearbyEtaTarget>[_target('248路', Direction.down, 3, 's1')]);

      final NearbyEtaState state = controller.states[_key('248路', Direction.down, 3)]!;
      expect(state, isA<NearbyEtaKnown>());
      final StopEta eta = (state as NearbyEtaKnown).eta;
      expect(eta.hasPrediction, isTrue);
      expect(eta.estimates.single.p50, const Duration(minutes: 5));
    });

    test('一条失败不影响同站其它方向，且不会被当成「暂无预测」', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      repo.answers[_key('248路', Direction.down, 0)] = _eta(0, 4);
      repo.errors[_key('248路', Direction.upper, 0)] = Failure.of(ErrorCodes.netTimeout);

      await controller.load(<NearbyEtaTarget>[
        _target('248路', Direction.down, 0, 's1'),
        _target('248路', Direction.upper, 0, 's1'),
      ]);

      expect(controller.states[_key('248路', Direction.down, 0)], isA<NearbyEtaKnown>());
      final NearbyEtaState upper = controller.states[_key('248路', Direction.upper, 0)]!;
      expect(upper, isA<NearbyEtaFailed>(), reason: '失败要留痕，不许静默消失（R10）');
      expect((upper as NearbyEtaFailed).failure.code, 'NET_TIMEOUT');
    });

    test('重新定位后上一轮的迟到答复不覆盖新一轮', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      final Completer<void> slow = Completer<void>();
      repo.gates[_key('202路', Direction.down, 0)] = slow;
      repo.answers[_key('202路', Direction.down, 0)] = _eta(0, 9);

      // 第一轮：挂在闸门上。
      final Future<void> first = controller.load(<NearbyEtaTarget>[
        _target('202路', Direction.down, 0, 'old'),
      ]);
      await pumpEventQueue();

      // 第二轮：新的目标集合（换了位置），立刻拿到结果。
      repo.answers[_key('248路', Direction.down, 2)] = _eta(2, 2);
      await controller.load(<NearbyEtaTarget>[_target('248路', Direction.down, 2, 'new')]);

      expect(controller.states.keys, <String>[_key('248路', Direction.down, 2)]);

      // 第一轮这时才回来：必须被丢弃，不能把旧站的结果塞进新一轮。
      slow.complete();
      await first;

      expect(controller.states.keys, <String>[
        _key('248路', Direction.down, 2),
      ], reason: '旧轮次的答复不许盖到新一轮的清单上');
      expect(controller.states[_key('248路', Direction.down, 2)], isA<NearbyEtaKnown>());
    });

    test('空清单立即结束，不留「还在查」的状态', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      await controller.load(const <NearbyEtaTarget>[]);

      expect(controller.states, isEmpty);
      expect(controller.isLoading, isFalse);
      expect(controller.total, 0);
      expect(repo.calls, isEmpty);
    });

    test('站序不属于该方向时记成失败，不当成「没有预测」', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      // 仓储答 `null`：用例会把它当成「这里没有这一站」。
      repo.answers[_key('202路', Direction.down, 7)] = null;

      await controller.load(<NearbyEtaTarget>[_target('202路', Direction.down, 7, 's1')]);

      expect(
        controller.states[_key('202路', Direction.down, 7)],
        isA<NearbyEtaFailed>(),
        reason: '自己算错站序也不能画成「暂无预测」',
      );
    });

    test('dispose 之后迟到的答复不再通知监听者（页面已经走了）', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      int notifications = 0;
      controller.addListener(() => notifications += 1);

      final Completer<void> slow = Completer<void>();
      repo.gates[_key('202路', Direction.down, 0)] = slow;
      repo.answers[_key('202路', Direction.down, 0)] = _eta(0, 6);

      final Future<void> loading = controller.load(<NearbyEtaTarget>[
        _target('202路', Direction.down, 0, 's1'),
      ]);
      await pumpEventQueue();
      final int before = notifications;

      controller.dispose();
      slow.complete();
      await loading;

      expect(notifications, before, reason: 'dispose 之后一次通知都不许再发');
    });
  });

  group('nearbyEtaTargets 与 NearbyEtaController 合用', () {
    test('清单为空时一次请求都不发（没有线路目录）', () async {
      final _FakeEtaRepository repo = _FakeEtaRepository();
      final NearbyEtaController controller = NearbyEtaController(
        getEtaForStops: GetEtaForStops(repo),
      );
      addTearDown(controller.dispose);

      await controller.load(nearbyEtaTargets(groups: const <NearbyStopGroup>[], transfers: null));

      expect(repo.calls, isEmpty);
      expect(controller.isLoading, isFalse);
    });
  });
}
