// 线路搜索控制器。纯 Dart + `ChangeNotifier`，不 import `flutter/material.dart`
// —— 与 `favorites_controller.dart` 同一策略：测试可以完全脱离 Widget 树驱动它。
//
// 规则出处：`docs/ai/TASKS.md` T3.1（搜索 + 二次精确过滤 + 防抖）、
// `docs/DATA-CONTRACT.md` §2.6.2（红线：不得直接展示上游的包含匹配结果）、
// §2.9.1（这里只负责上游线路；站名由搜索页并行查本地 StopSearchIndex）。
//
// 三件**刻意不做**的事：
// 1. 不做本地模糊匹配。上游 `CMD=102` 的匹配规则我们没掌握，在客户端再猜一套
//    会得到两个都不知道对不对的答案（R2）。过滤只做「精确比对线路号」。
// 2. 不把「没找到」说成「搜索失败」。空结果是一个正常答案。
// 3. 不缓存搜索结果。缓存会让人以为网络抖动之后还看得到旧线路；数量太少也
//    不值得为它引入失效逻辑。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/line_entry.dart';
import '../../domain/entities/line_search_result.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/route_stations.dart';
import '../../domain/entities/route_stations_result.dart';
import '../../domain/repositories/route_search_repository.dart';

/// 默认防抖间隔。
///
/// 120 ms 是「打字停顿」与「响应及时」的折中：本地站名会在输入变化时立即刷新，
/// 线路上游请求只在短暂停顿后发送；拼音输入法连续变化仍由代数丢弃旧结果。
const Duration searchDebounce = Duration(milliseconds: 120);

/// 搜索的四种状态，互斥且穷尽。
sealed class SearchState {
  const SearchState();
}

/// 还没输入（或输入被清空）。
final class SearchIdle extends SearchState {
  const SearchIdle();
}

/// 正在等上游回答。[previous] 是上一次的结果，用来避免列表闪成空白。
final class SearchInFlight extends SearchState {
  const SearchInFlight(this.query, this.previous);

  final String query;
  final List<LineEntry> previous;
}

/// 拿到了结果。[entries] 可能为空 = 查无此线（**不是**失败）。
final class SearchSuccess extends SearchState {
  SearchSuccess({required this.query, required this.rawCount, required List<LineEntry> entries})
    : entries = List<LineEntry>.unmodifiable(entries);

  final String query;

  /// 上游返回的条数（过滤前），用于在 UI 上说明「上游给了多少、我们留了多少」。
  final int rawCount;

  final List<LineEntry> entries;
}

/// 请求失败。[failure] 已在构造时脱敏。
final class SearchFailure extends SearchState {
  const SearchFailure(this.query, this.failure);

  final String query;
  final Failure failure;
}

/// 线路搜索控制器。
final class RouteSearchController extends ChangeNotifier {
  RouteSearchController({
    required RouteSearchRepository repository,
    this.debounce = searchDebounce,
    Duration etaTimeout = const Duration(seconds: 20),
  }) : _repository = repository,
       _etaTimeout = etaTimeout;

  final RouteSearchRepository _repository;

  /// 防抖间隔，测试里可以传 [Duration.zero] 关掉。
  final Duration debounce;

  final Duration _etaTimeout;

  Timer? _timer;

  /// 请求代数。输入改变或发起新请求即自增；返回时若代数已变，
  /// 旧结果必须丢弃 —— 否则「搜 3」的慢响应会覆盖「搜 35」的快响应。
  int _generation = 0;

  String _query = '';
  SearchState _state = const SearchIdle();
  bool _disposed = false;

  /// 当前输入框里的文本（已 trim）。
  String get query => _query;

  /// 当前状态。
  SearchState get state => _state;

  /// 输入框内容变化。空串直接回到 idle 并取消在途请求。
  void updateQuery(String raw) {
    final String next = raw.trim();
    if (next == _query) {
      return;
    }
    _query = next;
    _timer?.cancel();
    // 不能等到下次发请求才作废：防抖窗口内新站名已经在本地展示了。
    _generation++;

    if (next.isEmpty) {
      _state = const SearchIdle();
      _notify();
      return;
    }

    // 立刻进入 in-flight，让输入框旁边的转圈马上出现；真正的请求等防抖结束。
    final List<LineEntry> previous = switch (_state) {
      SearchSuccess(:final List<LineEntry> entries) => entries,
      SearchInFlight(:final List<LineEntry> previous) => previous,
      _ => const <LineEntry>[],
    };
    _state = SearchInFlight(next, previous);
    _notify();

    _timer = Timer(debounce, () => unawaited(_run(next)));
  }

  /// 立即搜索（跳过防抖）。下拉刷新与输入框提交用。
  Future<void> submit() async {
    _timer?.cancel();
    if (_query.isEmpty) {
      return;
    }
    await _run(_query);
  }

  /// 清空输入并回到 idle。
  void clear() {
    _timer?.cancel();
    _query = '';
    _generation++;
    _state = const SearchIdle();
    _notify();
  }

  Future<void> _run(String query) async {
    final int generation = ++_generation;
    final SearchState result;
    try {
      final LineSearchResult searched = await _repository.searchLines(query: query);
      result = switch (searched) {
        LineSearchSuccess(:final int rawCount, :final List<LineEntry> entries) => SearchSuccess(
          query: query,
          rawCount: rawCount,
          entries: entries,
        ),
        LineSearchError(:final Failure failure) => SearchFailure(query, failure),
      };
    } on Failure catch (failure) {
      // 仓储接口约定用 `LineSearchError` 表达失败，但实现里任何一处抛出的
      // Failure 都不该让气泡炸掉：统一折成同一个状态（R10 不静默，但要有出口）。
      if (generation != _generation || _disposed) return;
      _state = SearchFailure(query, failure);
      _notify();
      return;
    } on Object {
      // 非 Failure 的异常也必须落到一个终态。
      //
      // 实测踩过：`EndpointVault.reveal()` 在端点未生成时抛 `StateError`，
      // 而它既不是 `Failure`，也不是仓储的错误返回值 —— 异常一路冒到
      // `unawaited` 里，UI 永远停在「正在搜索…」。用户看到的是一个**不动的
      // 转圈**而不是任何错误，这正是 R10 要禁的形态。
      //
      // 折成 `clientBuildIncomplete`（新增，`docs/ERRORS.md` §3.7）：这条
      // 路径的共同点是**请求根本没发出去**，与网络、上游、解析都无关，
      // 是用例外表明「这份二进制缺了构建产物」。不猜具体原因，只如实说明
      // 「安装包不完整」，让人去重装或联系开发者。
      if (generation != _generation || _disposed) return;
      _state = SearchFailure(query, Failure.of(ErrorCodes.clientBuildIncomplete));
      _notify();
      return;
    }

    if (generation != _generation || _disposed) {
      return;
    }
    _state = result;
    _notify();
  }

  /// 把一条搜索结果解析成可上地图的 [RouteDirection]。
  ///
  /// 需要额外一次 `CMD=103`：搜索结果只有线路名与方向，**没有站序**，而地图
  /// 画线与共站判定都要站序（`docs/MAP.md` §4.1）。
  ///
  /// 返回 `null` 表示失败或该方向没有站表 —— 两种情况都不产出空的
  /// `RouteDirection`（那会让人以为「这条线没有站」，R2）。失败原因通过
  /// [lastFailure] 取。
  Future<RouteDirection?> resolveDirection({
    required LineEntry entry,
    required int directionIndex,
  }) async {
    if (directionIndex < 0 || directionIndex >= entry.directions.length) {
      return null;
    }
    final RouteDirectionKey key = RouteDirectionKey(
      routeName: entry.name,
      direction: entry.directions[directionIndex],
    );

    try {
      final RouteStationsResult stations = await _repository
          .stationsOf(key: key)
          .timeout(_etaTimeout);
      switch (stations) {
        case RouteStationsSuccess(:final RouteStations stations):
          if (stations.stops.isEmpty) {
            // 站表为空是「上游这次没给」而不是「这条线没有站」，用 info 级
            // 的 `inputNoResult` 族不合适（那是给用户看的搜索提示），这里用
            // `upstreamNoData` 并写清是哪条线。
            _lastFailure = Failure.of(ErrorCodes.upstreamNoData, hint: '${entry.name} 没有站表数据');
            _notify();
            return null;
          }
          _lastFailure = null;
          return RouteDirection(
            route: entry.route,
            direction: key.direction,
            stops: stations.stops,
          );
        case RouteStationsError(:final Failure failure):
          _lastFailure = failure;
          _notify();
          return null;
      }
    } on TimeoutException {
      _lastFailure = Failure.of(ErrorCodes.netTimeout, hint: '拉取 ${entry.name} 站表超时');
      _notify();
      return null;
    } on Failure catch (failure) {
      _lastFailure = failure;
      _notify();
      return null;
    } on Object {
      // 与 `_run` 同一条理由：非 Failure 的异常（如端点未生成时的
      // `StateError`）必须落到一个可见的失败，不能静默返回 null 让人以为
      // 「这条线没有站表」。见 `docs/ERRORS.md` §3.7。
      if (_disposed) return null;
      _lastFailure = Failure.of(
        ErrorCodes.clientBuildIncomplete,
        hint: '拉取 ${entry.name} 站表失败：安装包不完整',
      );
      _notify();
      return null;
    }
  }

  Failure? _lastFailure;

  /// 最近一次 [resolveDirection] 的失败原因；成功后清空。
  Failure? get lastFailure => _lastFailure;

  void clearFailure() {
    if (_lastFailure == null) return;
    _lastFailure = null;
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
