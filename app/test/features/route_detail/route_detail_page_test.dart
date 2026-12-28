/// 线路详情页的渲染测试（`docs/UI-DESIGN.md` §4.2）。
///
/// 这里只测「状态 → 文案/结构」，不测像素：分钟数、站数、区间由
/// `formatEtaUnit` 保证（已有专门的单测），本文件要防的是页面自己**另写
/// 一套**判断：
/// 1. 未选候车站时不能画成「暂无预测」；
/// 2. `notDeparted` 与 `noPrediction` 两态文案不得互换；
/// 3. `stopsAway == null` 时不得出现「-- 站」这类假值（R2）；
/// 4. 点轨线上的站会重新取该站 ETA。
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/metro_link.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart' show SameStationRoute;
import 'package:puretransit/features/route_detail/route_detail_controller.dart'
    show SameStationRoutesResolver;
import 'package:puretransit/features/route_detail/route_detail_page.dart';
import 'package:puretransit/features/shared/failure/failure_view.dart';

import '../../support/app_lifecycle.dart';

/// 横向轨线里第 [index] 列的站名（逐字竖排，读回时拼起来）。
Stop _stop(int index) => Stop(
  id: 's$index',
  name: '站 $index',
  position: const GeoPoint(26.6, 106.7),
  sequence: index + 1,
);

/// 首末班是**方向**的属性，所以 fixture 挂在 `RouteDirection` 上。
/// `Route.firstLast` 故意留 null：迁移把线路级那一列改成了诚实缺失（它原
/// 本被导入器塞进了「首站名」，见 `staticpack_importer.dart`），界面不该再读它。
RouteDirection _direction({
  int stops = 4,
  String? first = '06:00',
  String? last = '21:00',
  int segmentCount = 1,
}) => RouteDirection(
  route: const domain.Route(id: 'r1', name: '248路', displayName: '248'),
  direction: Direction.upper,
  stops: <Stop>[for (int i = 0; i < stops; i += 1) _stop(i)],
  firstTime: first,
  lastTime: last,
  segmentCount: segmentCount,
);

ArrivalEstimate _estimate({int minutes = 6, int? stopsAway = 3, String? bus}) => ArrivalEstimate(
  p10: Duration(minutes: minutes - 2),
  p50: Duration(minutes: minutes),
  p90: Duration(minutes: minutes + 2),
  confidence: Confidence.high,
  basis: EtaBasis.upstreamPoint,
  computedAt: DateTime(2026, 12, 3, 12),
  stopsAway: stopsAway,
  busNumber: bus,
);

StopEta _available(int index, {int minutes = 6, int? stopsAway = 3}) => StopEta(
  stationIndex: index,
  availability: EtaAvailability.available,
  estimates: <ArrivalEstimate>[_estimate(minutes: minutes, stopsAway: stopsAway, bus: 'A1234')],
);

/// 假仓储：记录请求并把 `answers` 里的结果当成回答。
final class _ScriptedRepository implements EtaRepository {
  final List<int> requested = <int>[];
  final Map<int, StopEta?> answers = <int, StopEta?>{};
  Failure? failure;
  Completer<void>? gate;

  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async {
    requested.add(stationIndex);
    await gate?.future;
    final Failure? error = failure;
    if (error != null) throw error;
    return answers[stationIndex];
  }
}

Future<void> _pump(
  WidgetTester tester,
  _ScriptedRepository repo, {
  int? stationIndex,
  RouteDirection? direction,
  Map<int, List<MetroLink>> metroLinks = const <int, List<MetroLink>>{},
  SameStationRoutesResolver? sameStationResolver,
  void Function(RouteDirection direction, int stationIndex)? onOpenSameStationRoute,
  void Function(int? stationIndex)? onOpenMap,
  Clock clock = const SystemClock(),
  bool Function()? isFavorite,
  int Function()? compareCount,
  bool Function()? isInCompare,
  VoidCallback? onAddToCompare,
  Listenable? refreshListenable,
  VoidCallback? onToggleFavorite,
  VoidCallback? onOpenCompare,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: RouteDetailPage(
        direction: direction ?? _direction(),
        clock: clock,
        getEtaForStops: GetEtaForStops(repo),
        vehicleFetcher: () async => RealtimeSuccess(<Vehicle>[]),
        initialStationIndex: stationIndex,
        metroLinks: metroLinks,
        otherDirection: _direction(),
        sameStationResolver: sameStationResolver,
        onOpenSameStationRoute: onOpenSameStationRoute,
        onSwitchDirection: (Direction _, int? __) {},
        onOpenMap: onOpenMap ?? (int? _) {},
        onOpenInsights: (int? _) {},
        isFavorite: isFavorite,
        compareCount: compareCount,
        isInCompare: isInCompare,
        onAddToCompare: onAddToCompare,
        refreshListenable: refreshListenable,
        onToggleFavorite: onToggleFavorite,
        onOpenCompare: onOpenCompare,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手机宽度保留一份完整线路名，并给起终点留足一行', (tester) async {
    tester.view.physicalSize = const ui.Size(378, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final direction = RouteDirection(
      route: _direction().route,
      direction: Direction.upper,
      stops: const [
        Stop(id: 'a', name: '新添大道南段', position: GeoPoint(26.6, 106.7)),
        Stop(id: 'b', name: '洛平公交枢纽', position: GeoPoint(26.5, 106.7)),
      ],
    );
    await _pump(tester, _ScriptedRepository(), direction: direction, onToggleFavorite: () {});

    final endpoints = find.text('新添大道南段 → 洛平公交枢纽');
    expect(tester.renderObject<RenderParagraph>(endpoints).didExceedMaxLines, isFalse);
    expect(find.widgetWithText(AppBar, '248路'), findsOneWidget);
    expect(find.widgetWithText(AppBar, '248'), findsNothing);
    expect(find.byTooltip('收藏'), findsOneWidget);
  });

  testWidgets('窄屏长线路名只报读一次，单站不拼成从本站到本站', (tester) async {
    tester.view.physicalSize = const ui.Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = '花溪26度定制专线';
    final direction = RouteDirection(
      route: const domain.Route(id: 'custom', name: name, displayName: name),
      direction: Direction.upper,
      stops: [_stop(0)],
    );
    await _pump(tester, _ScriptedRepository(), direction: direction, onToggleFavorite: () {});
    expect(find.descendant(of: find.byType(AppBar), matching: find.text(name)), findsOneWidget);
    expect(find.widgetWithText(AppBar, '站 0'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('线路 $name')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('详情短列表下拉保留候车站和原预测，刷新完成才换数，连续下拉去重', (tester) async {
    final clock = FakeClock();
    final repo = _ScriptedRepository()..answers[1] = _available(1);
    await _pump(tester, repo, stationIndex: 1, clock: clock);
    final gate = Completer<void>();
    repo.gate = gate;
    repo.answers[1] = _available(1, minutes: 9);
    final list = find.byType(ListView).first;
    await tester.drag(list, const Offset(0, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.requested, [1, 1]);
    expect(find.text('站 1 · 第 2 站'), findsOneWidget);
    expect(find.textContaining('6 分钟'), findsWidgets);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('9 分钟'), findsWidgets);
    await tester.drag(list, const Offset(0, 420));
    await tester.pumpAndSettle();
    expect(repo.requested, [1, 1]);
    clock.advance(const Duration(seconds: 4));
    await tester.drag(list, const Offset(0, 420));
    await tester.pumpAndSettle();
    expect(repo.requested, [1, 1, 1]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('退到后台不再轮询，回前台保留候车站且只补刷一次', (WidgetTester tester) async {
    final repo = _ScriptedRepository();
    repo.answers[1] = _available(1);
    await _pump(tester, repo, stationIndex: 1);
    expect(repo.requested, <int>[1]);
    backgroundApp(tester);
    await tester.pump(const Duration(seconds: 45));
    final int backgroundCount = repo.requested.length;
    resumeApp(tester);
    await tester.pump(Duration.zero);
    await tester.pump();
    expect(backgroundCount, 1);
    expect(repo.requested, <int>[1, 1]);
    expect(find.bySemanticsLabel(RegExp('^候车站 站 1')), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('被其它页面覆盖的线路不因前台恢复而轮询，超期返回补刷', (WidgetTester tester) async {
    final repo = _ScriptedRepository();
    repo.answers[1] = _available(1);
    final clock = FakeClock();
    await _pump(tester, repo, stationIndex: 1, clock: clock);
    final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push<void>(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    backgroundApp(tester);
    resumeApp(tester);
    clock.advance(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    expect(repo.requested, <int>[1]);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(repo.requested, <int>[1, 1]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('短暂被覆盖后保持原刷新截止时间，不多查一轮', (WidgetTester tester) async {
    final repo = _ScriptedRepository();
    repo.answers[1] = _available(1);
    final clock = FakeClock();
    await _pump(tester, repo, stationIndex: 1, clock: clock);
    final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push<void>(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    clock.advance(const Duration(seconds: 8));
    await tester.pump(const Duration(seconds: 8));
    navigator.pop();
    await tester.pumpAndSettle();
    expect(repo.requested, <int>[1]);
    await tester.pump(const Duration(seconds: 7));
    expect(repo.requested, <int>[1, 1]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('未选候车站：提示选站，不画「暂无预测」', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo);

    // 文案是 `docs/UI-DESIGN.md` §4.2 的原文：不能显示成「暂无预测」，
    // 也不能拿首站 0 充数（R2）。
    expect(find.text('点选下方站点查看到站预测'), findsOneWidget);
    expect(find.text('暂无预测'), findsNothing);
    expect(repo.requested, isEmpty, reason: '没选站不该打上游');
  });

  // 真机上这块原本是 `BusEmpty`：一个巨大的灰色手掌图标 + 半屏空白，和
  // 车来了/掌上公交的详情页比像没做完。改成一张卡，且必须给出站数 ——
  // 用户下一步要点站，得知道下面有几个站可点。
  testWidgets('未选候车站时是引导卡，并写出总站数', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo);

    expect(find.byType(BusEmpty), findsNothing, reason: '不该用撑满整屏的空态');
    // 夹具是 4 站（`_direction(stops: 4)`）。
    expect(find.textContaining('共 4 站'), findsOneWidget);
  });

  testWidgets('有 ETA 时显示分钟数与站数', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = _available(1, minutes: 6, stopsAway: 3);
    await _pump(tester, repo, stationIndex: 1);

    expect(find.textContaining('6 分钟'), findsWidgets);
    expect(find.textContaining('3 站'), findsWidgets);
  });

  testWidgets('两班上游点预测都保留车号和约数，不显示样本不足', (tester) async {
    final repo = _ScriptedRepository()
      ..answers[1] = StopEta(
        stationIndex: 1,
        availability: EtaAvailability.available,
        estimates: [
          for (final minutes in [0, 7])
            ArrivalEstimate(
              p10: Duration(minutes: minutes),
              p50: Duration(minutes: minutes),
              p90: Duration(minutes: minutes),
              confidence: Confidence.low,
              basis: EtaBasis.upstreamPoint,
              upstreamRaw: minutes,
              computedAt: DateTime(2026, 12, 3, 12),
              busNumber: '0071$minutes',
              stopsAway: minutes == 0 ? 0 : 4,
            ),
        ],
      );
    await _pump(tester, repo, stationIndex: 1);
    for (final text in ['约 1 分钟内', '约 7 分钟', '00710', '00717']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.textContaining('样本不足'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('样本不足')), findsNothing);
  });

  testWidgets('stopsAway 为 null 时不出现「站」占位', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = _available(1, stopsAway: null);
    await _pump(tester, repo, stationIndex: 1);

    expect(find.text('-- 站'), findsNothing);
    expect(find.textContaining('null'), findsNothing);
  });

  testWidgets('未发车与无预测两态文案不互换', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = StopEta(
        stationIndex: 1,
        availability: EtaAvailability.notDeparted,
        estimates: const <ArrivalEstimate>[],
      );
    await _pump(tester, repo, stationIndex: 1);

    expect(find.text('等待发车'), findsOneWidget);
    expect(find.text('车辆尚未从首站发出'), findsOneWidget);
    expect(find.text('暂无预测'), findsNothing);
  });

  testWidgets('noPrediction 不提「等待发车」', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = StopEta(
        stationIndex: 1,
        availability: EtaAvailability.noPrediction,
        estimates: const <ArrivalEstimate>[],
      );
    // 运营时段内（首 06:00 末 21:00，此刻 12:00）。
    await _pump(tester, repo, stationIndex: 1, clock: FakeClock(DateTime(2026, 12, 3, 12)));

    expect(find.text('暂无预测'), findsOneWidget);
    expect(find.text('非运营时间'), findsNothing);
    expect(find.text('等待发车'), findsNothing);
  });

  testWidgets('noPrediction 且已过末班：照掌上公交写「非运营时间」，不写「车辆在途」', (WidgetTester tester) async {
    // 真机 2026-12-13 23:09：末班 21:00 的 100 路被写成了「车辆在途」。
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = StopEta(
        stationIndex: 1,
        availability: EtaAvailability.noPrediction,
        estimates: const <ArrivalEstimate>[],
      );
    await _pump(tester, repo, stationIndex: 1, clock: FakeClock(DateTime(2026, 12, 13, 23, 9)));

    expect(find.text('非运营时间'), findsOneWidget);
    expect(find.text('暂无预测'), findsNothing);
    expect(find.text('车辆在途但无预测数据'), findsNothing);
  });

  testWidgets('noPrediction 且首末班未知：仍写「暂无预测」，不猜「非运营时间」', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = StopEta(
        stationIndex: 1,
        availability: EtaAvailability.noPrediction,
        estimates: const <ArrivalEstimate>[],
      );
    await _pump(
      tester,
      repo,
      stationIndex: 1,
      direction: _direction(first: null, last: null),
      clock: FakeClock(DateTime(2026, 12, 13, 23, 9)),
    );

    expect(find.text('暂无预测'), findsOneWidget);
    expect(find.text('非运营时间'), findsNothing);
    expect(find.text('车辆在途但无预测数据'), findsNothing);
  });

  testWidgets('首末班读的是方向级字段，两端都在才显示', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo);

    expect(find.text('首 06:00'), findsOneWidget);
    expect(find.text('末 21:00'), findsOneWidget);
    expect(find.textContaining('分 '), findsNothing, reason: '单段线路不该画分段提示');
  });

  testWidgets('两段线路必须说出来，否则会被读成全天在跑', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo, direction: _direction(segmentCount: 2));

    expect(find.text('首 06:00'), findsOneWidget);
    expect(find.text('分 2 段'), findsOneWidget);
  });

  testWidgets('首末班缺一端时整条不显示，不留半条', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo, direction: _direction(first: null));

    expect(find.textContaining('首 '), findsNothing);
    expect(find.textContaining('末 '), findsNothing);
    expect(find.textContaining('线路详情'), findsWidgets, reason: '入口仍在，只是不占首末班那条');
  });

  testWidgets('候车站越界：提示重新选择，不显示错误原文', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    // 不给 answers[3] → 上游返回 null。
    await _pump(tester, repo, stationIndex: 3);

    expect(find.text('候车站已变更，请重新选择'), findsOneWidget);
  });

  // 2026-12-13 用户第 ⑥ 条后半段：候车站要能点开下拉换站，学掌上公交
  // 290 路真机上「等车站 ▾」的交互。之前这行是纯静态文字，站多的线只能
  // 靠横向滚轨线找站。
  testWidgets('候车站行可点开全站表，选中项打勾', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = _available(1, minutes: 6, stopsAway: 3);
    await _pump(tester, repo, stationIndex: 1);

    expect(find.text('站 1 · 第 2 站'), findsOneWidget);

    await tester.tap(find.text('站 1 · 第 2 站'));
    await tester.pumpAndSettle();

    expect(find.text('选择候车站'), findsOneWidget);
    // 夹具 4 站，弹层里每一站都在（站序从 1 开始）。
    for (int i = 0; i < 4; i += 1) {
      expect(find.text('站 $i'), findsWidgets, reason: '第 ${i + 1} 站要在表里');
    }
    expect(find.byIcon(Icons.check), findsOneWidget, reason: '当前候车站只有一个勾');
  });

  testWidgets('在弹层里换站会重新取该站 ETA', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..answers[1] = _available(1, minutes: 6, stopsAway: 3)
      ..answers[2] = _available(2, minutes: 9, stopsAway: 5);
    await _pump(tester, repo, stationIndex: 1);

    await tester.tap(find.text('站 1 · 第 2 站'));
    await tester.pumpAndSettle();
    // 弹层里「站 2」是第 3 站。
    await tester.tap(find.text('站 2').last);
    await tester.pumpAndSettle();

    expect(repo.requested, contains(2), reason: '换到索引 2 应重新请求');
    expect(find.text('站 2 · 第 3 站'), findsOneWidget);
    expect(find.textContaining('9 分钟'), findsWidgets);
  });

  testWidgets('站表为空时不开弹层，也不伪造可点', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo, direction: _direction(stops: 0));

    expect(find.text('未选择候车站'), findsOneWidget);
    await tester.tap(find.text('未选择候车站'));
    await tester.pumpAndSettle();

    expect(find.text('选择候车站'), findsNothing);
    expect(repo.requested, isEmpty);
  });

  // 障碍：`docs/PRODUCT.md` P3「零账号」。掌上公交的「下车站」下拉在真机上
  // 直接跳登录页，说明它属于账号功能（换乘/提醒）。本项目不实现它，但要在
  // 测试里钉住这个决定，免得以后又冒出来一个需要登录的入口。
  testWidgets('不做「下车站选择」：没有该入口，也不出现登录字样', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()..answers[1] = _available(1);
    await _pump(tester, repo, stationIndex: 1);

    expect(find.textContaining('下车'), findsNothing);
    expect(find.textContaining('登录'), findsNothing);
  });

  testWidgets('首次拉取失败：可重试卡（无缓存）', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()
      ..failure = Failure.of(ErrorCodes.netOffline);
    await _pump(tester, repo, stationIndex: 1);

    // 标题随严重性变化（netOffline 是 warning），所以断言结构而不是某个档位
    // 的标题字面量：这一页要保证「有可重试的整块错误卡」，不是某个 title。
    expect(find.byType(FailureView), findsOneWidget);
    expect(find.text('重试'), findsWidgets);
    expect(find.text('暂无预测'), findsNothing, reason: '网络失败不得伪装成「无预测」');
  });

  // 2026-12-10：「线路详情」是发车时间 / 到站分析 / 线路概况的**唯一**入口。
  // `docs/UI-DESIGN.md` §4.2 的底部栏不再重复放「分析」格子。
  testWidgets('换站后再点地图，带的是新站序而不是进页时的旧站序', (WidgetTester tester) async {
    // 回归：`onOpenMap` 曾是无参回调，组合根在首次构建时把站序闭包进去，
    // 换站后地图页仍拿旧 `seq`（用户实测：改候车站再打开地图不变化）。
    final _ScriptedRepository repo = _ScriptedRepository();
    final List<int?> opened = <int?>[];
    repo.answers[1] = _available(1, minutes: 6);
    repo.answers[2] = _available(2, minutes: 9);
    await _pump(tester, repo, stationIndex: 1, onOpenMap: opened.add);

    expect(opened, isEmpty);

    // 通过候车站行弹层换到第 3 站。
    await tester.tap(find.text('站 1 · 第 2 站'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('站 2').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('地图'));
    await tester.pumpAndSettle();

    expect(opened, hasLength(1));
    expect(opened.single, 2);
  });

  testWidgets('底部栏是换向/地图/反馈，不重复给分析入口', (WidgetTester tester) async {
    await _pump(tester, _ScriptedRepository());

    expect(find.text('换向'), findsOneWidget);
    expect(find.text('地图'), findsOneWidget);
    expect(find.text('反馈'), findsOneWidget);
    expect(find.text('分析'), findsNothing);
  });

  testWidgets('反馈先确认，取消和系统返回不外跳，确认只打开仓库首页', (tester) async {
    const channel = MethodChannel('puretransit/app');
    final messenger = tester.binding.defaultBinaryMessenger;
    final opened = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'openGitHub');
      opened.add(call.arguments);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _pump(tester, _ScriptedRepository(), stationIndex: 2);
    for (final action in ['取消', '返回', '打开 GitHub']) {
      await tester.tap(find.text('反馈'));
      await tester.pumpAndSettle();
      expect(find.textContaining('浏览器'), findsOneWidget);
      expect(find.textContaining('UNIEPOpep/PureTransit'), findsOneWidget);
      expect(opened, isEmpty);
      if (action == '返回') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.text(action));
      }
      await tester.pumpAndSettle();
      expect(find.text('打开 GitHub'), findsNothing);
      expect(find.byType(RouteDetailPage), findsOneWidget);
    }
    expect(opened, [
      Uri.https(['github', 'com'].join('.'), '/UNIEPOpep/PureTransit').toString(),
    ]);
  });

  testWidgets('浏览器启动失败时留在原页，用户可手动复制地址', (tester) async {
    const channel = MethodChannel('puretransit/app');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'unavailable', message: '不展示的原文');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final writes = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') writes.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _pump(tester, _ScriptedRepository());
    await tester.tap(find.text('反馈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开 GitHub'));
    await tester.pumpAndSettle();
    expect(find.textContaining('不展示的原文'), findsNothing);
    expect(writes, isEmpty);
    await tester.tap(find.text('复制地址'));
    await tester.pumpAndSettle();
    expect(writes, [
      {
        'text': Uri.https(['github', 'com'].join('.'), '/UNIEPOpep/PureTransit').toString(),
      },
    ]);
    expect(find.byType(RouteDetailPage), findsOneWidget);
  });

  testWidgets('线路详情入口仍可点，分析不因底部栏收敛而消失', (WidgetTester tester) async {
    int opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: RouteDetailPage(
          direction: _direction(),
          getEtaForStops: GetEtaForStops(_ScriptedRepository()),
          vehicleFetcher: () async => RealtimeSuccess(<Vehicle>[]),
          otherDirection: _direction(),
          onSwitchDirection: (Direction _, int? __) {},
          onOpenMap: (int? _) {},
          onOpenInsights: (int? _) => opened++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('线路详情'), findsOneWidget);
    await tester.tap(find.text('线路详情'));
    await tester.pump();
    expect(opened, 1);
  });

  // `docs/UI-DESIGN.md` §4.2 的那一行「更多 2 班 ›」：前两班在双栏里，
  // 其余折叠，展开后每行写作 `9 站 · 约 25 分钟 · 车号 xxxx`。
  testWidgets('超过两班时给「更多 N 班」，展开后每班一行', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    repo.answers[0] = StopEta(
      stationIndex: 0,
      availability: EtaAvailability.available,
      estimates: <ArrivalEstimate>[
        _estimate(minutes: 6, stopsAway: 3, bus: 'A1234'),
        _estimate(minutes: 14, stopsAway: 9, bus: '5678'),
        _estimate(minutes: 20, stopsAway: 12, bus: '9999'),
        _estimate(minutes: 25, stopsAway: 15, bus: '4321'),
      ],
    );
    await _pump(tester, repo, stationIndex: 0);

    expect(find.text('更多 2 班'), findsOneWidget);
    expect(find.textContaining('车号 9999'), findsNothing, reason: '收起时不该把后几班铺开');

    await tester.tap(find.text('更多 2 班'));
    await tester.pumpAndSettle();

    expect(find.text('收起'), findsOneWidget);
    expect(find.textContaining('12 站'), findsOneWidget);
    expect(find.textContaining('车号 9999'), findsOneWidget);
    expect(find.textContaining('车号 4321'), findsOneWidget);
  });

  // 用户 2026-12-13 第 5 条：「全部 N 站」块换成「同站其它线路」。
  // 完整站序仍在轨线里（逐字竖排可读），掌上公交也是这么收的（站序列表
  // 在「线路详情」里，不在首页上铺开）。
  testWidgets('候车站下方是同站其它线路块', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()..answers[1] = _available(1);
    await _pump(
      tester,
      repo,
      stationIndex: 1,
      sameStationResolver: (Stop boarding) => <SameStationRoute>[
        SameStationRoute(
          direction: RouteDirection(
            route: const domain.Route(id: 'r2', name: '609路', displayName: '609'),
            direction: Direction.upper,
            stops: <Stop>[_stop(0), _stop(1)],
            firstTime: '06:30',
            lastTime: '21:30',
            segmentCount: 1,
          ),
          stationIndex: 0,
        ),
      ],
    );

    expect(find.text('站 1 · 其它线路'), findsOneWidget);
    expect(find.widgetWithText(BusBadge, '609路'), findsOneWidget);
    // 用户 2026-12-14 第 4 条：「同站线路为什么不写方向？」——同一站台上
    // 202 路的上下行都停，只写徽标的话两行一模一样，用户分不清。
    expect(find.text('往 站 1'), findsOneWidget, reason: '方向取该方向站表末站');
  });

  testWidgets('同站线路块：没选候车站时不渲染', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository();
    await _pump(tester, repo, sameStationResolver: (Stop boarding) => const <SameStationRoute>[]);
    // 标题都带候车站名；没选站时整块不画（`sameStationRoutes == null`）。
    expect(find.textContaining('其它线路'), findsNothing);
  });

  testWidgets('同站其它线路点击进入那条线的详情页', (WidgetTester tester) async {
    RouteDirection? opened;
    int? openedIndex;
    final _ScriptedRepository repo = _ScriptedRepository()..answers[1] = _available(1);
    final RouteDirection other = RouteDirection(
      route: const domain.Route(id: 'r2', name: '609路', displayName: '609'),
      direction: Direction.upper,
      stops: <Stop>[_stop(0), _stop(1)],
      firstTime: '06:30',
      lastTime: '21:30',
      segmentCount: 1,
    );
    await _pump(
      tester,
      repo,
      stationIndex: 1,
      sameStationResolver: (Stop boarding) => <SameStationRoute>[
        SameStationRoute(direction: other, stationIndex: 0),
      ],
      onOpenSameStationRoute: (RouteDirection direction, int stationIndex) {
        opened = direction;
        openedIndex = stationIndex;
      },
    );

    await tester.tap(find.text('609路'));
    await tester.pumpAndSettle();
    expect(identical(opened, other), isTrue);
    expect(openedIndex, 0);
  });

  testWidgets('同站其它线路块不贴屏幕左边缘', (WidgetTester tester) async {
    final _ScriptedRepository repo = _ScriptedRepository()..answers[1] = _available(1);
    await _pump(
      tester,
      repo,
      stationIndex: 1,
      sameStationResolver: (Stop boarding) => <SameStationRoute>[
        SameStationRoute(
          direction: RouteDirection(
            route: const domain.Route(id: 'r2', name: '609路', displayName: '609'),
            direction: Direction.upper,
            stops: <Stop>[_stop(0), _stop(1)],
            firstTime: '06:30',
            lastTime: '21:30',
            segmentCount: 1,
          ),
          stationIndex: 0,
        ),
      ],
    );

    final double left = tester.getTopLeft(find.text('站 1 · 其它线路')).dx;
    expect(left, greaterThanOrEqualTo(AppSpacing.pageHorizontal));
  });

  group('收藏星标与对比入口（用户 2026-12-15 第 1、2 条）', () {
    testWidgets('点星标后图标要翻成实心——收藏状态是现读的回调，不是进页面时的快照', (WidgetTester tester) async {
      bool favorite = false;
      await _pump(
        tester,
        _ScriptedRepository(),
        isFavorite: () => favorite,
        onToggleFavorite: () {
          // 模拟控制器落库后再让页面重建（组合根用它自己的刷新链路，
          // 这里直接改状态 + 触发一次重建即可复现真机上「点了不翻」）。
          favorite = true;
          (tester.state(find.byType(RouteDetailPage)) as dynamic).setState(() {});
        },
      );

      expect(find.byIcon(Icons.star_border), findsOneWidget);

      await tester.tap(find.byIcon(Icons.star_border));
      await tester.pump();

      expect(find.byIcon(Icons.star), findsOneWidget, reason: '点过之后必须是实心星');
      expect(find.byIcon(Icons.star_border), findsNothing);
    });

    testWidgets('已经收藏的线路进来就是实心星，语义是「取消收藏」', (WidgetTester tester) async {
      await _pump(
        tester,
        _ScriptedRepository(),
        isFavorite: () => true,
        // 星标只在宿主给了回调时才渲染（否则是个点不动的图标）。
        onToggleFavorite: () {},
      );

      expect(find.byIcon(Icons.star), findsOneWidget);
      expect(find.byTooltip('取消收藏'), findsOneWidget);
    });

    testWidgets('没有收藏能力时（宿主没传回调）不画星标，也不画点不动的图标', (WidgetTester tester) async {
      await _pump(tester, _ScriptedRepository());

      expect(find.byIcon(Icons.star_border), findsNothing);
      expect(find.byIcon(Icons.star), findsNothing);
    });

    testWidgets('加入不跳页，按钮和计数同步变化，移除或回滚后可再加', (tester) async {
      final member = ValueNotifier(false);
      addTearDown(member.dispose);
      await _pump(
        tester,
        _ScriptedRepository(),
        compareCount: () => member.value ? 3 : 2,
        isInCompare: () => member.value,
        onAddToCompare: () => member.value = true,
        refreshListenable: member,
        onOpenCompare: () => fail('加入时不应跳走'),
      );
      final button = find.widgetWithText(BusRowAction, '对比');
      expect(find.text('对比 2 条'), findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      expect(find.text('对比 3 条'), findsOneWidget);
      final joined = find.widgetWithText(BusRowAction, '已在对比');
      expect(joined, findsOneWidget);
      expect(tester.widget<BusRowAction>(joined).onPressed, isNull);

      member.value = false;
      await tester.pump();
      expect(find.text('对比 2 条'), findsOneWidget);
      expect(tester.widget<BusRowAction>(button).onPressed, isNotNull);
    });

    testWidgets('对比条数现读：从 0 变 2 时入口自己出现，不需要重新进页面', (WidgetTester tester) async {
      int count = 0;
      await _pump(tester, _ScriptedRepository(), compareCount: () => count, onOpenCompare: () {});
      expect(find.textContaining('查看对比'), findsNothing);

      count = 2;
      (tester.state(find.byType(RouteDetailPage)) as dynamic).setState(() {});
      await tester.pump();

      expect(find.text('对比 2 条'), findsOneWidget);
      expect(find.text('查看对比'), findsOneWidget);
    });
  });
}
