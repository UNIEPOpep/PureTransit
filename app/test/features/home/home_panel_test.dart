// 首页面板三标签的行为（`docs/UI-DESIGN.md` §4.1）。
//
// 这里只钉「面板说了什么、点下去做什么」。排序规则在 `favorite_order_test.dart`、
// 拖动的物理细节在 `BusReorderableList` 自己的测试里；分区重复测会让
// 改一处要改三个文件。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/repositories/location_source.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/compare_repository.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/repositories/favorite_repository.dart';
import 'package:puretransit/domain/entities/compare_route.dart';
// 带前缀：Flutter 的 `navigator.dart` 也有一个 `Route`（路由页），
// 无前缀会与线路实体撞名。
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/usecases/toggle_favorite.dart';
import 'package:puretransit/features/compare/compare_controller.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:puretransit/features/home/home_feed.dart';
import 'package:puretransit/features/home/favorite_feed_tile.dart';
import 'package:puretransit/features/stop_detail/stop_detail_lines.dart';
import 'package:puretransit/router/router.dart' show TransitRouter, StopDetailArgs;
import 'package:puretransit/features/home/home_panel.dart';
import 'package:puretransit/features/shared/nearby/nearby_controller.dart';
import 'package:puretransit/features/shared/nearby/nearby_stop_card.dart';

void main() {
  late _FakeFavorites repository;
  late FavoritesController favorites;

  setUp(() {
    repository = _FakeFavorites();
    favorites = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_NoEta()),
    );
  });

  tearDown(() => favorites.dispose());

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: SizedBox(height: 420, width: 360, child: child)),
    );
  }

  Favorite favorite(String id, {int order = 0, FavoriteKind kind = FavoriteKind.direction}) {
    return Favorite(
      id: order + 1,
      key: FavoriteKey(
        kind: kind,
        targetId: id,
        direction: kind == FavoriteKind.stop ? null : Direction.upper,
      ),
      displayName: id,
      createdAt: DateTime.utc(2026, 12, 3),
      sortOrder: order,
    );
  }

  testWidgets('首页的关于与设置并列，点击互不串联', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      wrap(
        HomeFeed(
          favorites: favorites,
          onOpenSettings: () => opened.add('设置'),
          onOpenAbout: () => opened.add('关于'),
        ),
      ),
    );
    expect(find.text('关于'), findsNothing, reason: '标题栏只展示图标，名称留给长按和读屏');
    final about = find.byTooltip('关于');
    final settings = find.byTooltip('设置');
    expect(find.descendant(of: about, matching: find.byType(Icon)), findsOneWidget);
    expect(tester.getSize(about), tester.getSize(settings));
    expect(tester.getSize(about).shortestSide, greaterThanOrEqualTo(48));
    expect(tester.getCenter(about).dx, lessThan(tester.getCenter(settings).dx));
    expect(tester.getCenter(about).dy, closeTo(tester.getCenter(settings).dy, 4));
    await tester.tap(about);
    expect(opened, ['关于']);
    await tester.tap(settings);
    expect(opened, ['关于', '设置']);
  });

  testWidgets('首页复用启动时已有的附近列表，挂载不再定位', (tester) async {
    final source = _NearbySource();
    final nearby = NearbyController(location: source, search: source);
    await nearby.load();
    await tester.pumpWidget(wrap(HomeFeed(favorites: favorites, nearby: nearby)));
    await tester.pumpAndSettle();
    expect(find.text('喷水池'), findsOneWidget);
    expect(source.calls, 1);
  });

  testWidgets('首页收藏长按松手不跳转，可置顶并保留短按入口', (tester) async {
    repository.stored = [favorite('248'), favorite('202', order: 1), favorite('204', order: 2)];
    await favorites.load();
    final opened = <Favorite>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeFeed(favorites: favorites, onOpenFavorite: opened.add),
      ),
    );
    await tester.pumpAndSettle();
    final tiles = find.byType(FavoriteFeedTile);
    await tester.longPress(tiles.at(1));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    for (final action in ['置顶', '上移', '下移', '取消收藏']) {
      expect(find.text(action), findsOneWidget);
    }
    await tester.tap(find.text('置顶'));
    await tester.pumpAndSettle();
    await favorites.load();
    await tester.pumpAndSettle();
    await tester.tap(tiles.first);
    expect(opened.single.key.targetId, '202');
  });

  testWidgets('附近长列表按视口构建，滚到末尾不重新定位', (tester) async {
    final source = _NearbySource()..gate = Completer<NearbyStopsResult>();
    source.gate?.complete(
      NearbyStopsSuccess([
        for (var i = 0; i < 80; i++) NearbyStop(stop: _stop('测试站$i'), distanceMeters: 80 + i),
      ]),
    );
    final nearby = NearbyController(location: source, search: source);
    await nearby.load();
    await tester.pumpWidget(wrap(HomeFeed(favorites: favorites, nearby: nearby)));
    await tester.pumpAndSettle();
    expect(find.byType(NearbyStopCard, skipOffstage: false).evaluate().length, lessThan(20));
    expect(find.text('测试站0'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('测试站79'), 350, maxScrolls: 50);
    await tester.pumpAndSettle();
    expect(find.text('测试站79'), findsOneWidget);
    expect(source.calls, 1);
  });

  testWidgets('首页短列表下拉刷新收藏和附近，定位中不收起、失败保留旧站，连续下拉去重', (tester) async {
    final source = _NearbySource();
    final nearby = NearbyController(location: source, search: source);
    final eta = _TwoBuses();
    repository.stored = [favorite('248')];
    final saved = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(eta),
      resolveEtaTarget: (_) async => const EtaTarget(
        directionKey: RouteDirectionKey(routeName: '248路', direction: Direction.upper),
        stationIndex: 0,
      ),
    );
    addTearDown(saved.dispose);
    await saved.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeFeed(
          favorites: saved,
          nearby: nearby,
          catalog: [
            _direction('1路', [_stop('喷水池'), _stop('终点', 100)]),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = tester.widget<NearbyStopCard>(find.byType(NearbyStopCard));
    await tester.tap(find.text('展开'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NearbyStopCard>(find.byType(NearbyStopCard)).servings,
      same(before.servings),
    );
    expect(find.text('往 终点'), findsOneWidget);
    final gate = Completer<NearbyStopsResult>();
    source.gate = gate;
    await tester.drag(find.text('收藏'), const Offset(0, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, 2);
    expect(eta.calls, 2);
    expect(find.text('往 终点'), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    gate.complete(NearbyStopsError(Failure.of(ErrorCodes.netTimeout)));
    await tester.pumpAndSettle();
    expect(find.textContaining('刷新失败'), findsOneWidget);
    expect(find.text('往 终点'), findsOneWidget);
    await tester.drag(find.text('收藏'), const Offset(0, 420));
    await tester.pumpAndSettle();
    expect(source.calls, 2);
    expect(eta.calls, 2);
  });

  testWidgets('三个标签都在，默认停在收藏', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(HomePanel(favorites: favorites, initialTab: HomeTab.favorites)));
    await tester.pumpAndSettle();

    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('附近'), findsOneWidget);
    expect(find.text('对比'), findsOneWidget);
    expect(find.text('还没有收藏'), findsOneWidget);
  });

  testWidgets('附近标签如实说没有定位，不给假距离', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(HomePanel(favorites: favorites, initialTab: HomeTab.nearby)));
    await tester.pumpAndSettle();

    expect(find.text('附近站点暂不可用'), findsOneWidget);
    expect(find.textContaining('米'), findsNothing);
  });

  testWidgets('附近标签的「搜索站点」只在给了回调时可点', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        HomePanel(
          favorites: favorites,
          initialTab: HomeTab.nearby,
          onOpenSearch: () => searchTaps += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜索站点'));
    expect(searchTaps, 1);
  });

  testWidgets('收藏行显示副标题，点一下带出这条收藏', (WidgetTester tester) async {
    repository.stored = <Favorite>[favorite('248', order: 0)];
    await favorites.load();
    Favorite? opened;

    await tester.pumpWidget(
      wrap(HomePanel(favorites: favorites, onOpenFavorite: (Favorite f) => opened = f)),
    );
    await tester.pumpAndSettle();

    // 「248」同时出现在徽标与标题里，所以按卡片点，而不是按文字点。
    expect(find.text('248'), findsWidgets);
    await tester.tap(find.byType(BusCard).first);
    expect(opened?.key.targetId, '248');
  });

  testWidgets('收藏行的读屏标签是中文人话，不是内部 key', (WidgetTester tester) async {
    // 回归：`BusReorderableList` 在没给 `semanticLabelOf` 时拿 `itemKey` 当
    // 读屏标签，而首页传的 key 是 `FavoriteKey.toString()`。真机上 TalkBack
    // 因此读出 `FavoriteKey(direction:100路/upper)` 这种内部串。
    repository.stored = <Favorite>[favorite('248', order: 0)];
    await favorites.load();

    await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
    await tester.pumpAndSettle();

    final SemanticsNode node = tester.getSemantics(find.byType(BusCard).first);
    expect(node.label, contains('248'), reason: '读屏要说出这是哪条线路');
    expect(node.label, contains('线路方向'), reason: '同一线路的上下行是两条不同收藏，必须说出来');
    expect(node.label, isNot(contains('FavoriteKey')), reason: '内部类型名不得进入读屏；TalkBack 会逐字念出来');
    expect(node.label, isNot(contains('upper')), reason: '上游方向码不得进入读屏');
  });

  testWidgets('没有候车站的收藏说「未关联候车站」，不说「暂无预测」', (WidgetTester tester) async {
    repository.stored = <Favorite>[favorite('248')];
    await favorites.load();

    await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
    await tester.pumpAndSettle();

    // 「未关联」= 我们不知道问哪一站；「暂无预测」= 问了、上游说没车。
    // 两者混写是在编造信息（AGENTS.md R2）。
    //
    // 文案按 `docs/UI-DESIGN.md` §4.1「整线收藏或未选择候车站的收藏只显示
    // 『点击选择方向/候车站』」——写动作而不是状态，用户才知道点进去要补什么。
    expect(find.text('点击选择候车站'), findsOneWidget);
    expect(find.text('暂无预测'), findsNothing);
  });

  testWidgets('两班预测：下一班带站数，再下一班只给分钟数', (WidgetTester tester) async {
    // `docs/UI-DESIGN.md` §4.1「下一班显示『站数 · 分钟数』，再下一班只显示
    // 分钟数」。第二班离得远，站数对它没有增量信息，塞进同一行会读成
    // 「这班 3 站、那班 7 站」——所以分两行，第二行只写分钟。
    repository.stored = <Favorite>[favorite('248')];
    final FavoritesController withEta = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_TwoBuses()),
      resolveEtaTarget: (Favorite _) async => const EtaTarget(
        directionKey: RouteDirectionKey(routeName: '248路', direction: Direction.upper),
        stationIndex: 0,
      ),
    );
    addTearDown(withEta.dispose);
    await withEta.load();

    await tester.pumpWidget(wrap(HomePanel(favorites: withEta)));
    await tester.pumpAndSettle();

    expect(find.textContaining('6 分钟'), findsOneWidget);
    expect(find.textContaining('再下一班'), findsOneWidget, reason: '第二班要给，但只给分钟数');
    expect(find.textContaining('18 分钟'), findsOneWidget);
  });

  testWidgets('对比标签空态说清楚上限', (WidgetTester tester) async {
    final _FakeCompare compareRepo = _FakeCompare();
    final CompareController compare = CompareController(repository: compareRepo);
    addTearDown(compare.dispose);

    await tester.pumpWidget(
      wrap(
        HomePanel(
          favorites: favorites,
          compare: compare,
          initialTab: HomeTab.compare,
          onOpenSearch: () => searchTaps += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有对比线路'), findsOneWidget);
    expect(find.textContaining('最多放 5 条'), findsOneWidget);
  });

  testWidgets('对比标签列出已加入的线路并支持隐藏与移除', (WidgetTester tester) async {
    final _FakeCompare compareRepo = _FakeCompare();
    final CompareController compare = CompareController(repository: compareRepo);
    addTearDown(compare.dispose);
    await compare.add(const CompareRoute(routeId: '248', direction: Direction.upper, slot: 0));

    await tester.pumpWidget(
      wrap(HomePanel(favorites: favorites, compare: compare, initialTab: HomeTab.compare)),
    );
    await tester.pumpAndSettle();

    expect(find.text('248'), findsOneWidget);

    await tester.tap(find.byTooltip('隐藏这条线路'));
    await tester.pumpAndSettle();
    expect(compare.routes.single.visible, isFalse);

    await tester.tap(find.byTooltip('从对比中移除'));
    await tester.pumpAndSettle();
    expect(compare.routes, isEmpty);
  });

  testWidgets('没有对比控制器时说「尚未接入」，不假装空表', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(HomePanel(favorites: favorites, initialTab: HomeTab.compare)));
    await tester.pumpAndSettle();

    expect(find.text('对比功能尚未接入'), findsOneWidget);
  });

  group('对比标签（§4.1）', () {
    final RouteDirection one = _direction('1路', <Stop>[_stop('喷水池'), _stop('大十字', 300)]);
    final RouteDirection two = _direction('2路', <Stop>[_stop('喷水池'), _stop('火车站', 600)]);
    final List<RouteDirection> catalog = <RouteDirection>[one, two];

    Future<CompareController> filled({int count = 2}) async {
      final CompareController compare = CompareController(repository: _FakeCompare());
      addTearDown(compare.dispose);
      for (var i = 0; i < count; i += 1) {
        await compare.add(
          CompareRoute(routeId: catalog[i % 2].route.name, direction: Direction.upper, slot: 0),
        );
      }
      return compare;
    }

    testWidgets('计数行写「对比 n/5」，并给出共站与共线段', (WidgetTester tester) async {
      final CompareController compare = await filled();
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('对比 2/5'), findsOneWidget);
      // 1路 与 2路 共用「喷水池」一站、没有连续两站，所以共线段 0。
      expect(find.text('共站 1 · 共线段 0'), findsOneWidget);
    });

    testWidgets('对比段有「在地图上对比」入口，点了回报给调用方', (WidgetTester tester) async {
      // 用户 2026-12-15 第 ③ 条：对比表自己要有进地图的入口 —— 地图对比页
      // 原来只能从站点详情的浮层进，首页对比段看不到它。
      final CompareController compare = await filled();
      int openedMap = 0;
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
            onOpenCompareMap: () => openedMap++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('在地图上对比'), findsOneWidget);
      await tester.tap(find.text('在地图上对比'));
      await tester.pumpAndSettle();
      expect(openedMap, 1);
    });

    testWidgets('没有地图回调时不画「在地图上对比」——点了没反应比没有更糟', (WidgetTester tester) async {
      final CompareController compare = await filled();
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('在地图上对比'), findsNothing);
    });

    testWidgets('没有目录站序时不显示共站结论（不知道 ≠ 0）', (WidgetTester tester) async {
      final CompareController compare = await filled();
      await tester.pumpWidget(
        wrap(HomePanel(favorites: favorites, compare: compare, initialTab: HomeTab.compare)),
      );
      await tester.pumpAndSettle();

      expect(find.text('对比 2/5'), findsOneWidget);
      expect(find.textContaining('共站'), findsNothing, reason: '目录为空算不出共站，此时写「共站 0」就是把不知道说成没有（R2）');
    });

    testWidgets('共站默认收起，展开才列出站名，切换本身不进站点详情', (WidgetTester tester) async {
      final CompareController compare = await filled();
      final List<String> opened = <String>[];
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
            onOpenCompareStop: opened.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('喷水池'), findsNothing);
      expect(find.text('共站 1 · 共线段 0'), findsOneWidget);
      await tester.tap(find.text('展开共站'));
      await tester.pumpAndSettle();
      expect(find.text('喷水池'), findsOneWidget);
      expect(find.text('2 条线路经停'), findsOneWidget);
      expect(opened, isEmpty);

      await tester.tap(find.text('喷水池'));
      await tester.pumpAndSettle();
      expect(opened, <String>['喷水池#0']);
      await tester.tap(find.text('收起共站'));
      await tester.pumpAndSettle();
      expect(find.text('喷水池'), findsNothing);
      expect(opened, hasLength(1));
    });

    testWidgets('首页共站把每条对比记录周围的目录站点带入详情，不混入远处同名站', (tester) async {
      final compare = await filled();
      await compare.load();
      final directions = [
        one,
        _direction('2路', [_stop('喷水池', 35)]),
        _direction('3路', [_stop('喷水池', 70)]),
        _direction('4路', [_stop('喷水池', 300)]),
      ];
      final opened = <List<String>>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: HomeFeed(
            favorites: favorites,
            compare: compare,
            catalog: directions,
            onOpenCompareStop: opened.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('展开共站'));
      await tester.tap(find.text('展开共站'));
      await tester.pumpAndSettle();
      expect(find.text('3 条线路经停'), findsOneWidget);
      await tester.ensureVisible(find.text('喷水池'));
      await tester.tap(find.text('喷水池'));
      final ids = opened.single;
      final uri = Uri.parse(TransitRouter.stopDetailWithPlatforms(ids.first, ids));
      final args = StopDetailArgs.parse(
        stopId: uri.pathSegments.last,
        also: uri.queryParameters['also'],
      );
      final target = resolveStopDetailTarget(
        directions,
        stopId: args.stopId,
        alsoStopIds: args.alsoStopIds,
      );
      expect(target.allLines.map((line) => line.routeName), unorderedEquals(['1路', '2路', '3路']));
      expect(target.platformViews, hasLength(3));
    });

    testWidgets('经停线路数统计的是全目录线路，不是只数对比里的那几条', (WidgetTester tester) async {
      // 用户 2026-12-18 投诉：对比 2 条线时所有共站都写「2 条线路经停」。
      // 目录里再来一条 3路 也停「喷水池」（同位置，≤ 50 m），但对比里只有
      // 1路 与 2路 —— 共站行应写 3 条。
      final RouteDirection three = _direction('3路', <Stop>[_stop('喷水池'), _stop('油榨街', 900)]);
      final List<RouteDirection> bigCatalog = <RouteDirection>[one, two, three];
      final CompareController compare = CompareController(repository: _FakeCompare());
      addTearDown(compare.dispose);
      await compare.add(const CompareRoute(routeId: '1路', direction: Direction.upper, slot: 0));
      await compare.add(const CompareRoute(routeId: '2路', direction: Direction.upper, slot: 1));
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: bigCatalog,
            initialTab: HomeTab.compare,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('对比 2/5'), findsOneWidget);
      await tester.tap(find.text('展开共站'));
      await tester.pumpAndSettle();
      expect(find.text('喷水池'), findsOneWidget);
      expect(find.text('3 条线路经停'), findsOneWidget);
      expect(find.text('2 条线路经停'), findsNothing);
    });

    testWidgets('隐藏一条线路后共站随之消失（隐藏的不在图上）', (WidgetTester tester) async {
      final CompareController compare = await filled();
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('展开共站'));
      await tester.pumpAndSettle();
      expect(find.text('喷水池'), findsOneWidget);

      await tester.tap(find.byTooltip('隐藏这条线路').first);
      await tester.pumpAndSettle();

      expect(find.text('喷水池'), findsNothing);
      expect(find.text('展开共站'), findsNothing);
      expect(find.text('收起共站'), findsNothing);
      expect(find.text('共站 0 · 共线段 0'), findsOneWidget, reason: '只剩一条线，谈不上一「共」');
    });

    for (final failWrite in [false, true]) {
      testWidgets(failWrite ? '首页移除失败不报成功、不提供撤销' : '首页移除最后一条落盘后仍能撤销', (tester) async {
        final store = _FakeCompare()
          ..stored = [const CompareRoute(routeId: '1路', direction: Direction.upper, slot: 0)];
        final compare = CompareController(repository: store);
        addTearDown(compare.dispose);
        await compare.load();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: HomeFeed(favorites: favorites, compare: compare),
          ),
        );
        await tester.pumpAndSettle();
        final saving = Completer<void>();
        store.writeGate = saving.future;
        await tester.tap(find.byTooltip('从对比中移除'));
        await tester.pumpAndSettle();
        expect(find.textContaining('已移除'), findsNothing, reason: '写入未完成');
        if (failWrite) {
          saving.completeError(Failure.of(ErrorCodes.dbQueryFailed));
        } else {
          saving.complete();
        }
        await tester.pumpAndSettle();
        if (failWrite) {
          expect(find.textContaining('移除失败'), findsOneWidget);
          expect(find.textContaining('已移除'), findsNothing);
          expect(find.text('撤销'), findsNothing);
        } else {
          expect(find.text('对比 1/5'), findsNothing);
          expect(store.stored, isEmpty);
          await tester.tap(find.text('撤销'));
          await tester.pumpAndSettle();
        }
        expect(find.text('对比 1/5'), findsOneWidget);
        expect(store.stored.single.routeId, '1路');
      });
    }

    testWidgets('✕ 移除弹撤销 Toast，点撤销回到原位', (WidgetTester tester) async {
      final CompareController compare = await filled(count: 1);
      await compare.add(const CompareRoute(routeId: '已存在', direction: Direction.upper, slot: 0));
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(compare.routes, hasLength(2));

      await tester.tap(find.byTooltip('从对比中移除').first);
      await tester.pumpAndSettle();

      expect(compare.routes, hasLength(1));
      expect(find.textContaining('已移除'), findsOneWidget);

      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();

      expect(compare.routes, hasLength(2));
      expect(compare.routes.first.routeId, '1路', reason: '撤销要回到原位，不能追加到末尾');
    });

    testWidgets('满了以后「添加线路」置灰并说明上限', (WidgetTester tester) async {
      final CompareController compare = CompareController(repository: _FakeCompare());
      addTearDown(compare.dispose);
      for (var i = 0; i < maxCompareRoutes; i += 1) {
        await compare.add(CompareRoute(routeId: '线路$i', direction: Direction.upper, slot: 0));
      }
      int adds = 0;
      await tester.pumpWidget(
        wrap(
          HomePanel(
            favorites: favorites,
            compare: compare,
            catalog: catalog,
            initialTab: HomeTab.compare,
            onAddCompare: () => adds += 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('对比 5/5'), findsOneWidget);
      expect(find.text('最多同时对比 5 条线路'), findsOneWidget);

      await tester.tap(find.text('添加线路'));
      await tester.pumpAndSettle();
      expect(adds, 0, reason: '满了以后按钮只是变灰，点不动');
    });
  });

  testWidgets('收藏标签带上条数徽标', (WidgetTester tester) async {
    repository.stored = <Favorite>[favorite('a'), favorite('b', order: 1)];
    await favorites.load();

    await tester.pumpWidget(wrap(HomePanel(favorites: favorites)));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
  });
}

int searchTaps = 0;

final class _FakeFavorites implements FavoriteRepository {
  List<Favorite> stored = <Favorite>[];

  @override
  Future<List<Favorite>> listAll() async => stored;

  @override
  Future<bool> isFavorite(FavoriteKey key) async => stored.any((Favorite f) => f.key == key);

  @override
  Future<Favorite> add(Favorite favorite) async {
    stored = <Favorite>[...stored, favorite];
    return favorite;
  }

  @override
  Future<void> remove(FavoriteKey key) async {
    stored = <Favorite>[...stored.where((Favorite f) => f.key != key)];
  }

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {
    stored = <Favorite>[
      for (final Favorite f in stored)
        Favorite(
          id: f.id,
          key: f.key,
          displayName: f.displayName,
          createdAt: f.createdAt,
          sortOrder: orders[f.key] ?? f.sortOrder,
        ),
    ];
  }
}

final class _FakeCompare implements CompareRepository {
  List<CompareRoute> stored = <CompareRoute>[];

  @override
  Future<List<CompareRoute>> listAll() async => stored;

  Future<void>? writeGate;

  @override
  Future<void> replaceAll(List<CompareRoute> routes) async {
    await writeGate;
    stored = <CompareRoute>[...routes];
  }

  @override
  Future<void> upsert(CompareRoute route) async {
    stored = <CompareRoute>[
      for (final CompareRoute existing in stored)
        if (existing.key == route.key) route else existing,
      if (!stored.any((CompareRoute r) => r.key == route.key)) route,
    ];
  }

  @override
  Future<void> remove(RouteDirectionKey key) async {
    stored = <CompareRoute>[...stored.where((CompareRoute r) => r.key != key)];
  }

  @override
  Future<void> clear() async => stored = <CompareRoute>[];
}

const double _metersPerDegreeLat = 111194.93;

GeoPoint _pointAt(double northMeters) =>
    GeoPoint(26.578 + northMeters / _metersPerDegreeLat, 106.713);

Stop _stop(String name, [double northMeters = 0]) =>
    Stop(id: '$name#${northMeters.round()}', name: name, position: _pointAt(northMeters));

RouteDirection _direction(String routeName, List<Stop> stops) => RouteDirection(
  route: domain.Route(
    id: 'id-$routeName',
    name: routeName,
    displayName: routeName.replaceAll('路', ''),
  ),
  direction: Direction.upper,
  stops: stops,
);

final class _NearbySource implements LocationSource, RouteSearchRepository {
  int calls = 0;
  Completer<NearbyStopsResult>? gate;

  @override
  Future<LocationOutcome> currentPosition() async {
    calls++;
    return LocationPosition(_pointAt(0));
  }

  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) async {
    if (gate case final waiting?) return waiting.future;
    return NearbyStopsSuccess([NearbyStop(stop: _stop('喷水池'), distanceMeters: 80)]);
  }

  @override
  Future<LineSearchResult> searchLines({required String query}) => throw UnimplementedError();

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) =>
      throw UnimplementedError();

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) =>
      throw UnimplementedError();
}

/// 同一站两条预测：最近的 6 分钟、下一班 18 分钟。
final class _TwoBuses implements EtaRepository {
  int calls = 0;
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    calls++;
    return StopEta(
      stationIndex: stationIndex,
      availability: EtaAvailability.available,
      estimates: <ArrivalEstimate>[
        _estimate(minutes: 6, bus: 'A1'),
        _estimate(minutes: 18, bus: 'A2'),
      ],
    );
  }
}

ArrivalEstimate _estimate({required int minutes, required String bus}) => ArrivalEstimate(
  p10: Duration(minutes: minutes - 1),
  p50: Duration(minutes: minutes),
  p90: Duration(minutes: minutes + 1),
  confidence: Confidence.high,
  basis: EtaBasis.upstreamPoint,
  computedAt: DateTime(2026, 12, 3, 12),
  stopsAway: 2,
  busNumber: bus,
);

final class _NoEta implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    throw Failure.of(ErrorCodes.netTimeout);
  }
}
