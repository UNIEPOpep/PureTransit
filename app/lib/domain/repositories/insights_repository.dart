// 历史统计的读取端口（`docs/UI-DESIGN.md` §4.5）。
//
// 纯 Dart 接口：实现放在 `data/local/insights_dao.dart`。页面只认这个端口，
// 不 import drift（AGENTS.md R3）。
library;

import '../entities/route_direction_key.dart';
import '../entities/route_insights.dart';

abstract interface class InsightsRepository {
  /// 读一条线路方向的历史统计。
  ///
  /// 返回 `RouteInsights` 而不是 `RouteInsights?`：**「这个包没带统计」
  /// 本身是一条可展示的事实**（页面要写「当前离线统计包未包含此项数据」），
  /// 不该让调用方把 null 猜成读取失败。
  Future<RouteInsights> insightsFor(RouteDirectionKey directionKey);
}
