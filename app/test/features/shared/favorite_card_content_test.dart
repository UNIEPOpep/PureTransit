// 收藏卡文案的纯函数测试。`docs/UI-DESIGN.md` §4.1「收藏卡」。
//
// 重点是三件事分开（AGENTS.md R2）：
//   1. 索引里查不到起终点  ≠ 写「方向未知」占位（不显示那一行）；
//   2. 用户没选候车站      ≠ 站序是 1；
//   3. 有站序但静态包查不到站名 ≠ 不写站序。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/route/favorite_card_content.dart';
import 'package:puretransit/features/shared/route/terminus_index.dart';
import 'package:test/test.dart';

RouteDirection _direction({
  required String id,
  required String name,
  required Direction direction,
  required List<String> stops,
}) => RouteDirection(
  route: Route(id: id, name: name, displayName: name.replaceAll('路', '')),
  direction: direction,
  stops: <Stop>[
    for (int i = 0; i < stops.length; i++)
      Stop(
        id: '$id-${direction.name}-$i',
        name: stops[i],
        position: GeoPoint(26.5 + i * 0.01, 106.6),
      ),
  ],
);

Favorite _favorite({
  FavoriteKind kind = FavoriteKind.direction,
  String targetId = 'r248',
  Direction? direction = Direction.upper,
  int? stationSequence,
  String displayName = '248路',
}) => Favorite(
  id: 1,
  key: FavoriteKey(
    kind: kind,
    targetId: targetId,
    direction: direction,
    stationSequence: stationSequence,
  ),
  displayName: displayName,
  createdAt: DateTime.utc(2026, 12, 9),
);

TerminusIndex _index() => TerminusIndex(<RouteDirection>[
  _direction(
    id: 'r248',
    name: '248路',
    direction: Direction.upper,
    stops: <String>['龙洞堡客站', '市一医', '明珠大道', '宾阳大道（中）'],
  ),
]);

void main() {
  group('favoriteCardContent：方向收藏', () {
    test('起终点按「起点 → 终点」写，站名与站序一起给', () {
      final FavoriteCardContent content = favoriteCardContent(
        _favorite(stationSequence: 3),
        termini: _index(),
      );

      expect(content.title, '248路');
      expect(content.endpoints, '龙洞堡客站 → 宾阳大道（中）');
      expect(content.station, '明珠大道 · 第 3 站');
    });

    test('没选候车站时写「未选择候车站」，不写「第 1 站」', () {
      final FavoriteCardContent content = favoriteCardContent(_favorite(), termini: _index());

      // 这一行整个不出现（有单独的动作提示行），也不写「第 1 站」：
      // 站序是 1 基，null ≠ 1，拿首站顶替就是在编用户的选择（R2）。
      expect(content.station, isNull);
      expect(favoriteNotLinkedHint(_favorite()), '点击选择候车站');
    });

    test('有站序但索引查不到站名时仍写站序，不吞掉它', () {
      // 静态包换版后站序还在、站表对不上：用户确实选了第 5 站，
      // 把这条信息整个抹掉比只写「第 5 站」更糟。
      final FavoriteCardContent content = favoriteCardContent(
        _favorite(stationSequence: 5),
        termini: _index(),
      );

      expect(content.station, '第 5 站');
    });

    test('索引查不到这条线时不起终点，也不写「方向未知」占位', () {
      final FavoriteCardContent content = favoriteCardContent(
        _favorite(targetId: 'r999'),
        termini: _index(),
      );

      expect(content.endpoints, isNull);
      // 不显示那一行 ≠ 显示「方向未知」：卡片里没有这行的位置。
      expect(content.station, isNull);
    });

    test('宿主没有线路数据时仍写用户选过的站序', () {
      // 站序来自收藏记录本身，不依赖静态包；没有索引只影响站名与起终点。
      final FavoriteCardContent content = favoriteCardContent(_favorite(stationSequence: 2));

      expect(content.endpoints, isNull);
      expect(content.station, '第 2 站');
    });
  });

  group('favoriteCardContent：整线收藏', () {
    test('没有方向时只有标题，起终点与候车站都不写', () {
      final FavoriteCardContent content = favoriteCardContent(
        _favorite(kind: FavoriteKind.route, direction: null),
        termini: _index(),
      );

      expect(content.title, '248路');
      // 整线收藏不问「哪一站」：写了候车站会让人以为下次打开还需要选。
      expect(content.endpoints, isNull);
      expect(content.station, isNull);
      // 整线收藏能补的是方向。
      expect(favoriteNotLinkedHint(_favorite(kind: FavoriteKind.route, direction: null)), '点击选择方向');
    });
  });

  group('favoriteDirectionLabel：紧凑行的方向兜底', () {
    test('查到终点站时写「方向 X」', () {
      expect(favoriteDirectionLabel(_favorite(), termini: _index()), '方向 宾阳大道（中）');
    });

    test('查不到时写「方向未知」，不拿另一方向顶替', () {
      expect(favoriteDirectionLabel(_favorite(targetId: 'r999'), termini: _index()), '方向未知');
    });

    test('没有方向时返回空串（调用方据此不画这一行）', () {
      expect(favoriteDirectionLabel(_favorite(kind: FavoriteKind.route, direction: null)), '');
    });
  });
}
