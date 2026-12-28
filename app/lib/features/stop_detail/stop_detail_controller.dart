// 站点详情页的状态（`docs/UI-DESIGN.md` §4.4）。
//
// 这一页的请求形状是被上游契约逼出来的：`CMD=104` 一次只能问**一个方向 + 一个
// 候车站**（`docs/ETA.md`），所以「这个站所有线路的到站时间」是**每条线路方向
// 各一次请求**，不是一次批量请求。请求**同时提交**（`Future.wait`），实际放行
// 由全局 `RateLimiter` 串行决定（2026-12-16 修订；旧写法逐条 `await` 把网络往返
// 也串起来，用户投诉「加载非常久」）。某条线路失败不阻塞其他行，每行各自保留
// 加载 / 成功 / 旧值 / 失败状态。
//
// 排序不得把失败行伪装成「暂无预测」：两者对用户意味着不同的下一步动作
// （一个等一会儿，一个换条线路）。

import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../core/error/failure.dart';
import '../../core/net/rate_limiter.dart';
import '../../core/time/clock.dart';
import '../../core/error/severity.dart';
import '../../domain/entities/arrival_estimate.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/stop_eta.dart';
import '../../domain/usecases/get_eta_for_stops.dart';
import '../shared/refresh/refresh_scheduler.dart';
import '../shared/refresh/refresh_policy.dart';

/// 经停本站的一条线路方向，以及它在本方向的站序（0 基，与
/// `GetEtaForStops.stationIndexes` 一致）。
final class StopDetailLine {
  const StopDetailLine({required this.direction, required this.stationIndex});

  final RouteDirection direction;
  final int stationIndex;

  String get routeName => direction.route.name;

  /// 本方向的终点站名（行内「往 X」用）。站序缺失时返回空串，不猜。
  String get towardName {
    final List<Stop> stops = direction.stops;
    if (stops.isEmpty) return '';
    return stops.last.name;
  }
}

/// 一行的当前状态。
///
/// `eta` 与 `failure` **可以同时非空**：刷新失败时旧值仍要显示（§4.0
/// 「失败有缓存 → 保留旧值 + 胶囊」）。所以不要用「有 failure 就当没数据」。
final class StopDetailRow {
  StopDetailRow({required this.line});

  final StopDetailLine line;

  /// 最近一次成功的结果；从没成功过是 `null`。
  StopEta? eta;

  /// 最近一次刷新的失败；成功一次就清空。
  Failure? failure;

  /// 本轮是否正在请求（首轮之前也是 `false`，用 [hasLoaded] 区分）。
  bool loading = false;

  /// 是否已经拿到过一次结果（成功或失败都算）。
  bool hasLoaded = false;

  /// 这一行当前拿不到任何数据，需要对用户说「暂时看不到」。
  bool get isUnavailable => eta == null && failure != null;

  /// 第一班预测（`StopEta.estimates` 已按 p50 升序）。
  ArrivalEstimate? get first => eta == null || eta!.estimates.isEmpty ? null : eta!.estimates.first;

  /// 第二班预测。
  ArrivalEstimate? get second =>
      eta == null || eta!.estimates.length < 2 ? null : eta!.estimates[1];
}

/// 排序方式（§4.4「默认按到站，可切换为按线路号」）。
enum StopDetailSort {
  /// 按到站：`available`（按 p50）→ `notDeparted` → `noPrediction`。
  arrival,

  /// 按线路号：线路名的自然顺序。
  routeNumber,
}

/// 站点详情控制器。
final class StopDetailController extends ChangeNotifier {
  StopDetailController({
    required List<StopDetailLine> lines,
    required GetEtaForStops getEtaForStops,
    PageVisibility? visibility,
    Clock clock = const SystemClock(),
    RefreshPolicy? policy,
    StopDetailSort sort = StopDetailSort.arrival,
  }) : _rows = <StopDetailRow>[for (final StopDetailLine line in lines) StopDetailRow(line: line)],
       _getEtaForStops = getEtaForStops,
       _visibility = visibility ?? MutablePageVisibility(),
       _sort = sort {
    _scheduler = RefreshScheduler(
      task: _refresh,
      scene: RefreshScene.stationDetail,
      visibility: _visibility,
      clock: clock,
      policy: policy,
    )..addListener(_onSchedulerChanged);
  }

  final GetEtaForStops _getEtaForStops;
  final PageVisibility _visibility;
  final List<StopDetailRow> _rows;
  late final RefreshScheduler _scheduler;

  StopDetailSort _sort;
  bool _hasLoadedOnce = false;
  bool _disposed = false;
  DateTime? _lastSuccessAt;

  /// 当前排序方式。
  StopDetailSort get sort => _sort;

  /// 按当前排序方式排好的行。
  ///
  /// 每次访问都重新排：行状态在异步回来时会变，缓存一份排序就等于要求
  /// 每个写入点都记得失效它。
  List<StopDetailRow> get rows {
    final List<StopDetailRow> sorted = List<StopDetailRow>.of(_rows);
    if (_sort == StopDetailSort.routeNumber) {
      sorted.sort(
        (StopDetailRow a, StopDetailRow b) => a.line.routeName.compareTo(b.line.routeName),
      );
      return sorted;
    }
    sorted.sort(_compareByArrival);
    return sorted;
  }

  /// 是否至少完成过一轮（用于区分「还没刷」与「刷完啥也没有」）。
  bool get hasLoadedOnce => _hasLoadedOnce;

  /// 最近一次全部成功的时刻。
  DateTime? get lastSuccessAt => _lastSuccessAt;

  /// 是否有任何一行正在请求。
  bool get isRefreshing => _rows.any((StopDetailRow row) => row.loading);

  /// 换排序方式。不重新请求：排序是纯展示，数据形状与排序无关。
  void setSort(StopDetailSort next) {
    if (_sort == next) return;
    _sort = next;
    notifyListeners();
  }

  /// 开始周期刷新（25–30s，见 `RefreshScene.stationDetail`）。
  void start() => _scheduler.start();

  /// 停止刷新（页面不可见或销毁时）。
  void stop() => _scheduler.stop();

  /// 立刻刷一轮（下拉刷新 / 重试按钮）。
  Future<void> refreshNow() => _scheduler.refreshNow();

  /// 本轮刷新。
  ///
  /// **并发发出，限流器负责排队**（2026-12-16 修订）：每一行是一条独立
  /// 线路的请求，逐条 `await` 会让总耗时 = N ×（令牌等待 + 网络往返）。
  /// 令牌等待本来就由 `RateLimiter` 串行，一起提交只是让往返重叠，上游
  /// 压力不变 —— 用户投诉的「加载非常久」正是原来串行等出来的。
  /// `docs/ETA.md` §5.1 记录了这次修订。
  ///
  /// 返回本轮是否全部成功（调度器据此决定失败退避）。
  Future<bool> _refresh() async {
    if (_rows.isEmpty) return true;

    // 一起提交：先发后收，谁先拿到令牌谁先回来。逐行状态仍在各自回来时
    // 立刻翻成不 loading，用户看到的是「先到的先亮」。
    for (final StopDetailRow row in _rows) {
      row.loading = true;
    }
    notifyListeners();

    final List<bool> outcomes = await Future.wait(<Future<bool>>[
      for (final StopDetailRow row in _rows) _refreshRow(row),
    ]);

    var allSucceeded = true;
    for (final bool ok in outcomes) {
      if (!ok) allSucceeded = false;
    }

    if (allSucceeded && !RequestScope.cancelled) _lastSuccessAt = DateTime.now();
    return allSucceeded;
  }

  /// 刷一行。返回这一行是否成功。
  Future<bool> _refreshRow(StopDetailRow row) async {
    var succeeded = true;
    try {
      final GetEtaForStopsResult result = await _getEtaForStops(
        directionKey: _keyOf(row.line.direction),
        stationIndexes: <int>[row.line.stationIndex],
      );
      if (_disposed || RequestScope.cancelled) return false;
      final Failure? failure = result.failures[row.line.stationIndex];
      if (failure != null) {
        // 失败保留旧值（§4.0「失败有缓存 → 保留旧值」）。
        row.failure = failure;
        succeeded = false;
      } else {
        row.eta = result.estimates[row.line.stationIndex];
        row.failure = null;
        if (row.eta == null) succeeded = false;
      }
    } on Failure catch (error) {
      if (_disposed || RequestScope.cancelled) return false;
      row.failure = error;
      succeeded = false;
    } on StateError catch (error) {
      if (_disposed || RequestScope.cancelled) return false;
      // 端点未生成是构建问题（`.env` 没跑 gen_vault），不能折叠成网络错误。
      row.failure = Failure(
        code: 'CONFIGURATION_MISSING',
        message: '缺少本机构建配置（推送端点尚未生成）',
        hint: '重新执行构建流程后再试',
        severity: Severity.error,
        retryable: false,
        raw: error.message,
      );
      succeeded = false;
    }

    row.loading = false;
    row.hasLoaded = true;
    _hasLoadedOnce = true;
    // 切换站台后旧的 ETA 仍可能在全局限流队列里，不能再通知已销毁的页面。
    if (!_disposed) notifyListeners();
    return succeeded;
  }

  static RouteDirectionKey _keyOf(RouteDirection direction) =>
      RouteDirectionKey(routeName: direction.route.name, direction: direction.direction);

  /// 按到站排序。
  int _compareByArrival(StopDetailRow a, StopDetailRow b) {
    final int rank = _rankOf(a).compareTo(_rankOf(b));
    if (rank != 0) return rank;
    if (_rankOf(a) == 0) {
      final Duration? pa = a.first?.p50;
      final Duration? pb = b.first?.p50;
      if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
    }
    // 同档内保持线路名稳定顺序，否则每轮刷新行都会跳一下。
    return a.line.routeName.compareTo(b.line.routeName);
  }

  /// 0 = 有到站预测（按 p50 排），1 = 等待发车，2 = 暂无预测，
  /// 3 = 失败，4 = 还没刷过。
  ///
  /// 失败排在「暂无预测」之后而不是之前：失败的下一步是重试，不是换线路。
  int _rankOf(StopDetailRow row) {
    final StopEta? eta = row.eta;
    if (eta != null) {
      return switch (eta.availability) {
        EtaAvailability.available => 0,
        EtaAvailability.notDeparted => 1,
        EtaAvailability.noPrediction => 2,
      };
    }
    if (!row.hasLoaded) return 4;
    return 3;
  }

  void _onSchedulerChanged() => notifyListeners();

  @override
  void dispose() {
    _disposed = true;
    _scheduler.dispose();
    super.dispose();
  }
}
