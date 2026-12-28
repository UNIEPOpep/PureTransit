/// 对比地图页（用户 2026-12-15 第 3 条「我要求的地图对比呢？？？」）。
///
/// 这个页面存在的唯一理由：勾选对比之后，用户要能在**一张地图上同时看到
/// 几条线的走向与共站**，而不是回首页看一张列表。
///
/// 因此这里只钉四件用户能看见的事，钉像素没有意义：
/// 1. 没勾线时是空态（说清楚怎么进来），不是一张空白地图；
/// 2. 多条线渲染时，底部线路条每条线一个可点项（含方向）；
/// 3. 显隐切换真的会把线从「可见集合」里拿掉，但**至少留一条**
///    ——全关掉只剩一张底图，用户会以为页面坏了；
/// 4. **每条可见线路都有自己的车辆轮询**（2026-12-19 改，用户原话「给我把
///    所有对比路线的车辆都显示」），隐藏一条线就停掉它那一路，其余不动。
/// 5. 底部线路条默认收成一行，点开是竖向卡片 —— 横向药丸条会占掉整条底边。
///
/// 地图瓦片一律 `hasMapKeyOverride: true`：测试进程没有 `--dart-define`，
/// 不覆盖的话渲染的是「缺 key 提示」，量不到真实布局。
///
/// 站表一律留空是**有意的**：默认 800×600 画布上，站点列一铺满就会把底部
/// 线路条挤出屏幕，`find.text` 仍能找到、但 `tap` 会直接报「找不到可点的
/// 位置」。线路条要测的是它自己，与站有多少站无关。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/compare_route.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/repositories/compare_repository.dart';
import 'package:puretransit/features/compare/compare_controller.dart';
import 'package:puretransit/features/shared/map/layers/vehicle_layer.dart' show VehicleLayer;
import 'package:puretransit/features/shared/map/layers/route_line_layer.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
// 提防歧义：`package:flutter/material.dart` 也导出 `Route`（导航用）。
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/compare/compare_map_page.dart';
import 'package:puretransit/features/shared/map/layers/map_overlay_layers.dart';
import 'package:puretransit/features/shared/map/layers/shared_stop_layer.dart';
import 'package:puretransit/features/shared/map/layers/stop_dot_layer.dart';

final class _Store implements CompareRepository {
  bool failWrite = false;
  List<CompareRoute> rows = const [
    CompareRoute(routeId: 'id-202', direction: Direction.upper, slot: 0),
    CompareRoute(routeId: '204路', direction: Direction.upper, slot: 1),
  ];

  @override
  Future<List<CompareRoute>> listAll() async => rows;
  @override
  Future<void> replaceAll(List<CompareRoute> routes) async {
    if (failWrite) throw Failure.of(ErrorCodes.dbQueryFailed);
    rows = routes;
  }

  @override
  Future<void> upsert(CompareRoute route) => throw UnimplementedError();
  @override
  Future<void> remove(RouteDirectionKey key) => throw UnimplementedError();
  @override
  Future<void> clear() => throw UnimplementedError();
}

RouteDirection _line(String name, Direction dir) {
  return RouteDirection(
    route: domain.Route(id: name, name: name, displayName: name.replaceAll('路', '')),
    direction: dir,
    stops: const <Stop>[],
  );
}

List<RouteDirection> _pair() => <RouteDirection>[
  _line('202路', Direction.upper),
  _line('204路', Direction.upper),
];

List<RouteDirection> _triple() => <RouteDirection>[..._pair(), _line('210路', Direction.upper)];

/// 展开底部线路条。收起态只有一行摘要，行级断言要先点开。
Future<void> _expandStrip(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
  // 不能用 pumpAndSettle：有车辆轮询时 Ticker 永不停，settle 会一路超时。
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _pump(WidgetTester tester, List<RouteDirection> routes) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: CompareMapPage(
        routes: routes,
        hasMapKeyOverride: true,
        // 折线与车辆都不给：本文件不测网络，页面必须能在两者都缺时画出来。
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('对比地图页', () {
    for (final failWrite in [false, true]) {
      testWidgets(failWrite ? '删除失败恢复卡片和车辆，不提示成功' : '按 ID 移除，卡片、折线和车辆同步', (tester) async {
        final store = _Store()..failWrite = failWrite;
        final compare = CompareController(repository: store);
        addTearDown(compare.dispose);
        await compare.load();
        final messages = <String>[];
        final catalog = [
          RouteDirection(
            route: const domain.Route(id: 'id-202', name: '202路', displayName: '202'),
            direction: Direction.upper,
            stops: const <Stop>[],
          ),
          _line('204路', Direction.upper),
        ];
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: LiveCompareMap(
              controller: compare,
              catalog: catalog,
              hasMapKeyOverride: true,
              vehicleFetcherFor: (_) =>
                  () async => RealtimeSuccess(<Vehicle>[]),
              showToast: messages.add,
              onEmpty: () => fail('还有 204 路，不应退出'),
            ),
          ),
        );
        await tester.pump();
        await _expandStrip(tester);
        expect(find.byType(VehicleLayer), findsNWidgets(2));
        await tester.tap(find.bySemanticsLabel('从对比里移除 202路'));
        await tester.pump();
        await tester.pump();
        expect(find.text('202路'), failWrite ? findsOneWidget : findsNothing);
        expect(find.text('204路'), findsOneWidget);
        expect(store.rows.length, failWrite ? 2 : 1);
        expect(
          tester.widget<RouteLineLayer>(find.byType(RouteLineLayer)).routes.length,
          store.rows.length,
        );
        expect(find.byType(VehicleLayer), findsNWidgets(store.rows.length));
        expect(messages.single, failWrite ? contains('失败') : contains('已移除'));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('对比地图不再叠站点、共站脉冲和脱离道路的方向箭头', (WidgetTester tester) async {
      await _pump(tester, _pair());
      expect(find.byType(DirectionArrowLayer), findsNothing);
      expect(find.byType(SharedStopLayer), findsNothing);
      expect(find.byType(StopDotLayer), findsNothing);
    });

    testWidgets('没有对比线路时是空态，并说清怎么把线路加进来', (WidgetTester tester) async {
      await _pump(tester, const <RouteDirection>[]);

      expect(find.text('还没有对比线路'), findsOneWidget);
      expect(find.textContaining('加入对比'), findsOneWidget);
      // 空表时不画线路条。
      expect(find.textContaining('对比 '), findsNothing);
    });

    testWidgets('多条线时底部线路条每条线一项，带方向后缀', (WidgetTester tester) async {
      await _pump(tester, _pair());
      await _expandStrip(tester);

      // 同一条线的上下行是两条独立对比项，线路条必须写出方向，否则两个
      // 「248路」长得一模一样（用户 2026-12-13 第 4 条同一道理）。
      // 站表为空 ⇒ 终点未知，方向写「方向未知」而不是编一个站名（R2）。
      expect(find.text('202路'), findsOneWidget);
      expect(find.text('204路'), findsOneWidget);
      expect(find.text('方向未知'), findsNWidgets(2));
    });

    testWidgets('收起态只有一行摘要，不出线路名', (WidgetTester tester) async {
      await _pump(tester, _pair());

      // 收起态：一行「对比 2 条」+ 色点 + 展开。线路名留在展开卡片里。
      expect(find.text('对比 2 条'), findsOneWidget);
      expect(find.text('202路'), findsNothing);
    });

    testWidgets('点展开是竖向卡片，再点收起回一行', (WidgetTester tester) async {
      await _pump(tester, _pair());
      await _expandStrip(tester);
      expect(find.text('202路'), findsOneWidget);
      expect(find.text('204路'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('收起对比线路'));
      await tester.pump();
      expect(find.text('202路'), findsNothing);
      expect(find.text('对比 2 条'), findsOneWidget);
    });

    testWidgets('每条可见线路各有一个车辆轮询器，隐藏一条只停那一条', (WidgetTester tester) async {
      final List<String> fetched = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CompareMapPage(
            routes: _triple(),
            hasMapKeyOverride: true,
            // 每条线一个 fetcher：把线路名记下来，证明三路都真的被问过，
            // 而不是只问了第一条（用户 2026-12-18「给我把所有对比路线的
            // 车辆都显示」）。
            vehicleFetcherFor: (RouteDirection direction) => () async {
              fetched.add(direction.route.name);
              return RealtimeSuccess(<Vehicle>[]);
            },
          ),
        ),
      );
      await tester.pump();

      expect(fetched.toSet(), <String>{'202路', '204路', '210路'});

      // 隐藏 204 之后不再问它，另两条照旧。
      await _expandStrip(tester);
      fetched.clear();
      await tester.tap(find.bySemanticsLabel('204路 方向未知，显示中，点按隐藏'));
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      expect(fetched.contains('204路'), isFalse);
    });

    testWidgets('点线路行把线路隐藏，再点回来；至少留一条可见', (WidgetTester tester) async {
      await _pump(tester, _triple());
      await _expandStrip(tester);

      await tester.tap(find.bySemanticsLabel('202路 方向未知，显示中，点按隐藏'));
      await tester.pump();
      expect(find.bySemanticsLabel('202路 方向未知，已隐藏，点按显示'), findsOneWidget);

      // 只剩一条可见时，再点它不生效：全隐藏只剩底图，那是坏页面。
      await tester.tap(find.bySemanticsLabel('204路 方向未知，显示中，点按隐藏'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('210路 方向未知，显示中，点按隐藏'));
      await tester.pump();
      expect(find.bySemanticsLabel('210路 方向未知，显示中，点按隐藏'), findsOneWidget, reason: '最后一条不许隐藏');

      // 点回 202：它重新可见。
      await tester.tap(find.bySemanticsLabel('202路 方向未知，已隐藏，点按显示'));
      await tester.pump();
      expect(find.bySemanticsLabel('202路 方向未知，显示中，点按隐藏'), findsOneWidget);
    });

    testWidgets('点 ✕ 移除这条线时把方向回报给调用方', (WidgetTester tester) async {
      final List<RouteDirection> removed = <RouteDirection>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CompareMapPage(routes: _pair(), hasMapKeyOverride: true, onRemove: removed.add),
        ),
      );
      await tester.pump();
      await _expandStrip(tester);

      await tester.tap(find.bySemanticsLabel('从对比里移除 202路'));
      await tester.pump();

      expect(removed.map((RouteDirection d) => d.route.name), <String>['202路']);
    });
  });
}
