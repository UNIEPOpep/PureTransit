/// 站点详情迷你地图的交互（`docs/UI-DESIGN.md` §4.4）。
///
/// 真机现场（2026-12-11）：160dp 的迷你地图完全不能动 —— 拖不动、缩不了、
/// 点不开。用户想看清「这几个站台到底怎么摆的」时没有任何办法，只能退出去
/// 走别的入口。
///
/// 设计上要同时满足两件互相拉扯的事：
/// 1. **能缩放**：两指捏合放大，看清站台相对位置；
/// 2. **不能抢列表的滚动**：它与线路列表同处一个纵向滚动视图，单指拖动
///    如果被地图吃掉，用户往下滑想多看两条线路时列表纹丝不动。
///
/// 解法是把两种手势分开：单指拖动留给列表（地图关掉 `drag`），两指捏合
/// 归地图（保留 `pinchZoom`），再给一个点按入口进全屏地图（那里四个方向
/// 随便拖）。这样「能放大」和「列表还能滚」不再互斥。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/stop/stop_mini_map.dart';

Stop _stop(String id, String name, {double metersNorth = 0}) =>
    Stop(id: id, name: name, position: GeoPoint(26.58 + metersNorth / 111320, 106.71));

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

/// 取出迷你地图内部 `FlutterMap` 实际使用的交互标志。
///
/// 断言「哪个 flag 开着」而不是「能不能拖动」：手势是否真的生效要靠真机，
/// 但「单指拖动有没有被关掉」是纯配置，能在这里钉死。
int? _flags(WidgetTester tester) {
  final Finder map = find.byType(FlutterMap);
  if (map.evaluate().isEmpty) return null;
  final FlutterMap widget = tester.widget<FlutterMap>(map);
  return widget.options.interactionOptions.flags;
}

void main() {
  group('迷你地图手势', () {
    testWidgets('保留两指缩放，关掉单指拖动（不抢列表滚动）', (WidgetTester tester) async {
      await _pump(
        tester,
        StopMiniMap(stops: <Stop>[_stop('a', '明珠大道')], focusedStopId: 'a', hasKeyOverride: true),
      );

      final int? flags = _flags(tester);
      expect(flags, isNotNull, reason: '迷你地图应该真的建出了 FlutterMap');
      expect(flags! & InteractiveFlag.pinchZoom, isNonZero, reason: '两指捏合要能放大，否则用户看不清站台怎么摆');
      expect(flags & InteractiveFlag.drag, 0, reason: '单指拖动必须留给外层列表，否则往下滑列表时地图跟着跑');
    });

    testWidgets('不启用旋转：上北下南对公交场景不能丢', (WidgetTester tester) async {
      await _pump(
        tester,
        StopMiniMap(stops: <Stop>[_stop('a', '明珠大道')], focusedStopId: 'a', hasKeyOverride: true),
      );

      expect(_flags(tester)! & InteractiveFlag.rotate, 0);
    });

    testWidgets('没有 key 时不建地图，也不报错', (WidgetTester tester) async {
      await _pump(
        tester,
        StopMiniMap(stops: <Stop>[_stop('a', '明珠大道')], focusedStopId: 'a', hasKeyOverride: false),
      );

      expect(_flags(tester), isNull, reason: '没有天地图 key 时不该有瓦片层');
    });
  });

  group('全屏入口', () {
    testWidgets('给了 onExpand 就画出「全屏」按钮', (WidgetTester tester) async {
      await _pump(
        tester,
        StopMiniMap(
          stops: <Stop>[_stop('a', '明珠大道')],
          focusedStopId: 'a',
          hasKeyOverride: true,
          onExpand: () {},
        ),
      );

      expect(find.byTooltip('全屏地图'), findsOneWidget);
    });

    testWidgets('没给 onExpand 就不画按钮（点了没反应比没有更糟）', (WidgetTester tester) async {
      await _pump(
        tester,
        StopMiniMap(stops: <Stop>[_stop('a', '明珠大道')], focusedStopId: 'a', hasKeyOverride: true),
      );

      expect(find.byTooltip('全屏地图'), findsNothing);
    });

    testWidgets('点「全屏」触发回调', (WidgetTester tester) async {
      int taps = 0;
      await _pump(
        tester,
        StopMiniMap(
          stops: <Stop>[_stop('a', '明珠大道')],
          focusedStopId: 'a',
          hasKeyOverride: true,
          onExpand: () => taps += 1,
        ),
      );

      await tester.tap(find.byTooltip('全屏地图'));
      await tester.pump();

      expect(taps, 1);
    });
  });
}
