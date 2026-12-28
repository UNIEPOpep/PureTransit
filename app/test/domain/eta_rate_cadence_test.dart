/// `GetEtaForStops` × `RateLimiter` 的刷新节奏（`docs/UI-DESIGN.md` §8.5）。
///
/// 真机抓包做不了时，这里把静态能证的那一半钉死：多个站点的 ETA 一起
/// 提交（`Future.wait`），但真正决定上游压力的是全局 `RateLimiter` 的令牌桶
/// （默认 1 请求/秒、突发 3）。假仓储在入口先 `acquire()`，与
/// `app/lib/data/mygolbs/client.dart` 的「先限流、再请求」顺序一致；
/// 测试里没有任何网络请求，时钟与等待都是假的（R4、`docs/ai/CONVENTIONS.md` §6.3）。
library;

import 'dart:async';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/net/rate_limiter.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:test/test.dart';

const RouteDirectionKey _key = RouteDirectionKey(routeName: '248路', direction: Direction.upper);

/// 把令牌消耗放在仓储入口的假实现：对应生产代码里 `MygolbsClient` 的
/// 「先 `acquire()`、后 `postForm`」。`failStations` 里的站在拿到令牌后
/// 抛 `Failure`，用来验证单站失败不拖垮其余站。
final class _LimiterBackedEta implements EtaRepository {
  _LimiterBackedEta(this._limiter, {this.failStations = const <int>{}});

  final RateLimiter _limiter;
  final Set<int> failStations;

  /// 拿到令牌并「发出请求」的站序，按实际放行顺序记录。
  final List<int> dispatched = <int>[];

  /// 每个已放行请求的「回包闸门」：由测试手动 `complete()`，模拟网络往返
  /// 还没回来。没有它的话，一个立即返回的假仓储会让「逐条 `await`」与
  /// 「`Future.wait`」看起来一样，测不出并发提交。
  final List<Completer<void>> responses = <Completer<void>>[];

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    await _limiter.acquire();
    dispatched.add(stationIndex);
    final Completer<void> response = Completer<void>();
    responses.add(response);
    await response.future;
    if (failStations.contains(stationIndex)) {
      throw Failure.of(ErrorCodes.netTimeout);
    }
    return StopEta(
      stationIndex: stationIndex,
      estimates: const <ArrivalEstimate>[],
      availability: EtaAvailability.noPrediction,
    );
  }
}

void main() {
  late FakeClock clock;
  late List<Completer<void>> waits;

  RateLimiter newLimiter() => RateLimiter(
    clock: clock,
    delay: (Duration _) {
      final Completer<void> wait = Completer<void>();
      waits.add(wait);
      return wait.future;
    },
  );

  Future<void> releaseAll(List<Completer<void>> gates) async {
    for (final Completer<void> gate in gates) {
      gate.complete();
    }
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() {
    clock = FakeClock();
    waits = <Completer<void>>[];
  });

  test('一次刷新 4 个站：3 个请求同时在途，第 4 个等令牌，走完只等一次', () async {
    final RateLimiter limiter = newLimiter();
    final _LimiterBackedEta repository = _LimiterBackedEta(limiter);
    final GetEtaForStops useCase = GetEtaForStops(repository);

    final Future<GetEtaForStopsResult> pending = useCase(
      directionKey: _key,
      stationIndexes: const <int>[0, 1, 2, 3],
    );
    await Future<void>.delayed(Duration.zero);

    // 时钟没动、3 个回包都还没回来：已放行的 3 个请求必须同时在途
    //（逐条 `await` 的旧写法在这里只会发出 1 个）。第 4 个挂在限流器等令牌。
    expect(repository.dispatched, <int>[0, 1, 2]);
    expect(repository.responses.length, 3);
    expect(waits.length, 1);
    expect(limiter.availableTokens, 0.0);

    clock.advance(const Duration(seconds: 1));
    waits.removeAt(0).complete();
    await Future<void>.delayed(Duration.zero);

    // 令牌补上后第 4 个才放行；4 个请求合计只等过 1 次（突发 3 + 1 秒补 1）。
    expect(repository.dispatched, <int>[0, 1, 2, 3]);
    expect(repository.responses.length, 4);
    expect(waits.length, 0);

    await releaseAll(repository.responses);
    final GetEtaForStopsResult result = await pending;

    expect(result.estimates.keys.toList(), <int>[0, 1, 2, 3]);
    expect(result.failures, isEmpty);
    expect(limiter.availableTokens, 0.0);
  });

  test('一条线路失败不影响其余站：4 个站都放行过，失败只记在 failures', () async {
    final RateLimiter limiter = newLimiter();
    final _LimiterBackedEta repository = _LimiterBackedEta(limiter, failStations: <int>{1});
    final GetEtaForStops useCase = GetEtaForStops(repository);

    final Future<GetEtaForStopsResult> pending = useCase(
      directionKey: _key,
      stationIndexes: const <int>[0, 1, 2, 3],
    );
    await Future<void>.delayed(Duration.zero);
    expect(repository.dispatched, <int>[0, 1, 2]);
    expect(waits.length, 1);

    clock.advance(const Duration(seconds: 1));
    waits.removeAt(0).complete();
    await Future<void>.delayed(Duration.zero);
    expect(repository.dispatched, <int>[0, 1, 2, 3]);

    await releaseAll(repository.responses);
    final GetEtaForStopsResult result = await pending;

    expect(result.estimates.keys.toList(), <int>[0, 2, 3]);
    expect(result.failures.keys.toList(), <int>[1]);
  });

  test('重复站序先去重再提交：6 个参数只消耗 4 个令牌', () async {
    final RateLimiter limiter = newLimiter();
    final _LimiterBackedEta repository = _LimiterBackedEta(limiter);
    final GetEtaForStops useCase = GetEtaForStops(repository);

    final Future<GetEtaForStopsResult> pending = useCase(
      directionKey: _key,
      stationIndexes: const <int>[0, 0, 1, 1, 2, 3],
    );
    await Future<void>.delayed(Duration.zero);
    expect(repository.dispatched, <int>[0, 1, 2]);
    expect(waits.length, 1);

    clock.advance(const Duration(seconds: 1));
    waits.removeAt(0).complete();
    await Future<void>.delayed(Duration.zero);
    expect(repository.dispatched, <int>[0, 1, 2, 3]);
    expect(waits.length, 0);

    await releaseAll(repository.responses);
    final GetEtaForStopsResult result = await pending;

    expect(result.estimates.keys.toList(), <int>[0, 1, 2, 3]);
  });
}
