/// 多线路选择与共站高亮的控制器。
///
/// 规则见 `docs/ai/TASKS.md` T2.2、`docs/MAP.md` §4.1 – §4.5、`docs/ARCHITECTURE.md` §2.4。
///
/// 分三件事，且**都不碰 Widget**：
/// 1. 持有当前选择（[RouteSelection]）与可选线路清单；
/// 2. 复算配色（[RouteLayerManager.assignColors]）与共站 / 共线段；
/// 3. 把「用户想加第 6 条」这类拒绝留成 [lastRejection]，供 UI 展示。
///
/// 用 `ChangeNotifier` 而不是 Riverpod provider：`docs/ai/TASKS.md` §2 明确要求
/// 「用 `ChangeNotifier` 而不是 `StatefulWidget` 的 `State` 管定时器」，本项目
/// 现有 `VehicleRefreshController` 也是同款。Riverpod 的代码生成
/// （`docs/adr/0009-state-riverpod.md`）需要 `build_runner`，本机沙箱跑不了，
/// 所以这一层先按现有约定落地，不引入生成步骤。
///
/// 不 import `data/`（AGENTS.md R3）：线路数据由组合根（或调用方）通过
/// [available] 注入，本文件只认 `domain/` 实体。
library;

import 'package:flutter/foundation.dart';

import '../../core/error/failure.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/shared_segment.dart';
import '../../domain/entities/shared_stop.dart';
import '../shared/map/layers/route_layer_manager.dart';
import 'route_selection.dart';

/// 多线路 UI 的选择 + 派生数据控制器。
final class MultiRouteController extends ChangeNotifier {
  /// [available] 是可供选择的全部线路方向（含上下行），顺序即选择器里的展示顺序。
  ///
  /// 可以为空：T2.2 只做 UI，线路数据的加载是后续任务（`docs/ai/TASKS.md` §3）。
  /// 空清单时控制器一切正常，只是没得选。
  MultiRouteController({
    List<RouteDirection> available = const <RouteDirection>[],
    RouteLayerManager? manager,
  }) : _available = List<RouteDirection>.unmodifiable(available),
       _manager = manager ?? RouteLayerManager();

  List<RouteDirection> _available;
  final RouteLayerManager _manager;
  RouteSelection _selection = const RouteSelection.empty();
  RouteColorAssignment? _colors;
  List<SharedStop> _sharedStops = const <SharedStop>[];
  List<SharedSegment> _sharedSegments = const <SharedSegment>[];
  Failure? _lastRejection;

  /// 可供选择的线路方向（只读）。
  List<RouteDirection> get available => _available;

  /// 替换可选线路清单（线路目录从本地库异步读上来之后调用）。
  ///
  /// 构造时拿到的是空清单：`MapPage` 在 `initState` 里建这个控制器，而目录
  /// 要等数据库打开 + 查完三张表才拿得到。所以这里必须支持后补。
  ///
  /// **不碰当前选择**：用户已经选中的线路不会因为目录刷新而消失。若某条已选
  /// 线路在新目录里不存在（静态包换版后线路被删），保留它 —— 它带着完整的
  /// 站序，画得出来；把它从选择里悄悄删掉会让用户觉得「刚才点的怎么没了」。
  void replaceAvailable(List<RouteDirection> routes) {
    _available = List<RouteDirection>.unmodifiable(routes);
    notifyListeners();
  }

  /// 当前选择。
  RouteSelection get selection => _selection;

  /// 当前配色分派结果；未选任何线路时为 `null`（没有颜色可分派）。
  RouteColorAssignment? get colors => _colors;

  /// 至少两条选中线路共用的站点（`docs/MAP.md` §4.4）。一条都没选时为空。
  List<SharedStop> get sharedStops => _sharedStops;

  /// 至少两条选中线路同向连续共用的站段。
  List<SharedSegment> get sharedSegments => _sharedSegments;

  /// 最近一次被拒绝的加线请求（目前只有 `INPUT_TOO_MANY_ROUTES`）。
  ///
  /// **UI 必须展示它**：`docs/ai/TASKS.md` T2.2 的原文是「超 5 条时提示
  /// `INPUT_TOO_MANY_ROUTES`，不静默丢弃」。调用 [clearRejection] 消掉。
  Failure? get lastRejection => _lastRejection;

  /// 是否已达选择上限（UI 可据此把未选项置灰）。
  bool get isFull => _selection.isFull;

  /// 某条线路方向当前是否被选中。
  bool isSelected(String routeKey) => _selection.containsKey(routeKey);

  /// 选中 / 取消选中一条线路方向。
  ///
  /// 已满时抛出的 [Failure] 会被就地接住并存入 [lastRejection] 后
  /// `notifyListeners()`——这里**故意不再往外抛**：点击回调里抛异常没人接住会
  /// 直接崩到 FlutterError，而用户真正需要的是看到那句「最多同时显示 5 条线路」。
  /// 需要自己处理错误的调用方请直接用 `selection.add`。
  void toggle(RouteDirection route) {
    try {
      _apply(_selection.toggle(route));
    } on Failure catch (failure) {
      _lastRejection = failure;
      notifyListeners();
    }
  }

  /// 清空选择（同时清掉未展示的拒绝信息）。
  void clearSelection() {
    _lastRejection = null;
    _apply(const RouteSelection.empty());
  }

  /// 消掉 [lastRejection]（提示已被用户看过或自动消失时调用）。
  void clearRejection() {
    if (_lastRejection == null) return;
    _lastRejection = null;
    notifyListeners();
  }

  /// 线路站表可能已随静态包更新，清掉管理器里按线路组合缓存的共站结果。
  ///
  /// 调它之后本控制器会立即复算一次，避免缓存清了而界面上还是旧共站。
  void invalidateRouteData() {
    _manager.clearCache();
    _recompute();
    notifyListeners();
  }

  /// 落新选择、复算派生数据、通知监听者。**只在 [toggle] 成功路径与
  /// [clearSelection] 里调用**，所以不需要 try/catch：条数超限在 [toggle]
  /// 之前就已由 [RouteSelection] 拦下。
  void _apply(RouteSelection selection) {
    _selection = selection;
    _recompute();
    notifyListeners();
  }

  void _recompute() {
    if (_selection.isEmpty) {
      _colors = null;
      _sharedStops = const <SharedStop>[];
      _sharedSegments = const <SharedSegment>[];
      return;
    }
    // 选择上限与配色表槽位数当前相等（routeSelectMaxCount == routeMaxCount），
    // 所以 assignColors 的 checkRouteCount 不会在这里抛。将来若两者不再相等，
    // 这里会抛 Failure —— 那是需要立刻发现的配置错误，不该被吞掉（R10）。
    _colors = _manager.assignColors(_selection.items);
    _sharedStops = _manager.computeSharedStops(_selection.items);
    _sharedSegments = _manager.computeSharedSegments(_selection.items);
  }
}
