// 刷新调度器。`docs/UI-DESIGN.md` §3.1/§3.2 的「只有栈顶页面轮询」。
//
// 为什么不是 Riverpod：本项目 `lib/` 里所有控制器（`FavoritesController`、
// `MultiRouteController`、`VehicleRefreshController`）都是 `ChangeNotifier`，
// 且 `@riverpod` 代码生成要 `build_runner`，测试会多一层生成的间接物。
// §6.1 写的「基于 Riverpod」是愿景稿，本轮先与既有 DSH 约定保持一致，
// 差异记在 Agent Note 里。
//
// 这个类只做四件事，全部可测（注入 `Clock` + `FakeAsync` 或直接调 `tick`）：
// 1. 周期计时（`delayFor` 带抖动）；
// 2. 失败退避（`backoffAfter`）与成功后复位；
// 3. 手动刷新去重（3s 窗口）；
// 4. 前台/后台与栈顶可见性（不可见时**立即取消**排队中的周期请求）。
//
// 不 import `flutter/material.dart`：`ChangeNotifier` 来自 `foundation.dart`，
// `AppLifecycleState` 来自 `dart:ui`（经 `flutter/widgets.dart` 的 re-export
// 会拉进整个 widgets 库，所以这里只收一个 `bool isForeground` 由外层转换）。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/net/rate_limiter.dart';
import '../../../core/time/clock.dart';
import 'refresh_policy.dart';

/// 一次周期刷新的执行体。返回 `true` 表示成功（用于退避复位）。
typedef RefreshTask = Future<bool> Function();

/// 页面可见性。只有可见时才轮询（`docs/UI-DESIGN.md` §3.2「只有栈顶页面轮询」）。
abstract interface class PageVisibility {
  /// 当前是否可见且 App 在前台。
  bool get isVisible;

  /// 本次可见是否因为应用回到前台，而非关闭了覆盖当前页的路由。
  bool get resumed;

  /// 可见性变化。实现方负责在 `false` 时让调度器停表。
  void addListener(VoidCallback listener);

  /// 移除监听。
  void removeListener(VoidCallback listener);
}

/// 最简单的可见性实现：手动开关。生产由路由/生命周期调用 `setVisible`。
final class MutablePageVisibility extends ChangeNotifier implements PageVisibility {
  MutablePageVisibility({bool initiallyVisible = true}) : _visible = initiallyVisible;

  bool _visible;
  bool _resumed = false;

  @override
  bool get resumed => _resumed;

  @override
  bool get isVisible => _visible;

  /// 改可见性。值没变时不发通知，避免调度器无谓地重排计时。
  void setVisible(bool value, {bool resumed = false}) {
    if (_visible == value) return;
    _visible = value;
    _resumed = resumed;
    notifyListeners();
  }
}

/// 周期刷新调度器。
final class RefreshScheduler extends ChangeNotifier {
  RefreshScheduler({
    required RefreshTask task,
    required RefreshScene scene,
    required PageVisibility visibility,
    Clock clock = const SystemClock(),
    math.Random? random,
    RefreshPolicy? policy,
  }) : _task = task,
       _visibility = visibility,
       _clock = clock,
       _random = random ?? math.Random(),
       _policy = policy ?? RefreshPolicy.of(scene) {
    _visibility.addListener(_onVisibilityChanged);
  }

  final RefreshTask _task;
  final PageVisibility _visibility;
  final Clock _clock;
  final math.Random _random;
  final RefreshPolicy _policy;

  Timer? _timer;
  RequestScope _scope = RequestScope();
  DateTime? _dueAt;
  bool _started = false;
  int _cycle = 0;
  int _consecutiveFailures = 0;
  DateTime? _lastManualAt;
  DateTime? _lastSuccessAt;
  int? _lastRunCycle;
  Future<void>? _currentCycle;
  bool _disposed = false;

  /// 已经排过几个周期。测试用来断言「没有多刷」。
  int get cycleCount => _cycle;

  /// 连续失败次数。
  int get consecutiveFailures => _consecutiveFailures;

  /// 最近一次成功的时刻。
  DateTime? get lastSuccessAt => _lastSuccessAt;

  /// 成功次数。测试用。
  int get successCount => _successCount;
  int _successCount = 0;

  /// 当前是否在计时。
  bool get isScheduled => _timer?.isActive ?? false;

  /// 本次周期是第几次（从 1 开始；每次真正发起请求时 +1）。
  int? get lastRunCycle => _lastRunCycle;

  /// 下一次该等多久。
  ///
  /// 无失败时用「基础周期 + 抖动」（抖动的意义：首页同时开多个收藏卡，
  /// 不能让它们的请求在同一毫秒挤在一起，`docs/UI-DESIGN.md` §3.1）；
  /// 有失败时用退避值，**不再叠加抖动**——退避本身已经足够分散。
  Duration get nextDelay => _consecutiveFailures == 0
      ? _policy.delayFor(_cycle, _random)
      : _policy.backoffAfter(_consecutiveFailures);

  /// 开始轮询。立即执行一次（文档：进入页面就请求），然后按周期排。
  void start() {
    if (_disposed || _started) return;
    _started = true;
    _schedule(Duration.zero);
  }

  /// 停止轮询并取消排队中的请求（切后台、离开页面）。
  void stop() {
    _started = false;
    _dueAt = null;
    _pause();
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    _scope.cancel();
    _scope = RequestScope();
  }

  /// 与当前页面一起撤回的附加请求（例如其它经停线路），不单独开始一个周期。
  Future<void> runAuxiliary(Future<void> Function() task) async {
    if (_disposed || !_visibility.isVisible) return;
    await _scope.run<void>(task);
  }

  /// 手动刷新（点新鲜度胶囊 / 下拉）。
  ///
  /// 3s 内的重复触发合并为一次；触发后**重置计时**（用户操作优先，
  /// `docs/UI-DESIGN.md` §3.2）。
  /// 换候车站是新目标，不是对原站重复刷新；仍不并发开启两个周期。
  Future<void> refreshNow({bool targetChanged = false}) async {
    if (_disposed || !_visibility.isVisible) return;
    // 下拉指示器要等已有这一轮结束，而不是立刻消失或另发一轮。
    if (_currentCycle case final running?) return running;
    final DateTime now = _clock.now();
    final DateTime? last = _lastManualAt;
    if (!targetChanged && last != null && now.difference(last) < RefreshPolicy.manualDedupWindow) {
      return; // 去重窗口内，静默合并
    }
    _lastManualAt = now;
    _started = true;
    await _run();
  }

  void _onVisibilityChanged() {
    if (!_visibility.isVisible) {
      _pause();
      return;
    }
    // 从别页返回时保留原截止时间，不能每开关一次弹窗就多发一轮。
    final left = _dueAt?.difference(_clock.now()) ?? Duration.zero;
    _schedule(_visibility.resumed || left.isNegative ? Duration.zero : left);
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    if (!_started || _disposed || !_visibility.isVisible || _currentCycle != null) return;
    _dueAt = _clock.after(delay);
    _timer = Timer(delay, () => unawaited(_run()));
  }

  Future<void> _run() {
    if (_disposed || !_started || !_visibility.isVisible) return Future<void>.value();
    return _currentCycle ??= _runCycle();
  }

  Future<void> _runCycle() async {
    _timer?.cancel();
    _dueAt = null;
    _cycle += 1;
    _lastRunCycle = _cycle;
    final bool? ok;
    try {
      ok = await _scope.run(_task);
    } finally {
      _currentCycle = null;
    }
    if (_disposed || !_started || !_visibility.isVisible) return;
    if (ok == null) {
      // 在途时离开又回来：旧轮结束后再补一次，不同时跑两轮。
      _schedule(Duration.zero);
      return;
    }
    if (ok) {
      _consecutiveFailures = 0;
      _successCount += 1;
      _lastSuccessAt = _clock.now();
    } else {
      _consecutiveFailures += 1;
    }
    _schedule(nextDelay);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    _visibility.removeListener(_onVisibilityChanged);
    super.dispose();
  }
}
