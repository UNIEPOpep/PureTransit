/// 路由参数。
///
/// **为什么参数解析住在 `router/` 而不是各自的 feature 里**：
/// `docs/ARCHITECTURE.md` §2.5 把路由层的职责写成「路由表、启动重定向、
/// URL 参数解析与校验」，`docs/adr/0014-routing-go-router.md` 也要求
/// 「参数非法必须落到明确空态」。解析与校验是同一个决定的两半，拆到七个
/// feature 里会变成七份各写一遍的回退规则。
///
/// 三条共同约定（来自 `docs/UI-DESIGN.md` §2.2）：
///
/// 1. **非法值不抛异常**，一律走该路由在 §2.2 表里写明的回退规则。
/// 2. **回退的方向必须能被页面看见**。所以 `seq` 走默认站序时不是简单返回
///    `null`，而是同时给出 [RouteSequenceAdjustment] 说明「为什么不是 URL
///    里写的那个」—— 否则用户从收藏点进来会看到一个和他点的不一样的站，
///    而界面没有任何解释（AGENTS.md R2）。
/// 3. `seq` 是 **1 基**（上游 `STATIONORDER` 与收藏站序的口径），页面内部
///    统一用 domain 的 **0 基**，换算只在这里做一次。
library;

import '../domain/entities/direction.dart';

/// 首页面板的三个标签。
enum HomeTab { favorites, nearby, compare }

/// 线路详情页的两种呈现。
enum RouteDetailView { rail, map }

/// 分析页的三个标签。
enum InsightsTab { eta, history, overview }

/// 搜索页的模式。
enum SearchMode { normal, compare }

/// `seq` 这个参数最终有没有被采纳。
///
/// 用枚举而不是一个 `wasAdjusted` 布尔：页面要说的是**哪一种**没被采纳
/// （没给 / 不是数字 / 超出站数），三种情况给用户的提示不同。
enum RouteSequenceAdjustment {
  /// URL 里的 `seq` 有效，`stationIndex` 就是它换算后的 0 基站序。
  asRequested,

  /// 没给 `seq`，按默认候车站规则处理。
  missing,

  /// 给了但解析不出正整数（例如 `seq=abc`、`seq=0`、`seq=-3`）。
  invalid,

  /// 是正整数但超出了这条线路的站数（例如 10 站线路给 `seq=11`）。
  outOfRange,
}

/// `/` 的参数。
final class HomeArgs {
  const HomeArgs({required this.tab});

  /// 解析 `?tab=`。
  ///
  /// 缺省规则（§2.2）：**有收藏打开 `fav`，否则打开 `nearby`**。
  /// 非法值（`tab=nope`）走同一条缺省规则 —— 表里没有给 `tab` 写单独的
  /// 非法处理，按实现约定「非法值走上表的回退规则」，即当作没给。
  factory HomeArgs.parse({String? tab, required bool hasFavorites}) {
    final HomeTab fallback = hasFavorites ? HomeTab.favorites : HomeTab.nearby;
    switch (tab) {
      case 'fav':
        return const HomeArgs(tab: HomeTab.favorites);
      case 'nearby':
        return const HomeArgs(tab: HomeTab.nearby);
      case 'compare':
        return const HomeArgs(tab: HomeTab.compare);
      default:
        return HomeArgs(tab: fallback);
    }
  }

  final HomeTab tab;
}

/// `/search` 的参数。
final class SearchArgs {
  const SearchArgs({required this.mode, this.initialQuery});

  /// `mode=compare` 进入对比选择模式；其余一律普通搜索。
  ///
  /// `q` 只做**搜索框初值**，不触发自动请求：§4.5 要求进入搜索页不立刻
  /// 发请求（用户可能只是从深链进来看看，马上又返回）。对比选择模式下
  /// `q` 被忽略 —— 那个模式的输入来自用户在首页已选中的对比集合。
  factory SearchArgs.parse({String? mode, String? query}) {
    final SearchMode mode_ = mode == 'compare' ? SearchMode.compare : SearchMode.normal;
    final String? trimmed = query?.trim();
    return SearchArgs(
      mode: mode_,
      initialQuery: (mode_ == SearchMode.compare || trimmed == null || trimmed.isEmpty)
          ? null
          : trimmed,
    );
  }

  final SearchMode mode;

  /// 搜索框初值；`null` 表示空搜索框。
  final String? initialQuery;
}

/// `/stop/:stopId` 的参数。
final class StopDetailArgs {
  const StopDetailArgs({required this.stopId, required this.alsoStopIds});

  /// 解析路径参数与 `?also=`。
  ///
  /// `also` 是共站聚合的同地点其他站点 id，逗号分隔。空串、重复项与首尾
  /// 逗号按「没写」处理 —— 把 `""` 当成一个站点 id 会去查一个不存在的站，
  /// 再在界面上显示「未找到」。
  factory StopDetailArgs.parse({required String stopId, String? also}) {
    final List<String> ids = <String>[];
    for (final String raw in (also ?? '').split(',')) {
      final String id = raw.trim();
      if (id.isEmpty) continue;
      if (ids.contains(id)) continue;
      ids.add(id);
    }
    return StopDetailArgs(stopId: stopId, alsoStopIds: List<String>.unmodifiable(ids));
  }

  final String stopId;

  /// 同地点的其他站点 id，已去重、保持 URL 里的顺序。
  final List<String> alsoStopIds;

  /// 路径里没有 `stopId` 时页面要显示空态，不能去请求一个空 id。
  bool get isValid => stopId.isNotEmpty;
}

/// `/route/:routeId` 的参数。
final class RouteDetailArgs {
  const RouteDetailArgs({
    required this.routeId,
    required this.direction,
    required this.view,
    required this.stationIndex,
    required this.sequenceAdjustment,
    this.requestedSequence,
  });

  /// 解析 `?dir=` `?seq=` `?view=`。
  ///
  /// - `dir`：`upper` / `down` 原样采纳；缺省或非法时依次取
  ///   [lastDirection]（这条线路上次看的方向）与 `upper`。
  /// - `seq`：1 基，越界或非法一律回到默认候车站规则，并由
  ///   [sequenceAdjustment] 说明原因。
  /// - `view`：`map` 才是地图，其余都算轨线（缺省为轨线，§4.2）。
  factory RouteDetailArgs.parse({
    required String routeId,
    String? dir,
    String? seq,
    String? view,
    int? stopCount,
    Direction? lastDirection,
  }) {
    final _SequenceParse sequence = _parseSequence(seq: seq, stopCount: stopCount);
    return RouteDetailArgs(
      routeId: routeId,
      direction: _directionOf(dir) ?? lastDirection ?? Direction.upper,
      view: view == 'map' ? RouteDetailView.map : RouteDetailView.rail,
      stationIndex: sequence.stationIndex,
      sequenceAdjustment: sequence.adjustment,
      requestedSequence: sequence.requested,
    );
  }

  /// 线路身份。**不是**线路展示名（§2.2 的身份约定）。
  final String routeId;

  final Direction direction;

  final RouteDetailView view;

  /// 候车站在该方向的 **0 基**站序；`null` 表示走默认候车站规则。
  final int? stationIndex;

  /// `seq` 为什么没被采纳。页面据此决定要不要说一句「已回到默认候车站」。
  final RouteSequenceAdjustment sequenceAdjustment;

  /// URL 里原本写的 `seq` 原文（没写时为 `null`），只用于提示文案。
  final String? requestedSequence;

  /// 路径里没有 `routeId` 时不能发 ETA 请求。
  bool get isValid => routeId.isNotEmpty;
}

/// `/route/:routeId/insights` 的参数。
final class RouteInsightsArgs {
  const RouteInsightsArgs({
    required this.routeId,
    required this.direction,
    required this.tab,
    required this.stationIndex,
    required this.sequenceAdjustment,
  });

  /// 解析 `?dir=` `?seq=` `?tab=`。
  ///
  /// `tab` 缺省为 `eta`：§2.2 对三档都写了「打开 `eta`」，
  /// 只有 `notDeparted` 状态需要 `eta` 里的等待发车视图，而那是**页面内容**，
  /// 不是另一个标签，所以这里不引入第四个枚举值。
  factory RouteInsightsArgs.parse({
    required String routeId,
    String? dir,
    String? seq,
    String? tab,
    int? stopCount,
    Direction? lastDirection,
  }) {
    final _SequenceParse sequence = _parseSequence(seq: seq, stopCount: stopCount);
    return RouteInsightsArgs(
      routeId: routeId,
      direction: _directionOf(dir) ?? lastDirection ?? Direction.upper,
      tab: _insightsTabOf(tab),
      stationIndex: sequence.stationIndex,
      sequenceAdjustment: sequence.adjustment,
    );
  }

  final String routeId;

  final Direction direction;

  final InsightsTab tab;

  final int? stationIndex;

  final RouteSequenceAdjustment sequenceAdjustment;

  bool get isValid => routeId.isNotEmpty;
}

/// `dir` 的合法取值。
///
/// 返回 `null` 表示「这个值不能用」，由调用方决定退到哪个方向 ——
/// 不在这里直接返回 `Direction.upper`，因为详情页还要先看「上次方向」。
Direction? _directionOf(String? raw) {
  switch (raw) {
    case 'upper':
      return Direction.upper;
    case 'down':
      return Direction.down;
    default:
      return null;
  }
}

InsightsTab _insightsTabOf(String? raw) {
  switch (raw) {
    case 'history':
      return InsightsTab.history;
    case 'overview':
      return InsightsTab.overview;
    default:
      return InsightsTab.eta;
  }
}

/// `seq` 的解析结果。内部用，不对外暴露。
final class _SequenceParse {
  const _SequenceParse({required this.stationIndex, required this.adjustment, this.requested});

  final int? stationIndex;
  final RouteSequenceAdjustment adjustment;
  final String? requested;
}

_SequenceParse _parseSequence({String? seq, int? stopCount}) {
  final String? raw = seq?.trim();
  if (raw == null || raw.isEmpty) {
    return const _SequenceParse(stationIndex: null, adjustment: RouteSequenceAdjustment.missing);
  }
  final int? parsed = int.tryParse(raw);
  // `int.tryParse('0')` 给 0，但站序是 1 基，0 不指向任何站 —— 归到 invalid
  // 而不是 outOfRange：用户多半是照着 0 基的下标写的，提示方向不同。
  if (parsed == null || parsed < 1) {
    return _SequenceParse(
      stationIndex: null,
      adjustment: RouteSequenceAdjustment.invalid,
      requested: raw,
    );
  }
  if (stopCount != null && parsed > stopCount) {
    return _SequenceParse(
      stationIndex: null,
      adjustment: RouteSequenceAdjustment.outOfRange,
      requested: raw,
    );
  }
  return _SequenceParse(
    stationIndex: parsed - 1,
    adjustment: RouteSequenceAdjustment.asRequested,
    requested: raw,
  );
}
