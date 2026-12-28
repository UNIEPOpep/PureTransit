// 首页收藏行：未关联候车站时的动作提示不得用 ETA 大字阶。
//
// 2026-12-17 真机测试发现：收藏了一条没选候车站的方向，
// 首页那一行把「点击选择候车站」画成了整行最响的一句，把「贵阳北站②站台
// → 洛平…」挤成省略号。原因是 `FavoriteFeedTile` 对 `eta.primary` 一律用
// `context.type.etaInline`（给分钟数用的大字阶）。
//
// 这里钉住「提示用小字、分钟数用大字」这条分工。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:puretransit/features/home/favorite_feed_tile.dart';

/// 一条方向收藏：只有方向，站序为 null（还没选候车站）。
Favorite _unlinked() => Favorite(
  id: 1,
  key: const FavoriteKey(kind: FavoriteKind.direction, targetId: 'r1', direction: Direction.upper),
  displayName: 'B267',
  createdAt: DateTime(2026, 12, 17),
  sortOrder: 0,
);

Future<void> _pump(WidgetTester tester, {required FavoriteEtaState state}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: FavoriteFeedTile(favorite: _unlinked(), state: state, onTap: () {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('首页收藏行：提示与分钟数用不同字阶', () {
    testWidgets('未选候车站时写「点击选择候车站」，且用 caption 小字而不是 ETA 大字阶', (WidgetTester tester) async {
      await _pump(tester, state: const FavoriteEtaNotLinked());

      final Finder hint = find.text('点击选择候车站');
      expect(hint, findsOneWidget);

      final BuildContext context = tester.element(hint);
      final TextStyle caption = context.type.caption;
      final TextStyle etaInline = context.type.etaInline;

      final Text widget = tester.widget<Text>(hint);
      expect(widget.style?.fontSize, caption.fontSize, reason: '提示文案走小字，跟「8 分钟」那种数字不是一回事');
      expect(widget.style?.fontSize, isNot(etaInline.fontSize));
    });

    testWidgets('有预测时分钟数仍然用 ETA 大字阶', (WidgetTester tester) async {
      await _pump(tester, state: FavoriteEtaFailed(Failure.of(ErrorCodes.netTimeout)));

      final Finder text = find.text('取不到实时数据');
      expect(text, findsOneWidget);

      final BuildContext context = tester.element(text);
      expect(tester.widget<Text>(text).style?.fontSize, context.type.etaInline.fontSize);
    });
  });
}
