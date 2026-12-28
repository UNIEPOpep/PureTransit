// 对比表的读写接口。
//
// 放在 domain 是为了让 `features/compare/` 只依赖接口（AGENTS.md R3：
// features 不得 import data 的具体实现），Drift 细节留在 `data/local/`。
library;

import '../entities/compare_route.dart';
import '../entities/route_direction_key.dart';

/// `compare_entries` 表的读写。
///
/// 全部方法失败时抛 `Failure`，**不**返回空列表冒充「没有对比」（R2）。
abstract interface class CompareRepository {
  /// 全部条目，按 `slot` 升序（同槽位按加入时间、再按 id 兜底）。
  Future<List<CompareRoute>> listAll();

  /// 整表覆盖写入（拖动重排 / 清空后一次性落盘，单事务）。
  Future<void> replaceAll(List<CompareRoute> routes);

  /// 单条写入或更新（按 routeId + direction 幂等）。
  Future<void> upsert(CompareRoute route);

  /// 移除一条；不存在时是幂等空操作。
  Future<void> remove(RouteDirectionKey key);

  /// 清空。
  Future<void> clear();
}
