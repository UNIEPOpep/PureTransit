// 真正的生产装配 + 假时钟、假传输：检查优先级有没有从页面一直传到同一个桶。
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/composition/favorites_composition.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/net/rate_limiter.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/data/local/app_database.dart' show AppDatabase;
import 'package:puretransit/data/mygolbs/client.dart';
import 'package:puretransit/data/mygolbs/form_poster.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/nearby_eta_targets.dart';
import 'package:puretransit/features/route_detail/route_detail_controller.dart';
import 'package:puretransit/features/shared/nearby/nearby_eta_controller.dart';

final class _Poster implements FormPoster {
  final lines = <String?>[];

  @override
  Future<FormResponse> postForm({required String url, required Map<String, String> fields}) async {
    lines.add(fields['LINENAME']);
    return const FormResponse(
      statusCode: 200,
      body: '{"status":1,"routeOnStationRTimeInfoList":[],"data":[]}',
    );
  }
}

void main() {
  test('附近预取让位于收藏和候车站；同一方向站序共享排队、提级而不重复消耗令牌', () async {
    final clock = FakeClock();
    final waits = <Duration>[];
    final limiter = RateLimiter(
      clock: clock,
      burstCapacity: 1,
      delay: (wait) async {
        waits.add(wait);
        clock.advance(wait);
      },
    );
    final poster = _Poster();
    final client = MygolbsClient(poster: poster, rateLimiter: limiter, clock: clock);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final deps = await composeFavorites(database: db, client: client);
    addTearDown(deps.controller.dispose);
    final nearby = NearbyEtaController(getEtaForStops: deps.getEtaForStops);
    addTearDown(nearby.dispose);
    NearbyEtaTarget target(String line) => NearbyEtaTarget(
      directionKey: RouteDirectionKey(routeName: line, direction: Direction.upper),
      direction: Direction.upper,
      stationIndex: 0,
      stopId: line,
      stopName: line,
    );
    await limiter.acquire();
    final loading = nearby.load([target('预取'), target('同站')]);
    final favorite = deps.getEtaForStops(
      directionKey: target('收藏').directionKey,
      stationIndexes: [0],
    );
    final boarding = deps.getEtaForStops(
      directionKey: target('同站').directionKey,
      stationIndexes: [0],
      foreground: true,
    );
    await loading;
    expect((await boarding).estimates.keys, [0]);
    expect((await favorite).estimates.keys, [0]);
    expect(nearby.states.values.whereType<NearbyEtaKnown>(), hasLength(2));
    expect(poster.lines, ['同站', '收藏', '预取']);
    expect(waits, List.filled(3, const Duration(seconds: 1)));
    await deps.getEtaForStops(directionKey: target('同站').directionKey, stationIndexes: [0]);
    expect(poster.lines, hasLength(4));
  });

  test('离开附近只撤走无人再等的请求，不影响同站收藏', () async {
    final clock = FakeClock();
    final gate = Completer<void>();
    final limiter = RateLimiter(
      clock: clock,
      burstCapacity: 1,
      delay: (wait) async {
        await gate.future;
        clock.advance(wait);
      },
    );
    final poster = _Poster();
    final client = MygolbsClient(poster: poster, rateLimiter: limiter, clock: clock);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final deps = await composeFavorites(database: db, client: client);
    addTearDown(deps.controller.dispose);
    final nearby = NearbyEtaController(getEtaForStops: deps.getEtaForStops);
    const key = RouteDirectionKey(routeName: '同站', direction: Direction.upper);
    await limiter.acquire();
    final loading = nearby.load([
      for (final index in [0, 1])
        NearbyEtaTarget(
          directionKey: key,
          direction: key.direction,
          stationIndex: index,
          stopId: 's$index',
          stopName: '站$index',
        ),
    ]);
    final favorite = deps.getEtaForStops(directionKey: key, stationIndexes: [0]);
    nearby.dispose();
    gate.complete();
    await loading;
    expect((await favorite).estimates.keys, [0]);
    expect(poster.lines, ['同站']);
  });

  test('候车站和主动补站表先于后台 ETA，三次请求仍逐秒消耗同一个桶', () async {
    final clock = FakeClock();
    final waits = <Duration>[];
    final limiter = RateLimiter(
      clock: clock,
      burstCapacity: 1,
      delay: (wait) async {
        waits.add(wait);
        clock.advance(wait);
      },
    );
    final poster = _Poster();
    final client = MygolbsClient(poster: poster, rateLimiter: limiter, clock: clock);
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final deps = await composeFavorites(database: database, client: client);
    addTearDown(deps.controller.dispose);
    final controller = RouteDetailController(
      direction: RouteDirection(
        route: const Route(id: 'r', name: '主线', displayName: '主线'),
        direction: Direction.upper,
        stops: const [Stop(id: 's', name: '本站', sequence: 1, position: GeoPoint(26.6, 106.7))],
      ),
      getEtaForStops: deps.getEtaForStops,
      initialStationIndex: 0,
      clock: clock,
      fetchVehicles: () async => const RealtimeUnavailable(),
    );
    addTearDown(controller.dispose);
    await limiter.acquire();
    final background = deps.getEtaForStops(
      directionKey: const RouteDirectionKey(routeName: '辅助线', direction: Direction.upper),
      stationIndexes: [0],
    );
    final foreground = controller.refreshNow();
    final stations = client.fetchRouteStations(lineName: '补站表', direction: '1');
    await foreground;
    await stations;
    await background;
    expect(poster.lines, ['主线', '补站表', '辅助线']);
    expect(waits, List.filled(3, const Duration(seconds: 1)));
  });
}
