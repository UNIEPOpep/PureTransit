// 对比列表的状态：最多 5 条，隐藏不等于移除。
//
// 为什么上限放在这里而不是页面里：上限是**数据规则**（`docs/UI-DESIGN.md`
// §4.1「最多 5 条」），页面只负责在满了以后不给「添加」入口。放在页面里会出现
// 「首页说不能加、站点页还能加」的裂缝 —— 两边各有各的 5。
//
// 为什么这里不直接碰网络：对比只是「选了哪几条」，地图上画线由 MapPage 自己
// 用已有线路数据画。控制器只维护选择集，避免 UI 状态与请求状态纠缠。

import 'package:flutter/foundation.dart';

import '../../core/error/failure.dart';
import '../../domain/entities/compare_route.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/policies/compare_limit.dart';
import '../../domain/repositories/compare_repository.dart';

// 上限本身住在 `domain/policies/compare_limit.dart`：站点详情的对比选择
// 也要用它，而那是另一个 feature，不能 import 本控制器（R3 跨 feature）。
// 这里 re-export 一次，原有的 `import 'compare_controller.dart'` 调用点
// 不必改。
export '../../domain/policies/compare_limit.dart' show maxCompareRoutes;

/// 添加结果。用枚举而不是 `bool`：调用方要能区分「已经在了」与「满了」，
/// 两者的提示文案完全不同。
enum CompareAddResult {
  /// 新加进去了。
  added,

  /// 已经在这条了（不做任何改动）。
  duplicate,

  /// 已经 5 条，没加。
  full,

  /// 写入失败，已回滚。
  failed,
}

/// 对比列表的读写与顺序维护。
final class CompareController extends ChangeNotifier {
  CompareController({required CompareRepository repository}) : _repository = repository;

  final CompareRepository _repository;

  List<CompareRoute> _routes = const <CompareRoute>[];
  bool _loading = false;
  bool _hasLoaded = false;
  bool _disposed = false;
  Failure? _lastFailure;

  /// 当前对比条目，按槽位升序。
  List<CompareRoute> get routes => _routes;

  /// 参与地图绘制的条目（隐藏的已剔除）。
  List<CompareRoute> get visibleRoutes =>
      _routes.where((CompareRoute route) => route.visible).toList(growable: false);

  bool get loading => _loading;

  /// 是否已经尝试读过一次（成功或失败都算）。见 `FavoritesController.hasLoaded`
  /// 的同类注释：没读过就把「空」说成「没有」是 R2。
  bool get hasLoaded => _hasLoaded;

  bool get isFull => _routes.length >= maxCompareRoutes;

  Failure? get lastFailure => _lastFailure;

  /// 某条路线是否在对比里。
  bool contains(RouteDirectionKey key) => _routes.any((CompareRoute route) => route.key == key);

  /// 读全部条目。读失败不清空已有列表（理由同 `FavoritesController.load`）。
  Future<void> load() async {
    _loading = true;
    _lastFailure = null;
    _notify();
    try {
      _routes = _sorted(await _repository.listAll());
      _hasLoaded = true;
    } on Failure catch (failure) {
      _lastFailure = failure;
      _hasLoaded = true;
      _loading = false;
      _notify();
      return;
    }
    _loading = false;
    _notify();
  }

  /// 目录入口也识别原名保存的旧条目。判重必须等排在前面的写入结束。
  Future<CompareAddResult> addDirection(RouteDirection line) => _insert(
    CompareRoute(routeId: line.route.id, direction: line.direction, slot: 0),
    line: line,
  );

  Future<CompareAddResult> add(CompareRoute route) => _insert(route);

  /// 添加与撤销共用容量检查；没有指定恢复位置时，按执行时的表长追加。
  Future<CompareAddResult> _insert(CompareRoute route, {RouteDirection? line, int? index}) {
    return _serialize(() async {
      final exists = line == null
          ? contains(route.key)
          : CompareRoute.findFor(_routes, line) != null;
      if (exists) return CompareAddResult.duplicate;
      if (isFull) return CompareAddResult.full;
      final next = [..._routes];
      next.insert(index?.clamp(0, next.length) ?? next.length, route);
      final saved = await _persist(_renumbered(next));
      return saved ? CompareAddResult.added : CompareAddResult.failed;
    });
  }

  /// 切换可见性（👁）。刻意不删除：隐藏的那条还要占着槽位与颜色，
  /// 否则用户再点一次「显示」时颜色已经变了。
  Future<void> toggleVisible(RouteDirectionKey key) {
    return _serialize(() async {
      final int index = _indexOf(key);
      if (index < 0) return;
      final List<CompareRoute> next = <CompareRoute>[..._routes];
      next[index] = next[index].copyWith(visible: !next[index].visible);
      await _persist(next);
    });
  }

  /// 移除一条，并把剩余条目重新编号成 0..n-1。
  ///
  /// 对比表与收藏不同：收藏允许留空隙（拖动重排成本），对比只有 5 条，
  /// 留空隙会让「加一条」时的 `length` 算出重复槽位。
  Future<bool> remove(RouteDirectionKey key) {
    return _serialize(() async {
      final int index = _indexOf(key);
      if (index < 0) return false;
      final List<CompareRoute> next = <CompareRoute>[..._routes]..removeAt(index);
      return _persist(_renumbered(next));
    });
  }

  /// 清空。
  Future<void> clear() {
    return _serialize(() async {
      if (_routes.isEmpty) return;
      await _persist(const <CompareRoute>[]);
    });
  }

  /// 撤销时恢复原位，期间若已满则不能挤掉其它条目。
  Future<CompareAddResult> restore(CompareRoute route, int index) => _insert(route, index: index);

  /// 整表重排（拖动结束后一次落盘）。
  Future<void> reorder(List<CompareRoute> ordered) {
    return _serialize(() => _persist(_renumbered(ordered)));
  }

  /// 把所有列表变更串行化：后一个操作要等前一个的落盘（成功或失败）结束
  /// 才开始读当前状态。
  ///
  /// 为什么不并行乐观更新：两个并发的 `replaceAll` 在数据库里按到达顺序
  /// 执行，而失败回滚只能看到各自开始时的 `previous`。若较早的写入失败、
  /// 较晚的写入已成功，回滚会把内存退回到更早的状态，而数据库里是较晚的
  /// 状态 —— 界面与持久化分离，下次重载内容又会变。串行化后每个操作都
  /// 基于上一个操作的最终状态，失败只回滚自己那一版。
  Future<T> _serialize<T>(Future<T> Function() action) {
    final Future<T> result = _queue.then((_) => action());
    // 队列尾只关心「上一个结束了」，不关心成功失败；吞掉错误免得一个失败
    // 的 `then` 让后面的操作永远不开始。失败由 `result` 本身带给调用方。
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _queue = Future<void>.value();

  Future<bool> _persist(List<CompareRoute> next) async {
    final List<CompareRoute> previous = _routes;
    _routes = _sorted(next);
    _lastFailure = null;
    _notify();
    try {
      await _repository.replaceAll(_routes);
      return true;
    } on Failure catch (failure) {
      // 每次写入只回滚自己的变更，返回本次结果，不能让下一次写入覆盖反馈。
      _routes = previous;
      _lastFailure = failure;
      _notify();
      return false;
    }
  }

  int _indexOf(RouteDirectionKey key) =>
      _routes.indexWhere((CompareRoute route) => route.key == key);

  static List<CompareRoute> _sorted(List<CompareRoute> routes) {
    final List<CompareRoute> copy = <CompareRoute>[...routes]
      ..sort((CompareRoute a, CompareRoute b) {
        final int bySlot = a.slot.compareTo(b.slot);
        if (bySlot != 0) return bySlot;
        final int byTime = a.addedAtMs.compareTo(b.addedAtMs);
        if (byTime != 0) return byTime;
        return a.routeId.compareTo(b.routeId);
      });
    return List<CompareRoute>.unmodifiable(copy);
  }

  static List<CompareRoute> _renumbered(List<CompareRoute> routes) {
    final List<CompareRoute> next = <CompareRoute>[];
    for (var i = 0; i < routes.length; i += 1) {
      next.add(routes[i].copyWith(slot: i));
    }
    return next;
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
