// 两个**真实可达**的地图页上的「底图切换 + 实时路况开关」。
//
// 背景（2026-12-19）：这套开关 2026-12-11 就写了，但装在 `MapPage` 上，而
// `MapPage` 在 App 里**没有任何路由能进去**（`app/lib/router/app_router.dart`
// 只有 `/`、`/search`、`/settings`、`/stats`、`/route/:id`、`/route/:id/insights`、
// `/route/:id/map`、`/stop/:id`、`/compare/map`、`/startup-failure`）。
// 用户说的「地图页」是 `/route/:id/map`（`RouteMapPage`）与 `/compare/map`
// （`CompareMapPage`），这两页原来一个开关都没有。
//
// 所以本文件只测这两页 —— 测 `MapPage` 上的开关等于测一个用户看不见的东西
// （`test/features/map/map_page_traffic_toggle_test.dart` 保留它自己的断言，
// 但那些断言不能证明功能对用户可用）。
//
// 钉住三件事：
// 1. 开关真的出现在这两页上；
// 2. 关掉路况后**整层不挂**，不是留个空图层；
// 3. 两页的全图路况不借用线路色带；未接入图源时不显示开启态。

library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show MapController;
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/time/clock.dart';

// design_system 自己有一个 `enum Size`（码表），会遮住 `dart:ui` 的 `Size`。
// 这里要的是画布尺寸，把它 hide 掉。
import 'package:puretransit/design_system/design_system.dart' hide Size;
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/road_traffic.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
// `package:flutter/material.dart` 也导出 `Route`（导航用），这里要的是领域实体。
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/compare/compare_map_page.dart';
import 'package:puretransit/features/route_detail/route_map_page.dart';
import 'package:puretransit/features/shared/map/layers/route_traffic_layer.dart';
import 'package:puretransit/features/shared/map/map_view_toggles.dart';
import 'package:puretransit/features/shared/map/network_traffic.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_grid.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';

import '../../support/app_lifecycle.dart';

RouteDirection _line(String name, Direction dir) {
  return RouteDirection(
    route: domain.Route(id: name, name: name, displayName: name.replaceAll('路', '')),
    direction: dir,
    stops: const <Stop>[],
  );
}

Future<void> _pumpRouteMap(WidgetTester tester, {TrafficTileSource? source}) async {
  tester.view.physicalSize = const Size(1133, 2453);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: RouteMapPage(
        direction: _line('248路', Direction.upper),
        trafficSource: source,
        hasMapKeyOverride: true,
        // 不给 vehicleFetcher：本文件不碰网络，只测开关与图层挂载。
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpCompareMap(WidgetTester tester, {TrafficTileSource? source}) async {
  tester.view.physicalSize = const Size(1133, 2453);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: CompareMapPage(
        routes: <RouteDirection>[_line('202路', Direction.upper), _line('204路', Direction.upper)],
        trafficSource: source,
        hasMapKeyOverride: true,
      ),
    ),
  );
  await tester.pump();
}

void main() {
  // 测试绑定拦下所有图片加载；保留域只用来识别独立图层，不访问真实服务。
  final origin = Uri.https('fixture.invalid', '').origin;
  final template = '$origin/{z}/{x}/{y}?v={minute}';
  final source = TrafficTileSource.parse(template, '测试路网');

  testWidgets('线路地图只显示一次原名，空站表保留说明而不拼接起终点', (tester) async {
    await _pumpRouteMap(tester);
    expect(find.widgetWithText(AppBar, '248路'), findsOneWidget);
    expect(find.widgetWithText(AppBar, '248'), findsNothing);
    expect(find.widgetWithText(AppBar, '这个方向的站表为空'), findsOneWidget);
  });

  testWidgets('大字号时线路标题两行都在工具栏内，不被上下边缘裁掉', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpRouteMap(tester);
    final bar = tester.getRect(find.byType(AppBar));
    final name = tester.getRect(find.text('248路'));
    final endpoints = tester.getRect(find.text('这个方向的站表为空'));
    expect(name.top, greaterThanOrEqualTo(bar.top));
    expect(endpoints.top, greaterThanOrEqualTo(name.bottom));
    expect(endpoints.bottom, lessThanOrEqualTo(bar.bottom));
  });

  test('全图源必须为独立 HTTPS 瓦片、署名齐全且能按分钟更新', () {
    expect(source, isNotNull);
    expect(TrafficTileSource.parse(template, '  '), isNull);
    for (final invalid in [
      '',
      template.replaceFirst('https:', 'http:'),
      template.replaceFirst('https:', 'HTTPS:'),
      template.replaceFirst('{x}', '0'),
      template.replaceFirst('{minute}', '0'),
      template.replaceFirst('fixture', '{s}'),
      template.replaceFirst('fixture', 'user@fixture'),
      '$template#test',
    ]) {
      expect(TrafficTileSource.parse(invalid, '测试路网'), isNull);
    }
  });

  testWidgets('路网瓦片按分钟换代，退后台停刷，恢复后不重放旧分钟', (tester) async {
    final clock = FakeClock();
    final tiles = source;
    if (tiles == null) fail('合法的离线测试模板被拒绝');
    final controller = MapController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: TiandituMap(
            mapController: controller,
            hasKeyOverride: true,
            overlays: [NetworkTrafficLayer(source: tiles, clock: clock)],
          ),
        ),
      ),
    );
    await tester.pump(Duration.zero);
    String version() =>
        tester.widgetList<TiandituTileGrid>(find.byType(TiandituTileGrid)).last.urlTemplate;
    final first = version();
    final report = tester
        .widgetList<TiandituTileGrid>(find.byType(TiandituTileGrid))
        .last
        .onTileSettled;
    report?.call(true);
    await tester.pump();
    expect(find.text('部分或全部路况未加载'), findsOneWidget);
    clock.advance(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    final second = version();
    expect(second, isNot(first));
    report?.call(true);
    await tester.pump();
    expect(find.text('部分或全部路况未加载'), findsNothing, reason: '上一批的失败不能覆盖新一批');
    backgroundApp(tester);
    clock.advance(const Duration(minutes: 4));
    await tester.pump(const Duration(minutes: 4));
    expect(version(), second);
    resumeApp(tester);
    await tester.pump(Duration.zero);
    expect(version(), endsWith('v=${clock.now().millisecondsSinceEpoch ~/ 60000}'));
    await tester.pumpWidget(const SizedBox());
  });

  for (final bool compare in <bool>[false, true]) {
    testWidgets('${compare ? '对比' : '线路'}地图重复点已选底图不重建地图，换档仍生效', (tester) async {
      await (compare ? _pumpCompareMap(tester) : _pumpRouteMap(tester));
      TiandituMap map() => tester.widget<TiandituMap>(find.byType(TiandituMap));
      final before = map();
      await tester.tap(find.text('标准'));
      await tester.pump();
      expect(map(), same(before));
      await tester.tap(find.text('卫星'));
      await tester.pump();
      expect(map().baseLayer, isNot(before.baseLayer));
    });

    testWidgets('${compare ? '对比' : '线路'}地图：全图层随视口铺瓦片，开关不改动线路或底图', (tester) async {
      await (compare
          ? _pumpCompareMap(tester, source: source)
          : _pumpRouteMap(tester, source: source));
      expect(find.byType(NetworkTrafficLayer), findsNothing);
      await tester.tap(find.text('全图路况'));
      await tester.pump();
      await tester.pump(Duration.zero);
      expect(tester.getSemantics(find.bySemanticsLabel('全图路况')).value, '已开启');
      expect(find.textContaining('测试路网'), findsOneWidget);
      final map = tester.widget<TiandituMap>(find.byType(TiandituMap));
      expect(map.overlays.first, isA<NetworkTrafficLayer>());
      final grids = tester.widgetList<TiandituTileGrid>(find.byType(TiandituTileGrid));
      expect(grids, hasLength(3));
      expect(grids.last.urlTemplate, startsWith(origin));
      expect(grids.last.headers, isEmpty);
      final tiles = find.descendant(
        of: find.byType(NetworkTrafficLayer),
        matching: find.byType(Image),
      );
      Set<String> urls() =>
          tester.widgetList<Image>(tiles).map((w) => (w.image as NetworkImage).url).toSet();
      final before = urls();
      expect(before.length, greaterThan(1));
      expect(before.every((url) => url.startsWith(origin) && !url.contains('{')), isTrue);
      await tester.drag(find.byType(TiandituMap), const Offset(-320, 0));
      await tester.pump();
      expect(urls(), isNot(before));
      await tester.tap(find.text('卫星'));
      await tester.pump();
      expect(find.byType(NetworkTrafficLayer), findsOneWidget);
      if (!compare) {
        await tester.tap(find.text('线路路况'));
        await tester.pump();
        expect(find.byType(RouteTrafficLayer), findsNothing);
        expect(find.byType(NetworkTrafficLayer), findsOneWidget);
      }
      await tester.tap(find.text('全图路况'));
      await tester.pump();
      expect(find.byType(NetworkTrafficLayer), findsNothing);
      expect(find.textContaining('测试路网'), findsNothing);
      expect(
        tester.widget<TiandituMap>(find.byType(TiandituMap)).baseLayer,
        MapBaseLayer.satellite,
      );
      expect(find.byType(RouteTrafficLayer), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('${compare ? '对比' : '线路'}地图未配置全图路况：明示原因，不冒充开关', (tester) async {
      await (compare ? _pumpCompareMap(tester) : _pumpRouteMap(tester));
      expect(find.text('全图路况'), findsOneWidget);
      expect(find.text('未接入'), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('全图路况')).value, '未接入');
      expect(
        tester.getSemantics(find.bySemanticsLabel('卫星 底图')),
        matchesSemantics(
          label: '卫星 底图',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('全图路况'));
      await tester.pump();
      expect(find.text('暂未接入全路网实时路况'), findsOneWidget);
      expect(find.byType(TiandituTileGrid), findsNWidgets(2));
      expect(find.byType(RouteTrafficLayer), compare ? findsNothing : findsOneWidget);
    });

    testWidgets('${compare ? '对比' : '线路'}地图只在前台刷新可见线路', (WidgetTester tester) async {
      int calls = 0;
      Future<RealtimeResult> fetch() async {
        calls += 1;
        return RealtimeSuccess(<Vehicle>[]);
      }

      final first = _line('248路', Direction.upper);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: compare
              ? CompareMapPage(
                  routes: <RouteDirection>[first, _line('204路', Direction.upper)],
                  vehicleFetcherFor: (_) => fetch,
                  hasMapKeyOverride: false,
                )
              : RouteMapPage(direction: first, vehicleFetcher: fetch, hasMapKeyOverride: false),
        ),
      );
      await tester.pump();
      final int perRound = compare ? 2 : 1;
      expect(calls, perRound);
      backgroundApp(tester);
      await tester.pump(const Duration(seconds: 45));
      final int pausedCount = calls;
      resumeApp(tester);
      await tester.pump(Duration.zero);
      expect(pausedCount, perRound);
      expect(calls, perRound * 2);
      await tester.pumpWidget(const SizedBox());
    });
  }

  group('线路地图页（/route/:id/map）', () {
    testWidgets('首轮与下一轮车辆回包直接更新线路色带，不靠缩放或手动重开', (tester) async {
      final route = _line('248路', Direction.upper);
      final traffic = RoadTrafficSegments.fromRaw([
        {'co': 'green'},
      ]);
      int calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RouteMapPage(
            direction: route,
            hasMapKeyOverride: true,
            vehicleFetcher: () async =>
                RealtimeSuccess(<Vehicle>[], traffic: ++calls == 1 ? traffic : null),
          ),
        ),
      );
      await tester.pump(Duration.zero);
      await tester.pump();
      RouteTrafficLayer layer() => tester.widget<RouteTrafficLayer>(find.byType(RouteTrafficLayer));
      expect(traffic, isNotNull);
      expect(layer().traffic[route.key], same(traffic));
      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(layer().traffic, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('两套开关都在：路况 + 标准/卫星底图', (WidgetTester tester) async {
      await _pumpRouteMap(tester);

      expect(find.byType(MapViewToggles), findsOneWidget);
      expect(find.text('线路路况'), findsOneWidget);
      expect(find.text('标准'), findsOneWidget);
      expect(find.text('卫星'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('默认开着路况：整层挂着', (WidgetTester tester) async {
      await _pumpRouteMap(tester);

      expect(find.byType(RouteTrafficLayer), findsOneWidget);
    });

    testWidgets('点一下关掉：整层不画，按钮还在；再点回来', (WidgetTester tester) async {
      await _pumpRouteMap(tester);

      await tester.tap(find.text('线路路况'));
      await tester.pump();
      expect(find.byType(RouteTrafficLayer), findsNothing, reason: '关掉后不应留空图层');
      // 按钮本身必须还在：藏起来会让人找不到重新打开的入口。
      expect(find.text('线路路况'), findsOneWidget);

      await tester.tap(find.text('线路路况'));
      await tester.pump();
      expect(find.byType(RouteTrafficLayer), findsOneWidget);
    });

    testWidgets('点「卫星」切到卫星底图，再点「标准」切回来', (WidgetTester tester) async {
      await _pumpRouteMap(tester);

      await tester.tap(find.text('卫星'));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('标准'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('路况开关带开关语义，读屏能说出当前状态', (WidgetTester tester) async {
      await _pumpRouteMap(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel('线路路况')),
        matchesSemantics(
          label: '线路路况',
          value: '已开启',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(find.text('线路路况'));
      await tester.pump();
      expect(tester.getSemantics(find.bySemanticsLabel('线路路况')).value, '已关闭');
    });
  });

  group('对比地图页（/compare/map）', () {
    testWidgets('给底图切换，但不画单线色带', (WidgetTester tester) async {
      await _pumpCompareMap(tester);

      expect(find.byType(MapViewToggles), findsOneWidget);
      expect(find.text('标准'), findsOneWidget);
      expect(find.text('卫星'), findsOneWidget);
      expect(find.text('线路路况'), findsNothing);
      expect(find.byType(RouteTrafficLayer), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('切到卫星底图不炸', (WidgetTester tester) async {
      await _pumpCompareMap(tester);

      await tester.tap(find.text('卫星'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
