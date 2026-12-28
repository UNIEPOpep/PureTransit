// 附近标签的四种状态（`docs/UI-DESIGN.md` §4.1）。
//
// 这一组测试守的是一条红线：**不能把所有失败都说成「附近站点暂不可用」**。
// 用户需要知道是自己没给权限、手机没开定位、还是上游这次没问出来 ——
// 三种的下一步动作完全不同（去开权限 / 去开 GPS / 重试）。
//
// 纯 Dart 测试：控制器里没有 widget，也不碰真实定位与网络。

import 'dart:async';

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/repositories/location_source.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/shared/nearby/nearby_controller.dart';
import 'package:test/test.dart';

const GeoPoint _here = GeoPoint(26.58, 106.71);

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

/// 永远不返回的定位实现。
///
/// 复现 2026-12-10 真机上的那条路径：权限被「拒绝且不再询问」后，
/// 某些机型的 `requestPermission` 等不到 activity result，`await` 永不完成。
/// 没有闸门时界面就停在转圈上，用户看不到任何结论。
final class _HangingLocation implements LocationSource {
  int calls = 0;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<LocationOutcome> currentPosition() {
    calls++;
    return Completer<LocationOutcome>().future;
  }
}

final class _FakeSearch implements RouteSearchRepository {
  _FakeSearch({this.result});

  NearbyStopsResult? result;
  int nearbyCalls = 0;
  GeoPoint? lastCenter;

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) async {
    nearbyCalls++;
    lastCenter = center;
    final NearbyStopsResult? result = this.result;
    if (result == null) {
      throw Failure.of(ErrorCodes.netTimeout);
    }
    return result;
  }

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
  group('拿不到坐标的三种原因各自成一个状态', () {
    test('给了坐标 ⇒ 查周边站点并进入 ready', () async {
      final _FakeSearch search = _FakeSearch(
        result: NearbyStopsSuccess(<NearbyStop>[_stop('喷水池', 180)]),
      );
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: search,
      );

      await controller.load();

      expect(controller.state, isA<NearbyReady>());
      expect((controller.state as NearbyReady).groups.single.representative.distanceMeters, 180);
      expect(search.lastCenter, _here);
    });

    test('没权限（还能再问）⇒ permissionDenied，且不去查站点', () async {
      final _FakeSearch search = _FakeSearch();
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPermissionDenied(permanentlyDenied: false)),
        search: search,
      );

      await controller.load();

      expect(controller.state, isA<NearbyPermissionDenied>());
      expect((controller.state as NearbyPermissionDenied).permanentlyDenied, isFalse);
      expect(search.nearbyCalls, 0);
    });

    test('永久拒绝 ⇒ permissionDenied 且 permanentlyDenied 为真', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPermissionDenied(permanentlyDenied: true)),
        search: _FakeSearch(),
      );

      await controller.load();

      expect((controller.state as NearbyPermissionDenied).permanentlyDenied, isTrue);
    });

    test('定位服务关着 ⇒ locationDisabled，不是 permissionDenied', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationServiceDisabled()),
        search: _FakeSearch(),
      );

      await controller.load();

      expect(controller.state, isA<NearbyLocationDisabled>());
      expect(controller.state, isNot(isA<NearbyPermissionDenied>()));
    });

    test('拿坐标本身失败 ⇒ failed，带上原 Failure', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(LocationFailure(Failure.of(ErrorCodes.netTimeout))),
        search: _FakeSearch(),
      );

      await controller.load();

      expect(controller.state, isA<NearbyFailed>());
      expect((controller.state as NearbyFailed).failure.code, ErrorCodes.netTimeout.code);
    });
  });

  group('拿到坐标之后', () {
    test('周边站点为空 ⇒ ready 且列表为空（不是失败）', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: _FakeSearch(result: const NearbyStopsSuccess(<NearbyStop>[])),
      );

      await controller.load();

      expect(controller.state, isA<NearbyReady>());
      expect((controller.state as NearbyReady).groups, isEmpty);
    });

    test('周边站点查询失败 ⇒ failed，不是 ready 空列表', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: _FakeSearch(result: NearbyStopsError(Failure.of(ErrorCodes.netTimeout))),
      );

      await controller.load();

      expect(controller.state, isA<NearbyFailed>());
    });

    test('失败后重试成功 ⇒ 状态回到 ready，并记住上次成功结果', () async {
      final _FakeSearch search = _FakeSearch(
        result: NearbyStopsSuccess(<NearbyStop>[_stop('喷水池', 180)]),
      );
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: search,
      );

      await controller.load();
      expect(controller.lastReady, isNotNull);

      search.result = NearbyStopsError(Failure.of(ErrorCodes.netTimeout));
      await controller.refresh();
      expect(controller.state, isA<NearbyFailed>());
      // 旧数据还在：UI 可以「显示旧的 + 一条失败提示」而不是整块清空。
      expect(controller.lastReady, isNotNull);

      search.result = NearbyStopsSuccess(<NearbyStop>[_stop('大十字', 90)]);
      await controller.refresh();
      expect(controller.state, isA<NearbyReady>());
      expect((controller.state as NearbyReady).groups.single.representative.stop.name, '大十字');
    });
  });

  group('状态变化要能被界面与地图听见', () {
    test('每次状态变化都触发一次监听回调', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: _FakeSearch(result: NearbyStopsSuccess(<NearbyStop>[_stop('喷水池', 180)])),
      );
      int notified = 0;
      controller.addListener(() => notified++);

      await controller.load();

      // loading → ready 至少两次。不钉死精确次数：实现里多一次也不会错，
      // 少一次（界面收不到）才是问题。
      expect(notified, greaterThanOrEqualTo(2));
    });

    test('移除监听后不再收到回调', () async {
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: _FakeSearch(result: const NearbyStopsSuccess(<NearbyStop>[])),
      );
      int notified = 0;
      void listener() => notified++;
      controller.addListener(listener);
      controller.removeListener(listener);

      await controller.load();

      expect(notified, 0);
    });
  });

  group('连点不串台', () {
    test('下拉复用正在进行的首次定位，不重复请求站点', () async {
      final search = _DeferredSearch();
      final location = _FixedLocation(const LocationPosition(_here));
      final controller = NearbyController(location: location, search: search);
      final first = controller.load();
      final joined = controller.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(location.calls, 1);
      expect(search.pendingCount, 1);
      search.completeLatest([_stop('喷水池', 180)]);
      await Future.wait([first, joined]);
      expect(controller.state, isA<NearbyReady>());
    });

    test('先发的请求后回来，不覆盖后发的结果', () async {
      // 第一次请求用一个手动完成的 Completer 卡住，第二次立刻返回。
      // 然后先放开第二次、再放开第一次 —— 旧结果晚到，必须被丢弃。
      final _DeferredSearch search = _DeferredSearch();
      final NearbyController controller = NearbyController(
        location: _FixedLocation(const LocationPosition(_here)),
        search: search,
      );

      final Future<void> first = controller.load();
      final Future<void> second = controller.load();

      // 两次 `load()` 都是 async：`currentPosition()` 是一个 await 点，
      // 所以此刻还不会走到 `nearbyStops`。让出一个微任务让两次请求都发出去。
      await Future<void>.delayed(Duration.zero);
      expect(search.pendingCount, 2);

      // 第二次（后发）先完成。
      search.completeLatest(<NearbyStop>[_stop('大十字', 90)]);
      await second;
      expect((controller.state as NearbyReady).groups.single.representative.stop.name, '大十字');

      // 第一次（先发）后完成：必须被丢弃，状态不变。
      search.completeEarliest(<NearbyStop>[_stop('喷水池', 180)]);
      await first;

      expect(controller.state, isA<NearbyReady>());
      expect((controller.state as NearbyReady).groups.single.representative.stop.name, '大十字');
    });
  });
  group('定位挂起', () {
    test('取坐标不返回时，超时后落到可展示的失败而不是一直转圈', () async {
      final _HangingLocation location = _HangingLocation();
      final NearbyController controller = NearbyController(
        location: location,
        search: _FakeSearch(result: const NearbyStopsSuccess(<NearbyStop>[])),
        // 注入一个短时限，不然这条用例要真等 12 秒。
        locationTimeout: const Duration(milliseconds: 20),
      );

      await controller.load().timeout(const Duration(seconds: 5));

      expect(location.calls, 1);
      final NearbyState state = controller.state;
      expect(state, isA<NearbyFailed>());
      expect((state as NearbyFailed).failure.code, ErrorCodes.locationTimeout.code);
    });
  });
}

/// 每个请求挂在一个 `Completer` 上，完成顺序由测试决定。
final class _DeferredSearch implements RouteSearchRepository {
  final List<Completer<NearbyStopsResult>> _pending = <Completer<NearbyStopsResult>>[];

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) {
    final Completer<NearbyStopsResult> completer = Completer<NearbyStopsResult>();
    _pending.add(completer);
    return completer.future;
  }

  /// 完成最早那次还没完成的请求。
  void completeEarliest(List<NearbyStop> stops) =>
      _pending.first.complete(NearbyStopsSuccess(stops));

  /// 完成最近那次请求。
  void completeLatest(List<NearbyStop> stops) => _pending.last.complete(NearbyStopsSuccess(stops));

  int get pendingCount => _pending.length;

  @override
  Future<LineSearchResult> searchLines({required String query}) async => throw UnimplementedError();

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) async =>
      throw UnimplementedError();

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) async =>
      throw UnimplementedError();
}
