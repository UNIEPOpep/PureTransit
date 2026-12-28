/// 「在地图上点一个站 → 收藏这一站」这条链路的 Widget 回归测试。
///
/// ## 为什么需要这个文件
///
/// T3.2 剩下的两条验收（收藏项显示「第 N 站」、重启后仍在）此前只有纯函数的
/// 零件测试：`station_focus_test.dart` 测了命中半径的数学，`favorites_dao_test.dart`
/// 测了带站序的存取，`eta_target_resolver_test.dart` 测了站序到 0 基索引的换算。
/// 但**没有任何一条测试把它们串起来**——于是「点站之后 `MapPage` 到底有没有把
/// 站序写进收藏」这件事，只能靠真机点一遍来确认。真机点选受截图不可读与坐标
/// 换算困扰（见 `docs/MAP.md` §4.7 与 HANDOFF 的 VM Service 一节），不能当回归。
///
/// 这里补的就是那一环：用真实 `MapPage` + 真实 `FavoritesController`，唯一替换掉
/// 的是仓储（内存实现）。点地图中心 → 焦点落到中心那一站 → 点星标 → 断言写进
/// 仓储的 `FavoriteKey.stationSequence` 就是那一站的站序。
///
/// ## 为什么点「地图中心」一定能命中
///
/// `TiandituMap` 的初始中心是 `mapLatLng(guiyangCenter)`。把测试站的 GCJ-02 坐标
/// 设成 `guiyangCenter` 本身，它就投影在视口正中；点正中经过 `geoPointFromMap`
/// 回到 `guiyangCenter`，与站的距离是 0，一定落在命中半径内。这样不必在测试里
/// 复算投影（复算错了会得到一条「测了个假位置」的假绿灯）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route.dart' as domain;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/repositories/favorite_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/usecases/toggle_favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:puretransit/features/map/map_page.dart';
import 'package:puretransit/features/map/selected_route_strip.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';

/// 内存版收藏仓储。记录每次 `add` 写进来的键，供断言检查。
class _MemoryFavoriteRepository implements FavoriteRepository {
  final List<Favorite> added = <Favorite>[];
  final List<FavoriteKey> removed = <FavoriteKey>[];
  final Map<FavoriteKey, Favorite> _stored = <FavoriteKey, Favorite>{};

  @override
  Future<List<Favorite>> listAll() async => _stored.values.toList();

  @override
  Future<bool> isFavorite(FavoriteKey key) async => _stored.containsKey(key);

  @override
  Future<Favorite> add(Favorite favorite) async {
    added.add(favorite);
    final Favorite stored = Favorite(
      id: _stored.length + 1,
      key: favorite.key,
      displayName: favorite.displayName,
      createdAt: favorite.createdAt,
    );
    _stored[favorite.key] = stored;
    return stored;
  }

  @override
  Future<void> remove(FavoriteKey key) async {
    removed.add(key);
    _stored.remove(key);
  }

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {
    orders.forEach((FavoriteKey key, int order) {
      final Favorite? current = _stored[key];
      if (current == null) return;
      _stored[key] = Favorite(
        id: current.id,
        key: current.key,
        displayName: current.displayName,
        createdAt: current.createdAt,
        sortOrder: order,
      );
    });
  }
}

/// 永远说「查不到这一站」的 ETA 仓储。
///
/// 本文件不测 ETA 数值，但 `FavoritesController.load()` 会在每次切换后
/// 调一遍 `refreshEta()`；让这里返回 `null`（该站不属于这个方向）比抛异常
/// 更贴近真实，也避免把测试失败原因混进「取 ETA 失败」。
class _NullEtaRepository implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async => null;
}

/// 一个方向，三个站，中心那站是 `sequence` 指定的那一站。
RouteDirection _directionWithCenterStop({required int sequence}) {
  const double metersPerDegreeLat = 111194.93;
  Stop stop(String id, String name, double northMeters, int order) => Stop(
    id: id,
    name: name,
    position: GeoPoint(
      guiyangCenter.latitude + northMeters / metersPerDegreeLat,
      guiyangCenter.longitude,
    ),
    sequence: order,
  );

  return RouteDirection(
    route: const domain.Route(id: '3路', name: '3路', displayName: '3', idIsFallback: true),
    direction: Direction.upper,
    stops: <Stop>[
      stop('3路:1:1', '前一站', -400, 1),
      // 中心站：坐标恰好是初始地图中心，点视口正中必定命中它。
      Stop(id: '3路:1:2', name: '中心站', position: guiyangCenter, sequence: sequence),
      stop('3路:1:3', '后一站', 400, 3),
    ],
  );
}

/// 把测试窗口设成真机那台 VM 的尺寸（720x1280 @320dpi = 360x640 dp）。
void usePhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  late _MemoryFavoriteRepository repository;
  late FavoritesController favorites;

  setUp(() {
    repository = _MemoryFavoriteRepository();
    favorites = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_NullEtaRepository()),
      // 不注入 resolver：本文件只关心「站序有没有被写进收藏」，
      // 站序 → ETA 索引的换算由 `eta_target_resolver_test.dart` 负责。
    );
  });

  tearDown(() => favorites.dispose());

  Widget pageWith(RouteDirection direction) => MaterialApp(
    home: MapPage(
      favorites: favorites,
      routes: <RouteDirection>[direction],
      // 测试里没有 --dart-define，缺 key 时 TiandituMap 会渲染
      // TiandituMissingKeyNotice（正确行为），但那样就没有地图可点。
      hasMapKeyOverride: true,
    ),
  );

  /// 打开线路面板并选中唯一那条线路，让已选线路条（含星标）出现。
  ///
  /// 2026-11-17 起可选线路住在底部弹层里（首页只显示已选线路），所以必须
  /// 先点开面板，再点 chip，最后关掉面板 —— 否则 chip 在屏幕外，
  /// `tester.tap` 会报 "finder found no widgets"。
  Future<void> selectOnlyRoute(WidgetTester tester) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilterChip).first);
    await tester.pumpAndSettle();
    // 面板的关闭按钮（`route_selector.dart` 的 `_Header`），用 tooltip 定位
    // 以免和搜索框的清空按钮混淆。
    await tester.tap(find.byTooltip('收起'));
    await tester.pumpAndSettle();
  }

  /// 点地图上一点。
  ///
  /// **不能直接用 `tester.tapAt`**：flutter_map 用 `PositionedTapDetector2`
  /// 区分单击与双击，单击要等 `doubleTapDelay`（默认 250ms）超时才回调
  /// `onTap`。`tapAt` 只 `pump()` 一帧就返回，回调根本没来 —— 表现为
  /// 「点了地图但焦点站一直是 null」，而且测试结束时报
  /// `A Timer is still pending even after the widget tree was disposed`。
  ///
  /// 这里穿一次手势并把时钟推过 400ms（> 250ms），让回调真正发生。
  Future<void> tapMap(WidgetTester tester, Offset position) async {
    final TestGesture gesture = await tester.startGesture(position);
    await tester.pump(const Duration(milliseconds: 40));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  /// 地图控件的正中心。
  ///
  /// **不能写死坐标**：地图的初始中心投影在**地图控件**的中心，而控件
  /// 从 AppBar 下面开始（body 顶部），所以屏幕坐标的正中并不是地图中心。
  /// 第一版把触点写成 `(180, 320)`，实际比地图中心高 28dp ——
  /// zoom 13 下 28dp ≈ 476 米，早就出了 150 米的命中半径，于是焦点一直是
  /// null，测试看起来像「点站没生效」。
  Offset mapCenter(WidgetTester tester) => tester.getCenter(find.byType(TiandituMap));

  /// 远离所有站的地图内一点（横向偏出 150 米命中半径之外）。
  ///
  /// 纵向避开浮层：上组最高 42%、下组最高 35%，中间那条带子是地图。
  /// 横向偏 150dp 在 zoom 13 下约 2550 米，一定落空。
  Offset emptyMapPoint(WidgetTester tester) => mapCenter(tester) + const Offset(-150, 0);

  /// 已选线路条里那颗星标。
  ///
  /// **必须限定在 `SelectedRouteStrip` 内**：收藏面板的空态说明也用
  /// `Icons.star_border`（`favorites_view.dart:54`），裸
  /// `find.byIcon(Icons.star_border)` 会命中两个 —— 而那两份文案一个是
  /// 「收藏这条线路」的按钮、一个是纯图标说明，点错不会报错，只会让断言
  /// 在别的原因上失败。
  Finder legendStar(IconData icon) =>
      find.descendant(of: find.byType(SelectedRouteStrip), matching: find.byIcon(icon));

  group('点站后收藏带走站序', () {
    testWidgets('点地图中心站再点星标，收藏里的站序就是这一站', (tester) async {
      usePhoneSurface(tester);
      final RouteDirection direction = _directionWithCenterStop(sequence: 2);
      await tester.pumpWidget(pageWith(direction));
      await tester.pump();
      await selectOnlyRoute(tester);

      // 地图整幅铺满屏幕，中心点仍在地图可见区域内（上组最高 42%、
      // 下组最高 35%，中间至少有一段空白留给地图）。
      await tapMap(tester, mapCenter(tester));
      await tester.pumpAndSettle();

      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      expect(repository.added, hasLength(1), reason: '点星标应写进一条收藏');
      final Favorite written = repository.added.single;
      expect(written.key.kind, FavoriteKind.direction);
      expect(written.key.targetId, '3路');
      expect(written.key.direction, Direction.upper);
      // 这一条是本文件的全部意义：没有焦点站时它是 null，点过中心站之后
      // 必须是那一站的站序，而不是首站、也不是 0。
      expect(written.key.stationSequence, 2);
      expect(written.displayName, '3 · 第 2 站');
    });

    testWidgets('没点站直接收藏，站序如实为 null（不拿首站顶上）', (tester) async {
      usePhoneSurface(tester);
      final RouteDirection direction = _directionWithCenterStop(sequence: 2);
      await tester.pumpWidget(pageWith(direction));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      final Favorite written = repository.added.single;
      // R2：用户没说等哪一站，就不能替他把首站写进去。
      expect(written.key.stationSequence, isNull);
      expect(written.displayName, '3');
    });

    testWidgets('焦点站是这一站，收藏显示「第 N 站」；取消后焦点不残留', (tester) async {
      usePhoneSurface(tester);
      final RouteDirection direction = _directionWithCenterStop(sequence: 3);
      await tester.pumpWidget(pageWith(direction));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tapMap(tester, mapCenter(tester));
      await tester.pumpAndSettle();
      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      expect(repository.added.single.key.stationSequence, 3);

      // 再点一次星标 = 取消收藏。取消用的是同一个键（含站序），
      // 否则会删到另一条只有同线路同方向、没有站序的记录。
      await tester.tap(legendStar(Icons.star));
      await tester.pumpAndSettle();

      expect(repository.removed, hasLength(1));
      expect(repository.removed.single.stationSequence, 3);
      expect(repository.added, hasLength(1), reason: '取消不该再写一条');
    });
  });

  group('两条收藏互不覆盖', () {
    testWidgets('同一方向收藏两个不同站，得到两条独立记录', (tester) async {
      usePhoneSurface(tester);
      // 两个站都放在地图中心是不现实的；这里换成「中心站 + 点别处落空」的
      // 组合来验证唯一键：先收藏中心站（站序 2），再在没有焦点站时按星标，
      // 得到一条站序为 null 的记录。两条键不同，都必须留下。
      final RouteDirection direction = _directionWithCenterStop(sequence: 2);
      await tester.pumpWidget(pageWith(direction));
      await tester.pump();
      await selectOnlyRoute(tester);

      await tapMap(tester, mapCenter(tester));
      await tester.pumpAndSettle();
      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      // 点地图上一个远离所有站的角落 → 命中半径外，焦点被清空。
      await tapMap(tester, emptyMapPoint(tester));
      await tester.pumpAndSettle();
      await tester.tap(legendStar(Icons.star_border));
      await tester.pumpAndSettle();

      expect(repository.added, hasLength(2));
      expect(repository.added.map((Favorite f) => f.key.stationSequence).toList(), <int?>[2, null]);
      // 两条 key 必须不相等，否则第二次 add 会覆盖第一条。
      expect(repository.added[0].key, isNot(repository.added[1].key));
    });
  });
}
