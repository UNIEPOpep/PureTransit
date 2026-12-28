// `resolveRouteDetailTarget` 的边界：线路不存在、方向不存在、双向齐全、
// routeId 用兜底名。这些判断决定页面是「未找到线路」还是照常渲染，
// 所以每条都单独锁住。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/route_detail/route_detail_target.dart';

RouteDirection _direction({
  required String id,
  required String name,
  required Direction direction,
  bool idIsFallback = false,
}) {
  return RouteDirection(
    route: Route(id: id, name: name, displayName: name, idIsFallback: idIsFallback),
    direction: direction,
    stops: const <Stop>[],
  );
}

void main() {
  final RouteDirection up = _direction(id: 'r248', name: '248路', direction: Direction.upper);
  final RouteDirection down = _direction(id: 'r248', name: '248路', direction: Direction.down);
  final RouteDirection oneWay = _direction(id: 'r9', name: '9路', direction: Direction.upper);
  final RouteDirection fallbackId = _direction(
    id: '3路',
    name: '3路',
    direction: Direction.upper,
    idIsFallback: true,
  );

  test('双向齐全时按 dir 选方向，并给出反向', () {
    final RouteDetailTarget? target = resolveRouteDetailTarget(
      <RouteDirection>[up, down],
      routeId: 'r248',
      direction: Direction.down,
    );

    expect(target, isNotNull);
    expect(target!.direction, same(down));
    expect(target.other, same(up));
    expect(target.directionAdjusted, isFalse);
  });

  test('包里只有单向：退回该方向并标记 directionAdjusted', () {
    final RouteDetailTarget? target = resolveRouteDetailTarget(
      <RouteDirection>[oneWay],
      routeId: 'r9',
      direction: Direction.down,
    );

    expect(target, isNotNull);
    expect(target!.direction, same(oneWay));
    expect(target.other, isNull, reason: '反向不存在时不能编一个出来');
    expect(target.directionAdjusted, isTrue, reason: 'URL 要的是 down，让页面能说清');
  });

  test('线路不存在时返回 null，不拿其它线路顶替', () {
    expect(
      resolveRouteDetailTarget(
        <RouteDirection>[up, down],
        routeId: 'r999',
        direction: Direction.upper,
      ),
      isNull,
    );
  });

  test('空 routeId 直接 null（不误匹配任何线路）', () {
    expect(
      resolveRouteDetailTarget(<RouteDirection>[up], routeId: '', direction: Direction.upper),
      isNull,
    );
  });

  test('routeId 用兜底线路名时仍能解析', () {
    final RouteDetailTarget? target = resolveRouteDetailTarget(
      <RouteDirection>[fallbackId],
      routeId: '3路',
      direction: Direction.upper,
    );

    expect(target, isNotNull);
    expect(target!.direction, same(fallbackId));
  });

  test('反向只取另一方向，不把同方向第二个候选当反向', () {
    final RouteDirection duplicateUpper = _direction(
      id: 'r248',
      name: '248路',
      direction: Direction.upper,
    );

    final RouteDetailTarget? target = resolveRouteDetailTarget(
      <RouteDirection>[up, duplicateUpper],
      routeId: 'r248',
      direction: Direction.upper,
    );

    expect(target!.direction, same(up));
    expect(target.other, isNull);
  });
}
