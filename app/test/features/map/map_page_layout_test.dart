/// 首页布局回归测试：地图优先、浮层互不重叠。
///
/// ## 为什么需要这个文件（两代同一个教训）
///
/// 第一代：三个各自 `Positioned` 的面板，选择器 `left: 8, top: 8` +
/// 搜索 `right: 8, top: 8`，前两个都 `maxWidth: 300`，在 360dp 宽的真机上
/// `8+300+300+8 = 616 > 360`，后画的搜索面板整个盖住选择器。当时 566 个
/// 测试全绿，因为**没有任何一条断言在检查两个面板的位置关系**。
///
/// 第二代（2026-11-17 用户反馈「各个窗口互相覆盖毫无重点、毫无美感，地图
/// 跟他妈打酱油的一样」）：改成三个 `Positioned` 之后上组**漏了 `bottom`**，
/// `LayoutBuilder` 拿到的 `maxHeight` 是 `Infinity`，于是
/// `maxHeight: constraints.maxHeight * 0.42` 也是 `Infinity` —— 42% 的上限
/// 从来没生效。现网 383 条线路的 `Wrap` 把上组撑满整屏，压住地图与收藏面板。
///
/// 所以这个文件测两件事，都跟「某个控件内部对不对」无关：
/// 1. **几何**：任意两组成员不重叠，且地图始终留有可见高度；
/// 2. **规模**：线路再多，首页也只显示已选的（≤5 条），不是全部平铺。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
// 提防歧义：`package:flutter/material.dart` 也导出 `Route`（导航用）。
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/map/route_selector.dart';
import 'package:puretransit/features/map/selected_route_strip.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';
import 'package:puretransit/features/search/search_controller.dart';
import 'package:puretransit/features/search/search_view.dart';

/// 只为把控制器构造出来；本文件不测搜索，故四条命令全部返回未完成。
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

/// 立刻返回一批结果，用于把搜索面板撑到最大高度。
class _PopulatedRepository implements RouteSearchRepository {
  @override
  Future<LineSearchResult> searchLines({required String query}) async =>
      LineSearchSuccess(query: query, rawCount: 20, entries: _manyEntries());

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

List<LineEntry> _manyEntries() => List<LineEntry>.generate(
  20,
  (int i) => LineEntry(
    route: domain.Route(id: 'r$i', name: '${i + 1}路', displayName: '${i + 1}', idIsFallback: true),
    directions: Direction.values,
  ),
);

/// 造 [count] 条线路方向，用来模拟真机上「现网 383 条」的规模。
List<RouteDirection> _manyDirections({int count = 8}) => List<RouteDirection>.generate(
  count,
  (int i) => RouteDirection(
    route: domain.Route(id: 'd$i', name: '${i + 2}路', displayName: '${i + 2}', idIsFallback: true),
    direction: Direction.upper,
    stops: i == 0 ? _threeStops() : const <Stop>[],
  ),
);

List<Stop> _threeStops() => const <Stop>[
  Stop(id: 's1', name: '甲', position: GeoPoint(26.60, 106.70), sequence: 1),
  Stop(id: 's2', name: '乙', position: GeoPoint(26.62, 106.72), sequence: 2),
  Stop(id: 's3', name: '丙', position: GeoPoint(26.64, 106.74), sequence: 3),
];

void main() {
  /// 把测试窗口设成真机那台 VM 的尺寸（720x1280 @320dpi = 360x640 dp）。
  ///
  /// 用默认的 800x600 dp 测不出第一代那个 bug：800 宽装得下两个 300dp 面板，
  /// 修复前的代码在 800 宽下也是「不重叠」的。
  void usePhoneSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Widget pageWithSearch({
    List<RouteDirection> routes = const <RouteDirection>[],
    String? activePackVersion,
    RouteSearchRepository? repository,
  }) {
    final RouteSearchController search = RouteSearchController(
      repository: repository ?? _IdleRepository(),
      // 关掉防抖，测试里不必真的等 300ms。
      debounce: Duration.zero,
    );
    addTearDown(search.dispose);
    return MaterialApp(
      home: MapPage(
        search: search,
        routes: routes,
        activePackVersion: activePackVersion,
        // 没有 --dart-define 时 TiandituMap 会渲染缺 key 提示而不是地图，
        // 那样就没有「地图可见高度」可量。
        hasMapKeyOverride: true,
      ),
    );
  }

  group('360dp 窄屏：浮层互不重叠、地图留出可见区', () {
    testWidgets('上组（搜索）与下组（收藏）不重叠，且地图留出至少 14% 高度', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(pageWithSearch());
      await tester.pump();

      final Rect search = tester.getRect(find.byType(SearchView));

      // 上组的真实底边：搜索框 + 8 + 线路条（无选择时是那条提示）。
      final Rect strip = tester.getRect(find.textContaining('点这里选择线路'));
      final Rect favoritesPanel = tester.getRect(find.text('收藏'));

      // 搜索框必须在收藏面板上方。
      expect(
        search.bottom,
        lessThanOrEqualTo(favoritesPanel.top),
        reason: '搜索框底边 ${search.bottom} 压到了收藏标题 ${favoritesPanel.top}',
      );
      expect(
        strip.bottom,
        lessThanOrEqualTo(favoritesPanel.top),
        reason: '线路条底边 ${strip.bottom} 压到了收藏标题 ${favoritesPanel.top}',
      );

      // 地图可见区：上组底边到下组顶边之间的高度。
      final double visible = favoritesPanel.top - strip.bottom;
      expect(
        visible,
        greaterThanOrEqualTo(640 * 0.14),
        reason: '地图只剩 $visible dp 可见高度（应 ≥ 89.6dp）—— 这就是「地图打酱油」',
      );

      // 上组内部两块也必须互不重叠：搜索框在上、线路条在下。
      expect(search.overlaps(strip), isFalse, reason: '搜索面板 $search 与线路条 $strip 重叠了');
      expect(strip.top, greaterThanOrEqualTo(search.bottom), reason: '线路条应排在搜索面板下方');
    });

    testWidgets('所有浮层都在屏幕内，没有横向溢出', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(pageWithSearch());
      await tester.pump();

      const Rect screen = Rect.fromLTWH(0, 0, 360, 640);
      for (final Finder panel in <Finder>[
        find.byType(SearchView),
        find.byType(FloatingActionButton),
        find.byType(TiandituAttribution),
        find.text('收藏'),
      ]) {
        final Rect rect = tester.getRect(panel);
        expect(screen.contains(rect.topLeft), isTrue, reason: '$panel 左上角出界');
        expect(
          rect.right <= screen.right + 0.01,
          isTrue,
          reason: '$panel 右边界 ${rect.right} 超出屏幕 ${screen.right}',
        );
        expect(rect.bottom <= screen.bottom + 0.01, isTrue, reason: '$panel 底边出界');
      }
    });

    testWidgets('天地图来源标注不被收藏面板遮住', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(pageWithSearch());
      await tester.pump();

      final Rect mark = tester.getRect(find.byType(TiandituAttribution));
      final Rect favorites = tester.getRect(find.text('收藏'));

      expect(
        mark.overlaps(favorites),
        isFalse,
        reason: '来源标注被收藏面板压住 —— 遮挡天地图标注违反使用条款（docs/MAP.md §1）',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('没有搜索控制器时只剩线路条与收藏，仍不溢出', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(const MaterialApp(home: MapPage(hasMapKeyOverride: true)));
      await tester.pump();

      expect(tester.takeException(), isNull, reason: '不应出现 RenderFlex overflowed');
      expect(find.byType(SearchView), findsNothing);
      // 一条线都没选时给出可点的提示，而不是空白地图。
      expect(find.textContaining('点这里选择线路'), findsOneWidget);
    });

    testWidgets('搜索出满屏结果 + 已选 5 条线路时不溢出', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        pageWithSearch(
          routes: _manyDirections(),
          activePackVersion: '2026.11.17',
          repository: _PopulatedRepository(),
        ),
      );
      await tester.pump();
      // 选满 5 条，让线路条达到最大宽度。
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      for (int i = 0; i < 5; i++) {
        await tester.tap(find.byType(FilterChip).at(i));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('收起'));
      await tester.pumpAndSettle();

      final RouteSearchController controller = tester
          .widget<SearchView>(find.byType(SearchView))
          .controller;
      controller.updateQuery('1');
      // `RouteSearchController` 即使 `debounce: Duration.zero` 也走
      // `Timer(Duration.zero)`，所以必须先让定时器真的到期，再让 future 落地。
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();

      expect(tester.takeException(), isNull, reason: '不应出现 RenderFlex overflowed');

      final Rect searchBox = tester.getRect(find.byType(SearchView));
      final Rect strip = tester.getRect(find.byType(SelectedRouteStrip));
      expect(searchBox.overlaps(strip), isFalse, reason: '搜索框盖住了已选线路条');
      expect(strip.bottom <= 640 + 0.01, isTrue, reason: '线路条被挤出屏幕');
    });
  });

  group('规模：首页只显示已选线路', () {
    testWidgets('383 条可选线路时首页一个 chip 都不出现', (tester) async {
      usePhoneSurface(tester);
      // 现网实测 383 条（2026-11-17），这里用 383 模拟同一规模。
      await tester.pumpWidget(
        pageWithSearch(routes: _manyDirections(count: 383), activePackVersion: '2026.11.17'),
      );
      await tester.pump();

      // 首页不该把全部线路摊开 —— 那正是用户截图里「满屏 chip」的成因。
      expect(find.byType(FilterChip), findsNothing, reason: '可选线路必须待在底部弹层里，不能平铺在首页');
      expect(find.textContaining('点这里选择线路'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('点提示条打开弹层，能筛选出目标线路并选中', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        pageWithSearch(routes: _manyDirections(count: 383), activePackVersion: '2026.11.17'),
      );
      await tester.pump();

      await tester.tap(find.textContaining('点这里选择线路'));
      await tester.pumpAndSettle();

      expect(find.byType(RouteSelector), findsOneWidget);
      // 383 条全部在弹层里（`FilterChip` 只在弹层内出现）。
      expect(find.byType(FilterChip), findsWidgets);

      // 弹层打开时页面里有两个 `TextField`：地图上那个搜索框仍然在树上，
      // 弹层里这个才是筛选框。`find.byType(TextField)` 命中两个会让
      // `enterText` 抛 `Bad state: Too many elements`（不是布局问题）。
      final Finder sheetFilter = find.descendant(
        of: find.byType(RouteSelector),
        matching: find.byType(TextField),
      );
      expect(sheetFilter, findsOneWidget);

      // 筛选「100」应把 383 条缩到 1 条（只有「100路」命中）。
      await tester.enterText(sheetFilter, '100');
      await tester.pumpAndSettle();
      expect(find.byType(FilterChip), findsOneWidget);

      await tester.tap(find.byType(FilterChip));
      await tester.pumpAndSettle();
      // 选中后 chip 仍是选中态（弹层不自动关，用户可以继续加）。
      expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);

      await tester.tap(find.byTooltip('收起'));
      await tester.pumpAndSettle();

      // 关掉弹层后，首页出现已选线路条（只有这一条）。
      expect(find.byType(SelectedRouteStrip), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('筛选无匹配时说明原因，而不是空白', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(pageWithSearch(routes: _manyDirections(), activePackVersion: 'p'));
      await tester.pump();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: find.byType(RouteSelector), matching: find.byType(TextField)),
        '不存在的线',
      );
      await tester.pumpAndSettle();

      expect(find.byType(FilterChip), findsNothing);
      expect(find.textContaining('没有匹配'), findsOneWidget);
    });

    testWidgets('没有数据包时弹层说明「导入后才有线路」', (tester) async {
      usePhoneSurface(tester);
      // `routes` 为空 + 没有 version → 必须说「还没有数据包」，
      // 而不是「城市里没有公交」（AGENTS.md R2）。
      await tester.pumpWidget(pageWithSearch());
      await tester.pump();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.textContaining('还没有数据包'), findsOneWidget);
    });
  });
}
