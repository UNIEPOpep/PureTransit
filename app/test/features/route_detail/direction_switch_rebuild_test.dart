/// 换向之后**页面自己**要换成新方向（`docs/UI-DESIGN.md` §4.2）。
///
/// 为什么单独一份：`direction_switch_wiring_test.dart` 只断言「回调拿到的
/// 是哪个方向、哪个站序」—— 它把 `onSwitchDirection` 换成一个记录器，页面
/// 本身没变，所以**看不见「回调被调用但页面没换」**。
///
/// 真机现场（2026-12-11）：248 路点「换向」，页头变成「新添大道南段 → 洛平
/// 公交枢纽」、首班从 06:00 变 06:30，但下面的轨线和「全部 44 站」还是
/// 洛平公交枢纽开头的原方向站表。根因是 `_RouteDetailPageState._controller`
/// 是 `late final`，只在 `initState` 里按 `widget.direction` 建一次；
/// go_router 换 query 时复用了同一个 State。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/features/route_detail/route_detail_page.dart';
import 'package:puretransit/features/shared/route/route_rail.dart';

/// 什么都不给的 ETA 仓库：这组测试只关心站表，不关心到站时间。
final class _EmptyEta implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async => null;
}

RouteDirection _direction(List<Stop> stops, {Direction direction = Direction.upper}) {
  return RouteDirection(
    route: const domain.Route(id: 'r1', name: '248路', displayName: '248'),
    direction: direction,
    stops: stops,
  );
}

Stop _stop(String id, String name, {double metersNorth = 0}) {
  // 纬度 1 度 ≈ 111.32 km，所以米数除以 111320 就是纬度增量。
  return Stop(id: id, name: name, position: GeoPoint(26.58 + metersNorth / 111320.0, 106.71));
}

void main() {
  testWidgets('新方向恰好也是同一站序时，不沿用旧方向手动拖出的滚动位置', (tester) async {
    final stops = [for (int i = 0; i < 30; i++) _stop('$i', '站$i')];
    Future<void> show(Direction direction) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RouteDetailPage(
            direction: _direction(
              direction == Direction.upper ? stops : stops.reversed.toList(),
              direction: direction,
            ),
            initialStationIndex: 12,
            getEtaForStops: GetEtaForStops(_EmptyEta()),
            vehicleFetcher: () async => RealtimeSuccess(<Vehicle>[]),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(Direction.upper);
    final rail = find.byType(RouteRail);
    final station = find.byKey(railStationColumnKey(12));
    await tester.drag(rail, const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(station).dx, isNot(closeTo(tester.getCenter(rail).dx, 1)));
    await show(Direction.down);
    expect(tester.getCenter(station).dx, closeTo(tester.getCenter(rail).dx, 0.5));
  });

  testWidgets('换向后轨线与站表跟着换成新方向的', (WidgetTester tester) async {
    final RouteDirection upper = _direction(<Stop>[_stop('a', '洛平公交枢纽'), _stop('b', '明珠大道')]);
    final RouteDirection down = _direction(<Stop>[
      _stop('y', '新添大道南段'),
      _stop('z', '轨道茶店站'),
      _stop('w', '洛平公交枢纽'),
    ], direction: Direction.down);

    // 用一个可变的方向源模拟「外面换了 query，页面被复用」：
    // 先把上层 widget 的 direction 换成 down，再让页面自己响应。
    late StateSetter setOuter;
    RouteDirection current = upper;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            setOuter = setState;
            return RouteDetailPage(
              // key 固定：模拟 go_router 复用同一个 State，而不是重建。
              key: const ValueKey<String>('route-detail'),
              direction: current,
              getEtaForStops: GetEtaForStops(_EmptyEta()),
              vehicleFetcher: () async => RealtimeSuccess(<Vehicle>[]),
              otherDirection: current == upper ? down : upper,
              onSwitchDirection: (Direction direction, int? index) {
                // 真实接线里这里会 `_go(...)` 换路由；测试里直接把
                // 上层喂给页面的方向换掉，等价于「新方向数据到了」。
                setOuter(() => current = direction == Direction.down ? down : upper);
              },
              onOpenMap: (int? _) {},
              onOpenInsights: (int? _) {},
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 换向之前：站表是原方向。轨线站名是逐字竖排（2026-12-12 用户需求），
    // 整名不再以一个 Text 存在，改查字素与页头方向（upper 终点站=明珠大道）。
    expect(find.text('洛'), findsWidgets, reason: '原方向首站的首字要在轨线上');
    expect(find.textContaining('明珠大道'), findsWidgets, reason: '页头方向是原方向终点站');

    await tester.tap(find.widgetWithText(BusRowAction, '换向'));
    await tester.pumpAndSettle();

    // 换向之后：页头变成新方向终点站；轨线竖排里新方向独有的「茶」字要出现
    //（「轨道茶店站」只在 down 方向出现）；原方向独有的「明」字不能还在
    // 竖排里 —— 它只在 upper 方向出现（页头那处「明珠大道」也随方向换掉了）。
    expect(find.textContaining('新添大道南段'), findsWidgets, reason: '页头应变成新方向终点站');
    expect(find.text('茶'), findsWidgets, reason: '新方向独有的站要出现（竖排字素）');
    expect(find.text('明'), findsNothing, reason: '站表必须是新方向的，不能还是旧方向');
  });
}
