import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/design_system/design_system.dart' hide Size;
import 'package:puretransit/domain/entities/announcement.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart' as bus;
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/announcement_controller.dart';
import 'package:puretransit/features/shared/announcement_views.dart';

import '../notice_fixture.dart';
import 'settings/update_fakes.dart';

const _title = '关于节日活动期间广场周边公交线路服务调整的公告';
const _body = '以下线路车辆双向提前至6:00发车：\n11、15、36、52、307\n\n以下线路车辆单向提前至6:00发车：\n29、218、219、237、253、308';
const _numbers = ['11', '15', '36', '52', '307', '29', '218', '219', '237', '253', '308'];

Map<String, Object?> _many({int revision = 1}) => noticeJson(revision: revision)
  ..addAll({
    'title': _title,
    'body': _body,
    'category': 'hours',
    'startsAt': '2026-12-31T16:00:00Z',
    'endsAt': '2027-01-01T15:59:00Z',
    'routes': [
      for (final (i, number) in _numbers.indexed)
        {'id': 'R$number', 'name': '$number路', 'direction': i < 5 ? 'both' : 'upper'},
    ],
    'stops': [],
  });

void main() {
  late FakeAnnouncementPort source;
  late AnnouncementController controller;
  setUp(() {
    source = FakeAnnouncementPort();
    controller = AnnouncementController(
      port: source,
      preferences: UpdatePrefs(),
      clock: FakeClock(DateTime.utc(2027, 1, 1, 8)),
    );
    controller.setCatalog([
      for (final number in _numbers.skip(5))
        RouteDirection(
          route: bus.Route(id: 'R$number', name: '$number路', displayName: '$number路'),
          direction: Direction.upper,
          stops: [
            Stop(id: 'a$number', name: '示例始发站$number', position: const GeoPoint(26, 106)),
            Stop(id: 'b$number', name: '示例终点站$number', position: const GeoPoint(26, 106)),
          ],
        ),
    ]);
  });
  tearDown(() => controller.dispose());

  Future<void> show(
    WidgetTester tester,
    Map<String, Object?> notice, {
    double width = 381,
    double scale = 1,
    bool dark = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 763);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    source.next = AnnouncementFeed.fromJson(feedJson()..['notices'] = [notice]);
    await controller.resume();
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child ?? const SizedBox.shrink(),
        ),
        home: AnnouncementCenter(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.ensureVisible(find.text(_title));
    await tester.tap(find.text(_title));
    await tester.pumpAndSettle();
  }

  testWidgets('同一北京时间日只展示一次日期，列表预览线路，点卡片非标题区域也能进入', (tester) async {
    await show(tester, _many());
    expect(find.textContaining('00:00–23:59'), findsOneWidget);
    expect(find.textContaining('11 条线路'), findsOneWidget);
    expect(find.text('11路'), findsOneWidget);
    expect(find.text('未读'), findsOneWidget);
    await tester.tap(find.text('15路'));
    await tester.pumpAndSettle();
    expect(find.text('公告详情'), findsOneWidget);
    expect(controller.unread, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('未读'), findsNothing);
    controller.pause();
  });

  testWidgets('先读正文再查影响范围，长列表列出线路，按需展开和收起全部单向起终点', (tester) async {
    await show(tester, _many());
    await open(tester);
    final body = find.byType(SelectableText);
    expect(body, findsOneWidget);
    final text = tester.widget<SelectableText>(body);
    expect(text.data ?? text.textSpan?.toPlainText(), _body);
    final highlights = text.textSpan?.children?.whereType<TextSpan>().where(
      (span) => span.text == '6:00' && span.style?.fontWeight == FontWeight.w700,
    );
    expect(highlights, hasLength(2));
    expect(tester.getTopLeft(body).dy, lessThan(380));
    expect(tester.getTopLeft(body).dy, lessThan(tester.getTopLeft(find.text('影响范围')).dy));
    expect(find.text('双向 5 条'), findsOneWidget);
    expect(find.text('单向 6 条'), findsOneWidget);
    for (final no in _numbers) {
      expect(find.text('$no路'), findsOneWidget);
    }
    expect(find.textContaining('示例始发站'), findsNothing);
    await tester.ensureVisible(find.text('展开方向'));
    await tester.tap(find.text('展开方向'));
    await tester.pumpAndSettle();
    for (final no in _numbers.skip(5)) {
      expect(find.text('示例始发站$no → 示例终点站$no'), findsOneWidget);
    }
    expect(
      tester.getTopLeft(find.text('示例始发站29 → 示例终点站29')).dx,
      closeTo(tester.getTopLeft(find.text('示例始发站218 → 示例终点站218')).dx, 0.5),
    );
    await tester.ensureVisible(find.text('收起方向'));
    await tester.tap(find.text('收起方向'));
    await tester.pumpAndSettle();
    expect(find.textContaining('示例始发站'), findsNothing);
    expect(tester.takeException(), isNull);
    controller.pause();
  });

  testWidgets('大批双向线路先预览，展开可看全名，不显示无用方向按钮', (tester) async {
    final n = _many()
      ..['routes'] = [
        for (var i = 1; i <= 20; i++)
          {'id': 'route$i', 'name': '示例长线路名称第$i号线', 'direction': 'both'},
      ];
    await show(tester, n);
    await open(tester);
    expect(find.text('展开方向'), findsNothing);
    expect(find.text('双向 20 条'), findsOneWidget);
    expect(find.text('示例长线路名称第20号线'), findsNothing);
    await tester.ensureVisible(find.text('展开线路'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('展开线路'));
    await tester.pumpAndSettle();
    expect(find.text('示例长线路名称第20号线'), findsOneWidget);
    expect(tester.takeException(), isNull);
    controller.pause();
  });

  testWidgets('刷新后当前公告下架，详情不能继续显示过期内容', (tester) async {
    await show(tester, _many());
    await open(tester);
    source.next = AnnouncementFeed.fromJson(feedJson(sequence: 2)..['notices'] = []);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('这条公告已下架'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('暂无公告'), findsOneWidget);
    controller.pause();
  });

  testWidgets('长来源链接不铺在正文，复制的是完整原文地址', (tester) async {
    final url = Uri.https('example.invalid', '/${'path' * 80}').toString();
    Object? copied;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await show(tester, _many()..['sourceUrl'] = url);
    await open(tester);
    await tester.scrollUntilVisible(
      find.text('复制原文链接'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('复制原文链接').hitTestable(), findsOneWidget);
    expect(find.text(url), findsNothing);
    expect(copied, isNull);
    await tester.tap(find.text('复制原文链接'));
    await tester.pumpAndSettle();
    expect(copied, {'text': url});
    controller.pause();
  });

  testWidgets('跨年时间不省略年份，撤回不充当恢复，刷新失败显示缓存和来源状态', (tester) async {
    final n = _many()..addAll({'withdrawn': true, 'startsAt': '2026-12-30T10:00:00+08:00'});
    await show(tester, n);
    expect(find.text('历史'), findsOneWidget);
    expect(find.text('已撤回'), findsOneWidget);
    expect(find.textContaining('2026年12月30日'), findsWidgets);
    expect(find.textContaining('2027年1月1日'), findsWidgets);
    source.problem = Failure.of(ErrorCodes.netOffline);
    await tester.tap(find.text('刷新'));
    await tester.pumpAndSettle();
    expect(find.textContaining('暂时无法连接'), findsOneWidget);
    expect(find.textContaining('本机缓存'), findsWidgets);
    await open(tester);
    expect(find.textContaining('仅供查阅'), findsOneWidget);
    expect(find.text('已恢复'), findsNothing);
    controller.pause();
  });

  testWidgets('长正文滚回顶部再查看影响范围，仍保留这版公告的展开状态', (tester) async {
    await show(tester, _many()..['body'] = '这是本次运营时间的调整说明。\n' * 90);
    await open(tester);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    await tester.scrollUntilVisible(
      find.text('展开方向'),
      450,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('展开方向'));
    await tester.pumpAndSettle();
    expect(find.text('收起方向'), findsOneWidget);
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('收起方向'), findsOneWidget);
    expect(find.text('示例始发站29 → 示例终点站29'), findsOneWidget);
    controller.pause();
  });

  for (final (width, scale, dark) in [(320.0, 2.0, true), (768.0, 1.0, false)]) {
    testWidgets('宽 $width、字号 $scale：长标题与长站台名可读，范围可展开，未泄露标识', (tester) async {
      final n = _many()
        ..['stops'] = [
          for (var i = 0; i < 5; i++) {'id': 'platform-$i', 'name': '很长的站台名称示例第$i站'},
        ];
      await show(tester, n, width: width, scale: scale, dark: dark);
      expect(tester.takeException(), isNull);
      await open(tester);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('展开方向'),
        210,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('展开方向').hitTestable(), findsOneWidget);
      await tester.tap(find.text('展开方向'));
      await tester.pumpAndSettle();
      expect(find.text('收起方向'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('很长的站台名称示例第4站'),
        255,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('platform-'), findsNothing);
      expect(find.textContaining('方向未知'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('复制原文链接'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final copy = find.text('复制原文链接');
      expect(copy.hitTestable(), findsOneWidget);
      // 不仅检查 RenderFlex：固定按钮高度也可能默默裁掉大字下半行。
      // bodyStrong 的标准行高为 22dp，字号放大后至少容得下一整行。
      expect(tester.getSize(copy).height, greaterThanOrEqualTo(22 * scale - 1));
      expect(tester.takeException(), isNull);
      controller.pause();
    });
  }
}
