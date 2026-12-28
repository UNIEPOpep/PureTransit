/// 搜索结果列表的滚动回归测试。
///
/// ## 为什么需要这个文件
///
/// 真机上输入「3」时上游回 150 条，列表区域 `maxResultHeight = 260dp`，
/// 一屏只看得到 12 条。第一次用 `adb input swipe` 验证时滚动位置始终是 0，
/// 一度怀疑「列表滚不动」。实际原因是软键盘弹出后盖住了列表下半部分，
/// swipe 落在了键盘上（同一次测试里输入框内容被改成了「355」就是证据）。
///
/// 但「手势落点对了就一定能滚」这件事本身此前没有任何测试守着：列表是
/// `ListView.builder(shrinkWrap: true)`，**嵌在 `SingleChildScrollView` 里**，
/// 两个可滚动区域套在一起，手势归谁是 Flutter 的分配规则决定的。写错
/// （例如给内层 `NeverScrollableScrollPhysics`、或把 `shrinkWrap` 拿掉后
/// 高度算成无限）时，界面上就是「看得见 12 条、怎么拖都不动」。
///
/// 所以这里断言三件事：
/// 1. 内容超过 `maxResultHeight` 时，列表自己可滚（`maxScrollExtent > 0`）；
/// 2. 在列表区域内拖动时，**是列表在滚**，不是外层页面在滚；
/// 3. 拖到末尾后能看见最后一条 —— 只断言 offset 变大，可能滚的是一段
///    空白。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/search/search_controller.dart';
import 'package:puretransit/features/search/search_view.dart';

/// 一次返回 [count] 条线路，模拟上游对「3」回 150 条那种情况。
class _ManyResultsRepository implements RouteSearchRepository {
  _ManyResultsRepository({this.count = 20});

  final int count;

  @override
  Future<LineSearchResult> searchLines({required String query}) async {
    final List<LineEntry> entries = List<LineEntry>.generate(
      count,
      (int i) => LineEntry(
        route: domain.Route(
          id: 'r$i',
          name: '${i + 1}路',
          displayName: '${i + 1}',
          firstLast: '起点$i → 终点$i',
          idIsFallback: true,
        ),
        // 每行两个方向按钮，行高才接近真机上的样子。
        directions: Direction.values,
      ),
    );
    return LineSearchSuccess(query: query, rawCount: count, entries: entries);
  }

  @override
  // 本文件不测站表与周边站点，返回失败占位即可。
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) async =>
      RouteStationsError(Failure.of(ErrorCodes.upstreamNoData));

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) async =>
      LineSearchSuccess(query: stationName, rawCount: 0, entries: const <LineEntry>[]);

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) async =>
      NearbyStopsError(Failure.of(ErrorCodes.upstreamNoData));
}

void main() {
  /// 把搜索面板放进真机那种「外层可滚动 + 内层列表」的结构里。
  ///
  /// `MapPage` 的上组是 `SingleChildScrollView`（选择器 + 搜索面板可以一起
  /// 滚动），搜索面板内部又有一个 `ListView`。这里复刻这个嵌套关系，
  /// 否则测出来的只是「孤立列表能滚」，与真机结构不符。
  Widget host({required RouteSearchController controller, double outerMaxHeight = 420}) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: outerMaxHeight),
              child: SingleChildScrollView(
                child: SearchView(controller: controller, onDirectionPicked: (_) {}),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<RouteSearchController> pumpSearch(
    WidgetTester tester, {
    double outerMaxHeight = 420,
  }) async {
    final RouteSearchController controller = RouteSearchController(
      repository: _ManyResultsRepository(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller: controller, outerMaxHeight: outerMaxHeight));
    controller.updateQuery('3');
    // `debounce: Duration.zero` 仍走 `Timer(Duration.zero)`，必须让定时器
    // 真的到期，再让 future 落地并重建。
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    return controller;
  }

  /// 结果列表自己的 `Scrollable`。外层 `SingleChildScrollView` 也是
  /// `Scrollable`，所以必须按「在 ListView 里面」来定位。
  Finder listScrollable() =>
      find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable));

  testWidgets('结果超出 maxResultHeight 时列表自己可滚动', (tester) async {
    await pumpSearch(tester);

    final ScrollableState inner = tester.state<ScrollableState>(listScrollable());
    expect(
      inner.position.maxScrollExtent,
      greaterThan(0),
      reason: '20 条结果放进 260dp 的框里必须溢出，否则这条测试证明不了任何事',
    );
    // 列表被限高到 `maxResultHeight`，不能无限长。
    expect(inner.position.viewportDimension, lessThanOrEqualTo(260.0));
  });

  testWidgets('在列表上拖动时是列表在滚，不是外层页面', (tester) async {
    await pumpSearch(tester);

    final ScrollableState inner = tester.state<ScrollableState>(listScrollable());
    final Finder outerFinder = find.byType(SingleChildScrollView);
    final ScrollableState outer = tester.state<ScrollableState>(
      find.descendant(of: outerFinder, matching: find.byType(Scrollable)).first,
    );
    final double outerBefore = outer.position.pixels;

    // 手指落在**列表内部**（第一条结果的位置）往上拖。
    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(inner.position.pixels, greaterThan(0), reason: '手势落在结果列表上，滚的必须是列表；停在 0 就是「看得见、拖不动」');
    expect(outer.position.pixels, outerBefore, reason: '外层不该跟着动 —— 两层一起滚会让滚动距离变成两倍，用户拖一下跳很远');
  });

  testWidgets('滚到末尾能看见最后一条结果', (tester) async {
    await pumpSearch(tester);

    // 最后一条初始时不参与布局（懒构建），所以拖动前它不在树里。
    expect(find.text('20'), findsNothing);

    await tester.scrollUntilVisible(find.text('20'), 200, scrollable: listScrollable());
    await tester.pumpAndSettle();

    expect(find.text('20'), findsOneWidget);
    final ScrollableState inner = tester.state<ScrollableState>(listScrollable());
    expect(inner.position.pixels, greaterThan(0));
    expect(
      inner.position.pixels,
      closeTo(inner.position.maxScrollExtent, 1),
      reason: '`scrollUntilVisible` 应停在末尾附近；差太远说明列表滚的是空白',
    );
  });

  // ---------------------------------------------------------------------
  // 下面这组走**真实 MapPage**，而不是上面那个简化宿主。
  //
  // 真机上「输入 3 后拖不动列表」只在 MapPage 里复现：搜索面板被塞进
  // 上组那个 `Positioned + SafeArea + LayoutBuilder + ConstrainedBox +
  // SingleChildScrollView` 里，外层可滚动、内层也可滚动。简化宿主测不出
  // 两者的手势归属问题，所以必须把 MapPage 本身拖一遍。
  // ---------------------------------------------------------------------
  group('MapPage 里的结果列表（真机结构）', () {
    void usePhoneSurface(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    Future<RouteSearchController> pumpMapPage(WidgetTester tester) async {
      final RouteSearchController controller = RouteSearchController(
        repository: _ManyResultsRepository(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(MaterialApp(home: MapPage(search: controller)));
      controller.updateQuery('3');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      return controller;
    }

    testWidgets('在结果列表上拖动时列表真的滚动', (tester) async {
      usePhoneSurface(tester);
      await pumpMapPage(tester);

      final Finder list = find.byType(ListView);
      expect(list, findsOneWidget, reason: '20 条结果应走 ListView，而不是 _SingleResult');

      final ScrollableState inner = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      expect(
        inner.position.maxScrollExtent,
        greaterThan(0),
        reason: '结果放不进 260dp 的框，maxScrollExtent 必须大于 0',
      );

      await tester.drag(list, const Offset(0, -150));
      await tester.pumpAndSettle();

      expect(inner.position.pixels, greaterThan(0), reason: '手势落在结果列表上却滚不动 —— 真机上就是这个现象');
    });

    testWidgets('结果列表外面没有第二层滚动容器', (tester) async {
      usePhoneSurface(tester);
      await pumpMapPage(tester);

      // 2026-11-17 重构后，上组不再套 `SingleChildScrollView`：外层可滚动 +
      // 内层可滚动会让手势归属变得不可预测（同组第一条用例就是在钉这件事）。
      // 现在的约束是反过来的 —— 结果列表**不该**再有滚动祖先，否则用户
      // 拖列表时可能滚到的是外层，列表看起来「看得见、拖不动」。
      final Finder outerFinder = find.ancestor(
        of: find.byType(ListView),
        matching: find.byType(SingleChildScrollView),
      );
      expect(outerFinder, findsNothing, reason: '结果列表又被包进外层滚动容器了 —— 手势归属会重新变得不可预测');

      // 拖动仍然只影响列表本身：屏幕上的可滚动容器只有结果列表一个。
      final ScrollableState inner = tester.state<ScrollableState>(
        find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)),
      );
      final double before = inner.position.pixels;
      await tester.drag(find.byType(ListView), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(inner.position.pixels, greaterThan(before));
    });
  });

  testWidgets('只有一条结果时不出现滚动条（单条走 _SingleResult）', (tester) async {
    final RouteSearchController controller = RouteSearchController(
      repository: _ManyResultsRepository(count: 1),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller: controller));
    controller.updateQuery('3');
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();

    // 单条也走 `_ResultTile`，但不再用 `ListView` 包一层。
    expect(find.byType(ListView), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });
}
