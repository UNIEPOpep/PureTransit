/// 首页地图的深色瓦片回归。
///
/// ## 为什么需要这个文件
///
/// `docs/UI-DESIGN.md` §5.2 末段要求「深色主题下把天地图瓦片压暗」，§8 第 8 步
/// 要求「深色地图参数实测定型」。`BusMap` 为此准备好了 [MapTileFilter] 与
/// [mapTileFilterFor]，但 `MapPage` 当时直接用 `TiandituMap`、绕开了 `BusMap`，
/// 于是 `mapTileFilterFor` **一次都没被调用过**，深色下地图一直是刺眼的亮底。
///
/// 问题之所以没被测试挡住：全仓库没有任何一条断言在检查「深色时地图被滤镜包住」。
/// 这和 `map_page_layout_test.dart` 文件头记的那两代教训是同一类错误 ——
/// 组件内部都对，接线错了，而没有测试看接线。
///
/// 所以这里只测三件事：
/// 1. 深色主题下 `TiandituMap` 外面必须有 `ColorFiltered`，且矩阵就是
///    `MapTileFilter` 给的那一套（不是随手写个别的）；
/// 2. 浅色主题下不得有滤镜（`dim15` 在浅色下会把地图压灰，是错的）；
/// 3. 滤镜必须**包住整张地图**，不能只包底图而把标注留在外面。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
// 设计系统也导出 `enum Size`，会遮蔽 `dart:ui` / `flutter/material` 的 `Size`。
// 本文件需要后者来设测试窗口尺寸，所以显式藏掉前者。
import 'package:puretransit/design_system/design_system.dart' hide Size;
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';
import 'package:puretransit/features/search/search_controller.dart';
import 'package:puretransit/features/shared/map/layers/route_line_layer.dart';

/// 本文件不测搜索，四条命令全部返回未完成。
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
  Widget pageIn(Brightness brightness, {MapTileFilter? darkMapFilter}) {
    final RouteSearchController search = RouteSearchController(
      repository: _IdleRepository(),
      debounce: Duration.zero,
    );
    addTearDown(search.dispose);
    return MaterialApp(
      theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
      home: MapPage(
        search: search,
        // 没有 --dart-define 时 TiandituMap 渲染缺 key 提示而不是地图。
        hasMapKeyOverride: true,
        darkMapFilter: darkMapFilter,
      ),
    );
  }

  /// 取地图**内部**包瓦片的 `ColorFiltered`。
  ///
  /// 位置很关键：它在 `TiandituMap` 里面、只包两个 `TileLayer`；不在外面。
  /// 早先在外面的版本会把覆盖层一起压暗，所以断言里额外检查它不包
  /// `RouteLineLayer`（见第三个用例）。
  Finder filterInsideMap() =>
      find.descendant(of: find.byType(TiandituMap), matching: find.byType(ColorFiltered));

  ColorFilter? filterColor(WidgetTester tester) {
    final Finder filter = filterInsideMap();
    if (filter.evaluate().isEmpty) return null;
    return tester.widget<ColorFiltered>(filter.first).colorFilter;
  }

  testWidgets('深色主题下地图被压暗滤镜包住，用的就是 MapTileFilter 那一套', (WidgetTester tester) async {
    await tester.pumpWidget(pageIn(Brightness.dark));
    await tester.pump();

    final ColorFilter? filter = filterColor(tester);
    expect(filter, isNotNull, reason: '深色下地图没有任何滤镜，瓦片会一直是刺眼的亮底');
    expect(filter, MapTileFilter.nightBlend.colorFilter, reason: '深色下用的不是 MapTileFilter 定义的矩阵');
  });

  testWidgets('浅色主题下不得套滤镜（dim15 会把浅色地图压灰）', (WidgetTester tester) async {
    await tester.pumpWidget(pageIn(Brightness.light));
    await tester.pump();

    expect(filterColor(tester), isNull, reason: '浅色下不该有瓦片滤镜');
  });

  testWidgets('滤镜只包瓦片层，不包业务覆盖层（线路色板不能被压暗）', (WidgetTester tester) async {
    await tester.pumpWidget(pageIn(Brightness.dark));
    await tester.pump();

    final Finder map = find.byType(TiandituMap);
    final Finder filter = filterInsideMap();
    expect(filter, findsOneWidget);

    // 滤镜的矩形必须等于地图的矩形 —— 大于它说明连覆盖层也被套进去了。
    //
    // 不用 `Rect.contains`：它对右下边界是开区间，一个矩形**包含不了自己的
    // 角点**，相等时也会判 false（这一版测试就是这么误报的）。
    final Rect mapRect = tester.getRect(map);
    final Rect filterRect = tester.getRect(filter);
    expect(
      filterRect.expandToInclude(mapRect),
      filterRect,
      reason: '地图 $mapRect 没有被滤镜 $filterRect 完整包住',
    );

    // 关键的一条：覆盖层不在滤镜里面。线路颜色是线路身份（§5.2），
    // 被压暗就分不清 1 路和 2 路。
    expect(
      find.descendant(of: filter, matching: find.byType(RouteLineLayer)),
      findsNothing,
      reason: '线路图层被套进了瓦片滤镜，深色下线路色板会被冲淡',
    );
  });

  testWidgets('设置页选的深色地图方式会传给地图（D5）', (WidgetTester tester) async {
    await tester.pumpWidget(pageIn(Brightness.dark, darkMapFilter: MapTileFilter.dim15));
    await tester.pump();

    final ColorFilter? filter = filterColor(tester);
    expect(filter, isNotNull);
    expect(
      filter,
      MapTileFilter.dim15.colorFilter,
      reason: '深色下应套用户在设置页选的 dim15，而不是定型默认 nightBlend',
    );
    expect(filter, isNot(MapTileFilter.nightBlend.colorFilter));
  });
}
