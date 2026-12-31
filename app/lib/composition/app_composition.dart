// 启动流程的装配点（composition root）。
//
// 为什么需要它：`docs/ARCHITECTURE.md` §2.4 规定 `features/app/` 是唯一允许
// import `data/` 的 feature（它是组合根）。数据库打开、目录读取、仓储装配这
// 三件事都属于启动流程，不属于任何一个页面。
//
// 为什么装配要返回一个不可变的值对象而不是让 UI 各自 new：
// 上游客户端必须**全进程共用一个**（`RateLimiter` 是令牌桶，多开一个就等于把
// 限流放宽一倍，见 `docs/DATA-CONTRACT.md` §2.2 与 `core/net/rate_limiter.dart`
// 的红线注释）。`composeFavorites()` 内部默认会自建一个客户端，所以这里把
// 已经建好的那个**传进去**，而不是让两边各建一份。
//
// 本文件不 import `flutter/*`：装配是纯 Dart，可以被单元测试直接驱动。

import '../data/announcements/announcement_repository.dart';
import '../domain/repositories/announcement_port.dart';
import '../data/app_update/android_app_update.dart';
import '../data/app_update/app_update_client.dart';
import '../domain/repositories/app_update_port.dart';
import '../data/local/app_database.dart' as db;
import '../data/local/catalog_dao.dart';
import '../domain/entities/metro_link.dart';
import '../data/local/database_opener.dart';
import '../data/local/favorites_dao.dart';
import '../data/local/compare_dao.dart';
import '../data/local/insights_dao.dart';
import '../data/local/preferences_dao.dart';
import '../data/local/stats_dao.dart';
import '../data/local/search_history_dao.dart';
import '../data/location/geolocator_location_source.dart';
import '../data/mygolbs/client.dart';
import '../data/mygolbs/dio_form_poster.dart';
import '../data/mygolbs/direction_param.dart';
import '../data/repositories/favorite_repository_impl.dart';
import '../data/repositories/route_search_repository_impl.dart';
import '../data/staticpack/builtin_pack.dart';
import '../data/staticpack/remote_pack_updater.dart';
import '../domain/entities/direction.dart';
import '../domain/entities/favorite.dart';
import '../domain/entities/route_direction.dart';
import '../domain/entities/route_direction_key.dart';
import '../domain/entities/station_stop_id.dart';
import '../domain/repositories/favorite_repository.dart';
import '../domain/repositories/route_search_repository.dart';
import '../domain/repositories/location_source.dart';
import '../domain/repositories/pack_update_port.dart';
import '../features/favorites/favorites_controller.dart';
import '../features/shared/map/layers/vehicle_layer.dart' show VehicleFetcher;
import '../features/search/search_controller.dart';
import 'favorites_composition.dart';

/// 启动完成后交给 UI 的一整套依赖。
///
/// 全部字段在装配阶段就绪：页面拿到它时数据库已经能查、目录已经读上来、
/// 收藏已经 `load()` 过一遍。这样首屏不会出现「先显示空、一秒后再跳」的闪烁。
final class AppDependencies {
  AppDependencies({
    required this.database,
    required this.catalogDao,
    required this.catalog,
    required this.metroLinks,
    required this.favorites,
    required this.search,
    required this.searchRepository,
    required this.preferences,
    required this.compare,
    required this.insights,
    required this.stats,
    required this.searchHistory,
    required this.client,
    required this.location,
    required this.activePackVersion,
    required this.packUpdater,
    required this.appUpdater,
    required this.announcements,
  });

  final db.AppDatabase database;

  /// 目录读取入口（导入新静态包之后重读时用）。
  final CatalogDao catalogDao;

  /// 启动时读到的目录快照（含 `missingStops` 诊断计数）。
  /// 远端离线包安装成功后会由 [reloadCatalog] 刷新。
  CatalogSnapshot catalog;

  /// 目录里的线路方向，直接喂给 `MultiRouteController`。
  List<RouteDirection> get catalogDirections => catalog.directions;

  /// 全部地铁接驳，按 `(线路 id, direction)` → `{1 基站序 → 接驳列表}`。
  ///
  /// 与 [catalog] 一样在装配阶段一次读完（`metro_links.json` 只有几千行），
  /// 避免线路详情页构造时挂一串异步查询。空表 = 这一版包没有接驳数据，轨线
  /// 不画换乘标志（R2）。
  Map<(String, String), Map<int, List<MetroLink>>> metroLinks;
  final FavoritesComposition favorites;

  /// 重读当前生效包对应的目录快照与地铁接驳索引（远端包导入成功后调用）。
  Future<void> reloadCatalog() async {
    final next = await catalogDao.loadDirections();
    final links = await catalogDao.loadAllMetroLinks();
    final version = await catalogDao.activePackVersion();
    // 三项都成功才换内存快照，避免新版本号搭配旧线路或旧接驳。
    catalog = next;
    metroLinks = links;
    activePackVersion = version;
  }

  final RouteSearchController search;

  /// 搜索仓储（附近标签用它的 `nearbyStops`）。
  final RouteSearchRepository searchRepository;

  /// 本机偏好存储（`app_prefs` 表）。主题模式、每条线路的上次方向等都走它。
  final PreferencesDao preferences;

  /// 对比表的持久化存储（`compare_entries` 表）。
  final CompareDao compare;

  /// 历史统计（`punctuality_buckets` / `attendance_*` 的只读入口）。
  final InsightsDao insights;

  /// 统计页的整包读取端口（T5.3）。与 [insights] 分开：那个按线路方向查一条，
  /// 这个一次读出「哪些线路有统计 + 覆盖区间」。
  final StatsDao stats;

  /// 搜索历史（`docs/UI-DESIGN.md` §4.5 的最近 20 条）。
  final SearchHistoryDao searchHistory;

  /// 当前生效的静态包版本；`null` 表示**这台设备上还没导入过任何静态包**。
  ///
  /// 它决定「地图上有没有线路可选」。为 `null` 时 UI 必须说「还没有数据包，
  /// 请先导入」，不能显示一个空线路列表让人以为软件坏了（R2）。
  String? activePackVersion;

  /// 远端离线包更新端口（`data/staticpack/remote_pack_updater.dart` 实现）。
  final PackUpdatePort packUpdater;
  final AppUpdatePort appUpdater;
  final AnnouncementPort announcements;

  /// 上游客户端。只在本文件里流转，不外露给 `features/`（R3）。
  final MygolbsClient client;

  /// 定位能力（附近标签）。抽象成接口是为了让控制器能在纯 Dart 里测。
  final LocationSource location;

  /// 释放长生命周期资源（控制器与数据库连接）。
  Future<void> dispose() async {
    search.dispose();
    favorites.controller.dispose();
    await database.close();
  }

  /// 给某个线路方向造一个车辆拉取函数（L5 车辆层用）。
  ///
  /// 放在这里而不是页面里，是因为 `features/` 不得 import `data/`（R3）：
  /// 页面只能拿到「调用它就得到一次结果」的回调，拿不到上游客户端。
  /// 这里复用同一个 [client]（同一个令牌桶，见文件头注）。
  VehicleFetcher vehicleFetcherFor(RouteDirection direction) {
    final String directionParam = upstreamDirection(direction.direction);
    return () =>
        client.fetchRealtimeVehicles(lineName: direction.route.name, direction: directionParam);
  }
}

/// 打开本地库、读目录、装配收藏与搜索。
///
/// 失败**不吞**：任何一步抛出的异常原样向上，由 `features/app/app_root.dart`
/// 映射成一句可读的错误（R10）。
///
/// [database] 可注入：`flutter test` 里传 `AppDatabase(NativeDatabase.memory())`
/// 就能在不起 Flutter 插件的情况下跑完整装配。
Future<AppDependencies> composeApp({db.AppDatabase? database}) async {
  final db.AppDatabase opened = database ?? await openAppDatabase();

  // 内置静态包（ADR-0013 阶段一）必须在读目录**之前**导一遍，否则首屏
  // 永远拿不到线路。`installBuiltinPack` 不抛异常：装不上就继续用本机数据，
  // 目录为空时选择器会如实说「还没有数据包」（R2）。
  await installBuiltinPack(database: opened);

  final CatalogDao catalogDao = CatalogDao(opened);
  final PreferencesDao preferences = PreferencesDao(opened);
  final CompareDao compare = CompareDao(opened);
  final InsightsDao insights = InsightsDao(opened);
  final StatsDao stats = StatsDao(opened, preferences: preferences);
  final SearchHistoryDao searchHistory = SearchHistoryDao(preferences);
  final CatalogSnapshot catalog = await catalogDao.loadDirections();
  final Map<(String, String), Map<int, List<MetroLink>>> metroLinks = await catalogDao
      .loadAllMetroLinks();
  final String? activeVersion = await catalogDao.activePackVersion();

  // 只建一个客户端：令牌桶必须全进程唯一（见文件头注）。
  final MygolbsClient client = MygolbsClient(poster: DioFormPoster());
  const LocationSource location = GeolocatorLocationSource();

  final FavoriteRepository favoriteRepository = FavoriteRepositoryImpl(FavoritesDao(opened));
  final FavoritesComposition favorites = await composeFavorites(
    database: opened,
    client: client,
    favoriteRepository: favoriteRepository,
    resolveEtaTarget: etaTargetResolverForStopFavorites(),
  );

  // 仓储与控制器两份都留着：`RouteSearchController` 是搜索页的状态机，
  // 附近标签要的是**仓储**（它只需要 `nearbyStops` 一个方法），拿整个控制器
  // 会逼附近标签依赖搜索页的防抖与历史逻辑。
  final RouteSearchRepository searchRepository = RouteSearchRepositoryImpl(client);
  final RouteSearchController search = RouteSearchController(repository: searchRepository);

  // 收藏必须在这里读一遍：`FavoritesView` 依赖 `hasLoaded` 区分「还没读」与
  // 「确实没有收藏」。留到页面 `initState` 再读也行，但那会让首屏先闪一下空态。
  //
  // 只读库，**不**取 ETA：`docs/UI-DESIGN.md` §5 要求首帧先渲染面板、ETA 位
  // 显示骨架，ETA 在首帧之后才取。`composeApp()` 在启动链路上，多等一个网络
  // 往返就是首页晚出现那么久 —— release 实测 1.40 秒。ETA 由调用方在
  // `markReady()` 之后用 `unawaited(refreshEta())` 触发（见 `features/app/app_root.dart`）。
  await favorites.controller.loadLocal();

  return AppDependencies(
    database: opened,
    catalogDao: catalogDao,
    catalog: catalog,
    metroLinks: metroLinks,
    favorites: favorites,
    search: search,
    searchRepository: searchRepository,
    location: location,
    preferences: preferences,
    compare: compare,
    insights: insights,
    stats: stats,
    searchHistory: searchHistory,
    client: client,
    activePackVersion: activeVersion,
    appUpdater: AppUpdateClient(platform: const AndroidAppUpdate()),
    announcements: AnnouncementRepository(preferences: preferences),
    packUpdater: RemotePackUpdater(database: opened, indexUrl: packManifestUrlDefine),
  );
}

/// 给收藏条目算 ETA 目标。处理两种形态：
///
/// 1. **站点收藏**（`FavoriteKind.stop`）：`targetId` 是 `线路:方向:站序` 的
///    合成键，直接解出方向与站序。
/// 2. **方向收藏**（`FavoriteKind.direction`）：站序存在
///    `FavoriteKey.stationSequence`（收藏那一刻地图上的焦点站）。没有站序
///    就返回 `null` —— 用户的乘车站通常在中段，拿首站 0 充数就是把他没问的
///    那个数字给他（R2）。UI 因此如实显示「收藏时没有选中站点」。
///
/// 线路收藏（`FavoriteKind.route`）永远返回 `null`：它连方向都没有，
/// 而同一条线的上行与下行是两趟不同的车。
///
/// 方向收藏的线路名用 `key.targetId`：搜索/目录里的 `Route.id` 在上游不给
/// `routeId` 时就是线路名（`idIsFallback = true`），而 `CMD=103` 的入参要的
/// 正是带「路」的线路名本身，所以这里可以直接用。
EtaTargetResolver etaTargetResolverForStopFavorites() {
  return (Favorite favorite) async {
    final FavoriteKey key = favorite.key;
    if (key.kind == FavoriteKind.stop) {
      final StationStopId? parsed = parseStationStopId(key.targetId);
      if (parsed == null) {
        return null;
      }
      final Direction? direction = directionFromUpstream(parsed.directionParam);
      if (direction == null) {
        return null;
      }
      return EtaTarget(
        directionKey: RouteDirectionKey(routeName: parsed.line, direction: direction),
        stationIndex: parsed.stationIndex,
      );
    }
    if (key.kind == FavoriteKind.direction) {
      final Direction? direction = key.direction;
      final int? sequence = key.stationSequence;
      if (direction == null || sequence == null || sequence < 1) {
        return null;
      }
      return EtaTarget(
        directionKey: RouteDirectionKey(routeName: key.targetId, direction: direction),
        // 站序是 1 基（STATIONORDER 口径），ETA 要 0 基（`EtaTarget.stationIndex`）。
        stationIndex: sequence - 1,
      );
    }
    return null;
  };
}
