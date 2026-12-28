// 搜索页（`docs/UI-DESIGN.md` §4.5）。
//
// 钉三件事：历史区能点能删能撤销清空、结果里的「精确」徽标只给完全一致的
// 查询、点方向行才去解析站序并跳转（不猜终点站）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/domain/repositories/search_history_repository.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/features/search/search_controller.dart';
import 'package:puretransit/features/search/search_page.dart';

void main() {
  late _FakeSearch repository;
  late _FakeHistory history;

  setUp(() {
    repository = _FakeSearch();
    history = _FakeHistory();
  });

  Widget wrap({
    String? initialQuery,
    bool compareMode = false,
    ValueChanged<RouteDirection>? onOpenDirection,
    ValueChanged<List<String>>? onOpenStop,
    List<RouteDirection> catalog = const <RouteDirection>[],
  }) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: SearchPage(
        controller: RouteSearchController(repository: repository, debounce: Duration.zero),
        history: history,
        initialQuery: initialQuery,
        compareMode: compareMode,
        onOpenDirection: onOpenDirection,
        onOpenStop: onOpenStop,
        catalog: catalog,
      ),
    );
  }

  testWidgets('没有历史时说清楚，而不是空白', (WidgetTester tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('还没有搜索记录'), findsOneWidget);
  });

  testWidgets('有历史时列出，点一条填进输入框并搜索', (WidgetTester tester) async {
    history.stored = <String>['248', '3'];
    repository.lines = <LineEntry>[_entry('248路', '248')];

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.text('248').first);
    await tester.pumpAndSettle();

    expect(repository.queries, contains('248'));
    expect(find.text('线路'), findsOneWidget);
  });

  testWidgets('清空历史带撤销', (WidgetTester tester) async {
    history.stored = <String>['248'];
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(history.stored, isEmpty);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(history.stored, <String>['248']);
  });

  testWidgets('查无此线时给可操作的建议', (WidgetTester tester) async {
    repository.lines = const <LineEntry>[];
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '999');
    await tester.pumpAndSettle();

    expect(find.text('没有找到「999」'), findsOneWidget);
    expect(find.textContaining('可检查线路号'), findsOneWidget);
  });

  testWidgets('搜站名，线路尚未返回或离线时也能看见本地站点', (WidgetTester tester) async {
    final Completer<LineSearchResult> pending = Completer<LineSearchResult>();
    repository.pending = pending;
    await tester.pumpWidget(
      wrap(catalog: <RouteDirection>[_direction('248路', '248', Direction.upper)]),
    );
    await tester.enterText(find.byType(TextField), '起');
    await tester.pump();
    expect(find.text('站点'), findsOneWidget);
    expect(find.text('起点', findRichText: true), findsOneWidget);
    pending.complete(LineSearchError(Failure.of(ErrorCodes.netOffline)));
    await tester.pumpAndSettle();
    expect(find.text('起点', findRichText: true), findsOneWidget);
    expect(find.textContaining('没有找到'), findsNothing);
  });

  testWidgets('静态包线路先显示，点方向直接复用本地站序', (WidgetTester tester) async {
    final Completer<LineSearchResult> pending = Completer<LineSearchResult>();
    repository.pending = pending;
    RouteDirection? opened;
    await tester.pumpWidget(
      wrap(
        catalog: <RouteDirection>[_direction('248路', '248', Direction.upper)],
        onOpenDirection: (RouteDirection direction) => opened = direction,
      ),
    );
    await tester.enterText(find.byType(TextField), '248');
    await tester.pump();
    await tester.pump();

    // 上游仍在等待，静态包的线路候选也必须可见，不能让用户先看一个整屏转圈。
    expect(find.text('248路'), findsOneWidget);
    await tester.tap(find.textContaining('查看站序').first);
    await tester.pump();
    await tester.pump();
    expect(opened?.route.name, '248路');
    expect(repository.stationCalls, 0, reason: '静态包已有站序，不应再发 CMD=103');

    pending.complete(LineSearchSuccess(query: '248', rawCount: 0, entries: const <LineEntry>[]));
    await tester.pump();
  });

  testWidgets('线路查无结果时显示站点，清空不残留；对比模式只找线路', (WidgetTester tester) async {
    final catalog = <RouteDirection>[_direction('248路', '248', Direction.upper)];
    await tester.pumpWidget(wrap(catalog: catalog));
    await tester.enterText(find.byType(TextField), '点');
    await tester.pumpAndSettle();
    expect(find.text('起点', findRichText: true), findsOneWidget);
    expect(find.text('终点', findRichText: true), findsOneWidget);
    expect(find.textContaining('没有找到'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('站点'), findsNothing);
    await tester.pumpWidget(wrap(compareMode: true, catalog: catalog));
    await tester.enterText(find.byType(TextField), '点');
    await tester.pumpAndSettle();
    expect(find.text('站点'), findsNothing);
    expect(find.text('没有找到「点」'), findsOneWidget);
  });

  testWidgets('线路与站点共存，点站名带全部真实 id 进详情并记搜索历史', (WidgetTester tester) async {
    repository.lines = [_entry('八匹马专线', '八匹马专线')];
    List<String>? opened;
    final catalog = <RouteDirection>[
      for (final d in Direction.values)
        RouteDirection(
          route: const domain.Route(id: '48', name: '48路', displayName: '48'),
          direction: d,
          stops: [
            Stop(id: d.name, name: '八匹马（北）', position: GeoPoint(26.5 + d.index * 0.001, 106.7)),
          ],
        ),
    ];
    await tester.pumpWidget(wrap(catalog: catalog, onOpenStop: (ids) => opened = ids));
    await tester.enterText(find.byType(TextField), '八匹马');
    await tester.pumpAndSettle();
    expect(find.text('线路'), findsOneWidget);
    expect(find.text('站点'), findsOneWidget);
    expect(find.text('2个站台'), findsOneWidget);
    expect(find.text('48路'), findsOneWidget);
    await tester.tap(find.text('八匹马（北）', findRichText: true));
    await tester.pumpAndSettle();
    expect(opened, ['upper', 'down']);
    expect(history.stored, ['八匹马']);
    expect(repository.stationCalls, 0);
  });

  testWidgets('对比搜索同样先显示本地线路，网络失败不把线路说成站点', (tester) async {
    final pending = Completer<LineSearchResult>();
    repository.pending = pending;
    await tester.pumpWidget(
      wrap(compareMode: true, catalog: [_direction('248路', '248', Direction.down)]),
    );
    await tester.enterText(find.byType(TextField), '248');
    await tester.pump();
    expect(find.text('248路'), findsOneWidget);
    expect(find.text('方向 终点'), findsOneWidget);
    pending.complete(LineSearchError(Failure.of(ErrorCodes.netOffline)));
    await tester.pumpAndSettle();
    expect(find.text('248路'), findsOneWidget);
    expect(find.textContaining('以下为本地站点'), findsNothing);
    expect(find.text('站点'), findsNothing);
  });

  testWidgets('包中有方向但缺站序时仍须向上游解析站表', (tester) async {
    final line = _entry('248路', '248');
    repository.lines = [line];
    RouteDirection? opened;
    await tester.pumpWidget(
      wrap(
        onOpenDirection: (selected) => opened = selected,
        catalog: [RouteDirection(route: line.route, direction: Direction.upper, stops: const [])],
      ),
    );
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('查看站序').first);
    await tester.pumpAndSettle();
    expect(opened?.stops.firstOrNull?.name, '明珠大道');
    expect(repository.stationCalls, 1);
  });

  testWidgets('完全一致的查询给「精确」徽标，前缀命中不给', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248'), _entry('248A路', '248A')];

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    // 只有「248路」那条是完全一致。
    expect(find.text('精确'), findsOneWidget);
  });

  testWidgets('点方向行先解析站序，成功后才跳到详情', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248')];
    RouteDirection? opened;

    await tester.pumpWidget(wrap(onOpenDirection: (RouteDirection d) => opened = d));
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('查看站序').first);
    await tester.pumpAndSettle();

    expect(repository.stationCalls, 1);
    expect(opened, isNotNull);
    expect(opened!.route.name, '248路');
    // 成功搜索会记一条历史。
    expect(history.stored, contains('248'));
  });

  testWidgets('解析失败时不跳转，也不编造错误原因', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248')];
    repository.stationsFail = true;
    RouteDirection? opened;

    await tester.pumpWidget(wrap(onOpenDirection: (RouteDirection d) => opened = d));
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('查看站序').first);
    await tester.pumpAndSettle();

    expect(opened, isNull);
    expect(find.text('没拿到这条线路的站序，稍后再试'), findsOneWidget);
  });

  testWidgets('方向行写首末班，取自静态包的方向表', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248')];

    await tester.pumpWidget(
      wrap(
        catalog: <RouteDirection>[
          _direction('248路', '248', Direction.upper, first: '06:00', last: '21:00'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    expect(find.textContaining('首 06:00 末 21:00'), findsOneWidget);
    expect(find.textContaining('查看站序'), findsOneWidget);
  });

  testWidgets('包里没有这条方向时不写「首末班未知」，只写查看站序', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248')];

    // 目录里有 248 路，但只有 down 方向；结果里的 upper 在包里查不到。
    await tester.pumpWidget(
      wrap(
        catalog: <RouteDirection>[
          _direction('248路', '248', Direction.down, first: '07:00', last: '20:00'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    expect(find.text('查看站序'), findsOneWidget);
    expect(find.textContaining('首末班未知'), findsNothing);
    expect(find.textContaining('首 07:00'), findsNothing);
  });

  testWidgets('方向表里首末班只有一端时也不写半条', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248')];

    await tester.pumpWidget(
      wrap(
        catalog: <RouteDirection>[
          _direction('248路', '248', Direction.upper, first: '06:00', last: null),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    expect(find.text('查看站序'), findsOneWidget);
    expect(find.textContaining('首 06:00'), findsNothing);
  });

  testWidgets('对比模式标题不同，选中后把结果 pop 回去', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248')];
    SearchPick? picked;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: BusButton(
                label: '打开搜索',
                onPressed: () async {
                  picked = await Navigator.of(context).push<SearchPick>(
                    MaterialPageRoute<SearchPick>(
                      builder: (_) => SearchPage(
                        controller: RouteSearchController(
                          repository: repository,
                          debounce: Duration.zero,
                        ),
                        history: history,
                        compareMode: true,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开搜索'));
    await tester.pumpAndSettle();
    expect(find.text('选择要对比的线路'), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('查看站序').first);
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!.direction, Direction.upper);
  });

  testWidgets('上游没给方向时如实说明，不显示可点的方向', (WidgetTester tester) async {
    repository.lines = <LineEntry>[_entry('248路', '248', directions: const <Direction>[])];

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '248');
    await tester.pumpAndSettle();

    expect(find.text('上游没给可识别的方向'), findsOneWidget);
    expect(find.textContaining('查看站序'), findsNothing);
  });
}

LineEntry _entry(String name, String displayName, {List<Direction>? directions}) {
  return LineEntry(
    route: domain.Route(id: name, name: name, displayName: displayName),
    directions: directions ?? <Direction>[Direction.upper],
  );
}

RouteDirection _direction(
  String name,
  String displayName,
  Direction direction, {
  String? first,
  String? last,
}) {
  return RouteDirection(
    route: domain.Route(id: name, name: name, displayName: displayName),
    direction: direction,
    stops: <Stop>[
      Stop(id: '${name}_a', name: '起点', position: const GeoPoint(26.5, 106.7)),
      Stop(id: '${name}_b', name: '终点', position: const GeoPoint(26.6, 106.8)),
    ],
    firstTime: first,
    lastTime: last,
  );
}

final class _FakeSearch implements RouteSearchRepository {
  List<LineEntry> lines = <LineEntry>[];
  Completer<LineSearchResult>? pending;
  final List<String> queries = <String>[];
  bool stationsFail = false;
  int stationCalls = 0;

  @override
  Future<LineSearchResult> searchLines({required String query}) async {
    queries.add(query);
    if (pending case final request?) return request.future;
    return LineSearchSuccess(query: query, entries: lines, rawCount: lines.length);
  }

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) async {
    stationCalls += 1;
    if (stationsFail) {
      return RouteStationsError(Failure.of(ErrorCodes.netTimeout));
    }
    return RouteStationsSuccess(
      lineName: key.routeName,
      stations: RouteStations(
        routeId: 'r248',
        stops: const <Stop>[
          Stop(id: 's1', name: '明珠大道', position: GeoPoint(26.5, 106.6)),
          Stop(id: 's2', name: '贵阳北站', position: GeoPoint(26.6, 106.7)),
        ],
      ),
      direction: key.direction,
    );
  }

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) async {
    return LineSearchSuccess(query: stationName, entries: const <LineEntry>[], rawCount: 0);
  }

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) async {
    return const NearbyStopsSuccess(<NearbyStop>[]);
  }
}

final class _FakeHistory implements SearchHistoryRepository {
  List<String> stored = <String>[];

  @override
  Future<List<String>> recent() async => stored;

  @override
  Future<List<String>> record(String query) async {
    stored = <String>[query, ...stored.where((String item) => item != query)];
    return stored;
  }

  @override
  Future<List<String>> remove(String query) async {
    stored = <String>[...stored.where((String item) => item != query)];
    return stored;
  }

  @override
  Future<void> clear() async => stored = <String>[];
}
