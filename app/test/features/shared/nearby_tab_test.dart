// 附近标签的界面状态（`docs/UI-DESIGN.md` §4.1）。
//
// 核心断言：五种状态的文案与下一步动作各不相同。把「没权限」写成
// 「暂不可用」是这一块最容易犯的错，用户会一直在点「重试」而问题在权限。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/net/rate_limiter.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/repositories/location_source.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/shared/nearby/nearby_controller.dart';
import 'package:puretransit/features/shared/nearby/nearby_eta_controller.dart';
import 'package:puretransit/features/shared/nearby/nearby_tab.dart';

import '../../support/app_lifecycle.dart';

const GeoPoint _here = GeoPoint(26.58, 106.71);

final class _GatedEta implements EtaRepository {
  final calls = <Completer<StopEta?>>[];

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) {
    final gate = Completer<StopEta?>();
    calls.add(gate);
    return gate.future;
  }
}

final class _QueuedEta implements EtaRepository {
  _QueuedEta(this.limiter);
  final RateLimiter limiter;
  final sent = <int>[];

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    await limiter.acquire(priority: RateLimitPriority.background);
    sent.add(stationIndex);
    return StopEta(
      stationIndex: stationIndex,
      estimates: const [],
      availability: EtaAvailability.notDeparted,
    );
  }
}

final class _FixedLocation implements LocationSource {
  _FixedLocation(this.outcome);
  LocationOutcome outcome;
  int calls = 0;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<LocationOutcome> currentPosition() async {
    calls++;
    return outcome;
  }
}

final class _FakeSearch implements RouteSearchRepository {
  _FakeSearch(this.result);

  NearbyStopsResult result;

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) async => result;

  @override
  Future<LineSearchResult> searchLines({required String query}) async => throw UnimplementedError();

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) async =>
      throw UnimplementedError();

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) async =>
      throw UnimplementedError();
}

NearbyStop _stop(String name, int meters) => NearbyStop(
  stop: Stop(id: 's-$name', name: name, position: _here),
  distanceMeters: meters,
);

void main() {
  Widget wrap(
    NearbyController controller, {
    ValueChanged<NearbyStop>? onOpenStop,
    VoidCallback? onOpenSearch,
    VoidCallback? onOpenAppSettings,
    StopTransferIndex? transfers,
    NearbyEtaController? etaController,
    void Function(String routeName, Direction direction, String stopName)? onOpenNearbyRoute,
  }) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SizedBox(
          height: 420,
          width: 360,
          child: NearbyTab(
            controller: controller,
            transfers: transfers,
            etaController: etaController,
            onOpenStop: onOpenStop,
            onOpenNearbyRoute: onOpenNearbyRoute,
            onOpenSearch: onOpenSearch,
            onOpenAppSettings: onOpenAppSettings,
          ),
        ),
      ),
    );
  }

  testWidgets('附近随页面隐藏撤回，旧答复不写入，回前台只提交一轮', (tester) async {
    final location = _FixedLocation(const LocationPosition(_here));
    final controller = NearbyController(
      location: location,
      search: _FakeSearch(NearbyStopsSuccess([_stop('喷水池', 180)])),
    );
    final transfers = StopTransferIndex.fromDirections([
      RouteDirection(
        route: const domain.Route(id: '1', name: '1路', displayName: '1'),
        direction: Direction.upper,
        stops: const [Stop(id: 'a', name: '喷水池', position: _here, sequence: 1)],
      ),
    ]);
    final repo = _GatedEta();
    final eta = NearbyEtaController(getEtaForStops: GetEtaForStops(repo));
    addTearDown(eta.dispose);
    await tester.pumpWidget(wrap(controller, transfers: transfers, etaController: eta));
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(1));
    backgroundApp(tester);
    repo.calls.first.complete(null);
    await tester.pump();
    expect(eta.completed, 0);
    expect(eta.isLoading, isFalse);
    resumeApp(tester);
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(2));
    expect(location.calls, 1);
    repo.calls.last.complete(null);
    await tester.pumpAndSettle();
    expect(eta.completed, 1);
    expect(repo.calls, hasLength(2));
  });

  testWidgets('展开远站原地提级，回包不折叠、不重发，近站仍收起', (tester) async {
    final controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess([_stop('近站', 90), _stop('远站', 220)])),
    );
    final transfers = StopTransferIndex.fromDirections([
      RouteDirection(
        route: const domain.Route(id: '1', name: '1路', displayName: '1'),
        direction: Direction.upper,
        stops: const [
          Stop(id: 'a', name: '近站', position: _here, sequence: 1),
          Stop(id: 'b', name: '远站', position: _here, sequence: 2),
          Stop(id: 'c', name: '终点', position: _here, sequence: 3),
        ],
      ),
    ]);
    final clock = FakeClock();
    final gate = Completer<void>();
    final bucket = RateLimiter(
      clock: clock,
      burstCapacity: 1,
      delay: (d) async {
        await gate.future;
        clock.advance(d);
      },
    );
    await bucket.acquire();
    final repo = _QueuedEta(bucket);
    final eta = NearbyEtaController(getEtaForStops: GetEtaForStops(repo));
    addTearDown(eta.dispose);
    await tester.pumpWidget(wrap(controller, transfers: transfers, etaController: eta));
    await tester.pumpAndSettle();
    expect(find.text('展开'), findsNWidgets(2));
    await tester.tap(find.text('展开').last);
    await tester.pumpAndSettle();
    expect(repo.sent, isEmpty);
    gate.complete();
    await tester.pumpAndSettle();
    expect(repo.sent, [1, 0]);
    expect(find.text('等待发车'), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);
    expect(find.text('展开'), findsOneWidget);
    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();
    expect(find.text('等待发车'), findsNothing);
    expect(repo.sent, hasLength(2));
  });

  testWidgets('有站点时按距离列出站名与米数', (WidgetTester tester) async {
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess(<NearbyStop>[_stop('喷水池', 180), _stop('大十字', 320)])),
    );
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('喷水池'), findsOneWidget);
    expect(find.text('180 米'), findsOneWidget);
    expect(find.text('大十字'), findsOneWidget);
    expect(find.text('320 米'), findsOneWidget);
  });

  // `docs/UI-DESIGN.md` §4.1：附近每行要有「经停线路徽标（最多 5 个 + N）」。
  // 这一条此前完全没实现，真机上对比车来了/掌上公交时一眼就能看出差距。
  testWidgets('每行画出经停线路徽标，超过 5 条折成 +N', (WidgetTester tester) async {
    final NearbyStop here = _stop('喷水池', 180);
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess(<NearbyStop>[here])),
    );
    final StopTransferIndex transfers = StopTransferIndex.fromDirections(<RouteDirection>[
      for (final String name in <String>['1路', '2路', '3路', '4路', '5路', '6路', '7路'])
        RouteDirection(
          route: domain.Route(id: name, name: name, displayName: name.replaceAll('路', '')),
          direction: Direction.upper,
          stops: <Stop>[Stop(id: name, name: '喷水池', position: _here)],
        ),
    ]);
    await tester.pumpWidget(wrap(controller, transfers: transfers));
    await tester.pumpAndSettle();

    for (final String name in <String>['1路', '2路', '3路', '4路', '5路']) {
      expect(find.text(name), findsOneWidget, reason: '前 5 条要各画一个徽标');
    }
    expect(find.text('6路'), findsNothing, reason: '第 6 条起折进 +N');
    expect(find.text('+2'), findsOneWidget);
    // 真机 360dp 宽、5 个徽标实测溢出 105px（`RenderFlex overflowed`）。
    // 徽标行必须能折行，不能把最后几个裁掉。
    expect(tester.takeException(), isNull);
  });

  // 用户 2026-12-13 第 10 条：附近的站有本向/对向时，卡片上要能选方向。
  testWidgets('附近默认只留站名和线路摘要，展开不跳站，方向和站名分别导航', (WidgetTester tester) async {
    final NearbyStop here = _stop('明珠大道', 395);
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess(<NearbyStop>[here])),
    );
    RouteDirection one(Direction dir, String toward) => RouteDirection(
      route: const domain.Route(id: '248', name: '248路', displayName: '248'),
      direction: dir,
      stops: <Stop>[
        Stop(id: '248-${dir.name}-1', name: '明珠大道', position: _here),
        Stop(id: '248-${dir.name}-2', name: toward, position: _here),
      ],
    );
    final StopTransferIndex transfers = StopTransferIndex.fromDirections(<RouteDirection>[
      one(Direction.upper, '洛平公交枢纽'),
      one(Direction.down, '花溪公园'),
    ]);
    final List<(String, Direction, String)> opened = <(String, Direction, String)>[];
    final stations = <NearbyStop>[];

    await tester.pumpWidget(
      wrap(
        controller,
        transfers: transfers,
        onOpenStop: stations.add,
        onOpenNearbyRoute: (String routeName, Direction direction, String stopName) =>
            opened.add((routeName, direction, stopName)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('往 洛平公交枢纽'), findsNothing);
    expect(find.text('248路'), findsOneWidget);
    await tester.tap(find.text('展开'));
    await tester.pumpAndSettle();
    expect(stations, isEmpty);
    expect(opened, isEmpty);
    expect(find.text('248路'), findsOneWidget);
    expect(find.text('往 洛平公交枢纽'), findsOneWidget);
    expect(find.text('往 花溪公园'), findsOneWidget);

    await tester.tap(find.text('往 花溪公园'));
    expect(opened, <(String, Direction, String)>[('248路', Direction.down, '明珠大道')]);
    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();
    expect(find.text('往 花溪公园'), findsNothing);
    expect(stations, isEmpty);
    await tester.tap(find.text('明珠大道'));
    expect(stations, [here]);
  });

  testWidgets('没有 onOpenNearbyRoute 时方向行照画但不可点', (WidgetTester tester) async {
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess(<NearbyStop>[_stop('明珠大道', 395)])),
    );
    RouteDirection one(Direction dir, String toward) => RouteDirection(
      route: const domain.Route(id: '248', name: '248路', displayName: '248'),
      direction: dir,
      stops: <Stop>[
        Stop(id: '248-${dir.name}-1', name: '明珠大道', position: _here),
        Stop(id: '248-${dir.name}-2', name: toward, position: _here),
      ],
    );
    final StopTransferIndex transfers = StopTransferIndex.fromDirections(<RouteDirection>[
      one(Direction.upper, '洛平公交枢纽'),
      one(Direction.down, '花溪公园'),
    ]);

    await tester.pumpWidget(wrap(controller, transfers: transfers));
    await tester.pumpAndSettle();

    await tester.tap(find.text('展开'));
    await tester.pumpAndSettle();
    expect(find.text('往 洛平公交枢纽'), findsOneWidget);
    await tester.tap(find.text('往 洛平公交枢纽'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有线路目录时不画徽标行，也不写「0 条线路」', (WidgetTester tester) async {
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess(<NearbyStop>[_stop('喷水池', 180)])),
    );
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    // 不知道 ≠ 没有。画「0 条线路经停」是把未知包装成已知（R2）。
    expect(find.textContaining('0 条'), findsNothing);
    expect(find.textContaining('经停'), findsNothing);
    expect(find.text('喷水池'), findsOneWidget);
  });

  testWidgets('点一行回报该站点', (WidgetTester tester) async {
    final List<NearbyStop> opened = <NearbyStop>[];
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsSuccess(<NearbyStop>[_stop('喷水池', 180)])),
    );
    await tester.pumpWidget(wrap(controller, onOpenStop: opened.add));
    await tester.pumpAndSettle();

    await tester.tap(find.text('喷水池'));
    expect(opened.single.stop.name, '喷水池');
  });

  testWidgets('空列表写「附近 500 米内没有公交站」，不说成失败', (WidgetTester tester) async {
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(const NearbyStopsSuccess(<NearbyStop>[])),
    );
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('附近 500 米内没有公交站'), findsOneWidget);
    expect(find.textContaining('不是查询失败'), findsOneWidget);
    // 不能出现网络错误的样子。
    expect(find.textContaining('恢复'), findsNothing);
  });

  testWidgets('没权限（还能再问）⇒ 说明权限并要求重新申请，不是「重试」', (WidgetTester tester) async {
    final _FixedLocation location = _FixedLocation(
      const LocationPermissionDenied(permanentlyDenied: false),
    );
    final NearbyController controller = NearbyController(
      location: location,
      search: _FakeSearch(const NearbyStopsSuccess(<NearbyStop>[])),
    );
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('需要定位权限'), findsOneWidget);
    expect(find.text('重新申请'), findsOneWidget);
    expect(find.textContaining('暂不可用'), findsNothing);

    // 点「重新申请」会再问一次定位。
    await tester.tap(find.text('重新申请'));
    await tester.pumpAndSettle();
    expect(location.calls, greaterThan(1));
  });

  testWidgets('永久拒绝 ⇒ 引导去应用设置，不再说「重新申请」', (WidgetTester tester) async {
    bool openedSettings = false;
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPermissionDenied(permanentlyDenied: true)),
      search: _FakeSearch(const NearbyStopsSuccess(<NearbyStop>[])),
    );
    await tester.pumpWidget(wrap(controller, onOpenAppSettings: () => openedSettings = true));
    await tester.pumpAndSettle();

    expect(find.text('定位权限已被拒绝'), findsOneWidget);
    expect(find.text('重新申请'), findsNothing);
    await tester.tap(find.text('去应用设置'));
    expect(openedSettings, isTrue);
  });

  testWidgets('GPS 关着 ⇒ 说的是定位服务，不是权限', (WidgetTester tester) async {
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationServiceDisabled()),
      search: _FakeSearch(const NearbyStopsSuccess(<NearbyStop>[])),
    );
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('手机定位服务未开启'), findsOneWidget);
    expect(find.textContaining('权限'), findsNothing);
    expect(find.text('重新查询'), findsOneWidget);
  });

  testWidgets('查询失败 ⇒ 可重试的错误卡，不是空列表', (WidgetTester tester) async {
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationPosition(_here)),
      search: _FakeSearch(NearbyStopsError(Failure.of(ErrorCodes.netTimeout))),
    );
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('附近 500 米内没有公交站'), findsNothing);
    expect(find.textContaining('定位超时'), findsNothing);
    // FailureView 会给出错误文案 + 重试按钮。
    expect(find.textContaining(ErrorCodes.netTimeout.message), findsWidgets);
  });

  testWidgets('两种状态都有「去搜索」出口（没有定位也能用）', (WidgetTester tester) async {
    bool openedSearch = false;
    final NearbyController controller = NearbyController(
      location: _FixedLocation(const LocationServiceDisabled()),
      search: _FakeSearch(const NearbyStopsSuccess(<NearbyStop>[])),
    );
    await tester.pumpWidget(wrap(controller, onOpenSearch: () => openedSearch = true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('去搜索站点'));
    expect(openedSearch, isTrue);
  });
}
