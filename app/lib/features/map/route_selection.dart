/// 多线路选择规则：最多同时选 5 条，超限时**报错而不是丢掉第 6 条**。
///
/// 规则见 `docs/ai/TASKS.md` T2.2 与 `docs/MAP.md` §4.2：
///
/// > 超 5 条时提示 `INPUT_TOO_MANY_ROUTES`，不静默丢弃。
///
/// 「不静默丢弃」是这一层存在的唯一理由。如果选择器只是
/// `routes.take(5)`，用户点第 6 条线时地图上什么都不会发生，他会以为那条线
/// 没有车或者 App 卡了——这是 R2「不得把未知包装成已知」的另一面：**不得把
/// 拒绝包装成无事发生**。
///
/// 本文件是纯 Dart：不 import `flutter/*`，也不 import 任何要 `dart:ui` 的东西，
/// 所以能被 `package:test` 在纯 Dart VM 里直接覆盖（同 `route_palette.dart`）。
/// 颜色与共站计算不在这里，分别在 `route_palette.dart` 与
/// `domain/policies/shared_routes.dart`。
library;

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/route_direction.dart';
import '../shared/map/layers/route_palette.dart';

/// 最多同时选中/显示的线路数。
///
/// 值与 [routeMaxCount] 相同：配色表只有 5 个槽位，页面上也不可能同时看清
/// 更多条线。这里另起一个名字是因为「配色槽位数」和「选择上限」是两回事，
/// 将来若配色表扩到 8 色而仍只让选 5 条，改这里即可。
/// `test/features/map/route_selection_test.dart` 断言两者当前相等。
const int routeSelectMaxCount = routeMaxCount;

/// 一组**一起显示**的线路方向选择。不可变；每次增删返回新实例。
///
/// 身份是 [RouteDirection.key]（形如 `3路/upper`），不是对象身份：同一条线
/// 的上行与下行是两个选择项（站序不同、折线不同），但配色只看 `routeId`。
final class RouteSelection {
  /// 空选择。
  const RouteSelection.empty() : _items = const <RouteDirection>[], maxCount = routeSelectMaxCount;

  const RouteSelection._(this._items, this.maxCount);

  /// 从一组线路方向构造，按传入顺序去重（重复的 `key` 只留第一个）。
  ///
  /// 超过 [maxCount] 条时抛 [Failure]（`ErrorCodes.inputTooManyRoutes`），
  /// 与逐个 [add] 的行为一致——批量构造同样不允许静默截断。
  factory RouteSelection.of(Iterable<RouteDirection> routes, {int maxCount = routeSelectMaxCount}) {
    final items = <RouteDirection>[];
    final seen = <String>{};
    for (final route in routes) {
      if (!seen.add(route.key)) continue;
      if (items.length >= maxCount) {
        throw Failure.of(ErrorCodes.inputTooManyRoutes);
      }
      items.add(route);
    }
    return RouteSelection._(List<RouteDirection>.unmodifiable(items), maxCount);
  }

  /// 已选中的线路方向，顺序即用户选取顺序（也决定配色「谁先占坑」）。
  final List<RouteDirection> _items;

  /// 本实例的上限。正常恒为 [routeSelectMaxCount]，可配只是为了测试边界。
  final int maxCount;

  /// 已选中的线路方向（只读）。
  List<RouteDirection> get items => _items;

  /// 已选中线路方向的键，顺序同 [items]。
  List<String> get keys => <String>[for (final route in _items) route.key];

  /// 已选条数。
  int get length => _items.length;

  /// 还能再选几条。
  int get remaining => maxCount - length;

  /// 是否已达上限。
  bool get isFull => _items.length >= maxCount;

  /// 是否一条都没选。
  bool get isEmpty => _items.isEmpty;

  /// 是否至少选了一条。
  ///
  /// 与 [isEmpty] 并存而不是只留一个：调用处 `if (selection.isNotEmpty)` 比
  /// `if (!selection.isEmpty)` 读起来少一层取反，`main.dart` 与
  /// `route_selector.dart` 都用正面写法。
  bool get isNotEmpty => _items.isNotEmpty;

  /// 是否已选中同一线路方向（按 [RouteDirection.key] 比较）。
  bool containsKey(String key) {
    for (final route in _items) {
      if (route.key == key) return true;
    }
    return false;
  }

  /// 是否已选中该线路方向。
  bool contains(RouteDirection route) => containsKey(route.key);

  /// 加一条。已选中的返回自身（幂等，重复点同一条线不该报错）。
  ///
  /// 已满时抛 [Failure]（`ErrorCodes.inputTooManyRoutes`），**不返回被截断的
  /// 结果、也不丢掉这次请求**——调用方必须把这条 `Failure` 展示给用户。
  RouteSelection add(RouteDirection route) {
    if (containsKey(route.key)) return this;
    if (isFull) throw Failure.of(ErrorCodes.inputTooManyRoutes);
    return RouteSelection._(
      List<RouteDirection>.unmodifiable(<RouteDirection>[..._items, route]),
      maxCount,
    );
  }

  /// 去掉一条。未选中的返回自身（幂等）。
  RouteSelection remove(String key) {
    if (!containsKey(key)) return this;
    return RouteSelection._(
      List<RouteDirection>.unmodifiable(<RouteDirection>[
        for (final route in _items)
          if (route.key != key) route,
      ]),
      maxCount,
    );
  }

  /// 选中则去掉，未选中则加上。
  ///
  /// 已满且要加时抛 [Failure]——同 [add]，不静默失败。
  RouteSelection toggle(RouteDirection route) =>
      containsKey(route.key) ? remove(route.key) : add(route);

  /// 清空。
  RouteSelection clear() => isEmpty ? this : RouteSelection._(const <RouteDirection>[], maxCount);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RouteSelection) return false;
    if (other.maxCount != maxCount) return false;
    if (other._items.length != _items.length) return false;
    for (var i = 0; i < _items.length; i++) {
      if (other._items[i].key != _items[i].key) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(maxCount, Object.hashAll(keys));

  /// 不含站表内容，只报键与计数（`docs/ERRORS.md` §4.3：日志不塞大对象）。
  @override
  String toString() => 'RouteSelection(${_items.length}/$maxCount: ${keys.join(', ')})';
}
