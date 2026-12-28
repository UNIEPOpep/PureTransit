// 统计页的状态（`docs/ai/TASKS.md` T5.3）。
//
// 统计是离线包的快照，页面停留期间不会变，所以没有轮询，只有一个一次性
// `load()` 与失败重试（与 `RouteInsightsController` 同一取舍）。
library;

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../core/error/failure.dart';
import '../../domain/entities/stats_overview.dart';
import '../../domain/repositories/stats_repository.dart';

/// 统计页控制器。
final class StatsController extends ChangeNotifier {
  StatsController({required StatsRepository repository}) : _repository = repository;

  final StatsRepository _repository;

  StatsOverview? _overview;
  Failure? _failure;
  bool _loading = false;
  bool _hasLoaded = false;
  bool _disposed = false;

  /// 读到的总览。`null` 表示还没读到（加载中或失败）。
  StatsOverview? get overview => _overview;

  Failure? get failure => _failure;

  bool get loading => _loading;

  bool get hasLoaded => _hasLoaded;

  /// 读一次总览。已经读过且未 [force] 时直接返回，避免重复查询。
  Future<void> load({bool force = false}) async {
    if (_loading || (_hasLoaded && !force)) {
      return;
    }
    _loading = true;
    _failure = null;
    _notify();
    try {
      final StatsOverview value = await _repository.overview();
      if (_disposed) return;
      _overview = value;
      _hasLoaded = true;
      _failure = null;
    } on Failure catch (failure) {
      if (_disposed) return;
      // 失败不清空上一次的成功结果：留着旧数据比闪回空态更有用。
      _failure = failure;
    } finally {
      _loading = false;
      _notify();
    }
  }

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
