/// 多线路图层的管理：配色分派、共站与共线段计算。
///
/// 规则见 `docs/MAP.md` §4.2 – §4.5；分层见 `docs/ARCHITECTURE.md` §2.4
/// （`features/map/` 的职责含 `RouteLayerManager`）。
///
/// 本类只做两件事，都不碰 Widget：
/// 1. 把 `routeId` 映射到稳定颜色，并处理「两条线撞色」；
/// 2. 转调 `domain/policies/shared_routes.dart` 算共站 / 共线段，顺带缓存。
///
/// 纯逻辑部分**不在本文件**：配色表在 `route_palette.dart`（纯 Dart），
/// 共站规则在 `domain/policies/shared_routes.dart`（纯 Dart）。这样做是因为
/// 本文件要 `Color`（`dart:ui`），纯 Dart VM 起不来；拆开后那两部分能被
/// `package:test` 直接覆盖，本文件只剩「整数 -> Color」这类无逻辑的适配。
library;

import 'package:flutter/material.dart';

import '../../../../core/error/error_codes.dart';
import '../../../../core/error/failure.dart';
import '../../../../domain/entities/route_direction.dart';
import '../../../../domain/entities/shared_segment.dart';
import '../../../../domain/entities/shared_stop.dart';
import '../../../../domain/policies/shared_routes.dart' as policies;
import 'route_palette.dart';

/// 一条线路在图例里的条目。
///
/// [collided] 为真表示这条线路的颜色与另一条撞了、已改用深色变体，图例**必须**
/// 标出线路号（`docs/MAP.md` §4.3 的冲突处理）。`collided` 只描述「颜色不够
/// 用」这个事实，不表示数据有问题。
final class RouteLegendEntry {
  const RouteLegendEntry({
    required this.routeKey,
    required this.label,
    required this.color,
    required this.collided,
  });

  /// 线路方向键，形如 `3路/upper`（`RouteDirection.key`）。
  final String routeKey;

  /// 图例文字，用 `Route.displayName`（如 `3`），不是带上游前缀的原文。
  final String label;

  /// 本条线路的线条颜色。
  final Color color;

  /// 颜色是否与更早的线路撞了（撞了才用深色变体）。
  final bool collided;

  @override
  String toString() => 'RouteLegendEntry($routeKey, $label, collided: $collided)';
}

/// 一次配色分派的结果：查询表 + 图例。
final class RouteColorAssignment {
  RouteColorAssignment({required Map<String, Color> colors, required List<RouteLegendEntry> legend})
    : _colors = Map<String, Color>.unmodifiable(colors),
      legend = List<RouteLegendEntry>.unmodifiable(legend);

  final Map<String, Color> _colors;

  /// 图例，按传入线路的顺序。
  final List<RouteLegendEntry> legend;

  /// 取某条线路方向的颜色；未参与本次分派时返回 `null`。
  Color? colorOf(String routeKey) => _colors[routeKey];

  /// 是否有线路撞色（决定图例是否需要标线路号）。
  bool get hasCollision => legend.any((entry) => entry.collided);
}

/// 线路图层管理器。无状态之外只持有两个缓存，可安全地在多个会话里复用。
final class RouteLayerManager {
  RouteLayerManager();

  /// 最多同时显示的线路数（`docs/MAP.md` §4.2）。
  ///
  /// 超出的处理见 [checkRouteCount]：抛 [Failure]，**不静默丢弃**——悄悄只画
  /// 前 5 条会让用户以为第 6 条没有车。
  static const int maxRoutes = routeMaxCount;

  /// 单条线路的线条颜色（不处理撞色，用于单线场景与车辆标记）。
  ///
  /// 同一 `routeId` 永远返回同一颜色，跨会话、跨进程、跨 SDK 版本都一致
  /// （`docs/MAP.md` §4.3）。撞色处理只在 [assignColors] 里做，因为撞不撞
  /// 取决于「这次一起显示了哪几条」。
  Color colorFor(String routeId) => Color(colorValueFor(routeId));

  /// 检查线路数是否超限，超了就抛 [Failure]（`ErrorCodes.inputTooManyRoutes`）。
  ///
  /// 抛而不是返回 `null`：调用方若忘了处理，`null` 会一路传下去变成「画了 0 条
  /// 线」；抛异常会在开发期立刻暴露。库内已有同款先例（`RateLimiter` 冷却期
  /// 直接抛 `Failure`）。
  void checkRouteCount(int count) {
    if (count > maxRoutes) {
      throw Failure.of(ErrorCodes.inputTooManyRoutes);
    }
  }

  /// 为一起显示的一组线路分派颜色，并给出图例。
  ///
  /// 撞色的判定单元是 **`routeId`**，不是线路方向：3 路上行与 3 路下行属于同一
  /// 条线路，理当同色，不算撞色。只有两个**不同** `routeId` 落到同一个配色索引
  /// 时，后到的才改用深色变体。
  ///
  /// 深色变体只有一档：若三条不同线路撞到同一索引，第 3 条仍用深色，此时颜色
  /// 已无法区分，只能靠图例文字——所以 [RouteLegendEntry.collided] 会让图例
  /// 强制标出线路号，UI 不得省掉。
  RouteColorAssignment assignColors(List<RouteDirection> routes) {
    checkRouteCount(routes.length);

    // 撞色判定是纯整数逻辑，放在 route_palette.dart 里，这样纯 Dart VM 也能
    // 覆盖它（本文件要 Color，`package:test` 在沙箱里起不来）。
    final slots = assignColorSlots(routes.map((route) => route.route.id));

    final colors = <String, Color>{};
    final legend = <RouteLegendEntry>[];
    for (final route in routes) {
      final slot = slots[route.route.id];
      if (slot == null) {
        // assignColorSlots 对每个传入的 routeId 都产出槽位，正常不会到这里。
        // 真到了说明两处逻辑不同步，宁可炸也不画一条没有颜色的线（R10）。
        throw StateError('配色槽位缺失：${route.route.id}');
      }
      final color = Color(slot.argb);
      colors[route.key] = color;
      legend.add(
        RouteLegendEntry(
          routeKey: route.key,
          label: route.route.displayName,
          color: color,
          collided: slot.usedDarkVariant,
        ),
      );
    }

    return RouteColorAssignment(colors: colors, legend: legend);
  }

  /// 在至少两条选中线路中都出现的站点（`docs/MAP.md` §4.4）。
  ///
  /// 结果与「画了几条线」无关，必须独立渲染一次，否则同一个共站会被画 N 次
  /// （`docs/MAP.md` §4.1）。
  List<SharedStop> computeSharedStops(List<RouteDirection> routes) {
    checkRouteCount(routes.length);
    final key = _cacheKey(routes);
    final cached = _stopCache[key];
    if (cached != null) return cached;
    final result = policies.computeSharedStops(routes);
    _remember(_stopCache, key, result);
    return result;
  }

  /// 至少两条线路同向连续共用的站段（`docs/MAP.md` §4.4）。
  List<SharedSegment> computeSharedSegments(List<RouteDirection> routes) {
    checkRouteCount(routes.length);
    final key = _cacheKey(routes);
    final cached = _segmentCache[key];
    if (cached != null) return cached;
    final result = policies.computeSharedSegments(routes);
    _remember(_segmentCache, key, result);
    return result;
  }

  /// 清空缓存。线路的站序可能随静态包更新而变化，调用方拿到新站表后要清一次。
  void clearCache() {
    _stopCache.clear();
    _segmentCache.clear();
  }

  // ---------------------------------------------------------------------------
  // 缓存
  // ---------------------------------------------------------------------------

  /// 缓存上限。共站计算是 O(线路数 × 站数²) 的，但组合数不会大到需要 LRU；
  /// 超过就直接整个清掉——用户一次最多选 5 条线，重建的代价远小于维护 LRU 的
  /// 复杂度（`docs/MAP.md` §4.5 要求 5 条 × 30 站 < 10 ms）。
  static const int _maxCacheEntries = 16;

  final Map<String, List<SharedStop>> _stopCache = <String, List<SharedStop>>{};
  final Map<String, List<SharedSegment>> _segmentCache = <String, List<SharedSegment>>{};

  /// 缓存键：线路方向键 + 每条的站数 + 首末站 id。
  ///
  /// 只用「线路组合」当键是不够的：静态包换版后同一条线的站表会变，而
  /// `(route.name, direction)` 不变，那样会拿到上一次的共站结果。加上站数与
  /// 首末站 id 是廉价的一致性探测——它不能证明中间没变，但能挡住整段替换、
  /// 站数增减、线路改道这几类最常见的变动；真要不漏，得在换包时调
  /// [clearCache]（静态包加载侧本来就知道自己换了包）。
  String _cacheKey(List<RouteDirection> routes) {
    final buffer = StringBuffer();
    for (final route in routes) {
      buffer
        ..write(route.key)
        ..write('|')
        ..write(route.stops.length)
        ..write('|');
      if (route.stops.isNotEmpty) {
        buffer
          ..write(route.stops.first.id)
          ..write('~')
          ..write(route.stops.last.id);
      }
      buffer.write(';');
    }
    return buffer.toString();
  }

  void _remember<T>(Map<String, List<T>> cache, String key, List<T> value) {
    if (cache.length >= _maxCacheEntries) cache.clear();
    cache[key] = List<T>.unmodifiable(value);
  }
}
