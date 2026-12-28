// 线路分析页的状态（`docs/UI-DESIGN.md` §4.5）。
//
// 设计规定「静态统计只在进入页面时读一次」（§4.2 的刷新节奏表）：统计是
// 离线包的快照，不会在页面停留期间变化，按秒轮询只会白耗 IO 与电量。
// 所以这里没有 `RefreshScheduler`，只有一个一次性 `load()` 与失败重试。
library;

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../core/error/failure.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/route_insights.dart';
import '../../domain/repositories/insights_repository.dart';

/// 线路分析页控制器。
final class RouteInsightsController extends ChangeNotifier {
  RouteInsightsController({
    required RouteDirectionKey directionKey,
    required InsightsRepository repository,
  }) : _directionKey = directionKey,
       _repository = repository;

  final RouteDirectionKey _directionKey;
  final InsightsRepository _repository;

  RouteInsights? _insights;
  Failure? _failure;
  bool _loading = false;
  bool _hasLoaded = false;
  bool _disposed = false;

  RouteDirectionKey get directionKey => _directionKey;

  /// 读到的统计。`null` 表示还没读到（加载中或失败），不是「没有统计」——
  /// 后者是一个 `RouteInsights` 实例，只是各区块为空。
  RouteInsights? get insights => _insights;

  Failure? get failure => _failure;

  bool get loading => _loading;

  /// 是否尝试过读一次（成功或失败都算）。
  bool get hasLoaded => _hasLoaded;

  /// 读一次。重复调用是幂等的：已有结果时不再重读（统计不会变）。
  Future<void> load({bool force = false}) async {
    if (_disposed || (_hasLoaded && !force)) {
      return;
    }
    _loading = true;
    _failure = null;
    _notify();
    try {
      final RouteInsights result = await _repository.insightsFor(_directionKey);
      _insights = result;
      _failure = null;
    } on Failure catch (failure) {
      // 读失败**不清空**已有结果：上一次读到的统计仍然有效，清空会让
      // 页面看起来像「这条线路没有统计」（R2）。
      _failure = failure;
    } finally {
      _loading = false;
      _hasLoaded = true;
      _notify();
    }
  }

  /// 失败重试。
  Future<void> retry() => load(force: true);

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
