/// 线路详情控制器测试（`docs/UI-DESIGN.md` §4.2）。
///
/// 被测的是「页面状态机」而不是像素：
/// 1. 未给站序时不请求 ETA，但车辆照常拉。
/// 2. 给定站序时 ETA 与车辆各拉一次（先 ETA 后车辆）。
/// 3. 局部失败不吞另一项（ETA 失败仍有车辆；车辆失败仍保留 ETA）。
/// 4. 换候车站会清掉旧 ETA，且旧请求晚回来**不得**覆盖新站的结果。
/// 5. `stationIndex` 越界时 `boardingUnavailable` 为真，不是 `failure`。
///
/// 用假仓储，不碰网络（AGENTS.md R4）。
library;

import 'dart:async';

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/net/rate_limiter.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/road_traffic.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart' show SameStationRoute;
import 'package:puretransit/features/route_detail/route_detail_controller.dart';
import 'package:puretransit/features/shared/refresh/refresh_scheduler.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';
import 'package:test/test.dart';

Stop _stop(int index) => Stop(
  id: 's$index',
  name: '第 $index 站',
  position: const GeoPoint(26.6, 106.7),
  sequence: index + 1,
);

RouteDirection _direction({int stops = 5}) => RouteDirection(
  route: const Route(id: 'r1', name: '1路', displayName: '1'),
  direction: Direction.upper,
  stops: <Stop>[for (int i = 0; i < stops; i += 1) _stop(i)],
);

Vehicle _vehicle(String busNumber) => Vehicle(
  busNumber: busNumber,
  status: VehicleStatus.moving,
  statusTypeRaw: '2',
  position: const GeoPoint(26.61, 106.71),
  observedAt: DateTime(2026, 12, 3, 12),
);

StopEta _eta(int stationIndex, {int minutes = 6, String? busNumber = 'A1234'}) => StopEta(
  stationIndex: stationIndex,
  availability: EtaAvailability.available,
  estimates: <ArrivalEstimate>[
    ArrivalEstimate(
      p10: Duration(minutes: minutes - 2),
      p50: Duration(minutes: minutes),
      p90: Duration(minutes: minutes + 2),
      confidence: Confidence.medium,
      basis: EtaBasis.upstreamPoint,
      computedAt: DateTime(2026, 12, 3, 12),
      stopsAway: 3,
      busNumber: busNumber,
    ),
  ],
);

/// 假 ETA 仓储：`immediate` 时立刻回答，否则挂起等测试放行。
final class _FakeEtaRepository implements EtaRepository {
  final List<int> requested = <int>[];
  final List<Completer<StopEta?>> pending = <Completer<StopEta?>>[];

  /// 站序 → 回答。没有条目 = 上游返回 `null`（该站不在这个方向）。
  final Map<int, StopEta> scripted = <int, StopEta>{};
  final Map<int, Failure> failures = <int, Failure>{};

  bool immediate = true;

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) {
    requested.add(stationIndex);
    final Failure? failure = failures[stationIndex];
    if (failure != null) return Future<StopEta?>.error(failure);
    if (immediate) return Future<StopEta?>.value(scripted[stationIndex]);
    final Completer<StopEta?> completer = Completer<StopEta?>();
    pending.add(completer);
    return completer.future;
  }
}

/// 记录调用并允许脚本化结果的车辆拉取函数。
final class _VehicleScript {
  final List<String> calls = <String>[];
  RealtimeResult result = RealtimeSuccess(<Vehicle>[]);
  bool throws = false;

  Future<RealtimeResult> call() async {
    calls.add('vehicles');
    if (throws) throw Failure.of(ErrorCodes.netOffline);
    return result;
  }
}

void main() {
  late _FakeEtaRepository eta;
  late _VehicleScript vehicles;

  setUp(() {
    eta = _FakeEtaRepository();
    vehicles = _VehicleScript();
  });

  RouteDetailController build({int? initialStationIndex, Clock? clock}) {
    eta.scripted[1] = _eta(1);
    return RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      fetchVehicles: vehicles.call,
      initialStationIndex: initialStationIndex,
      clock: clock ?? const SystemClock(),
    );
  }

  test('未给站序时不请求 ETA，但车辆照常拉', () async {
    final RouteDetailController controller = build();
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(eta.requested, isEmpty);
    expect(vehicles.calls, <String>['vehicles']);
    expect(controller.boardingIndex, isNull);
    expect(controller.hasLoadedOnce, isTrue);
  });

  test('给定站序时先拉 ETA 再拉车辆', () async {
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(eta.requested, <int>[1]);
    expect(vehicles.calls, <String>['vehicles']);
    expect(controller.eta?.estimates.single.p50, const Duration(minutes: 6));
    expect(controller.boardingIndex, 1);
    expect(controller.boardingStop?.id, 's1');
  });

  test('下拉遇到在途任务时等待同一轮完成，不能立刻假报结束', () async {
    final delayed = Completer<RealtimeResult>();
    eta.scripted[1] = _eta(1);
    final controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      fetchVehicles: () => delayed.future,
      initialStationIndex: 1,
    );
    addTearDown(controller.dispose);
    final first = controller.refreshNow();
    await pumpEventQueue();
    bool done = false;
    final joined = controller.refreshNow().then((_) => done = true);
    await pumpEventQueue();
    expect(done, isFalse);
    delayed.complete(const RealtimeUnavailable());
    await first;
    await joined;
    expect(eta.requested, [1]);
    expect(done, isTrue);
  });

  test('车辆还在等回包时，候车站 ETA 已经通知界面', () async {
    final delayed = Completer<RealtimeResult>();
    eta.scripted[1] = _eta(1);
    final controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      fetchVehicles: () => delayed.future,
      initialStationIndex: 1,
    );
    addTearDown(controller.dispose);
    final visible = <int?>[];
    controller.addListener(() => visible.add(controller.eta?.stationIndex));
    final first = controller.refreshNow();
    await pumpEventQueue();
    expect(visible, contains(1));
    expect(controller.hasLoadedOnce, isFalse);
    delayed.complete(const RealtimeUnavailable());
    await first;
    expect(controller.hasLoadedOnce, isTrue);
  });

  test('等待车辆时换站立刻查新站，连续切站不会被手动刷新去重吞掉', () async {
    final delayed = Completer<RealtimeResult>();
    eta.scripted.addAll({1: _eta(1), 2: _eta(2)});
    final controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      fetchVehicles: () => delayed.future,
      initialStationIndex: 1,
      clock: FakeClock(),
    );
    addTearDown(controller.dispose);
    final first = controller.refreshNow();
    await pumpEventQueue();
    controller.selectStation(2);
    await pumpEventQueue();
    expect(controller.eta?.stationIndex, 2);
    delayed.complete(const RealtimeUnavailable());
    await first;
    controller.selectStation(1);
    await pumpEventQueue();
    expect(controller.eta?.stationIndex, 1);
    expect(eta.requested, [1, 2, 1]);
  });

  test('换站时清除旧站失败，上一轮车辆回包也不能让旧错误复活', () async {
    final delayed = Completer<RealtimeResult>();
    eta.failures[1] = Failure.of(ErrorCodes.netOffline);
    eta.scripted[2] = _eta(2);
    final controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      fetchVehicles: () => delayed.future,
      initialStationIndex: 1,
    );
    addTearDown(controller.dispose);
    final first = controller.refreshNow();
    await pumpEventQueue();
    expect(controller.failure?.code, ErrorCodes.netOffline.code);
    controller.selectStation(2);
    expect(controller.failure, isNull);
    delayed.complete(const RealtimeUnavailable());
    await first;
    expect(controller.failure, isNull);
    expect(controller.eta?.stationIndex, 2);
  });

  test('ETA 失败但车辆成功：failure 有值，车辆仍在', () async {
    eta.failures[1] = Failure.of(ErrorCodes.netOffline);
    vehicles.result = RealtimeSuccess(<Vehicle>[_vehicle('A1234')]);
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(controller.failure?.code, ErrorCodes.netOffline.code);
    expect(controller.vehicles, hasLength(1));
    expect(controller.eta, isNull);
  });

  test('车辆抛 Failure 时保留 ETA（局部失败不吞另一项）', () async {
    vehicles.throws = true;
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(controller.failure?.code, ErrorCodes.netOffline.code);
    expect(controller.eta, isNotNull);
  });

  test('上游 RealtimeUnavailable 不算失败', () async {
    vehicles.result = const RealtimeUnavailable();
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(controller.failure, isNull);
    expect(controller.vehicles, isEmpty);
  });

  test('站序越界（上游返回 null）标成 boardingUnavailable，不是 failure', () async {
    // 不写 scripted[3]：仓储返回 null = 这站不在这条方向里。
    final RouteDetailController controller = build(initialStationIndex: 3);
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(controller.boardingUnavailable, isTrue);
    expect(controller.failure, isNull);
    expect(controller.eta, isNull);
  });

  test('换站会立刻清掉旧 ETA', () async {
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);
    await controller.refreshNow();
    expect(controller.eta, isNotNull);

    eta.immediate = false;
    controller.selectStation(2);

    expect(controller.boardingIndex, 2);
    expect(controller.eta, isNull, reason: '旧站的分钟数不能留在新站上');
    for (final Completer<StopEta?> completer in eta.pending) {
      if (!completer.isCompleted) completer.complete(null);
    }
    await Future<void>.delayed(Duration.zero);
  });

  test('换站后旧请求晚回来不得覆盖新站，且会立刻补取新站', () async {
    eta.immediate = false;
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);

    unawaited(controller.refreshNow());
    await Future<void>.delayed(Duration.zero);
    expect(eta.pending, hasLength(1));

    // 用户换到站 2。第一次请求还在飞，调度器不重入 —— 这一轮负责追赶。
    controller.selectStation(2);
    await Future<void>.delayed(Duration.zero);
    expect(eta.pending, hasLength(1), reason: '同一时刻只允许一个 ETA 请求在飞');

    // 站 1 的旧结果现在才回来：必须被丢弃，并在同一轮里补取站 2。
    eta.pending[0].complete(_eta(1, minutes: 3));
    await Future<void>.delayed(Duration.zero);
    expect(controller.eta, isNull, reason: '旧站的分钟数不得写进新站');
    expect(eta.requested, <int>[1, 2]);
    expect(eta.pending, hasLength(2));

    eta.pending[1].complete(_eta(2, minutes: 9));
    await Future<void>.delayed(Duration.zero);
    expect(controller.eta?.stationIndex, 2);
    expect(controller.eta?.estimates.single.p50, const Duration(minutes: 9));
  });

  test('端点未生成（StateError）折成 configProblem，不是网络失败', () async {
    final RouteDetailController controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      fetchVehicles: () async => throw StateError('端点未生成'),
      initialStationIndex: 1,
    );
    addTearDown(controller.dispose);

    await controller.refreshNow();

    expect(controller.configProblem, '端点未生成');
    expect(controller.failure, isNull, reason: '构建问题不能伪装成网络错误（R2）');
  });

  test('start / stop 交给 RefreshScheduler 排期', () async {
    final RouteDetailController controller = build(initialStationIndex: 1);
    addTearDown(controller.dispose);

    expect(controller.isRunning, isFalse);
    controller.start();
    expect(controller.isRunning, isTrue);
    controller.stop();
    expect(controller.isRunning, isFalse);
  });

  test('隐藏后撤销还在令牌桶排队的车辆查询，不消耗其它页面的配额', () async {
    final clock = FakeClock();
    final gate = Completer<void>();
    final limiter = RateLimiter(clock: clock, burstCapacity: 1, delay: (_) => gate.future);
    await limiter.acquire();
    final visibility = MutablePageVisibility();
    final controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      visibility: visibility,
      fetchVehicles: () async {
        await limiter.acquire(priority: RateLimitPriority.background);
        return vehicles.call();
      },
    );
    addTearDown(visibility.dispose);
    addTearDown(controller.dispose);
    final refresh = controller.refreshNow();
    await Future<void>.delayed(Duration.zero);
    visibility.setVisible(false);
    clock.advance(const Duration(seconds: 1));
    gate.complete();
    await refresh;
    expect(vehicles.calls, isEmpty);
    expect(limiter.availableTokens, 1);
    expect(controller.failure, isNull);
    expect(controller.lastSuccessAt, isNull);
  });

  test('隐藏时旧 ETA 回来不再串发车辆，也不覆盖原结果', () async {
    final visibility = MutablePageVisibility();
    final controller = RouteDetailController(
      direction: _direction(),
      getEtaForStops: GetEtaForStops(eta),
      initialStationIndex: 1,
      visibility: visibility,
      fetchVehicles: vehicles.call,
    );
    addTearDown(visibility.dispose);
    addTearDown(controller.dispose);
    eta.immediate = false;
    final refresh = controller.refreshNow();
    expect(eta.requested, <int>[1]);
    visibility.setVisible(false);
    eta.pending.single.complete(_eta(1));
    await refresh;
    expect(vehicles.calls, isEmpty);
    expect(controller.eta, isNull);
    expect(controller.isRunning, isFalse);
  });

  // 逐段路况（`docs/DATA-CONTRACT.md` §2.4.6）。它是车的**同源附加信息**，
  // 生命周期必须与车辆一致：一起来、一起清。留上一轮的颜色比不画更糟，
  // 因为用户会以为那是刚查到的路况。
  group('路况随车辆一起进出', () {
    RoadTrafficSegments segments(List<String> cos) => RoadTrafficSegments.fromRaw(<Object?>[
      for (final String co in cos) <String, Object?>{'co': co, 'speed': 600.0},
    ])!;

    test('成功响应里的路况进入 railModel', () async {
      final RouteDetailController controller = build();
      addTearDown(controller.dispose);
      // 默认方向的站表是 5 站 → 4 段。
      vehicles.result = RealtimeSuccess(
        <Vehicle>[],
        traffic: segments(<String>['red', 'orange', 'green', 'green']),
      );

      await controller.refreshNow();

      final RailModel model = controller.railModel;
      expect(model.hasAnyTraffic, isTrue);
      expect(model.trafficAt(0), RoadTraffic.congested);
      expect(model.trafficAt(1), RoadTraffic.slow);
      expect(model.trafficAt(2), RoadTraffic.smooth);
      expect(model.trafficAt(3), RoadTraffic.smooth);
    });

    test('traffic 为 null 时轨线整条未知，不是全绿', () async {
      final RouteDetailController controller = build();
      addTearDown(controller.dispose);
      vehicles.result = RealtimeSuccess(<Vehicle>[]);

      await controller.refreshNow();

      expect(controller.railModel.hasAnyTraffic, isFalse);
      expect(controller.railModel.trafficAt(0), RoadTraffic.unknown);
    });

    test('先成功后失败：路况随车辆一起清空，不沿用旧颜色', () async {
      // 手动刷新有 3s 去重窗口（§3.2），拨表越过它，否则第二次调用被静默吞掉。
      final FakeClock clock = FakeClock(DateTime(2026, 12, 12, 8));
      final RouteDetailController controller = build(clock: clock);
      addTearDown(controller.dispose);
      vehicles.result = RealtimeSuccess(
        <Vehicle>[],
        traffic: segments(<String>['red', 'red', 'red', 'red']),
      );
      await controller.refreshNow();
      expect(controller.railModel.hasAnyTraffic, isTrue);

      clock.advance(const Duration(seconds: 4));
      vehicles.result = RealtimeError(Failure.of(ErrorCodes.netOffline));
      await controller.refreshNow();

      expect(controller.vehicles, isEmpty);
      expect(controller.railModel.hasAnyTraffic, isFalse, reason: '失败后不得留上一轮的拥堵色（§7.2）');
    });

    test('unavailable 时路况也清空', () async {
      final FakeClock clock = FakeClock(DateTime(2026, 12, 12, 8));
      final RouteDetailController controller = build(clock: clock);
      addTearDown(controller.dispose);
      vehicles.result = RealtimeSuccess(
        <Vehicle>[],
        traffic: segments(<String>['red', 'red', 'red', 'red']),
      );
      await controller.refreshNow();

      clock.advance(const Duration(seconds: 4));
      vehicles.result = const RealtimeUnavailable();
      await controller.refreshNow();

      expect(controller.railModel.hasAnyTraffic, isFalse);
    });

    test('段数与站数对不上时对齐层把它丢掉', () async {
      // 造一条 3 站的线只需要 2 段；这里给 5 段。
      final RouteDetailController controller = build();
      addTearDown(controller.dispose);
      vehicles.result = RealtimeSuccess(
        <Vehicle>[],
        traffic: segments(<String>['red', 'red', 'red', 'red', 'red', 'red']),
      );

      await controller.refreshNow();

      // 断言用的是「不如实画」这个结论，而不是内部字段。
      expect(controller.railModel.traffic, isNull);
      expect(controller.railModel.trafficAt(0), RoadTraffic.unknown);
    });
  });

  group('同站其它线路（用户 2026-12-13 第 5 条）', () {
    RouteDirection otherLine() => RouteDirection(
      route: const Route(id: 'r2', name: '2路', displayName: '2'),
      direction: Direction.upper,
      stops: <Stop>[_stop(0), _stop(1), _stop(2)],
    );

    test('按当前候车站解析并取每条线路的 ETA', () async {
      eta.scripted[1] = _eta(1);
      eta.scripted[2] = _eta(2, minutes: 9);
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        sameStationResolver: (Stop boarding) => <SameStationRoute>[
          SameStationRoute(direction: otherLine(), stationIndex: 2),
        ],
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      // 同站线路的 ETA 在主刷新后异步补拉（`unawaited(_refreshSameStationEtas)`），
      // 让事件队列跑完再断言。
      await pumpEventQueue();

      // 主站 1 次候车站 ETA + 1 次同站线路 ETA（stationIndex 2）。
      expect(eta.requested, <int>[1, 2]);
      expect(controller.sameStationRoutes, hasLength(1));
      expect(controller.sameStationEtas[otherLine().key], isNotNull);
    });

    test('单条线路 ETA 失败不拖死整块，也不标失败', () async {
      eta.scripted[1] = _eta(1);
      eta.failures[2] = Failure.of(ErrorCodes.netOffline);
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        sameStationResolver: (Stop boarding) => <SameStationRoute>[
          SameStationRoute(direction: otherLine(), stationIndex: 2),
        ],
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      await pumpEventQueue();

      expect(controller.failure, isNull, reason: '别的线路拉不到不是本线路的失败');
      expect(controller.sameStationEtas, isEmpty);
      // 列表仍在（页面画「暂无预测」的行）。
      expect(controller.sameStationRoutes, hasLength(1));
    });

    test('站表对不上（-1）的线路不请求、不进列表', () async {
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        sameStationResolver: (Stop boarding) => <SameStationRoute>[
          SameStationRoute(direction: otherLine(), stationIndex: -1),
          SameStationRoute(direction: otherLine(), stationIndex: 0),
        ],
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      await pumpEventQueue();

      // 只有能对上站表的那条进了列表（stationIndex 0）。
      expect(eta.requested, <int>[1, 0]);
      expect(controller.sameStationRoutes, hasLength(1));
      expect(controller.sameStationRoutes![0].stationIndex, 0);
    });

    test('超过 4 条只给前 4 条实时，控制请求量', () async {
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        sameStationResolver: (Stop boarding) => <SameStationRoute>[
          for (int i = 0; i < 6; i++)
            SameStationRoute(
              direction: RouteDirection(
                route: Route(id: 'r$i', name: '$i路', displayName: '$i'),
                direction: Direction.upper,
                stops: <Stop>[_stop(0), _stop(1)],
              ),
              stationIndex: 0,
            ),
        ],
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      await pumpEventQueue();

      // 1 次候车站 + 4 次同站线路 = 5。
      expect(eta.requested, hasLength(5));
      expect(controller.sameStationRoutes, hasLength(4));
    });

    test('没给解析器时整块静默（宿主无换乘索引）', () async {
      final RouteDetailController controller = build(initialStationIndex: 1);
      addTearDown(controller.dispose);

      await controller.refreshNow();

      expect(controller.sameStationRoutes, isNull);
      expect(eta.requested, <int>[1]);
    });

    test('换站后下一轮按新候车站解析', () async {
      // 换站后紧接手动刷新，两个入口不能重复拉同一份数据。
      final FakeClock clock = FakeClock(DateTime(2026, 12, 13, 15));
      final RouteDirection lineB = RouteDirection(
        route: const Route(id: 'r3', name: '3路', displayName: '3'),
        direction: Direction.down,
        stops: <Stop>[_stop(0), _stop(1)],
      );
      final List<Stop> asked = <Stop>[];
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        clock: clock,
        sameStationResolver: (Stop boarding) {
          asked.add(boarding);
          return <SameStationRoute>[SameStationRoute(direction: lineB, stationIndex: 0)];
        },
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      await pumpEventQueue();
      clock.advance(const Duration(seconds: 4));
      controller.selectStation(2);
      await controller.refreshNow();
      await pumpEventQueue();

      expect(asked, hasLength(2));
      expect(eta.requested.where((index) => index == 2), hasLength(1));
      expect(asked[0].id, 's1');
      expect(asked[1].id, 's2');
      expect(controller.sameStationRoutes!.single.direction.route.name, '3路');
      expect(identical(controller.sameStationRoutes!.single.direction, lineB), isTrue);
    });

    test('同站块按 TTL 节流，一个 TTL 内只取一次', () async {
      // 用户实测「数据刷新太慢」：这一块以前每轮都全量重取，最多吃掉 4 个
      // 请求，而上游限流是 1 请求/秒。
      final FakeClock clock = FakeClock(DateTime(2026, 12, 13, 15));
      int resolverCalls = 0;
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        clock: clock,
        sameStationResolver: (Stop boarding) {
          resolverCalls += 1;
          return <SameStationRoute>[SameStationRoute(direction: otherLine(), stationIndex: 2)];
        },
      );
      addTearDown(controller.dispose);

      eta.scripted[1] = _eta(1);
      eta.scripted[2] = _eta(2, minutes: 9);
      await controller.refreshNow();
      await pumpEventQueue();
      final List<int> afterFirst = List<int>.of(eta.requested);

      // 15 秒后第二主周期：主站重取，同站块在 TTL 内不再发请求。
      clock.advance(const Duration(seconds: 16));
      await controller.refreshNow();
      await pumpEventQueue();

      expect(afterFirst, <int>[1, 2]);
      expect(eta.requested.where((int i) => i == 1), hasLength(2), reason: '主站每轮都取');
      expect(eta.requested.where((int i) => i == 2), hasLength(1), reason: '同站块被 TTL 节流');
      expect(resolverCalls, 2, reason: '解析器是纯内存查询，仍可每轮调用');

      // 过了 TTL 就允许重取。
      clock.advance(sameStationEtaTtl);
      await controller.refreshNow();
      await pumpEventQueue();
      expect(eta.requested.where((int i) => i == 2), hasLength(2));
    });

    test('换站立刻清掉旧的同站数字，不等 TTL 到期', () async {
      final FakeClock clock = FakeClock(DateTime(2026, 12, 13, 15));
      final RouteDetailController controller = RouteDetailController(
        direction: _direction(),
        getEtaForStops: GetEtaForStops(eta),
        fetchVehicles: vehicles.call,
        initialStationIndex: 1,
        clock: clock,
        sameStationResolver: (Stop boarding) => <SameStationRoute>[
          SameStationRoute(direction: otherLine(), stationIndex: boarding.id == 's1' ? 2 : 0),
        ],
      );
      addTearDown(controller.dispose);

      eta.scripted[1] = _eta(1);
      eta.scripted[2] = _eta(2, minutes: 9);
      eta.scripted[0] = _eta(0, minutes: 3);
      await controller.refreshNow();
      await pumpEventQueue();
      expect(controller.sameStationEtas, isNotEmpty);

      clock.advance(const Duration(seconds: 4));
      controller.selectStation(2);
      expect(controller.sameStationEtas, isEmpty, reason: '不能把上一站的分钟数挂在新站下');
      await controller.refreshNow();
      await pumpEventQueue();

      // 站序变了 ⇒ 换到 0 基 0，不再是 2 号站的「约 9 分钟」。
      final StopEta? eta0 = controller.sameStationEtas[otherLine().key];
      expect(eta0, isNotNull);
      expect(eta0!.estimates.first.p50, const Duration(minutes: 3));
    });
  });
}
