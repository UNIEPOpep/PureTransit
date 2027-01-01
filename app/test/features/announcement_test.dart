import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/entities/announcement.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as transit;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/announcement_controller.dart';
import 'package:puretransit/features/shared/announcement_views.dart';

import '../notice_fixture.dart';
import 'settings/update_fakes.dart';

void main() {
  late FakeAnnouncementPort source;
  late UpdatePrefs prefs;
  late FakeClock clock;
  late AnnouncementController controller;
  const favorites = [FavoriteKey(kind: FavoriteKind.route, targetId: 'R1')];
  AnnouncementController create() =>
      AnnouncementController(port: source, preferences: prefs, clock: clock);
  setUp(() {
    source = FakeAnnouncementPort();
    prefs = UpdatePrefs();
    clock = FakeClock(DateTime.utc(2027));
    controller = create();
  });
  tearDown(() => controller.dispose());

  test('并发合并，失败也计时，前台限频跨启动，手动可立即检查，后台不检查', () async {
    source.problem = Failure.of(ErrorCodes.netOffline);
    await Future.wait([controller.resume(), controller.resume(), controller.refresh()]);
    expect(source.attempts, 1);
    expect(controller.status, AnnouncementStatus.offline);
    controller.dispose();
    controller = create();
    clock.advance(const Duration(minutes: 14, seconds: 59));
    await controller.resume();
    expect(source.attempts, 1);
    clock.advance(const Duration(seconds: 1));
    await controller.resume();
    expect(source.attempts, 2);
    source.problem = null;
    await controller.refresh();
    expect(source.attempts, 3);
    expect(controller.unread, 1);
    controller.pause();
    await controller.refresh();
    expect(source.attempts, 3);
  });
  test('摘要只选全市或收藏相关的重要未读，关闭只影响该修订，撤回不计未读', () async {
    source.next = AnnouncementFeed.fromJson(
      feedJson()
        ..['notices'] = [
          noticeJson(),
          noticeJson(id: 'city')
            ..addAll({'priority': 'urgent', 'citywide': true, 'routes': [], 'stops': []}),
          noticeJson(id: 'regular')..['priority'] = 'normal',
          noticeJson(id: 'old')..['withdrawn'] = true,
        ],
    );
    await controller.resume();
    expect(controller.unread, 3);
    expect(controller.bannerFor(favorites)?.id, 'city');
    await controller.markRead(controller.items.first);
    expect(controller.unread, 2);
    expect(controller.bannerFor([]), isNull);
    final selected = controller.bannerFor(favorites);
    expect(selected?.id, 'demo-1');
    if (selected != null) await controller.markRead(selected);
    controller.dispose();
    controller = create();
    await controller.resume();
    expect(controller.unread, 1);
    source.next = AnnouncementFeed.fromJson(
      feedJson(sequence: 2)..['notices'] = [noticeJson(revision: 2)],
    );
    await controller.refresh();
    expect(controller.bannerFor(favorites)?.revision, 2);
  });
  testWidgets('先显示缓存；时间边界只更新本地视图，不轮询网络或宣称恢复', (tester) async {
    source.cache = source.next;
    source.gate = Completer<void>();
    clock.set(DateTime.utc(2027, 1, 1, 23, 59, 59));
    final checking = controller.resume();
    await tester.pump();
    expect(controller.unread, 1);
    source.gate?.complete();
    await checking;
    await tester.pumpWidget(MaterialApp(home: AnnouncementCenter(controller: controller)));
    expect(find.text('生效中'), findsOneWidget);
    expect(find.text('示例线临时绕行'), findsOneWidget);
    clock.advance(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.unread, 0);
    expect(find.text('历史'), findsOneWidget);
    expect(find.text('已恢复'), findsNothing);
    expect(source.attempts, 1);
    controller.pause();
  });
  testWidgets('从首页入口进入中心、查看来源与未知截止日，返回后已读', (tester) async {
    source.next = AnnouncementFeed.fromJson(
      feedJson()..['notices'] = [noticeJson()..['endsAt'] = null],
    );
    await controller.resume();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AnnouncementEntry(controller: controller)),
      ),
    );
    expect(find.text('出行公告'), findsOneWidget);
    await tester.tap(find.text('出行公告'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('示例线临时绕行'));
    await tester.pumpAndSettle();
    expect(find.textContaining('示例公交'), findsWidgets);
    expect(find.textContaining('未公布'), findsWidgets);
    expect(find.text('复制原文链接'), findsOneWidget);
    expect(controller.unread, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    controller.pause();
  });
  testWidgets('无链接只展示单位和时间，方向用该向站序，站点不显示内部标识', (tester) async {
    source.next = AnnouncementFeed.fromJson(
      feedJson()..['notices'] = [noticeJson()..['sourceUrl'] = null],
    );
    final route = RouteDirection(
      route: const transit.Route(id: 'R1', name: '示例线', displayName: '示例线'),
      direction: Direction.upper,
      stops: const [
        Stop(id: 'A', name: '同名站', position: GeoPoint(26, 106)),
        Stop(id: 'B', name: '乙站', position: GeoPoint(26, 106)),
      ],
    );
    controller.setCatalog([route]);
    await controller.resume();
    await tester.pumpWidget(MaterialApp(home: AnnouncementCenter(controller: controller)));
    await tester.tap(find.text('示例线临时绕行'));
    await tester.pumpAndSettle();
    // 线路和站台现在各自成行，分别核对方向和实际站序。
    expect(find.text('同名站 → 乙站'), findsOneWidget);
    expect(find.text('示例线 · 同名站 → 乙站 · 第 1 站'), findsOneWidget);
    expect(find.textContaining('上行'), findsNothing);
    expect(find.textContaining('同名站（A）'), findsNothing);
    expect(find.textContaining('示例公交'), findsWidgets);
    expect(find.text('复制原文链接'), findsNothing);
    expect(find.text('null'), findsNothing);
    controller.setCatalog([]);
    await tester.pump();
    expect(find.text('方向未知'), findsNWidgets(2));
    expect(find.textContaining('同名站 → 乙站'), findsNothing);
    controller.pause();
  });

  testWidgets('线路反向无入口、合并站台可进入；全市摘要可关闭且不隐藏详情入口', (tester) async {
    await controller.resume();
    final favorites = ValueNotifier<int>(0);
    addTearDown(favorites.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              AnnouncementSummary(
                controller: controller,
                favorites: favorites,
                keys: () => [],
                catalog: const [],
              ),
              RelatedAnnouncements(
                controller: controller,
                matches: (n) => n.matchesRoute('R1', Direction.down),
              ),
              RelatedAnnouncements(
                controller: controller,
                matches: (n) => n.matchesStops({'B', 'A'}, names: {'A': '同名站'}),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.textContaining('示例线临时绕行'), findsOneWidget);
    expect(find.text('关闭'), findsNothing);
    source.next = AnnouncementFeed.fromJson(
      feedJson(sequence: 2)
        ..['notices'] = [
          noticeJson(revision: 2)..addAll({'citywide': true, 'routes': [], 'stops': []}),
        ],
    );
    await controller.refresh();
    await tester.pump();
    expect(find.textContaining('示例线临时绕行'), findsNWidgets(3));
    await tester.tap(find.text('关闭'));
    await tester.pump();
    expect(find.textContaining('示例线临时绕行'), findsNWidgets(2));
    expect(controller.unread, 0);
    controller.pause();
  });

  test('未配置不联网，已核验空清单不同于无可信数据', () async {
    source.configured = false;
    await controller.resume();
    expect(source.attempts, 0);
    expect(controller.status, AnnouncementStatus.disabled);
    source.configured = true;
    source.next = AnnouncementFeed.fromJson(feedJson()..['notices'] = []);
    await controller.refresh();
    expect(controller.status, AnnouncementStatus.ready);
    expect(controller.items, isEmpty);
    source.problem = Failure.of(ErrorCodes.packSignatureInvalid);
    await controller.refresh();
    expect(controller.status, AnnouncementStatus.invalid);
    expect(controller.syncedAt, isNotNull);
  });
}
