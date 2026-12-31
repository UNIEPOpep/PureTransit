// 启动流程 + 路由装配。`docs/ARCHITECTURE.md` §2.4 的 `features/app/` 就是这里。
//
// 它解决一个具体问题：`openAppDatabase()` 与「读线路目录」都是**可能失败的
// 异步**操作，而 `main()` 里 `runApp()` 之前不能 `await`（`WidgetsFlutterBinding`
// 还没初始化完，而且 `main` 变 async 会让首帧延后）。所以启动过程本身要有一个
// 状态机：正在启动 / 启动失败 / 就绪，而**路由层要在第一帧之前就能读到它**
// （`docs/UI-DESIGN.md` §2.2 的 startup redirect）。
//
// 这就是 [BootstrapStatus] 的由来：它既是状态机，也是 `GoRouter` 的
// `refreshListenable`。三态与路由的对应关系：
//
// | 状态 | 渲染什么 |
// |---|---|
// | `opening` | `/` 上渲染启动页（不进失败页，那会让人以为已经失败） |
// | `unavailable` | 重定向到 `/startup-failure`，说明阶段并区分重试/重置 |
// | `ready` | 首页，深链直接可用 |
//
// 这是**唯一**允许 import `data/` 的 feature（它是组合根），因为装配必须同时
// 看到 Drift、仓储实现与上游客户端。其余 `features/*` 仍受 R3 约束。
//
// 失败时**不**退回「空数据库 + 空目录」：那会让用户看到一张没有线路的地图，
// 以为这个城市没有公交（R2）。要么正常启动，要么说清楚打不开。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../../composition/app_composition.dart';
import '../../core/app_info.dart';
import '../../core/coord/gcj02.dart';
import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/metro_link.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import '../../domain/policies/default_boarding_stop.dart';
import '../../domain/policies/nearby_catalog_match.dart';
import '../../domain/policies/stop_transfers.dart';
import '../../design_system/design_system.dart';
import '../../router/navigation_intent.dart';
import '../../router/router.dart';
import '../home/home_feed.dart';
import '../search/search_page.dart';
import '../route_detail/route_detail_page.dart';
import '../route_detail/route_map_page.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/nearby_stop.dart';
import '../compare/compare_controller.dart';
import '../compare/compare_map_page.dart';
import '../favorites/favorites_controller.dart';
import '../../domain/usecases/toggle_favorite.dart';
import '../favorites/favorites_sort_hint.dart';
import '../settings/dark_map_filter_controller.dart';
import '../shared/announcement_controller.dart';
import '../shared/announcement_views.dart';
import '../shared/app_update_controller.dart';
import '../settings/pack_update_controller.dart';
import '../../domain/entities/compare_route.dart';

import '../shared/nearby/nearby_controller.dart';
import '../../domain/policies/nearby_stop_clusters.dart';
import '../stop_detail/stop_detail_controller.dart';
import '../stop_detail/stop_detail_lines.dart';
import '../stop_detail/stop_detail_page.dart';
import '../route_insights/route_insights_page.dart';
import '../settings/settings_page.dart';
import '../stats/stats_page.dart';
import '../settings/theme_mode_controller.dart';
import '../shared/route/rail_orientation.dart';
import '../shared/route/terminus_index.dart';
import '../route_detail/route_detail_target.dart';
import 'about_page.dart';

/// 启动根：打开依赖，接上路由表。
class AppRoot extends StatefulWidget {
  const AppRoot({super.key, this.compose});

  /// 装配函数。默认调 `composeApp()`。
  ///
  /// 留成参数只为测试：`flutter test` 里可以传一个返回假依赖的实现，从而在
  /// 不起 `path_provider` 插件的情况下覆盖三态界面。
  final Future<AppDependencies> Function()? compose;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_pages.appUpdate?.resume());
      unawaited(_pages._packUpdate?.resume());
      unawaited(_pages.announcements?.resume());
    } else {
      _pages.announcements?.pause();
      _pages.appUpdate?.pause();
      _pages._packUpdate?.pause();
    }
  }

  /// 启动状态机兼 `refreshListenable`。
  final BootstrapStatus _bootstrap = BootstrapStatus();

  /// 路由表的页面实现。字段在依赖就绪时被填上，路由表本身只建一次 ——
  /// 重建 `GoRouter` 会丢掉当前导航栈。
  late final _LivePages _pages;

  late final GoRouter _router;

  /// toast 用的 messenger。
  ///
  /// **不能用 `_AppRootState.context`**（2026-12-17 真机）：那个 context 在
  /// `MaterialApp` **之上**，`ScaffoldMessenger.of` 沿祖先链找不到 messenger，
  /// 直接抛断言 —— 于是每条 toast 都炸，而调用点后面的代码（比如对比页的
  /// `_go(compareMap)`）一起没跑。真机表现就是「点了按钮没有任何反应」。
  ///
  /// 挂在 `MaterialApp.router` 的 `scaffoldMessengerKey` 上：它在 `MaterialApp`
  /// 之下，主题拿得到，`showSnackBar` 也直接有宿主。`MaterialApp.router` 的
  /// 构造函数不接受 `navigatorKey`（导航栈由 `routerConfig` 持有）。
  final GlobalKey<ScaffoldMessengerState> _messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// 主题模式。**在 `initState` 就建出来**：`MaterialApp` 第一帧就要有
  /// `themeMode`，而数据库是异步打开的。偏好存储在 `_pages.attach()` 之后
  /// 才绑得上，之前恒为「跟随系统」。
  final ThemeModeController _theme = ThemeModeController();

  /// 轨线朝向偏好（D6）。同样在首帧前建好：线路详情页一进来就要知道朝向，
  /// 偏好存储在 `_pages.attach()` 之后才绑得上，之前按默认横向。
  final RailOrientationController _railOrientation = RailOrientationController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pages = _LivePages(
      onUpdate: (version) {
        final messenger = _messengerKey.currentState;
        if (!mounted ||
            messenger == null ||
            _router.routeInformationProvider.value.uri.path != TransitRouter.home)
          return;
        BusToast.showThrough(
          messenger,
          '发现新版本 $version',
          duration: const Duration(seconds: 6),
          actionLabel: '查看更新',
          onAction: () => _pages._go(TransitRouter.settings),
        );
      },
      showToast: (String message) {
        final ScaffoldMessengerState? messenger = _messengerKey.currentState;
        // 首帧之前还没有 messenger：此时没有能承载提示的界面，静默丢弃
        // 比抛异常好 —— 抛出去会连带打断调用点后面真正要做的事。
        if (!mounted || messenger == null) return;
        BusToast.showThrough(messenger, message);
      },
    );
    _router = TransitRouter.build(
      bootstrap: _bootstrap,
      pages: _pages,
      // 这两个回调在**导航时**才被调用，那时依赖已经接上；在 `opening`
      // 阶段它们不会被问到（`/` 由启动页拦住，深链被 redirect 拦住）。
      lastDirectionOf: _pages.lastDirectionOf,
      stopCountOf: _pages.stopCountOf,
    );
    // 页面内部的跳转（换向、进站点、进分析）需要同一个 router；不能新建
    // 一个，否则会多出一套导航栈，返回键行为会分裂。
    // 定位结果异步到达：`_pages` 更新字段后调这里让首页重绘。
    // 卸载后不再 setState（异步回来时页面可能已经没了）。
    _pages.attachHomeRefresh(() {
      if (mounted) setState(() {});
    });
    _pages.attachRouter(_router);
    _pages.attachStartupActions(onRetry: _retryStartup, onResetOfflineData: _resetOfflineData);
    _start();
  }

  /// 重试：回到 opening 再走一遍装配。
  ///
  /// 先 `markOpening()` 再 `_start()`：失败页上的「重试」要有可见反馈（回到加载态），
  /// 否则连点两次看不出变化。
  void _retryStartup() {
    if (_pages.resetting.value) return;
    _bootstrap.markOpening();
    unawaited(_start());
  }

  /// 重置离线数据：必须二次确认（`docs/UI-DESIGN.md` §4.7）。
  ///
  /// 为什么重新装配一次而不是拿旧依赖：进入失败页时 `_start()` 已把依赖 dispose
  /// 了（无包分支里的 `await deps.dispose()`），手上没有能连上库的对象。
  Future<void> _resetOfflineData() async {
    if (_pages.resetting.value) return;
    final bool? confirmed = await _askResetConfirmation();
    if (confirmed != true || !mounted) return;

    _pages.resetting.value = true;
    try {
      final AppDependencies deps = await (widget.compose ?? composeApp)();
      await deps.catalogDao.resetPackData();
      await deps.dispose();
    } on Object catch (error) {
      // 重置本身失败不换页：用户已经在失败页了，能做的只是告诉他「没成功」。
      if (mounted) BusToast.show(context, _resetFailureText(error));
      return;
    } finally {
      _pages.resetting.value = false;
    }
    if (!mounted) return;
    // 清完回到 opening 重新装配：内置包会被 `installBuiltinPack` 重新导一遍。
    _bootstrap.markOpening();
    await _start();
  }

  Future<bool?> _askResetConfirmation() {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: ctx.colors.surfaceRaised,
        title: Text('重置离线数据？', style: ctx.type.title),
        content: Text(
          '会清空下载与内置的离线数据包，然后重新导入。'
          '收藏、对比、主题偏好不会被删除。',
          style: ctx.type.body,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('取消', style: ctx.type.body),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('重置', style: ctx.type.bodyStrong),
          ),
        ],
      ),
    );
  }

  /// 重置失败的展示文案。`Failure` 已脱敏，其它异常只给类别不给原文（R6）。
  String _resetFailureText(Object error) {
    if (error is Failure) return error.message;
    debugPrint('重置离线数据失败：${error.runtimeType}');
    return ErrorCodes.dbQueryFailed.message;
  }

  Future<void> _start() async {
    try {
      final AppDependencies deps = await (widget.compose ?? composeApp)();
      if (!mounted) {
        // 页面已经销毁（用户在启动过程中退出）。关掉刚打开的库，否则连接泄漏。
        await deps.dispose();
        return;
      }
      // 一个包都没有：首次安装且内置包也没装上。这是「成功的装配」，
      // 不会走 catch，必须在这里判（`docs/UI-DESIGN.md` §4.7 的全屏阻断）。
      // 目录为空时不能放用户进一个没有线路的首页：那不是「空状态」，是数据缺失。
      if (deps.activePackVersion == null) {
        await deps.dispose();
        if (!mounted) return;
        _bootstrap.markUnavailable(
          stage: StartupFailureStage.missingPack,
          failure: Failure.of(ErrorCodes.packAbsent),
        );
        return;
      }
      _pages.attach(deps);
      _pages.attachTheme(_theme);
      _pages.attachRailOrientation(_railOrientation);
      _theme.bindPreferences(deps.preferences);
      // 轨线朝向与主题同一个节奏：先绑存储再读，不 await，失败由详情页菜单
      // 侧如实显示（默认横向已经可用）。
      _railOrientation.bindPreferences(deps.preferences);
      unawaited(_railOrientation.load());
      // 不 await：主题读盘失败/慢不该拖住首帧。读到后 `AnimatedBuilder`
      // 会让 `MaterialApp.themeMode` 跟上，失败则由设置页如实显示。
      unawaited(_theme.load());
      _bootstrap.markReady();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          unawaited(_pages.appUpdate?.resume());
          unawaited(_pages._packUpdate?.resume());
          unawaited(_pages.announcements?.resume());
        }
      });
      // ETA 在首帧之后才取（`docs/UI-DESIGN.md` §5 的冷启动顺序）。放这里而
      // 不是 `composeApp()`：那条链路上多等一个网络往返，首页就晚那么多出现。
      // 失败由 `FavoritesController` 自己折进每条收藏的状态，不会冒到这里。
      unawaited(deps.favorites.controller.refreshEta());
    } on Object catch (error) {
      if (!mounted) return;
      _bootstrap.markUnavailable(stage: _stageOf(error), failure: _asFailure(error));
    }
  }

  /// 失败落在哪一段。
  ///
  /// 「打不开库」与「没有数据包」在装配阶段的表现不同：前者抛异常，后者
  /// 是一个**成功**的装配但 `activePackVersion` 为 `null`。所以这里先看
  /// 异常类型，再交给 [AppDependencies] 判断 —— 但异常路径里拿不到依赖，
  /// 于是「没有数据包」这一支必须在成功路径上判。
  StartupFailureStage _stageOf(Object error) {
    if (error is Failure && error.code == ErrorCodes.packVersionIncompatible.code) {
      return StartupFailureStage.missingPack;
    }
    return StartupFailureStage.database;
  }

  /// 把启动期抛出的任何东西折成 [Failure]，用于展示。
  ///
  /// `Failure` 原样返回（它已经脱敏过）；其它异常一律映射成 `DB_OPEN_FAILED`
  /// —— 启动阶段能抛的几乎只有「打不开库」与「查不了库」，而这两者给用户的
  /// 动作都是「重启 App」。真实异常文本只写进日志，不进 UI（R6）。
  Failure _asFailure(Object? error) {
    if (error is Failure) return error;
    debugPrint('启动失败：${error.runtimeType}');
    return Failure.of(ErrorCodes.dbOpenFailed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    _pages.disposeControllers();
    _theme.dispose();
    _bootstrap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _theme,
      builder: (BuildContext context, Widget? child) => MaterialApp.router(
        scaffoldMessengerKey: _messengerKey,
        title: kAppName,
        // 关掉右上角的 debug 角标，否则它会压在地图标注的正上方。
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        // 主题模式持久化在 `app_prefs`（§4.6「偏好存储」）。读不到时是
        // 「跟随系统」，不假装记得用户的选择（R2）。
        themeMode: _theme.mode,
        // 中文界面。`zh` 让 Material / Cupertino 自带控件说中文（日期选择器、
        // 复制粘贴菜单、许可证页标题 `Licenses` → `开源许可`）。
        //
        // 为什么只声明 `zh` 一个：本项目是单一中文市场的工具，「跟随系统语言
        // 切到英文」没有产品意义，反而会让一处中文、一处英文的混合界面更常见。
        // `locale` 固定为 `zh` 也顺带避免了另一件事 —— 系统是英文时
        // Material 控件会全部变英文，而本项目自己的文案没有英文版本。
        locale: const Locale('zh'),
        supportedLocales: const <Locale>[Locale('zh')],
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: _router,
      ),
    );
  }
}

/// [RouterPages] 的可变实现：依赖还没就绪时首页不可用，就绪后接上。
///
/// 为什么可变：`GoRouter` 的 route builder 是在**导航时**调用的，不是构造时。
/// 所以「先建路由表、后填依赖」是安全的 —— 但必须保证依赖没填时不会被调，
/// 这一点由 `opening` 阶段的启动页兜住（见 [TransitRouter.build]）。
final class _LivePages implements RouterPages {
  _LivePages({required this.showToast, required this.onUpdate});
  final void Function(String) onUpdate;
  AppUpdateController? appUpdate;
  AnnouncementController? announcements;

  /// 弹一条短提示。由 `_AppRootState` 注入 —— 这里没有 `BuildContext`。
  final void Function(String message) showToast;

  AppDependencies? _deps;

  /// 主题控制器。设置页要改它，`AppRoot` 要用它喂 `MaterialApp.themeMode`，
  /// 所以由组合根持有、这里只记一个引用。
  ThemeModeController? _theme;

  void attachTheme(ThemeModeController theme) => _theme = theme;

  /// 轨线朝向控制器（D6）。同上：`AppRoot` 建它、绑存储，详情页改它。
  RailOrientationController? _railOrientation;

  void attachRailOrientation(RailOrientationController railOrientation) {
    _railOrientation = railOrientation;
  }

  /// 路由表。`attachRouter` 在 `TransitRouter.build` 之后立刻调用。
  GoRouter? _router;

  void attach(AppDependencies deps) {
    _deps = deps;
    // 分析页「线路概况」要标每站能换乘几条别的线路。按目录建一次索引
    // （O(站点数)），之后每站一次 O(同名站数) 查询 —— 逐站重扫全目录会
    // 变成「打开概况页扫几十万次」。
    _stopTransfers = StopTransferIndex.fromDirections(deps.catalogDirections);
    _stopTermini = TerminusIndex(deps.catalogDirections);
    // 附近标签：定位 → 周边站点（CMD=106）。控制器不自己查网络，
    // 只编排 `LocationSource` 与 `RouteSearchRepository` 两件事。
    _nearby = NearbyController(location: deps.location, search: deps.searchRepository)
      ..addListener(_onNearbyChanged);
    unawaited(_nearby!.load());
    // 对比表要在首屏就有内容：面板一打开就读库，而不是点标签才读。
    final CompareController compare = CompareController(repository: deps.compare);
    _compare = compare;
    unawaited(compare.load());
    // 收藏排序提示：绑存储并读一次。读失败由控制器自己带 `Failure` 出，
    // 界面照常显示提示（宁可多教一次，也不能让需要它的人看不到）。
    _sortHint.bindPreferences(deps.preferences);
    unawaited(_sortHint.load());
    _darkMap.bindPreferences(deps.preferences);
    unawaited(_darkMap.load());
    _packUpdate?.dispose();
    appUpdate?.dispose();
    announcements?.dispose();
    announcements = AnnouncementController(port: deps.announcements, preferences: deps.preferences)
      ..setCatalog(deps.catalogDirections);
    appUpdate = AppUpdateController(
      port: deps.appUpdater,
      preferences: deps.preferences,
      onAvailable: onUpdate,
    );
    _packUpdate = PackUpdateController(
      port: deps.packUpdater,
      preferences: deps.preferences,
      onInstalled: () => _reloadCatalog(deps),
    );
  }

  /// 远端离线包导入成功后：重读目录快照、重建换乘/终点站索引，并通知页面重绘。
  Future<void> _reloadCatalog(AppDependencies deps) async {
    if (!identical(_deps, deps)) return;
    await deps.reloadCatalog();
    if (!identical(_deps, deps)) return;
    _stopTransfers = StopTransferIndex.fromDirections(deps.catalogDirections);
    _stopTermini = TerminusIndex(deps.catalogDirections);
    announcements?.setCatalog(deps.catalogDirections);
    // 路由持有已创建的页面，单独刷新根主题无法更新首页中的旧目录引用。
    _router?.refresh();
    _refreshHome();
  }

  CompareController? _compare;

  /// 收藏排序一次性提示（D2）。提示「关过一次就不再出现」要跨会话，
  /// 所以它在 `attach` 里绑上偏好存储、启动时读一次。
  final FavoritesSortHintController _sortHint = FavoritesSortHintController();

  /// 深色地图方式（D5）。与主题同一节奏：先绑存储再读一次，读到后地图瓦片
  /// 滤镜跟着变；读失败由 `DarkMapFilterController.failure` 带出，地图用定型
  /// 默认 `nightBlend` 照常工作。
  final DarkMapFilterController _darkMap = DarkMapFilterController();

  PackUpdateController? _packUpdate;

  /// 换乘条数查表。目录为空时仍是空索引：页面据 `null` 显示「不知道」，
  /// 不显示「0 条」。
  StopTransferIndex? _stopTransfers;

  /// 终点站索引。分析页的线路概况与站点详情的多站台标题都要它 ——
  /// 按目录建一次（O(线路数)），避免每个页面自己扫一遍。
  TerminusIndex? _stopTermini;

  /// 附近标签的控制器。装配时建一次 —— 每次进标签重建会让已定位的结果
  /// 丢掉，用户切回来又要等一次定位。
  NearbyController? _nearby;

  /// 最近一次已知的当前位置，喂给地图上的蓝点。
  ///
  /// 只在 `NearbyReady` 时更新：`NearbyReady.center` 是「这次查询用的坐标」，
  /// 与站点列表同源，不会出现「按 A 点查的站、蓝点画在 B 点」。定位失败或
  /// 没权限时保持 `null` —— 地图上不画假点（R2）。
  GeoPoint? _userPosition;

  void _onNearbyChanged() {
    final NearbyState state = _nearby?.state ?? const NearbyIdle();
    if (state is! NearbyReady) return;
    if (_userPosition == state.center) return;
    _userPosition = state.center;
    _refreshHome();
  }

  /// 让首页重绘。由 `_AppRootState` 注入 —— 这里没有 `BuildContext`。
  void _refreshHome() {
    final void Function()? refresh = _refreshHomeHook;
    if (refresh != null) refresh();
  }

  void attachHomeRefresh(void Function() refresh) => _refreshHomeHook = refresh;

  void Function()? _refreshHomeHook;

  /// 最近一次已知的当前位置。`null` = 没有定位 —— 地图上不画假点（R2）。
  GeoPoint? get userPosition => _userPosition;

  /// 释放组合根替页面建的可变对象（依赖本身由 `AppDependencies.dispose` 管）。
  void disposeControllers() {
    _deps = null;
    _nearby?.removeListener(_onNearbyChanged);
    _nearby = null;
    _compare?.dispose();
    _compare = null;
    _sortHint.dispose();
    _darkMap.dispose();
    _packUpdate?.dispose();
    _packUpdate = null;
    appUpdate?.dispose();
    appUpdate = null;
    announcements?.dispose();
    announcements = null;
  }

  void attachRouter(GoRouter router) => _router = router;

  /// 开一次 `mode=compare` 的搜索，把选中的方向加进对比表。
  ///
  /// 用 `router.push` 而不是 `go`：对比选择要能「返回取消」，`go` 会把
  /// `/` 从栈里换掉，返回键就直接退出 App 了。
  Future<void> addCompareViaSearch() async {
    final GoRouter? router = _router;
    final CompareController? compare = _compare;
    if (router == null || compare == null) return;

    final SearchPick? picked = await router.push<SearchPick>(
      '${TransitRouter.search}?mode=compare',
    );
    if (picked == null) return;

    await addCompareDirection(picked.routeDirection);
  }

  /// 把一条线路方向加入对比表（线路详情页底部「对比」按钮）。
  ///
  /// 与 [addCompareViaSearch] 分开是因为入口不同：那个要先推搜索页选方向，
  /// 这个方向已经确定。**加完不跳页** —— 用户正在看这条线，把他踢到首页
  /// 就是「点了就返回首页」那个投诉（用户 2026-12-14 第 2、6 条）。
  Future<void> addCompareDirection(RouteDirection direction) async {
    final CompareController? compare = _compare;
    if (compare == null) return;
    final CompareAddResult result = await compare.addDirection(direction);
    switch (result) {
      case CompareAddResult.failed:
        showToast('加入对比失败，请重试');
      case CompareAddResult.added:
        showToast('已加入对比，共 ${compare.routes.length} 条');
      case CompareAddResult.duplicate:
        showToast('这条线路已经在对比里了');
      case CompareAddResult.full:
        showToast('对比最多 $maxCompareRoutes 条，先移除一条');
    }
  }

  /// 该线路上次看的方向。
  ///
  /// 还没有持久化（设置页是 §8 第 7 步剩余工作），所以如实返回 `null` ——
  /// 这让 `RouteDetailArgs.parse` 走 `upper` 兜底，而不是假装记得上次。
  Direction? lastDirectionOf(String routeId) => null;

  /// 这条线路方向对应的收藏键。
  ///
  /// 收藏对象是「整条线路的这个方向」，不带站序（`stationSequence: null`）：
  /// 线路页星标收藏的是这条线，不是「上一刻碰巧在看的第 12 站」。
  FavoriteKey _favoriteKeyOf(RouteDirection direction) => FavoriteKey(
    kind: FavoriteKind.direction,
    targetId: direction.route.id,
    direction: direction.direction,
  );

  bool _isFavoriteDirection(RouteDirection direction) {
    final AppDependencies? deps = _deps;
    if (deps == null) return false;
    final FavoriteKey key = _favoriteKeyOf(direction);
    return deps.favorites.controller.favorites.any((Favorite f) => f.key == key);
  }

  /// 线路页星标：收藏 / 取消收藏这条线路方向。
  ///
  /// 与地图页 `_toggleFavoriteRoute` 同口径（`FavoriteKind.direction`），但
  /// 不带站序 —— 线路页的对象是「线路」，地图页的面板是「焦点站」。
  Future<void> _toggleFavoriteDirection(RouteDirection direction) async {
    final AppDependencies? deps = _deps;
    if (deps == null) return;
    final FavoritesController favorites = deps.favorites.controller;
    final FavoriteKey key = _favoriteKeyOf(direction);
    final int existing = favorites.favorites.indexWhere((Favorite f) => f.key == key);
    if (existing >= 0) {
      final bool ok = await favorites.remove(key);
      if (ok) showToast('已取消收藏');
      return;
    }
    final ToggleFavoriteResult? result = await favorites.toggle(
      Favorite(
        id: Favorite.notPersistedId,
        key: key,
        displayName: direction.route.displayName,
        createdAt: DateTime.now().toUtc(),
      ),
    );
    if (result == null || !result.added) return;
    final int index = favorites.favorites.indexWhere((Favorite f) => f.key == key);
    if (index < 0) {
      showToast('已收藏');
      return;
    }
    showToast('已收藏，排在第 ${index + 1} 位');
  }

  /// 静态包里该方向的站数。解析不到就是 `null`（= 无法判越界）。
  int? stopCountOf(String routeId, Direction direction) {
    final AppDependencies? deps = _deps;
    if (deps == null) return null;
    return resolveRouteDetailTarget(
      deps.catalogDirections,
      routeId: routeId,
      direction: direction,
    )?.direction.stops.length;
  }

  @override
  bool get hasFavorites => _deps?.favorites.controller.favorites.isNotEmpty ?? false;

  @override
  Widget startupLoading() => const StartupLoadingPage();

  /// 启动失败页的两个动作（由组合根 `_AppRootState` 注入）。
  VoidCallback? _retryStartup;
  Future<void> Function()? _resetOfflineData;

  /// 「重置中」状态。用 `ValueNotifier` 而不是读一个普通字段：
  /// 路由 builder 只在导航时跑，普通字段变了页面不会重建，按钮会一直显示
  /// 「未点」。
  final ValueNotifier<bool> resetting = ValueNotifier<bool>(false);

  void attachStartupActions({
    required VoidCallback onRetry,
    required Future<void> Function() onResetOfflineData,
  }) {
    _retryStartup = onRetry;
    _resetOfflineData = onResetOfflineData;
  }

  @override
  Widget startupFailure(BootstrapStatus bootstrap) => ValueListenableBuilder<bool>(
    valueListenable: resetting,
    builder: (BuildContext context, bool isResetting, Widget? _) => StartupFailurePage(
      bootstrap: bootstrap,
      onRetry: _retryStartup,
      onResetOfflineData: _resetOfflineData,
      resetting: isResetting,
    ),
  );

  @override
  Widget home(HomeArgs args) {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      // 防御：正常路径下 `opening` 已经把这里挡住，走到这里说明
      // `markReady()` 与 `attach()` 的先后顺序被改坏了。宁可显示启动页，
      // 也不要拿空依赖去建页面（那会显示一张没有线路的地图，R2）。
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    return HomeFeed(
      favorites: deps.favorites.controller,
      announcements: announcements,
      termini: _stopTermini,
      transfers: _stopTransfers,
      favoriteActions: (
        sortHint: _sortHint,
        addToCompare: (favorite) {
          final direction = favorite.key.direction;
          if (direction == null) return;
          final target = resolveRouteDetailTarget(
            deps.catalogDirections,
            routeId: favorite.key.targetId,
            direction: direction,
          );
          if (target == null || target.directionAdjusted) {
            showToast('当前数据包未收录这个方向，无法加入对比');
            return;
          }
          unawaited(addCompareDirection(target.direction));
        },
      ),
      catalog: deps.catalogDirections,
      // 附近每站每方向的 ETA（用户 2026-12-19）。复用一个 `GetEtaForStops`：
      // 它只是仓储的一层薄封装，真正的限流在全局 `RateLimiter` 里，多一个
      // 实例不会多一份配额，但会让「同一秒内的请求」分散到两个对象上，
      // 排查次数时容易数错。
      etaForStops: deps.favorites.getEtaForStops,
      activePackVersion: deps.activePackVersion,
      nearby: _nearby,
      onOpenFavorite: _openFavorite,
      onOpenSearch: () => _go(TransitRouter.search),
      onOpenSettings: () => _go(TransitRouter.settings),
      onOpenAbout: () => _go(TransitRouter.about),
      // 点周边站点：CMD=106 不返回站点 id，解析层用「站名 + 坐标」合成的
      // id 在静态包里不存在。所以先按共站规则在目录里找回真实 `stop.id`；
      // 找不回（包按需裁剪）就退回按站名搜索，而不是打开一个「未找到」的页。
      onOpenNearbyRoute: (String routeName, Direction routeDirection, String stopName) {
        // 附近卡片只给站名；锚站（静态包里的具体站）要按共站规则从这一行的
        // 代表站找回，拿不到 id 就只按站名数站序。
        final NearbyStop? row = _nearbyRowNamed(stopName);
        final Stop? anchor = row == null
            ? null
            : _stopTransfers?.stopAt(row.stop.name, row.stop.position);
        _openNearbyRoute(routeName, routeDirection, stopName, anchor?.id);
      },
      onOpenNearbyStop: (NearbyStop nearby) {
        final String? stopId = resolveCatalogStopId(deps.catalogDirections, nearby);
        if (stopId == null) {
          _go('${TransitRouter.search}?q=${Uri.encodeQueryComponent(nearby.stop.name)}');
          return;
        }
        // 一行「附近」画的是一个**站簇**（同站名、相距 ≤ 50 m 的若干条线路各
        // 有一条记录），所以进详情页要把整簇的站台 id 一起带过去。只带一个
        // id 会出现「首页 5 个徽标、点进去 1 条线路」（2026-12-11 真机缺陷）。
        final Stop? resolved = _catalogStopById(deps.catalogDirections, stopId);
        final List<String>? cluster = resolved == null
            ? null
            : _stopTransfers?.coLocatedStopIds(resolved);
        _go(
          cluster == null
              ? TransitRouter.stopDetail(stopId)
              : TransitRouter.stopDetailWithPlatforms(stopId, cluster),
        );
      },
      onOpenAppSettings: () => unawaited(_openAppSettings()),
      // 对比段（用户 2026-12-14 第 3、6 条）：站点详情勾完「在地图上对比（n）」
      // 会 `go('/?tab=compare')`，首页必须有段落接住。
      compare: _compare,
      onOpenCompareRoute: (CompareRoute route) => _go(
        '${TransitRouter.routeDetail(route.routeId)}'
        '${_query(<String, String?>{'dir': route.direction.name})}',
      ),
      onAddCompare: () => unawaited(addCompareViaSearch()),
      onOpenCompareStop: (ids) => _go(TransitRouter.stopDetailWithPlatforms(ids.first, ids)),
      // 用户 2026-12-15 第 ③ 条「我要求的地图对比呢」：对比段自己要有进
      // 地图的入口 —— 那条视频/地图的主场在这里，不在站点详情页的浮层里。
      onOpenCompareMap: () => _go(TransitRouter.compareMap),
    );
  }

  /// 按 id 在目录里找回站点对象（`null` = 包里没有这个 id）。
  ///
  /// 之所以不直接查 `StopTransferIndex`：它按规范化站名分组，入参要一个
  /// `Stop`，而路由只给 id。这一步很便宜（一次全目录扫描，只在点击时跑一次），
  /// 所以不做缓存。
  static Stop? _catalogStopById(Iterable<RouteDirection> directions, String stopId) {
    for (final RouteDirection direction in directions) {
      for (final Stop stop in direction.stops) {
        if (stop.id == stopId) return stop;
      }
    }
    return null;
  }

  /// 站点页逐条加入。部分失败时保留已写入的方向，不把失败说成全部成功。
  Future<void> _compareOnMap(List<RouteDirection> picked) async {
    final CompareController? compare = _compare;
    if (compare == null) return;
    int added = 0;
    int duplicate = 0;
    int full = 0;
    int failed = 0;
    for (final direction in picked) {
      switch (await compare.addDirection(direction)) {
        case CompareAddResult.added:
          added++;
        case CompareAddResult.duplicate:
          duplicate++;
        case CompareAddResult.full:
          full++;
        case CompareAddResult.failed:
          failed++;
      }
    }
    if (failed > 0) {
      showToast(added == 0 ? '加入对比失败，请重试' : '已加入 $added 条，$failed 条保存失败');
      if (added == 0) return;
    } else if (full > 0) {
      showToast('最多同时对比 $maxCompareRoutes 条线路');
    } else if (added > 0) {
      showToast('已加入对比，共 ${compare.routes.length} 条');
    } else if (duplicate > 0) {
      showToast('这些线路已经在对比里了');
    }
    // 用户第 ③ 条：「勾了对比就该看到地图」。勾完直接进对比地图，
    // 不再只把人丢回首页 —— 那样用户还得再点一次地理感叹号才知道能看地图。
    _go(TransitRouter.compareMap);
  }

  /// 路由层的 `HomeTab` 与面板层的 `HomeTab` 是两个库里的同名枚举。
  ///
  /// 不让 `features/` 直接 import `router/`：依赖方向是 features → domain，
  /// 路由表属于装配层。这里做一次显式映射，两边各自演进互不牵连。

  /// 点收藏：线路类进线路详情，站点类进站点详情。
  ///
  /// `targetId` 是持久化的身份（线路名或站 id），不是展示名快照 ——
  /// `displayName` 会在静态包换版后过期，拿它拼 URL 会 404（§4.1）。
  /// 点「附近」卡片上某条线路的方向：带着这一站的站名进那条线。
  ///
  /// 用户 2026-12-13 第 10 条。线路用名字找而不是 id：CMD=106 的附近记录
  /// 只有站名，目录里的 id 是静态包的线路 id，两者没有交集；线路名是唯一
  /// 两边都有的键。同名多方向时按 `direction` 取，取不到就进线路默认方向
  /// （详情页会自己解析），不编一个站序 —— `seq` 只在这一站的站表里能对上时
  /// 才带，对不上就不带，详情页按默认候车站展示。
  /// 附近列表里站名为 [stopName] 的那一行（取离用户最近的一条）。
  NearbyStop? _nearbyRowNamed(String stopName) {
    final state = _nearby?.visibleResult;
    if (state == null) return null;
    for (final NearbyStopGroup group in state.groups) {
      if (group.representative.stop.name == stopName) return group.representative;
    }
    return null;
  }

  void _openNearbyRoute(
    String routeName,
    Direction direction,
    String stopName, [
    String? anchorStopId,
  ]) {
    final AppDependencies? deps = _deps;
    if (deps == null) return;
    final String? routeId = resolveRouteIdByName(deps.catalogDirections, routeName);
    if (routeId == null) {
      _go('${TransitRouter.search}?q=${Uri.encodeQueryComponent(routeName)}');
      return;
    }
    final int? sequence = resolveStationSequence(
      deps.catalogDirections,
      routeId: routeId,
      direction: direction,
      stopName: stopName,
      stopId: anchorStopId,
    );
    _go(
      TransitRouter.routeDetail(routeId) +
          _query(<String, String?>{'dir': direction.name, 'seq': sequence?.toString()}),
    );
  }

  void _openFavorite(Favorite favorite) {
    final String target = Uri.encodeComponent(favorite.key.targetId);
    switch (favorite.key.kind) {
      case FavoriteKind.stop:
        _go('/stop/$target');
      case FavoriteKind.direction:
        final Direction? direction = favorite.key.direction;
        final int? station = favorite.key.stationSequence;
        _go(
          '/route/$target?dir=${direction?.name ?? Direction.upper.name}'
          '${station == null ? '' : '&seq=$station'}',
        );
      case FavoriteKind.route:
        _go('/route/$target');
    }
  }

  @override
  Widget search(SearchArgs args) {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    return SearchPage(
      controller: deps.search,
      history: deps.searchHistory,
      initialQuery: args.initialQuery,
      compareMode: args.mode == SearchMode.compare,
      // 普通模式：点方向行跳到详情。对比模式不传，页面改为 `pop` 带回结果。
      onOpenDirection: args.mode == SearchMode.compare ? null : _openDirection,
      onOpenStop: args.mode == SearchMode.compare
          ? null
          : (ids) => _go(TransitRouter.stopDetailWithPlatforms(ids.first, ids)),
      userPosition: _userPosition,
      // 方向行补首末班：`CMD=102` 的返回没有这两段时间，只有静态包的方向表
      // 有（`ARCHITECTURE.md` §6.5）。不给目录时方向行只写终点站。
      catalog: deps.catalogDirections,
    );
  }

  /// 从搜索结果跳线路详情。`dir` 用枚举名（`upper` / `down`），与
  /// `RouteDetailArgs.parse` 的解析规则一致（`docs/UI-DESIGN.md` §2.2）。
  void _openDirection(RouteDirection direction) {
    final String name = Uri.encodeComponent(direction.route.name);
    _go('/route/$name?dir=${direction.direction.name}');
  }

  @override
  Widget settings() {
    final AppDependencies? deps = _deps;
    final ThemeModeController? theme = _theme;
    if (deps == null || theme == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    return SettingsPage(
      theme: theme,
      darkMap: _darkMap,
      activePackVersion: deps.activePackVersion,
      // 上下行分开计数与 `AppDependencies.catalogDirections` 一致：
      // 设置页说的是「线路方向」，不把一条线的两个方向说成两条线。
      routeCount: deps.catalogDirections.length,
      onOpenStats: () => _go(TransitRouter.stats),
      onOpenAbout: () => _go(TransitRouter.about),
      packUpdate: _packUpdate,
      appUpdate: appUpdate,
    );
  }

  @override
  Widget about() => AboutPage(activePackVersion: _deps?.activePackVersion);

  @override
  Widget routeMap(RouteDetailArgs args) {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    final RouteDetailTarget? target = resolveRouteDetailTarget(
      deps.catalogDirections,
      routeId: args.routeId,
      direction: args.direction,
    );
    if (target == null) return RouteNotFoundPage(routeId: args.routeId);
    final RouteDirection direction = target.direction;
    return RouteMapPage(
      direction: direction,
      // 折线按需读、按需解：这一页只看一条线，不必先解整个包
      // （`PolylineStore` 头注）。
      polylineLoader: (String routeId, String dir) =>
          deps.catalogDao.loadPolyline(routeId: routeId, direction: dir),
      boardingIndex: _clampStationIndex(args.stationIndex, direction.stops.length),
      onOpenStop: (Stop stop) => _go(TransitRouter.stopDetail(stop.id)),
      // 车辆与路况：用户 2026-12-13 第 9 条要求地图页也能看到车辆位置和
      // 实时路况色块。端口与详情页同一个（`vehicleFetcherFor`），不另开一套。
      vehicleFetcher: deps.vehicleFetcherFor(direction),
    );
  }

  @override
  Widget stats() {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    return StatsPage(
      repository: deps.stats,
      terminusIndex: _stopTermini,
      onOpenSettings: () => _go(TransitRouter.settings),
    );
  }

  @override
  Widget routeDetail(RouteDetailArgs args) {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }

    final RouteDetailTarget? target = resolveRouteDetailTarget(
      deps.catalogDirections,
      routeId: args.routeId,
      direction: args.direction,
    );
    if (target == null) {
      // 解析不到就不建详情页：拿首条线路顶替会把别人的到站时间挂在
      // 这条链接下面（R2）。也不发 ETA 请求。
      return RouteNotFoundPage(routeId: args.routeId);
    }

    final RouteDirection direction = target.direction;
    final int? explicitIndex = _clampStationIndex(args.stationIndex, direction.stops.length);
    // §4.2「默认候车站」第 2 条：没有显式 seq 时，定位在 1.5km 内就选该方向
    // 最近且有可靠坐标的站；并列或超阈值不猜（`resolveDefaultBoarding`）。
    // 定位还没回来（`_userPosition == null`）时不猜，等用户点站。
    final int? stationIndex = explicitIndex ?? _defaultBoardingIndex(direction);

    return RouteDetailPage(
      direction: direction,
      announcements: switch (announcements) {
        final c? => RelatedAnnouncements(
          controller: c,
          matches: (n) =>
              n.matchesRoute(direction.route.id, direction.direction, name: direction.route.name),
        ),
        null => null,
      },
      getEtaForStops: deps.favorites.getEtaForStops,
      vehicleFetcher: deps.vehicleFetcherFor(direction),
      initialStationIndex: stationIndex,
      metroLinks:
          deps.metroLinks[(direction.route.id, direction.direction.name)] ??
          const <int, List<MetroLink>>{},
      otherDirection: target.other,
      railOrientation: _railOrientation,
      // 同站其它线路（用户 2026-12-13 第 5 条）：按当前候车站解析，
      // 换站后下一轮刷新自动换一组线路（`SameStationRoutesResolver` 注释）。
      sameStationResolver: (Stop boarding) =>
          _stopTransfers?.sameStationRoutes(direction.key, boarding),
      onOpenSameStationRoute: (RouteDirection other, int stationIndex) => _go(
        '${TransitRouter.routeDetail(other.route.id)}'
        '${_query(<String, String?>{'dir': other.direction.name, 'seq': stationIndex < 0 ? null : (stationIndex + 1).toString()})}',
      ),
      notice: _routeDetailNotice(args: args, target: target),
      onSwitchDirection: (Direction next, int? nextStationIndex) {
        // 站序只在**页面按站点身份匹配上了**才带过来（`§4.2`）：环线首尾
        // 同名、同名多候选、缺坐标、太远这几种情况页面不会给索引，这里也就
        // 不带 `seq`，让用户重新点站。带一个没匹配上的旧站序等于编数据。
        _go(
          '${TransitRouter.routeDetail(direction.route.id)}'
          '${_query(<String, String?>{'dir': next.name, 'seq': nextStationIndex == null ? null : (nextStationIndex + 1).toString()})}',
        );
      },
      // 地图不再是 `?view=map` 的另一种渲染，而是详情页下的独立页
      // （`/route/:id/map`）：按返回回到轨线，与掌上公交的层级一致。
      // 参数是页面上**当前**的候车站，不是构建时的 `sequence`：用户换站后
      // 点地图/分析，目标页必须跟到同一站。
      onOpenMap: (int? current) => _go(
        '${TransitRouter.routeMap(direction.route.id)}'
        '${_query(<String, String?>{'dir': direction.direction.name, 'seq': _seqParam(current)})}',
      ),
      onOpenInsights: (int? current) =>
          _go(TransitRouter.insightsAtStation(direction.route.id, direction.direction, current)),
      onOpenStop: (String stopId) => _go(TransitRouter.stopDetail(stopId)),
      // 「对比」（用户 2026-12-14 第 6 条）：把当前线路方向加入对比表。
      // 加完只弹 Toast、不跳页 —— 用户是在看这条线的详情，不该被踢走。
      onAddToCompare: () => unawaited(addCompareDirection(direction)),
      isInCompare: () => CompareRoute.findFor(_compare?.routes ?? const [], direction) != null,
      // 收藏（用户 2026-12-15 第 1 条）：线路页右上角星标。收藏的对象是
      // **这条线路的这个方向**（`FavoriteKind.direction` + `direction`，不记站序），
      // 与地图页 `_toggleFavoriteRoute` 同一口径，不然同一方向在两个入口会
      // 变成两条不同记录。
      onToggleFavorite: () => unawaited(_toggleFavoriteDirection(direction)),
      // 传回调而不是快照：页面 setState 不会重新构造 widget，快照永远是
      // 进页面那一刻的值，点了星标图标不会翻（2026-12-16 真机实测）。
      isFavorite: () => _isFavoriteDirection(direction),
      // 对比指引（用户 2026-12-15 第 2 条）。
      compareCount: () => _compare?.visibleRoutes.length ?? 0,
      onOpenCompare: () => _go('${TransitRouter.home}?tab=${HomeTab.compare.name}'),
      // 两个控制器只通知重建；页面在同一帧读取星标、对比条数与当前方向成员状态。
      refreshListenable: Listenable.merge(<Listenable?>[_compare, deps.favorites.controller]),
    );
  }

  /// 页首横幅：只放「用户必须知道」的两件事。
  String? _routeDetailNotice({required RouteDetailArgs args, required RouteDetailTarget target}) {
    final List<String> notices = <String>[];
    if (target.directionAdjusted) {
      // 用终点站说「先看哪一条」，不用「上行/下行」（上游编号，对用户没意义）。
      // URL 要的那个方向在包里没有站表，所以它自己没有终点站名可说 ——
      // 这里只描述**能看的那一条**，不假装知道另一个方向开往哪里（R2）。
      notices.add('URL 要的方向在当前数据包里没有站序，先看${_towardText(target.direction)}。');
    }
    return notices.isEmpty ? null : notices.join('\n');
  }

  /// 「往 X 的这条」；站表为空时如实说没有。
  static String _towardText(RouteDirection direction) {
    final List<Stop> stops = direction.stops;
    if (stops.isEmpty) return '这条';
    return '往 ${stops.last.name} 的这条';
  }

  /// 没给 `seq` 时的默认候车站（§4.2 第 2 条）。
  ///
  /// 只在拿到过定位（`_userPosition`）时才有候选；定位失败/未授权时返回
  /// `null`，页面按规则 3 显示「点选下方站点查看到站预测」—— 不猜一个站
  /// 挂上去，否则用户看到的到站时间属于别人那站（R2）。
  int? _defaultBoardingIndex(RouteDirection direction) {
    final DefaultBoarding result = resolveDefaultBoarding(
      stops: direction.stops,
      position: _userPosition,
    );
    return switch (result) {
      DefaultBoardingChosen(:final int index) => index,
      DefaultBoardingNoCandidate() => null,
      DefaultBoardingAmbiguous() => null,
    };
  }

  /// 站序越界就当作没给：页面会提示点选站点，而不是显示一个不存在的站
  /// （`docs/UI-DESIGN.md` §4.2 的默认候车站第 1 条）。
  int? _clampStationIndex(int? index, int stopCount) {
    if (index == null || index < 0 || index >= stopCount) return null;
    return index;
  }

  /// 跳转。详情页压栈，其余替换整个栈（`router/navigation_intent.dart`）。
  ///
  /// 原先一律 `router.go()`，而 `go` 会替换整个匹配栈：从搜索页点一条线路
  /// 进详情，按返回直接回首页，搜索词和结果列表都没了（2026-12-11 真机缺陷）。
  /// 现在详情页走 `push`，返回就回到来源列表。
  void _go(String location) {
    final GoRouter? router = _router;
    if (router == null) return;
    switch (navigationIntentFor(location)) {
      case NavigationIntent.pushDetail:
        router.push<Object?>(location);
      case NavigationIntent.replaceStack:
        router.go(location);
    }
  }

  /// 打开系统应用设置页（永久拒绝定位权限时唯一的出路）。
  ///
  /// 用 `url_launcher` 之外的办法没有：Android 的「应用详情」是唯一能改
  /// 「不再询问」后权限的地方，Flutter 侧没有插件就做不到。这里不新增依赖 ——
  /// 先记录为未接通，见 `docs/ai/TASKS.md` §6。
  Future<void> _openAppSettings() async {
    final AppDependencies? deps = _deps;
    if (deps == null) return;
    // 打开失败时界面上的说明仍然完整（「要在系统设置里给…打开定位权限」），
    // 所以这里不需要额外的失败提示；返回值只用于排查。
    await deps.location.openAppSettings();
  }

  /// 替换当前路由，不入返回栈。
  ///
  /// 用于「同步 URL 但不该多一层返回」的场景（切分析页页签）：用 [go] 会
  /// 把上一次的地址推进历史，用户按返回会看到同一页的另一个标签，像卡住了。
  /// 路由层还没就绪时静默跳过 —— 这只影响地址栏，页面本身已经被 setState
  /// 切过去了，不构成用户可见的失败。
  void _replace(String location) {
    final GoRouter? router = _router;
    if (router == null) return;
    router.replace<Object?>(location);
  }

  /// 0 基站序 → URL 的 1 基 `seq` 参数。`null` 表示「没选站」，不带参数，
  /// 让目标页走自己的默认候车站规则，而不是继承一个可能已经不存在的站序。
  String? _seqParam(int? stationIndex) =>
      stationIndex == null ? null : (stationIndex + 1).toString();

  /// 构造从 0 基站点详情站序到 1 基路由参数的完整目标。
  String _routeAtStation(String routeId, Direction direction, int? stationIndex) =>
      stationIndex == null
      ? '${TransitRouter.routeDetail(routeId)}${_query(<String, String?>{'dir': direction.name})}'
      : TransitRouter.routeDetailAtStation(routeId, direction, stationIndex);

  String _query(Map<String, String?> parameters) {
    final List<String> parts = <String>[
      for (final MapEntry<String, String?> entry in parameters.entries)
        if (entry.value != null && entry.value!.isNotEmpty)
          '${entry.key}=${Uri.encodeQueryComponent(entry.value!)}',
    ];
    return parts.isEmpty ? '' : '?${parts.join('&')}';
  }

  @override
  Widget routeInsights(RouteInsightsArgs args) {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    final RouteDetailTarget? target = resolveRouteDetailTarget(
      deps.catalogDirections,
      routeId: args.routeId,
      direction: args.direction,
    );
    if (target == null) {
      return RouteInsightsPlaceholderPage(args: args);
    }
    return RouteInsightsPage(
      direction: target.direction,
      otherDirection: target.other,
      repository: deps.insights,
      transfers: _stopTransfers,
      initialTab: args.tab,
      // 切页签同步回 URL：`?tab=` 是深链的一部分（`docs/UI-DESIGN.md` §2.2），
      // 不写回地址栏的话，从分析页返回再前进会回到第一个子页。
      onTabChanged: (InsightsTab tab) => _replace(
        TransitRouter.insightsAtStation(
          target.direction.route.id,
          target.direction.direction,
          target.directionAdjusted ? null : args.stationIndex,
          tab: tab,
        ),
      ),
      // 分析是详情的子路由（深链也有父页）。与系统返回一样复用原页，
      // 不重新定位、不再压入一个详情页，也不把线路名当作目录 id。
      onOpenDetail: () => _router?.pop(),
      onOpenSettings: () => _go(TransitRouter.settings),
    );
  }

  @override
  Widget stopDetail(StopDetailArgs args) {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    final StopDetailTarget target = resolveStopDetailTarget(
      deps.catalogDirections,
      stopId: args.stopId,
      alsoStopIds: args.alsoStopIds,
    );
    if (target.stop == null) {
      return StopDetailPlaceholderPage(args: args);
    }
    final names = {for (final p in target.platforms) p.stop.id: p.stop.name};
    final ids = names.keys.toSet();
    return StopDetailPage(
      target: target,
      announcements: switch (announcements) {
        final c? => RelatedAnnouncements(
          controller: c,
          matches: (n) => n.matchesStops(ids, names: names),
        ),
        null => null,
      },
      getEtaForStops: deps.favorites.getEtaForStops,
      termini: _stopTermini,
      compareEntries: _compare?.routes ?? const <CompareRoute>[],
      userPosition: _userPosition,
      darkMapFilter: _darkMap.filter,
      onCompareOnMap: (List<RouteDirection> picked) => unawaited(_compareOnMap(picked)),
      onOpenRoute: (StopDetailLine line) => _go(
        _routeAtStation(line.direction.route.id, line.direction.direction, line.stationIndex),
      ),
    );
  }

  /// 地图对比页：把对比表里的可见线路叠在一张地图上（用户第 ③ 条）。
  ///
  /// 线路从对比表（而不是参数）取：这一页和图例、显隐、移除是同一份状态，
  /// 用户在地图上切掉一条线，回首页对比段也不该还亮着。
  @override
  Widget compareMap() {
    final AppDependencies? deps = _deps;
    if (deps == null) {
      assert(false, 'markReady() 必须在 attach() 之后调用');
      return const StartupLoadingPage();
    }
    final compare = _compare;
    if (compare == null) return const StartupLoadingPage();
    return LiveCompareMap(
      controller: compare,
      catalog: deps.catalogDirections,
      showToast: showToast,
      onEmpty: () => _go(TransitRouter.home),
      polylineLoader: (String routeId, String direction) =>
          deps.catalogDao.loadPolyline(routeId: routeId, direction: direction),
      // 每条可见线路各一个轮询（上游 1 请求/秒，5 条线也只排队 4 秒起步）。
      vehicleFetcherFor: deps.vehicleFetcherFor,
      onOpenRoute: (RouteDirection direction) => _go(
        TransitRouter.routeDetail(direction.route.id) +
            _query(<String, String?>{'dir': direction.direction.name}),
      ),
    );
  }
}
