/// 首页搜索入口：路由模式走胶囊，独立模式退回内联面板。
///
/// ## 为什么需要这个文件
///
/// 真机上 `/search` 与 `/settings` 走不到：`MapPage` 一直渲染内联搜索面板，
/// 而 `docs/UI-DESIGN.md` §4.1 要求首页是「48dp 悬浮搜索胶囊（内含设置入口）」，
/// 点它进 `/search`。搜索页本身有 32 项测试，路由表也有这一条 —— 但没有人
/// 从这里点过去，页面就等于不存在。
///
/// 两个模式并存是刻意的：内联面板由 7 项真机布局/滚动测试守着（那是
/// 2026-11-17 修过的 bug），所以它不退场，只是从「唯一入口」变成
/// 「没有路由时的退路」。这个文件钉的是：**给了回调就必须换成胶囊**。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart' as ui show Size;
import 'package:flutter_test/flutter_test.dart';
// `design_system` 也导出过一个名为 `Size` 的枚举（按钮尺寸档位），
// 不 hide 掉的话本文件里的几何 `Size(360, 640)` 会被解析成那个枚举。
import 'package:puretransit/design_system/design_system.dart' hide Size;
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/home/home_search_capsule.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/search/search_controller.dart';
import 'package:puretransit/features/search/search_view.dart';

class _IdleRepository implements RouteSearchRepository {
  @override
  Future<LineSearchResult> searchLines({required String query}) =>
      Completer<LineSearchResult>().future;

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) =>
      Completer<RouteStationsResult>().future;

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) =>
      Completer<LineSearchResult>().future;

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) =>
      Completer<NearbyStopsResult>().future;
}

void main() {
  Widget host({
    VoidCallback? onOpenSearch,
    VoidCallback? onOpenSettings,
    RouteSearchController? search,
  }) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: MapPage(
        hasMapKeyOverride: true,
        search: search,
        onOpenSearch: onOpenSearch,
        onOpenSettings: onOpenSettings,
      ),
    );
  }

  testWidgets('给了 onOpenSearch 就渲染胶囊，不再渲染内联搜索面板', (WidgetTester tester) async {
    final RouteSearchController search = RouteSearchController(
      repository: _IdleRepository(),
      debounce: Duration.zero,
    );
    addTearDown(search.dispose);

    await tester.pumpWidget(host(onOpenSearch: () {}, search: search));
    await tester.pump();

    expect(find.byType(HomeSearchCapsule), findsOneWidget);
    expect(find.byType(SearchView), findsNothing, reason: '首页同时出现胶囊和内联面板 = 两个搜索入口，用户不知道该点哪个');
  });

  testWidgets('点胶囊进搜索，点齿轮进设置', (WidgetTester tester) async {
    int searches = 0;
    int settings = 0;
    await tester.pumpWidget(
      host(onOpenSearch: () => searches += 1, onOpenSettings: () => settings += 1),
    );
    await tester.pump();

    await tester.tap(find.text(HomeSearchCapsule.defaultHint));
    await tester.pump();
    expect(searches, 1, reason: '点胶囊没进搜索页');

    await tester.tap(find.byTooltip('设置'));
    await tester.pump();
    expect(settings, 1, reason: '点齿轮没进设置页');
  });

  testWidgets('没给 onOpenSearch 时退回内联搜索面板（独立模式仍可用）', (WidgetTester tester) async {
    final RouteSearchController search = RouteSearchController(
      repository: _IdleRepository(),
      debounce: Duration.zero,
    );
    addTearDown(search.dispose);

    await tester.pumpWidget(host(search: search));
    await tester.pump();

    expect(find.byType(SearchView), findsOneWidget);
    expect(find.byType(HomeSearchCapsule), findsNothing);
  });

  testWidgets('胶囊和已选线路条不重叠、不溢出（360dp 窄屏）', (WidgetTester tester) async {
    tester.view.physicalSize = const ui.Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(onOpenSearch: () {}, onOpenSettings: () {}));
    await tester.pump();

    final Rect capsule = tester.getRect(find.byType(HomeSearchCapsule));
    final Rect strip = tester.getRect(find.textContaining('点这里选择线路'));

    expect(capsule.overlaps(strip), isFalse, reason: '胶囊压住了已选线路条');
    expect(capsule.right <= 360 + 0.01, isTrue, reason: '胶囊右边界出界');
    expect(tester.takeException(), isNull, reason: '不应出现 RenderFlex overflowed');
  });
}
