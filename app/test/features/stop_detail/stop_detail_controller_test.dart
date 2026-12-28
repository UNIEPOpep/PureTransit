/// `StopDetailController` 的行为测试：同时提交、逐行状态、排序、失败不伪装。
///
/// 这一页最容易错的两件事都在这测：把「某条线路失败」写成「暂无预测」，
/// 以及让一条线路的失败拖垮其他行。两者都会让用户对「这站到底有没有车」
/// 得到错误结论。
library;

import 'dart:async';

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/features/stop_detail/stop_detail_controller.dart';
import 'package:test/test.dart';

final DateTime _at = DateTime.utc(2026, 12, 3, 8);

Stop _stop(String name) => Stop(id: 's-$name', name: name, position: const GeoPoint(26.6, 106.7));

/// 一条两站的线路方向：`[起点, 本站]`，本站站序恒为 1。
RouteDirection _line(String name, {String toward = '终点站'}) => RouteDirection(
  route: Route(id: 'r-$name', name: '$name路', displayName: name),
  direction: Direction.upper,
  stops: <Stop>[_stop('起点'), _stop('本站'), _stop(toward)],
);

ArrivalEstimate _estimate({required int minutes, int stopsAway = 3}) => ArrivalEstimate(
  p10: Duration(minutes: minutes - 1),
  p50: Duration(minutes: minutes),
  p90: Duration(minutes: minutes + 1),
  confidence: Confidence.medium,
  basis: EtaBasis.upstreamPoint,
  computedAt: _at,
  stopsAway: stopsAway,
);

StopEta _eta({required int minutes, EtaAvailability availability = EtaAvailability.available}) =>
    StopEta(
      stationIndex: 1,
      estimates: availability == EtaAvailability.available
          ? <ArrivalEstimate>[_estimate(minutes: minutes)]
          : const <ArrivalEstimate>[],
      availability: availability,
    );

/// 假仓储：按线路名给结果，并记录调用顺序。
///
/// `GetEtaForStops` 是 `final class`（只做串行编排，没有可替换的行为），
/// 所以替身只能放在它下面的仓储这一层。
final class _FakeEta implements EtaRepository {
  _FakeEta({
    this.byRoute = const <String, StopEta>{},
    this.failures = const <String, Failure>{},
    this.mutable,
  });

  final Map<String, StopEta> byRoute;
  final Map<String, Failure> failures;

  /// 「先成功后失败」用例用：一旦非 null 就覆盖 [byRoute] 的结果。
  final _MutableEta? mutable;

  final List<String> calls = <String>[];

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    calls.add(directionKey.routeName);
    final String name = directionKey.routeName.replaceAll('路', '');
    final Failure? failure = failures[name] ?? mutable?.failure;
    if (failure != null) throw failure;
    return byRoute[name] ?? mutable?.eta;
  }
}

List<StopDetailLine> _lines(List<String> names) => <StopDetailLine>[
  for (final String name in names) StopDetailLine(direction: _line(name), stationIndex: 1),
];

/// 卡住不返回的假仓储：用来证明「请求是一起发出的」。
///
/// 每个 `estimatesFor` 把完成器存进 [completers] 后挂起，测试断言完
/// 「都发出去了」再统一 [releaseAll]。
final class _GatedEta implements EtaRepository {
  final List<String> calls = <String>[];
  final List<Completer<StopEta?>> completers = <Completer<StopEta?>>[];

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) {
    calls.add(directionKey.routeName);
    final Completer<StopEta?> completer = Completer<StopEta?>();
    completers.add(completer);
    return completer.future;
  }

  void releaseAll() {
    for (final Completer<StopEta?> completer in completers) {
      if (!completer.isCompleted) completer.complete(_eta(minutes: 5));
    }
  }
}

void main() {
  test('每条经停线路都发一次请求，按传入顺序提交', () async {
    final _FakeEta eta = _FakeEta(
      byRoute: <String, StopEta>{'1': _eta(minutes: 6), '2': _eta(minutes: 3)},
    );
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['1', '2']),
      getEtaForStops: GetEtaForStops(eta),
    );

    await controller.refreshNow();

    expect(eta.calls, <String>['1路', '2路'], reason: '按传入顺序提交');
    expect(controller.rows.every((StopDetailRow row) => row.eta != null), isTrue);
    expect(controller.hasLoadedOnce, isTrue);
  });

  test('一起提交：上一行还没回来时下一行已经发出（不再逐条等）', () async {
    // 用户 2026-12-16 投诉「加载非常久」。根因是逐条 `await`：总耗时
    // = N ×（令牌等待 + 往返）。改成一起提交后，第二行的请求在第一行
    // 完成之前就发出去了。放行速率仍由 `RateLimiter` 保证。
    final _GatedEta eta = _GatedEta();
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['1', '2', '3']),
      getEtaForStops: GetEtaForStops(eta),
    );

    final Future<void> refreshing = controller.refreshNow();
    // 让三个请求都走到「已发出、尚未完成」那一步。
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(eta.calls, <String>['1路', '2路', '3路'], reason: '三个请求都已发出，而不是等第一个回来才发第二个');
    expect(controller.isRefreshing, isTrue, reason: '都还没回来，仍在刷新中');

    eta.releaseAll();
    await refreshing;
    expect(controller.rows.every((StopDetailRow row) => row.eta != null), isTrue);
  });

  test('一条线路失败不影响其他行，并保留失败原因', () async {
    final _FakeEta eta = _FakeEta(
      byRoute: <String, StopEta>{'1': _eta(minutes: 6)},
      failures: <String, Failure>{'2': Failure.of(ErrorCodes.netTimeout)},
    );
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['1', '2']),
      getEtaForStops: GetEtaForStops(eta),
    );

    await controller.refreshNow();

    final StopDetailRow ok = controller.rows.firstWhere(
      (StopDetailRow row) => row.line.routeName == '1路',
    );
    final StopDetailRow bad = controller.rows.firstWhere(
      (StopDetailRow row) => row.line.routeName == '2路',
    );
    expect(ok.eta, isNotNull);
    expect(ok.failure, isNull);
    expect(bad.eta, isNull);
    expect(bad.failure, isNotNull);
    expect(bad.isUnavailable, isTrue);
  });

  test('刷新失败时保留旧值而不是清空', () async {
    // 第一轮成功，第二轮失败。ETA 是「会过期的观测」，失败时清空会让用户
    // 以为刚才真的有车。
    final _MutableEta mutable = _MutableEta(_eta(minutes: 6));
    final _FakeEta repo = _FakeEta(byRoute: <String, StopEta>{'1': mutable.eta}, mutable: mutable);
    // 手动刷新有 3s 去重窗口（`RefreshPolicy.manualDedupWindow`）：不推时钟，
    // 第二次 `refreshNow()` 会被静默合并，测到的其实只有一轮。
    final FakeClock clock = FakeClock(DateTime.utc(2026, 12, 3, 8));
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['1']),
      getEtaForStops: GetEtaForStops(repo),
      clock: clock,
    );

    await controller.refreshNow();
    mutable.failure = Failure.of(ErrorCodes.netTimeout);
    clock.advance(const Duration(seconds: 5));
    await controller.refreshNow();

    final StopDetailRow row = controller.rows.single;
    expect(row.eta, isNotNull);
    expect(row.failure, isNotNull);
  });

  test('默认按到站排序：available 按 p50 在 notDeparted 与 noPrediction 之前', () async {
    final _FakeEta eta = _FakeEta(
      byRoute: <String, StopEta>{
        '1': _eta(minutes: 9),
        '2': _eta(minutes: 0, availability: EtaAvailability.notDeparted),
        '3': _eta(minutes: 0, availability: EtaAvailability.noPrediction),
        '4': _eta(minutes: 4),
      },
    );
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['1', '2', '3', '4']),
      getEtaForStops: GetEtaForStops(eta),
    );

    await controller.refreshNow();

    expect(controller.rows.map((StopDetailRow row) => row.line.routeName).toList(), <String>[
      '4路',
      '1路',
      '2路',
      '3路',
    ]);
  });

  test('失败行排在「暂无预测」之后，不被伪装成 noPrediction', () async {
    final _FakeEta eta = _FakeEta(
      byRoute: <String, StopEta>{'3': _eta(minutes: 0, availability: EtaAvailability.noPrediction)},
      failures: <String, Failure>{'9': Failure.of(ErrorCodes.netTimeout)},
    );
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['9', '3']),
      getEtaForStops: GetEtaForStops(eta),
    );

    await controller.refreshNow();

    expect(controller.rows.map((StopDetailRow row) => row.line.routeName).toList(), <String>[
      '3路',
      '9路',
    ]);
    expect(controller.rows.last.failure, isNotNull);
  });

  test('按线路号排序时与到站状态无关', () async {
    final _FakeEta eta = _FakeEta(
      byRoute: <String, StopEta>{'1': _eta(minutes: 9), '2': _eta(minutes: 4)},
    );
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['2', '1']),
      getEtaForStops: GetEtaForStops(eta),
    );

    await controller.refreshNow();
    controller.setSort(StopDetailSort.routeNumber);

    expect(controller.rows.map((StopDetailRow row) => row.line.routeName).toList(), <String>[
      '1路',
      '2路',
    ]);
  });

  test('行内「往 X」用本方向终点站，不猜方向', () {
    final StopDetailLine line = StopDetailLine(
      direction: _line('1', toward: '贵阳北站'),
      stationIndex: 1,
    );

    expect(line.towardName, '贵阳北站');
  });

  test('一行从没刷过时排在最后，不会假装有数据', () async {
    final StopDetailController controller = StopDetailController(
      lines: _lines(<String>['1']),
      getEtaForStops: GetEtaForStops(_FakeEta()),
    );

    expect(controller.hasLoadedOnce, isFalse);
    expect(controller.rows.single.hasLoaded, isFalse);
    expect(controller.rows.single.eta, isNull);
  });
}

/// 可以在两轮之间切换结果的持有者，用于「先成功后失败」。
final class _MutableEta {
  _MutableEta(this.eta);

  final StopEta eta;
  Failure? failure;
}
