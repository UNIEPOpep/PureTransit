// 换向时页面到底带不带站序（`docs/UI-DESIGN.md` §4.2、§8 第 8 步验收）。
//
// 纯函数的匹配规则在 `direction_switch_test.dart` 里钉；这里钉的是页面接线：
// 证据充分才带索引、证据不足弹选层并且用户可以点、找不到站时只换方向。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/features/route_detail/route_detail_page.dart';

const GeoPoint _base = GeoPoint(26.6, 106.7);

GeoPoint _at(double metersNorth) =>
    GeoPoint(_base.latitude + metersNorth / 111320, _base.longitude);

Stop _stop(String id, String name, {double metersNorth = 0}) =>
    Stop(id: id, name: name, position: _at(metersNorth));

/// 上游没给坐标时的占位 `(0, 0)`（`docs/DATA-CONTRACT.md` §6.1）。
Stop _stopAtZero(String id, String name) =>
    Stop(id: id, name: name, position: const GeoPoint(0, 0));

RouteDirection _direction(List<Stop> stops, {Direction direction = Direction.upper}) =>
    RouteDirection(
      route: const domain.Route(id: 'r1', name: '248路', displayName: '248'),
      direction: direction,
      stops: stops,
    );

ArrivalEstimate _estimate() => ArrivalEstimate(
  p10: const Duration(minutes: 4),
  p50: const Duration(minutes: 6),
  p90: const Duration(minutes: 8),
  confidence: Confidence.high,
  basis: EtaBasis.upstreamPoint,
  computedAt: DateTime(2026, 12, 3, 12),
  stopsAway: 2,
  busNumber: 'A1234',
);

StopEta _available(int index) => StopEta(
  stationIndex: index,
  availability: EtaAvailability.available,
  estimates: <ArrivalEstimate>[_estimate()],
);

final class _Repo implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async => _available(stationIndex);
}

/// 记录页面交出去的 `(方向, 站序)`。
///
/// 必须用对象而不是局部变量：选层是异步的，返回局部变量的值拿到的永远是
/// 点选之前那一刻的 `null`（闭包捕获的是变量，但 `return result` 返回的是值）。
final class _Recorder {
  final List<(Direction, int?)> calls = <(Direction, int?)>[];

  (Direction, int?)? get last => calls.isEmpty ? null : calls.last;
}

/// 打开页面并点一次「换向」，记录页面交给外面的 `(方向, 站序)`。
Future<_Recorder> _switch(
  WidgetTester tester, {
  required RouteDirection from,
  required RouteDirection? to,
  int? boarding,
}) async {
  final _Recorder recorder = _Recorder();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: RouteDetailPage(
        direction: from,
        getEtaForStops: GetEtaForStops(_Repo()),
        vehicleFetcher: () async => RealtimeSuccess(<Vehicle>[]),
        initialStationIndex: boarding,
        otherDirection: to,
        onSwitchDirection: (Direction direction, int? index) =>
            recorder.calls.add((direction, index)),
        onOpenMap: (int? _) {},
        onOpenInsights: (int? _) {},
      ),
    ),
  );
  await tester.pumpAndSettle();

  // 底部栏的「换向」按钮。
  await tester.tap(find.widgetWithText(BusRowAction, '换向'));
  await tester.pumpAndSettle();
  return recorder;
}

void main() {
  testWidgets('唯一同名站且很近：直接换向并把对侧站序带过去', (WidgetTester tester) async {
    final _Recorder recorder = await _switch(
      tester,
      from: _direction(<Stop>[_stop('a', '大十字'), _stop('b', '甲站', metersNorth: 900)]),
      to: _direction(<Stop>[
        _stop('x', '起点'),
        _stop('y', '大十字', metersNorth: 20),
        _stop('z', '终点', metersNorth: 1800),
      ], direction: Direction.down),
      boarding: 0,
    );

    expect(recorder.last, isNotNull);
    expect(recorder.last!.$1, Direction.down);
    expect(recorder.last!.$2, 1, reason: '反方向里「大十字」在索引 1');
  });

  testWidgets('同名多候选：弹选层，点哪条就带哪条的站序', (WidgetTester tester) async {
    final _Recorder recorder = await _switch(
      tester,
      from: _direction(<Stop>[_stop('a', '头桥')]),
      to: _direction(<Stop>[
        _stop('x', '头桥', metersNorth: 40),
        _stop('y', '头桥', metersNorth: 120),
      ], direction: Direction.down),
      boarding: 0,
    );

    // 还没选，所以没有结果；选层里两条候选都在。
    expect(recorder.calls, isEmpty);
    expect(find.text('反方向要停哪一站？'), findsOneWidget);
    expect(find.textContaining('不止一个同名站'), findsOneWidget);

    await tester.tap(find.text('第 2 站'));
    await tester.pumpAndSettle();

    expect(recorder.last, isNotNull);
    expect(recorder.last!.$2, 1);
  });

  testWidgets('反向不经过本站：只换方向，不带站序', (WidgetTester tester) async {
    final _Recorder recorder = await _switch(
      tester,
      // 当前站缺坐标 → 无法按坐标兜底，才是真的「没有对侧站」。
      from: _direction(<Stop>[_stopAtZero('a', '甲站')]),
      to: _direction(<Stop>[_stop('x', '乙站', metersNorth: 2000)], direction: Direction.down),
      boarding: 0,
    );

    expect(recorder.last, isNotNull);
    expect(recorder.last!.$1, Direction.down);
    expect(recorder.last!.$2, isNull);
  });

  testWidgets('没有反方向时按钮置灰，不假装能换', (WidgetTester tester) async {
    (Direction, int?)? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: RouteDetailPage(
          direction: _direction(<Stop>[_stop('a', '甲站')]),
          getEtaForStops: GetEtaForStops(_Repo()),
          vehicleFetcher: () async => RealtimeSuccess(<Vehicle>[]),
          onSwitchDirection: (Direction direction, int? index) => result = (direction, index),
          onOpenMap: (int? _) {},
          onOpenInsights: (int? _) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 底部栏按钮是 `BusRowAction`（导航栏动作），不是 `BusButton`（页面按钮）。
    final BusRowAction button = tester.widget<BusRowAction>(
      find.widgetWithText(BusRowAction, '换向'),
    );
    expect(button.onPressed, isNull);
    expect(result, isNull);
  });

  testWidgets('还没选候车站时换向不带站序', (WidgetTester tester) async {
    final _Recorder recorder = await _switch(
      tester,
      from: _direction(<Stop>[_stop('a', '甲站')]),
      to: _direction(<Stop>[_stop('x', '甲站')], direction: Direction.down),
    );

    expect(recorder.last, isNotNull);
    expect(recorder.last!.$2, isNull);
  });

  testWidgets('按坐标兜底选站时提示「已选最近站」', (WidgetTester tester) async {
    final _Recorder recorder = await _switch(
      tester,
      from: _direction(<Stop>[_stop('a', '甲站')]),
      to: _direction(<Stop>[_stop('x', '乙站', metersNorth: 300)], direction: Direction.down),
      boarding: 0,
    );

    expect(recorder.last, isNotNull);
    expect(recorder.last!.$2, 0);
    expect(find.text('已选最近站'), findsOneWidget);
  });
}
