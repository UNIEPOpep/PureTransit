// 统计页的读取端口（`docs/ai/TASKS.md` T5.3）。
//
// 为什么单开一个端口而不是给 `InsightsRepository` 加方法：`InsightsRepository`
// 是「按线路方向查详情」，一次一条；统计页要的是**全量列表**（哪些线路有统计、
// 覆盖率是多少）。逐条查会变成「按目录条数发 N 次全表扫描」，而列表页要的是
// 一次聚合读。两个问题不同，端口也分开 —— 详情页不必被迫实现列表方法，反之亦然。
//
// 纯 Dart 接口：实现放在 `data/local/stats_dao.dart`（R3）。
library;

import '../entities/stats_overview.dart';

abstract interface class StatsRepository {
  /// 读统计总览（生效包版本、覆盖区间、全部有统计的线路方向行）。
  ///
  /// 返回 `StatsOverview` 而不是可空：**「这个包不含统计数据」是一条可展示的
  /// 事实**（`coverage == null`，页面写整页文案），不该让调用方把 null 猜成
  /// 读取失败（R2）。真的读失败抛 `Failure`。
  Future<StatsOverview> overview();
}
