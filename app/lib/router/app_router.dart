/// 路由表与启动重定向。
///
/// 位置与职责见 `docs/ARCHITECTURE.md` §2.5 与
/// `docs/adr/0014-routing-go-router.md`。路径与回退规则见 `docs/UI-DESIGN.md` §2.2。
///
/// **这一层不持有业务状态**：它只读 [BootstrapStatus]（一个阶段枚举），
/// 页面需要的依赖全部通过 [TransitRouter.build] 的参数由 `features/app/`
/// 注入。所以本文件不需要 import `composition/`，也不需要 import `data/`。
///
/// 本轮（§8 第 6 步）只做**骨架**：
/// - 六条路径与它们的参数解析（[RouteDetailArgs] 等）已经完整；
/// - `/` 已经接上真实的地图页；
/// - 其余五条是占位页，第 7 步逐个替换成真页面。
///
/// 占位页**不是** `SizedBox.shrink()`：它把解析出来的参数原样列出来。
/// 这样在真机上点一遍就能看见「URL 里的 `seq=12` 到底被解析成了第几站」，
/// 参数回退规则不必等到页面写完才能验收。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../domain/entities/direction.dart';
import '../design_system/design_system.dart';
import 'bootstrap_status.dart';
import 'route_args.dart';

/// 应用的路由表。
abstract final class TransitRouter {
  /// 路径常量。页面与测试都从这里取，避免手写字符串拼错。
  static const String home = '/';
  static const String search = '/search';
  static const String settings = '/settings';
  static const String about = '/about';

  /// `/stats`。离线统计包的准点率与出勤列表（T5.3）。
  static const String stats = '/stats';

  static const String startupFailure = '/startup-failure';

  /// `/compare/map` —— 把对比表里的线路叠在一张地图上看重叠。
  ///
  /// 独立成页而不是挂在详情页下面：它不属于任何一条线路，返回栈上是首页
  /// 对比段下钻来的一层。
  static const String compareMap = '/compare/map';

  /// `/route/:routeId`。
  static String routeDetail(String routeId) => '/route/${Uri.encodeComponent(routeId)}';

  /// 从站点详情进入该线路方向，保留所选的候车站。
  static String routeDetailAtStation(String routeId, Direction direction, int stationIndex) {
    if (stationIndex < 0) {
      throw ArgumentError.value(stationIndex, 'stationIndex', 'must be zero or greater');
    }
    return '${routeDetail(routeId)}?${Uri(queryParameters: <String, String>{'dir': direction.name, 'seq': (stationIndex + 1).toString()}).query}';
  }

  /// `/route/:routeId/insights`。
  static String routeInsights(String routeId) => '${routeDetail(routeId)}/insights';

  /// 进入分析和切换子页共用同一份候车上下文，站序只在写入地址时转为 1 基。
  static String insightsAtStation(
    String routeId,
    Direction direction,
    int? stationIndex, {
    InsightsTab? tab,
  }) {
    final query = Uri(
      queryParameters: <String, String>{
        'dir': direction.name,
        if (stationIndex != null && stationIndex >= 0) 'seq': '${stationIndex + 1}',
        if (tab != null) 'tab': tab.name,
      },
    ).query;
    return '${routeInsights(routeId)}?$query';
  }

  /// `/route/:routeId/map` —— 这条线路方向的地图视图。
  ///
  /// 独立成页而不是 `?view=map` 的另一种渲染：地图页有自己的相机、自己的
  /// 图层，也没有轨线与底部三按钮，塞进同一个 `Scaffold` 只会让两边都
  /// 变形。返回栈上它挂在详情页下面，按返回就回到轨线。
  static String routeMap(String routeId) => '${routeDetail(routeId)}/map';

  /// `/stop/:stopId`。
  static String stopDetail(String stopId) => '/stop/${Uri.encodeComponent(stopId)}';

  /// 站点详情并带上同站簇的其他站台 id（`docs/UI-DESIGN.md` §4.4）。
  ///
  /// 一个物理站点在上游目录里是按线路分开记录的：「明珠大道」有 5 条线路，
  /// 就有 5 个不同的 `stop.id`。只带 `stopId` 进详情页，页面只解析得到那一个
  /// id 名下的线路 —— 首页「附近」一行画了 5 个徽标、点进去只有 1 条线路
  /// （2026-12-11 真机缺陷）。`also` 是逗号分隔的其他站台 id。
  static String stopDetailWithPlatforms(String stopId, Iterable<String> alsoStopIds) {
    final String base = stopDetail(stopId);
    final List<String> others = <String>[
      for (final String id in alsoStopIds)
        if (id.isNotEmpty && id != stopId) id,
    ];
    if (others.isEmpty) return base;
    return '$base?also=${others.map(Uri.encodeComponent).join(',')}';
  }

  /// 构造 `GoRouter`。
  ///
  /// [pages] 是每一条路由要渲染的东西。做成参数而不是在这里 import 各
  /// feature，是因为 `router/` 若直接 import `features/{home,route_detail,…}`
  /// 就会变成所有 feature 的汇合点，等于把 §6.2 规则 3（feature 之间互不
  /// import）从后门打开。真实装配在 `features/app/` 里做。
  ///
  /// [lastDirectionOf] 给 `/route/:routeId` 的 `dir` 缺省规则用（§2.2：
  /// 「`dir` 缺省时依次取该线路上次的方向、`upper`」）。`null` 表示还没有
  /// 记录过任何方向。
  ///
  /// [stopCountOf] 给 `seq` 的越界判断用。`null` 表示**这个时刻还不知道**
  /// 这条线有几站（目录还没读、线路不存在）—— 这时不能判越界，否则会把
  /// 一个合法站序误判成非法（R2）。页面拿到站点列表后会自己再校一次。
  static GoRouter build({
    required BootstrapStatus bootstrap,
    required RouterPages pages,
    Direction? Function(String routeId)? lastDirectionOf,
    int? Function(String routeId, Direction direction)? stopCountOf,
  }) {
    return GoRouter(
      initialLocation: home,
      refreshListenable: bootstrap,
      redirect: (BuildContext context, GoRouterState state) =>
          startupRedirect(bootstrap, state.uri.path),
      errorBuilder: (BuildContext context, GoRouterState state) => const _UnknownRoutePage(),
      routes: <RouteBase>[
        GoRoute(
          path: home,
          builder: (BuildContext context, GoRouterState state) {
            // 启动还没结论时首页位置渲染启动页。**不进 `/startup-failure`**：
            // 那会让「正在打开」看起来像「已经失败了」（§2.2 的失败页只说明
            // 确定的失败）。这也让整个 App 只有一个 `MaterialApp`，主题与
            // `RefreshListenable` 不会在启动完成时被重建。
            //
            // **必须包一层 `ListenableBuilder`**：`refreshListenable` 只负责
            // 重跑 `redirect`，而停在 `/` 时 `startupRedirect` 返回 null ——
            // 路径没变，go_router 不会重建当前页面，builder 里这句
            // `phase == opening` 就再也不会被重新问一次。只靠 redirect 的话，
            // 装配成功、`markReady()` 也返回了，界面仍会永远停在启动页
            // （真机复现，见 `test/router/app_router_test.dart` 的
            // 「同一路径上 opening → ready 会渲染首页」）。
            return ListenableBuilder(
              listenable: bootstrap,
              builder: (BuildContext context, Widget? _) {
                if (bootstrap.phase == StartupPhase.opening) {
                  return pages.startupLoading();
                }
                return pages.home(
                  HomeArgs.parse(
                    tab: state.uri.queryParameters['tab'],
                    hasFavorites: pages.hasFavorites,
                  ),
                );
              },
            );
          },
          routes: <RouteBase>[
            // 从 `/` 嵌套所有子路由：深链进入时返回栈也能回到首页（§2.2）。
            GoRoute(
              path: 'search',
              builder: (BuildContext context, GoRouterState state) {
                return pages.search(
                  SearchArgs.parse(
                    mode: state.uri.queryParameters['mode'],
                    query: state.uri.queryParameters['q'],
                  ),
                );
              },
            ),
            GoRoute(
              path: 'settings',
              builder: (BuildContext context, GoRouterState state) => pages.settings(),
            ),
            GoRoute(
              path: 'about',
              builder: (BuildContext context, GoRouterState state) => pages.about(),
            ),
            GoRoute(
              path: 'stats',
              builder: (BuildContext context, GoRouterState state) => pages.stats(),
            ),
            GoRoute(
              path: 'route/:routeId',
              builder: (BuildContext context, GoRouterState state) {
                return pages.routeDetail(_routeArgsOf(state, lastDirectionOf, stopCountOf));
              },
              routes: <RouteBase>[
                GoRoute(
                  path: 'insights',
                  builder: (BuildContext context, GoRouterState state) {
                    return pages.routeInsights(
                      _insightsArgsOf(state, lastDirectionOf, stopCountOf),
                    );
                  },
                ),
                GoRoute(
                  path: 'map',
                  builder: (BuildContext context, GoRouterState state) {
                    return pages.routeMap(_routeArgsOf(state, lastDirectionOf, stopCountOf));
                  },
                ),
              ],
            ),
            GoRoute(
              path: 'stop/:stopId',
              builder: (BuildContext context, GoRouterState state) {
                return pages.stopDetail(
                  StopDetailArgs.parse(
                    stopId: state.pathParameters['stopId'] ?? '',
                    also: state.uri.queryParameters['also'],
                  ),
                );
              },
            ),
            GoRoute(
              path: 'compare/map',
              builder: (BuildContext context, GoRouterState state) => pages.compareMap(),
            ),
            GoRoute(
              path: 'startup-failure',
              builder: (BuildContext context, GoRouterState state) {
                return pages.startupFailure(bootstrap);
              },
            ),
          ],
        ),
      ],
    );
  }

  static RouteDetailArgs _routeArgsOf(
    GoRouterState state,
    Direction? Function(String routeId)? lastDirectionOf,
    int? Function(String routeId, Direction direction)? stopCountOf,
  ) {
    final String routeId = state.pathParameters['routeId'] ?? '';
    final String? dir = state.uri.queryParameters['dir'];
    final Direction? last = lastDirectionOf?.call(routeId);
    final Direction resolved = _directionOf(dir) ?? last ?? Direction.upper;
    return RouteDetailArgs.parse(
      routeId: routeId,
      dir: dir,
      seq: state.uri.queryParameters['seq'],
      view: state.uri.queryParameters['view'],
      stopCount: stopCountOf?.call(routeId, resolved),
      lastDirection: last,
    );
  }

  static RouteInsightsArgs _insightsArgsOf(
    GoRouterState state,
    Direction? Function(String routeId)? lastDirectionOf,
    int? Function(String routeId, Direction direction)? stopCountOf,
  ) {
    final String routeId = state.pathParameters['routeId'] ?? '';
    final String? dir = state.uri.queryParameters['dir'];
    final Direction? last = lastDirectionOf?.call(routeId);
    final Direction resolved = _directionOf(dir) ?? last ?? Direction.upper;
    return RouteInsightsArgs.parse(
      routeId: routeId,
      dir: dir,
      seq: state.uri.queryParameters['seq'],
      tab: state.uri.queryParameters['tab'],
      stopCount: stopCountOf?.call(routeId, resolved),
      lastDirection: last,
    );
  }

  static Direction? _directionOf(String? raw) {
    switch (raw) {
      case 'upper':
        return Direction.upper;
      case 'down':
        return Direction.down;
      default:
        return null;
    }
  }

  /// 启动重定向。
  ///
  /// 三条规则（§2.2）：
  /// 1. 不可用 → `/startup-failure`；
  /// 2. 可用 → 不在失败页就放行；在失败页（启动刚恢复）就回 `/`；
  /// 3. 还在打开 → 不重定向（启动页由 `features/app/` 直接渲染，不进路由）。
  ///
  /// 只吃一个 `location` 字符串而不是 `GoRouterState`：后者的构造器带一个
  /// 私有参数，测试里造不出来。而这条函数的全部输入就是「当前路径」，
  /// 收窄成字符串后测试可以直接断言，不必起一整个 `WidgetTester`。
  static String? startupRedirect(BootstrapStatus bootstrap, String location) {
    if (bootstrap.phase == StartupPhase.unavailable) {
      return location == startupFailure ? null : startupFailure;
    }
    if (bootstrap.phase == StartupPhase.ready) {
      // 启动刚恢复：失败页不能再留着，否则用户按返回会回到一张陈旧的错误页。
      return location == startupFailure ? home : null;
    }
    return null;
  }
}

/// 每条路由渲染什么。由 `features/app/` 提供实现。
///
/// 用参数对象（`HomeArgs` 等）而不是 `GoRouterState`：页面不应该知道
/// go_router 的存在，否则换路由库就要改七个 feature。
abstract interface class RouterPages {
  /// 是否有收藏 —— 决定 `?tab=` 缺省时打开哪个标签（§2.2）。
  bool get hasFavorites;

  Widget home(HomeArgs args);

  /// 启动尚未有结论时渲染什么。
  ///
  /// 挂在 `/` 上而不是单独一条路由：启动页不应该有地址（深链、返回栈都
  /// 不该停在「正在打开」）。
  Widget startupLoading();

  Widget search(SearchArgs args);

  Widget settings();

  Widget about();

  Widget stats();

  Widget routeDetail(RouteDetailArgs args);

  Widget routeInsights(RouteInsightsArgs args);

  /// 线路地图页。参数与详情页同一套（要同一个方向、同一个候车站序号）。
  Widget routeMap(RouteDetailArgs args);

  Widget stopDetail(StopDetailArgs args);

  /// 地图对比页：把对比表里的线路叠在一张地图上。
  Widget compareMap();

  Widget startupFailure(BootstrapStatus bootstrap);
}

/// 未知路径的兜底页。
///
/// §2.2 要求「`errorBuilder` 重定向到 `/`，并弹 Toast『页面不存在』」。
/// 用重定向而不是在这里直接渲染首页：直接渲染会让地址栏（深链、返回栈）
/// 停在一个不存在的路径上，用户按返回又触发一次同样的错误。
class _UnknownRoutePage extends StatefulWidget {
  const _UnknownRoutePage();

  @override
  State<_UnknownRoutePage> createState() => _UnknownRoutePageState();
}

class _UnknownRoutePageState extends State<_UnknownRoutePage> {
  @override
  void initState() {
    super.initState();
    // 在下一帧做：`initState` 里直接 `go` 会在构建期间改路由表。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final GoRouter? router = GoRouter.maybeOf(context);
      if (router == null) return;
      router.go(TransitRouter.home);
      BusToast.show(context, '页面不存在');
    });
  }

  @override
  Widget build(BuildContext context) {
    // 占一帧。这里不画内容，避免闪一下再跳走。
    return const Scaffold(body: SizedBox.shrink());
  }
}
