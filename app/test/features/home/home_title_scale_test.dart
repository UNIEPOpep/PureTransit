/// 首页标题层级（`docs/UI-DESIGN.md` §5.3 字阶、§4.1 首页）。
///
/// 真机现场（2026-12-11）：首页顶部「贵阳」用的是 `etaHero`（40/44 Bold，
/// 带 `tnum` 等宽数字），比下面的「收藏」「附近」小节标题（20/28）大两倍，
/// 一进 App 就是两个字压满屏宽。
///
/// 两个问题：
/// 1. **token 语义用错**：`etaHero` 的注释写明「首页 ETA 主数字」，它的
///    `FontFeature.tabularFigures()` 是为了倒计时跳秒时不左右抖。套在城市名
///    上一不会倒计时，二让中文宽度被数字网格约束。
/// 2. **层级不合比例**：页面主标题不该是小节标题的两倍，trackr 的城市名
///    与列表小节是同一量级。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart' hide Size;
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/entities/announcement.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/repositories/eta_repository.dart';
import 'package:puretransit/domain/repositories/favorite_repository.dart';
import 'package:puretransit/domain/usecases/get_eta_for_stops.dart';
import 'package:puretransit/domain/usecases/toggle_favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart';
import 'package:puretransit/features/home/home_feed.dart';
import 'package:puretransit/features/shared/announcement_controller.dart';
import 'package:puretransit/data/announcements/announcement_repository.dart';

import '../../notice_fixture.dart';
import '../settings/update_fakes.dart';

/// 空收藏仓库：这组测试只关心标题字阶。
final class _EmptyFavorites implements FavoriteRepository {
  @override
  Future<List<Favorite>> listAll() async => const <Favorite>[];

  @override
  Future<bool> isFavorite(FavoriteKey key) async => false;

  @override
  Future<Favorite> add(Favorite favorite) async => favorite;

  @override
  Future<void> remove(FavoriteKey key) async {}

  @override
  Future<void> updateSortOrders(Map<FavoriteKey, int> orders) async {}
}

/// 一律超时的 ETA 仓库：首页标题不该等它。
final class _NoEta implements EtaRepository {
  @override
  Future<StopEta?> estimatesFor({
    required RouteDirectionKey directionKey,
    required int stationIndex,
  }) async => throw Failure.of(ErrorCodes.netTimeout);
}

late FavoritesController favorites;

/// 只渲染 [HomeFeed] 的最小外壳。
Widget _feed() => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(
    body: HomeFeed(favorites: favorites, onOpenSearch: () {}),
  ),
);

void main() {
  setUp(() {
    final FavoriteRepository repository = _EmptyFavorites();
    favorites = FavoritesController(
      repository: repository,
      toggleFavorite: ToggleFavorite(repository),
      getEtaForStops: GetEtaForStops(_NoEta()),
    );
  });

  tearDown(() => favorites.dispose());

  group('首页公告', () {
    late FakeAnnouncementPort source;
    late AnnouncementController notices;
    late FakeClock clock;
    setUp(() {
      source = FakeAnnouncementPort();
      clock = FakeClock(DateTime.utc(2027));
      notices = AnnouncementController(port: source, preferences: UpdatePrefs(), clock: clock);
    });
    tearDown(() => notices.dispose());

    Future<void> showHome(WidgetTester tester, {double width = 376, double scale = 1}) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await notices.resume();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(scale)),
            child: HomeFeed(
              favorites: favorites,
              announcements: notices,
              clock: clock,
              onOpenSearch: () {},
              onOpenSettings: () {},
              onOpenAbout: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('下拉立即显示新发布的公告，短时重复合并，失败保留旧内容', (tester) async {
      source.next = AnnouncementFeed.fromJson(feedJson()..['notices'] = []);
      await showHome(tester);
      expect(find.textContaining('未读'), findsNothing);
      source.next = AnnouncementFeed.fromJson(
        feedJson(sequence: 2)
          ..['notices'] = [
            noticeJson()..addAll({'citywide': true, 'routes': [], 'stops': [], 'title': '明日临时绕行'}),
          ],
      );
      source.gate = Completer<void>();
      Future<void> pull() => tester.drag(find.text('收藏'), const Offset(0, 420));
      await pull();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(source.attempts, 2, reason: '手动下拉不应被 15 分钟自动间隔拦住');
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      source.gate?.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('1 未读'), findsOneWidget);
      expect(find.textContaining('明日临时绕行'), findsOneWidget);
      await pull();
      await tester.pumpAndSettle();
      expect(source.attempts, 2);
      clock.advance(const Duration(seconds: 3));
      source.problem = Failure.of(ErrorCodes.netOffline);
      await pull();
      await tester.pumpAndSettle();
      expect(source.attempts, 3);
      expect(find.textContaining('明日临时绕行'), findsOneWidget);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      notices.pause();
    });

    for (final (width, scale) in [(376.0, 1.0), (320.0, 1.5), (768.0, 1.0)]) {
      testWidgets('读完后公告、关于和设置保持右对齐（宽 $width，字号 $scale）', (tester) async {
        await showHome(tester, width: width, scale: scale);
        final settings = find.byTooltip('设置');
        final about = find.byTooltip('关于');
        final before = tester.getRect(settings);
        expect(find.textContaining('1 未读'), findsOneWidget);
        await tester.tap(find.text('出行公告'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('示例线临时绕行'));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.textContaining('未读'), findsNothing);
        final after = tester.getRect(settings);
        expect(after.right, closeTo(width - AppSpacing.pageHorizontal, 0.5));
        expect(before.right, closeTo(after.right, 0.5));
        expect(tester.getRect(about).right, closeTo(after.left, 0.5));
        final entry = find.widgetWithText(TextButton, '出行公告');
        expect(tester.getRect(entry).right, closeTo(tester.getRect(about).left, 0.5));
        expect(tester.getRect(find.text('贵阳')).left, closeTo(AppSpacing.pageHorizontal, 0.5));
        expect(tester.takeException(), isNull);
        notices.pause();
      });
    }
  });

  testWidgets('窄屏未配置公告也能查车，入口保留且可说明未配置', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = UpdatePrefs();
    final controller = AnnouncementController(
      port: AnnouncementRepository(preferences: prefs, publicKey: ''),
      preferences: prefs,
    );
    addTearDown(controller.dispose);
    var searches = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeFeed(
          favorites: favorites,
          announcements: controller,
          onOpenSearch: () => searches++,
          onOpenSettings: () {},
          onOpenAbout: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('搜线路、车站'));
    expect(searches, 1);
    await tester.tap(find.text('出行公告'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未配置公告公钥'), findsOneWidget);
  });

  testWidgets('城市标题不再用 ETA 主数字字阶', (WidgetTester tester) async {
    await tester.pumpWidget(_feed());
    await tester.pump();

    final Text title = tester.widget<Text>(find.text('贵阳'));
    final TextStyle style = title.style ?? const TextStyle();

    expect(style.fontSize, lessThan(40), reason: '40 是 ETA 主数字的字号，城市名套上去会压满屏宽');
    expect(
      style.fontFeatures ?? const <FontFeature>[],
      isNot(contains(const FontFeature.tabularFigures())),
      reason: '等宽数字是给倒计时用的，中文城市名不需要',
    );
  });

  testWidgets('城市标题与小节标题同量级，靠字重区分而不是字号', (WidgetTester tester) async {
    await tester.pumpWidget(_feed());
    await tester.pump();

    final TextStyle city = tester.widget<Text>(find.text('贵阳')).style ?? const TextStyle();
    final TextStyle section = tester.widget<Text>(find.text('收藏')).style ?? const TextStyle();

    // 2026-12-12 改：原来是「比小节大、但不到两倍」。用户第二次指出城市名
    // 仍然太大，于是降到与小节**同字号**，层级只靠字重（Bold vs SemiBold）。
    // 这条测试的意图不变 —— 仍是「城市名不能压过内容」，只是表达方式换了。
    expect(city.fontSize, section.fontSize, reason: '同字号：城市名是上下文，不是主角');
    expect(city.fontWeight, FontWeight.w700, reason: '层级改由字重表达，城市名保持 Bold');
    expect(section.fontWeight, FontWeight.w600, reason: '小节标题是 SemiBold，比城市名轻一档');
  });

  testWidgets('城市标题不超过 20pt（2026-12-12 再降一档）', (WidgetTester tester) async {
    // 用户 m17337 第二次指出「'贵阳'那两个字那么大你觉得好看吗」。
    // 上一轮从 40 降到 24，仍比小节标题（20）大一档；24pt 中文在城市名这种
    // 「只是上下文」的位置上依然抢戏。这里钉死 ≤20 —— 与 `title` 同字号，
    // 层级靠字重（Bold vs SemiBold）区分，不再靠字号压人。
    await tester.pumpWidget(_feed());
    await tester.pump();

    final double citySize = (tester.widget<Text>(find.text('贵阳')).style?.fontSize) ?? 0;
    expect(citySize, lessThanOrEqualTo(20));
  });

  testWidgets('token 本身也降到 20/28，避免别处复用又变回大字', (WidgetTester tester) async {
    // 只改页面、不改 token，会让 `context.type.cityTitle` 的其他消费者
    // （页面级主标题）继续用旧值 —— 那时「降字号」只修了首页一处。
    expect(AppTypeScale.cityTitle.fontSize, 20);
    expect(AppTypeScale.cityTitle.fontSize! * AppTypeScale.cityTitle.height!, closeTo(28, 0.01));
  });

  testWidgets('城市标题用主题的正文色，不是硬编码颜色', (WidgetTester tester) async {
    await tester.pumpWidget(_feed());
    await tester.pump();

    final BuildContext context = tester.element(find.text('贵阳'));
    final Text title = tester.widget<Text>(find.text('贵阳'));

    expect(title.style?.color, context.colors.textPrimary, reason: '统一配色方案：标题色从主题取，不在 widget 里写死');
  });
}
