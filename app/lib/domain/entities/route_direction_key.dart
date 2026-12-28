// 线路方向的稳定标识。
//
// 纯 Dart 值对象，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
//
// 为什么需要它：`docs/ETA.md` §5.1 的 `EtaRepository.estimatesFor` 只接受
// `RouteDirectionKey`，不接受整个 `RouteDirection`（后者带整条站序，把它当键传进
// 仓储既浪费又容易被误用成「按对象引用比较」）。而 `RouteDirection` 本身又没有
// `routeId`（上游可能不给，见 `route.dart` 的 `idIsFallback`），所以键只能由
// `(线路名, 方向)` 组成。
//
// 与 `RouteDirection.key` 的关系：两者产出同一个字符串。`value` 的实现刻意与
// `RouteDirection.key` 逐字符一致（`'${route.name}/${direction.name}'`），
// 并有测试断言二者相等 —— 若哪天改了其中一处而忘了另一处，测试会立刻失败。

import 'direction.dart';
import 'route_direction.dart';

/// 一条线路的一个方向。
///
/// 唯一性来自 `(routeName, direction)`，不含 `routeId`：上游 `routeId` 可能缺失，
/// 而上下行是两个独立实体（`docs/DATA-CONTRACT.md` §2.6）。
final class RouteDirectionKey {
  const RouteDirectionKey({required this.routeName, required this.direction});

  /// 从已解析的方向对象取键。
  ///
  /// 注意 `RouteDirection.route.name` 是带「路」的原名，**不是** `displayName`
  /// （`displayName` 只用于展示，见 `route.dart`）。
  factory RouteDirectionKey.of(RouteDirection routeDirection) =>
      RouteDirectionKey(routeName: routeDirection.route.name, direction: routeDirection.direction);

  /// 线路名，带「路」后缀，等于上游 `LINENAME` 请求值。
  final String routeName;

  /// 方向。`Direction.upper` 对应上游 `DIRECTION == "1"`，不代表地理方向。
  final Direction direction;

  /// 与 [RouteDirection.key] 完全一致的字符串形式。
  String get value => '$routeName/${direction.name}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteDirectionKey && other.routeName == routeName && other.direction == direction);

  @override
  int get hashCode => Object.hash(routeName, direction);

  @override
  String toString() => 'RouteDirectionKey($value)';
}
