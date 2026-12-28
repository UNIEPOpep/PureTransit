// 收藏功能的装配点（composition root）。
//
// 为什么这个文件不放在 `features/favorites/`：AGENTS.md R3 规定 `features/`
// 不得 import `data/` 的具体实现，而装配必须同时看到 `data/local`（Drift）、
// `data/repositories`（实现）与 `data/mygolbs`（上游客户端）。所以它只能待在
// 分层之外的一处——`app/lib/composition/`。这里不是第五层：它不定义任何业务
// 类型，唯一职责是把接口与实现配到一起，然后交给 UI。
//
// 为什么 `main.dart` 不直接调它：`main.dart` 头注第 1 条写明入口不调
// `openAppDatabase()`（数据库初始化属启动流程）。T3.2 需要「首页 0 点击直显下一班」，
// 所以真正的调用点是启动流程——它在 `docs/ARCHITECTURE.md` §2 里还没有落位，
// 见 `docs/ai/TASKS.md` T3.2 的「未完成项」。在这个函数被启动流程调用之前，
// `MapPage` 收到的 `favorites` 是 `null`，收藏面板会如实显示「尚未接入」，
// 而不是假装读了库（AGENTS.md R2）。
//
// 本文件不 import `flutter/*`：装配是纯 Dart，可以被单元测试直接驱动。
library;

// `app_database.dart` 必须带别名：Drift 为 `Favorites` 表生成的行类也叫
// `Favorite`，而本文件同时要用域实体 `domain/entities/favorite.dart` 的
// `Favorite`。不加别名会 `ambiguous_import`（同 `data/local/favorites_dao.dart`
// 的处理方式）。
import '../core/net/rate_limiter.dart';
import '../data/local/app_database.dart' as db;
import '../data/local/database_opener.dart';
import '../data/local/favorites_dao.dart';
import '../data/mygolbs/client.dart';
import '../data/mygolbs/dio_form_poster.dart';
import '../data/repositories/eta_repository_impl.dart';
import '../data/repositories/favorite_repository_impl.dart';
import '../domain/entities/favorite.dart';
import '../domain/entities/route_direction_key.dart';
import '../domain/repositories/favorite_repository.dart';
import '../domain/usecases/get_eta_for_stops.dart';
import '../domain/usecases/toggle_favorite.dart';
import '../features/favorites/favorites_controller.dart';

/// 装配完成的一组收藏依赖。
///
/// 单独返回而不是只返回控制器：调用方可能在别处还要用 `GetEtaForStops`
/// （例如地图上的站点气泡），重复装配会多开一个上游客户端、多一个限流桶。
final class FavoritesComposition {
  const FavoritesComposition({
    required this.controller,
    required this.favoriteRepository,
    required this.toggleFavorite,
    required this.getEtaForStops,
  });

  final FavoritesController controller;
  final FavoriteRepository favoriteRepository;
  final ToggleFavorite toggleFavorite;
  final GetEtaForStops getEtaForStops;
}

/// 打开本地库并装配收藏功能。
///
/// 四个参数都可注入，**装配路径本身不该被复制**：
/// - [database] 已打开的库（启动流程会先打开它去读线路目录，传进来就不必再开一次）；
///   `null` 时自己调 [openAppDatabase]。
/// - [client] 上游客户端。**必须传共享的那一份**：`MygolbsClient` 内部持有
///   `RateLimiter` 令牌桶，多建一个等于把限流放宽一倍（`core/net/rate_limiter.dart`
///   的红线注释）。`null` 时自建（仅供单测与「只想装配收藏」的场景）。
/// - [favoriteRepository] 收藏仓储；`null` 时按 [database] 新建。
/// - [resolveEtaTarget] 决定「一条收藏去查哪一站」。`null` 表示控制器会把每条
///   收藏标成「未关联线路」并如实显示，**不会**编一个 0 分钟出来（R2）。
///
/// 失败**不吞**：`openAppDatabase()` 抛的异常原样向上，由启动流程映射成
/// `DB_OPEN_FAILED` 之类的 `Failure`（R10）。
Future<FavoritesComposition> composeFavorites({
  EtaTargetResolver? resolveEtaTarget,
  db.AppDatabase? database,
  MygolbsClient? client,
  FavoriteRepository? favoriteRepository,
}) async {
  final db.AppDatabase opened = database ?? await openAppDatabase();
  final FavoriteRepository favorites =
      favoriteRepository ?? FavoriteRepositoryImpl(FavoritesDao(opened));
  final MygolbsClient upstream = client ?? MygolbsClient(poster: DioFormPoster());
  // 两种服务等级复用同一个客户端；候车站优先，附近、收藏和同站行按后台顺序。
  final GetEtaForStops getEtaForStops = GetEtaForStops(
    EtaRepositoryImpl(upstream),
    foreground: EtaRepositoryImpl(upstream, priority: RateLimitPriority.foreground),
  );
  final ToggleFavorite toggleFavorite = ToggleFavorite(favorites);
  final FavoritesController controller = FavoritesController(
    repository: favorites,
    toggleFavorite: toggleFavorite,
    getEtaForStops: getEtaForStops,
    resolveEtaTarget: resolveEtaTarget,
  );
  return FavoritesComposition(
    controller: controller,
    favoriteRepository: favorites,
    toggleFavorite: toggleFavorite,
    getEtaForStops: getEtaForStops,
  );
}

/// 一个什么都不做的解析器：所有收藏都返回 `null`（= 未关联线路）。
///
/// 显式提供它而不是让调用方传 `null`，是为了在启动流程里把「我们现在确实
/// 还查不了」写成一行可读的代码，而不是靠「忘了传参数」这个巧合。
Future<EtaTarget?> unresolvedEtaTarget(Favorite favorite) async => null;

/// 站序已知时的解析器工厂（给将来的静态包导入用）。
///
/// [stationIndexOf] 返回 `null` 表示这条收藏没有可查的站序，控制器会把它标成
/// 「未关联线路」。把「怎么查站序」留成回调，是为了让本文件不依赖线路数据源：
/// T5.1 换了静态包的格式，这里不用改。
EtaTargetResolver etaTargetResolverFor({
  required RouteDirectionKey Function(Favorite favorite) directionKeyOf,
  required int? Function(Favorite favorite) stationIndexOf,
}) {
  return (Favorite favorite) async {
    final int? stationIndex = stationIndexOf(favorite);
    if (stationIndex == null || stationIndex < 0) return null;
    return EtaTarget(directionKey: directionKeyOf(favorite), stationIndex: stationIndex);
  };
}
