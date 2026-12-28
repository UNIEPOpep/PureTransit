/// 站点详情页（§4.4）的 Widget 测试：迷你地图、多站台标题、选择对比。
///
/// 这页最容易「看起来对、其实在撒谎」的三处都在这测：
/// - 没有定位时不能写「距你 0 米」；
/// - 已在对比中的线路要计入 5 条上限，且本页不能重复勾；
/// - 一个终点站都查不到时标题不能编「往 方向」。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart' hide Size;
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/compare_route.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';
import 'package:puretransit/features/shared/route/terminus_index.dart';
import 'package:puretransit/features/shared/stop/stop_mini_map.dart';
import 'package:puretransit/features/stop_detail/stop_detail_controller.dart';
import 'package:puretransit/features/stop_detail/stop_detail_lines.dart';
import 'package:puretransit/features/stop_detail/stop_detail_page.dart';

import '../../support/app_lifecycle.dart';

final DateTime _at = DateTime.utc(2026, 12, 9, 8);

Stop _stop(String id, String name, {double lat = 26.6, double lon = 106.7}) =>
    Stop(id: id, name: name, position: GeoPoint(lat, lon));

/// 一条三站的方向：[起点, 本站(id 为 [stopId]), 终点]。本站站序恒为 1。
RouteDirection _line(
  String name, {
  required String stopId,
  String toward = '终点站',
  String stopName = '本站',
  double lat = 26.6,
  Direction direction = Direction.upper,
}) => RouteDirection(
  route: domain.Route(id: 'r-$name', name: '$name路', displayName: name),
  direction: direction,
  stops: <Stop>[
    _stop('s-起点-$name', '起点'),
    _stop(stopId, stopName, lat: lat),
    _stop('s-$toward-$name', toward),
  ],
);

ArrivalEstimate _estimate(int minutes) => ArrivalEstimate(
  p10: Duration(minutes: minutes - 1),
  p50: Duration(minutes: minutes),
  p90: Duration(minutes: minutes + 1),
  confidence: Confidence.medium,
  basis: EtaBasis.upstreamPoint,
  computedAt: _at,
  stopsAway: 2,
);

/// 假 ETA 仓储：所有方向都返回一条 5 分钟的预测（不碰网络）。
final class _FakeEta implements EtaRepository {
  Completer<StopEta?>? pending;
  final List<String> requested = [];

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    requested.add(directionKey.value);
    if (pending case final first?) return first.future;
    return StopEta(
      stationIndex: stationIndex,
      estimates: <ArrivalEstimate>[_estimate(5)],
      availability: EtaAvailability.available,
    );
  }
}

Widget _host(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

/// 卸载页面，让 [StopDetailController] 的轮询计时器随 State.dispose 取消，
/// 否则测试结束会报「A Timer is still pending」。
Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

void main() {
  testWidgets('后台超过一个站点周期不发请求，恢复时只查一轮', (WidgetTester tester) async {
    final eta = _FakeEta();
    final target = resolveStopDetailTarget(<RouteDirection>[
      _line('248', stopId: 's'),
    ], stopId: 's');
    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(eta),
          hasMapKeyOverride: false,
        ),
      ),
    );
    await tester.pump(Duration.zero);
    expect(eta.requested, hasLength(1));
    backgroundApp(tester);
    await tester.pump(const Duration(minutes: 1));
    final int pausedCount = eta.requested.length;
    resumeApp(tester);
    await tester.pump(Duration.zero);
    expect(pausedCount, 1);
    expect(eta.requested, hasLength(2));
    await _teardown(tester);
  });

  testWidgets('迷你地图按 160dp 渲染，且带天地图来源标注', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[_line('248', stopId: 's-本站')];
    final StopDetailTarget target = resolveStopDetailTarget(catalog, stopId: 's-本站');

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(StopMiniMap), findsOneWidget);
    expect(
      tester.getSize(find.byType(StopMiniMap)).height,
      greaterThanOrEqualTo(stopMiniMapHeight),
    );
    expect(find.byType(TiandituAttribution), findsOneWidget);

    await _teardown(tester);
  });

  testWidgets('没有定位时不写「距你」', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[_line('248', stopId: 's-本站')];
    final StopDetailTarget target = resolveStopDetailTarget(catalog, stopId: 's-本站');

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('距你'), findsNothing);
    expect(find.textContaining('条线路经停'), findsOneWidget);

    await _teardown(tester);
  });

  testWidgets('有定位时写「距你 N 米 · M 条线路经停」', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[_line('248', stopId: 's-本站')];
    final StopDetailTarget target = resolveStopDetailTarget(catalog, stopId: 's-本站');

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
          // 与站点相距约 111 米的纬度差。
          userPosition: const GeoPoint(26.601, 106.7),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('距你'), findsOneWidget);
    expect(find.textContaining('条线路经停'), findsOneWidget);

    await _teardown(tester);
  });

  testWidgets('同名多站台不分组：只画一遍标题，行按排序铺开', (WidgetTester tester) async {
    // 2026-12-14 用户第 1 条：「那么多『明珠大道·往X方向』是重复的」。
    // 首页「附近」带来的 `also` 往往是同一物理站的多条记录（站名相同、
    // id 不同）。按 id 分组会让 4 条线各起一个组、每组一个重复标题，
    // 并且把排序结果压回组顺序。
    final List<RouteDirection> catalog = <RouteDirection>[
      _line('248', stopId: 's-本站A', toward: '贵阳北站'),
      _line('27', stopId: 's-本站B', toward: '火车站'),
    ];
    final StopDetailTarget target = resolveStopDetailTarget(
      catalog,
      stopId: 's-本站A',
      alsoStopIds: <String>['s-本站B'],
    );
    expect(target.platforms, hasLength(2));
    expect(target.needsPlatformGrouping, isFalse);

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          termini: TerminusIndex(catalog),
          hasMapKeyOverride: true,
        ),
      ),
    );
    await tester.pump();

    // 一条分组标题都不该出现（AppBar 已经是站名）。
    expect(find.textContaining(' 方向'), findsNothing);

    await _teardown(tester);
  });

  testWidgets('同站台一条线路两个方向计为一条线路', (tester) async {
    final catalog = [
      _line('204', stopId: 'a'),
      _line('204', stopId: 'b', direction: Direction.down),
    ];
    final target = resolveStopDetailTarget(catalog, stopId: 'a', alsoStopIds: ['b']);
    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: false,
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('1 条线路经停'), findsOneWidget);
    expect(target.allLines, hasLength(2));
    await _teardown(tester);
  });

  testWidgets('同名三条记录来自两个站牌：同位置合看，切反向只显示另一个站牌', (WidgetTester tester) async {
    final catalog = <RouteDirection>[
      _line('204', stopId: 'a', toward: '油榨街口'),
      _line('210', stopId: 'b', toward: '青岩'),
      _line('204', stopId: 'c', lat: 26.601, direction: Direction.down, toward: '洛平公交枢纽'),
    ];
    final target = resolveStopDetailTarget(catalog, stopId: 'a', alsoStopIds: ['b', 'c']);
    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: false,
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('全站共 2 条线路'), findsOneWidget);
    expect(find.textContaining('2 条线路经停'), findsOneWidget);
    expect(find.text('往 油榨街口'), findsOneWidget);
    expect(find.text('往 洛平公交枢纽'), findsNothing);
    await tester.tap(find.text('反向站台'));
    await tester.pump();
    expect(find.textContaining('1 条线路经停'), findsOneWidget);
    expect(find.text('往 洛平公交枢纽'), findsOneWidget);
    expect(find.text('往 油榨街口'), findsNothing);
    expect(tester.widget<StopMiniMap>(find.byType(StopMiniMap)).focusedStopId, 'c');
    await _teardown(tester);
  });

  testWidgets('多站台按顺序轮换，只查当前站牌，前一站的迟到结果不串入', (WidgetTester tester) async {
    final catalog = <RouteDirection>[
      for (int i = 1; i <= 4; i++)
        _line('$i', stopId: 's$i', lat: 26.6 + i * 0.0002, toward: '终点$i'),
    ];
    final target = resolveStopDetailTarget(catalog, stopId: 's1', alsoStopIds: ['s2', 's3', 's4']);
    final first = Completer<StopEta?>();
    final repo = _FakeEta()..pending = first;
    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(repo),
          hasMapKeyOverride: false,
        ),
      ),
    );
    // start() 用 Timer(Duration.zero) 排首轮，显式推进测试时钟触发它。
    await tester.pump(Duration.zero);
    expect(repo.requested, ['1路/upper']);
    repo.pending = null;
    for (final i in [2, 3, 4, 1]) {
      await tester.tap(find.text('切换站台'));
      await tester.pump(Duration.zero);
      await tester.pump();
      if (i == 2) {
        first.complete(null);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(find.text('往 终点$i'), findsOneWidget);
      expect(repo.requested.last, '$i路/upper');
    }
    expect(repo.requested, hasLength(5));
    await _teardown(tester);
  });

  testWidgets('站名真的不同才分组，标题写成「站台 · 往 X 方向」', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[
      _line('248', stopId: 's-本站A', toward: '贵阳北站', stopName: '本站①'),
      _line('27', stopId: 's-本站B', toward: '火车站', stopName: '本站②'),
    ];
    final StopDetailTarget target = resolveStopDetailTarget(
      catalog,
      stopId: 's-本站A',
      alsoStopIds: <String>['s-本站B'],
    );
    expect(target.needsPlatformGrouping, isTrue);

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          termini: TerminusIndex(catalog),
          hasMapKeyOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('本站① · 往 贵阳北站 方向'), findsOneWidget);
    expect(find.text('本站② · 往 火车站 方向'), findsOneWidget);

    await _teardown(tester);
  });

  testWidgets('没有对比入口时不画「选择对比」', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[_line('248', stopId: 's-本站')];
    final StopDetailTarget target = resolveStopDetailTarget(catalog, stopId: 's-本站');

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('选择对比'), findsNothing);

    await _teardown(tester);
  });

  testWidgets('「选择对比」勾一条后浮出「在地图上对比（1）」并把方向交出去', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[_line('248', stopId: 's-本站')];
    final StopDetailTarget target = resolveStopDetailTarget(catalog, stopId: 's-本站');
    List<RouteDirection>? submitted;

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
          onCompareOnMap: (List<RouteDirection> picked) => submitted = picked,
        ),
      ),
    );
    await tester.pump();

    // 进入选择模式前没有复选框。
    expect(find.byType(BusCheckbox), findsNothing);
    await tester.tap(find.text('选择对比'));
    await tester.pump();

    expect(find.byType(BusCheckbox), findsOneWidget);
    // 还没勾，浮出条是 0。
    expect(find.text('在地图上对比（0）'), findsOneWidget);

    await tester.tap(find.byType(BusCheckbox));
    await tester.pump();
    expect(find.text('在地图上对比（1）'), findsOneWidget);

    await tester.tap(find.text('在地图上对比（1）'));
    await tester.pump();

    expect(submitted, isNotNull);
    expect(submitted!.length, 1);
    expect(submitted!.single.route.name, '248路');

    await _teardown(tester);
  });

  testWidgets('按原名保存且隐藏的方向仍在对比里，不能重复勾', (tester) async {
    final line = _line('248', stopId: 's-本站');
    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: resolveStopDetailTarget([line], stopId: 's-本站'),
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
          compareEntries: const [
            CompareRoute(routeId: '248路', direction: Direction.upper, slot: 0, visible: false),
          ],
          onCompareOnMap: (_) {},
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('选择对比'));
    await tester.pump();
    final box = tester.widget<BusCheckbox>(find.byType(BusCheckbox));
    expect(box.value, isTrue);
    expect(box.enabled, isFalse);
    expect(find.text('在地图上对比（1）'), findsOneWidget);
    await _teardown(tester);
  });

  testWidgets('已在对比中的线路也计入总数，且本页不能重复勾', (WidgetTester tester) async {
    final List<RouteDirection> catalog = <RouteDirection>[_line('248', stopId: 's-本站')];
    final StopDetailTarget target = resolveStopDetailTarget(catalog, stopId: 's-本站');

    await tester.pumpWidget(
      _host(
        StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_FakeEta()),
          hasMapKeyOverride: true,
          compareEntries: const <CompareRoute>[
            CompareRoute(routeId: 'r-248', direction: Direction.upper, slot: 0),
          ],
          onCompareOnMap: (List<RouteDirection> picked) {},
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('选择对比'));
    await tester.pump();

    // 已在对比中：复选框是勾上的，浮出条已经是 1。
    expect(find.text('在地图上对比（1）'), findsOneWidget);
    final BusCheckbox box = tester.widget<BusCheckbox>(find.byType(BusCheckbox));
    expect(box.value, isTrue);
    expect(box.enabled, isFalse);

    // 点它也不会变成两条。
    await tester.tap(find.byType(BusCheckbox));
    await tester.pump();
    expect(find.text('在地图上对比（1）'), findsOneWidget);

    await _teardown(tester);
  });
}
