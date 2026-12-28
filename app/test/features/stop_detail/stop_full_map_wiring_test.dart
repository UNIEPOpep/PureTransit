// 站点详情 → 全屏地图的接线（`docs/UI-DESIGN.md` §4.4）。
//
// 迷你地图手势的规则在 `stop_mini_map_gesture_test.dart` 里钉；这里钉的是
// 「详情页真的把全屏入口接上了」—— 那一步漏掉的话，迷你地图上会出现一个
// 点了没反应的按钮。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/features/stop_detail/stop_detail_lines.dart';
import 'package:puretransit/features/shared/stop/stop_full_map.dart';
import 'package:puretransit/features/stop_detail/stop_detail_page.dart';

Stop _stop(String id, String name, {double metersNorth = 0}) =>
    Stop(id: id, name: name, position: GeoPoint(26.58 + metersNorth / 111320, 106.71));

RouteDirection _direction(List<Stop> stops) => RouteDirection(
  route: const domain.Route(id: 'r1', name: '248路', displayName: '248'),
  direction: Direction.upper,
  stops: stops,
);

ArrivalEstimate _estimate() => ArrivalEstimate(
  p10: const Duration(minutes: 4),
  p50: const Duration(minutes: 6),
  p90: const Duration(minutes: 8),
  confidence: Confidence.high,
  basis: EtaBasis.upstreamPoint,
  computedAt: DateTime(2026, 12, 11, 12),
  stopsAway: 2,
  busNumber: 'A1234',
);

final class _Repo implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async => StopEta(
    stationIndex: stationIndex,
    availability: EtaAvailability.available,
    estimates: <ArrivalEstimate>[_estimate()],
  );
}

void main() {
  testWidgets('详情页的迷你地图带「全屏地图」按钮，点开进全屏页', (WidgetTester tester) async {
    final Stop main = _stop('s248', '明珠大道');
    final Stop sibling = _stop('s202', '明珠大道', metersNorth: 4);
    final List<RouteDirection> catalog = <RouteDirection>[
      _direction(<Stop>[main]),
      _direction(<Stop>[sibling]),
    ];
    final StopDetailTarget target = resolveStopDetailTarget(
      catalog,
      stopId: 's248',
      alsoStopIds: const <String>['s202'],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StopDetailPage(
          target: target,
          getEtaForStops: GetEtaForStops(_Repo()),
          hasMapKeyOverride: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('全屏地图'), findsOneWidget);

    await tester.tap(find.byTooltip('全屏地图'));
    await tester.pumpAndSettle();

    expect(find.byType(StopFullMapPage), findsOneWidget);
    // 全屏页的标题是焦点站站名。
    expect(find.text('明珠大道'), findsWidgets);

    // 卸载，避免 `FlutterMap` 的定时器留在测试末尾。
    await tester.pumpWidget(const SizedBox());
  });
}
