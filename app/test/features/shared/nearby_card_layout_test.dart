/// 首页「附近」段的排布：每站一张圆角卡（trackr 式）。
///
/// 真机对照（2026-12-11 用户 m17337）：trackr 的附近每站是**一张独立的
/// 圆角卡**（浅底、四周留白、站名与线路在卡内），点整张卡进站点详情；
/// 本项目原来是一条通栏裸行（只有一条分隔线），在浅色页面底上读起来像
/// 「一张长列表」，扫读时找不到每站的边界。
///
/// 这组测试钉住卡片的三条可验证特征：有圆角、有底色（不是透明）、
/// 两张卡之间有间隔。**不钉具体像素**：圆角与底色都取 token，将来换 token
/// 不该让测试变红。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/policies/stop_transfers.dart';
import 'package:puretransit/features/shared/nearby/nearby_eta_controller.dart';
import 'package:puretransit/features/shared/nearby/nearby_stop_card.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(AppSpacing.pageHorizontal), child: child),
      ),
    ),
  );
}

/// 从站名往上找带 `BoxDecoration` 的 `Container` —— 比按类型取第 N 个稳：
/// 实现里多包一层不会让测试失效。
BoxDecoration _cardDecorationOf(WidgetTester tester, String stopName) {
  final Finder box = find
      .ancestor(
        of: find.text(stopName),
        matching: find.byWidgetPredicate(
          (Widget w) => w is Container && w.decoration is BoxDecoration,
        ),
      )
      .first;
  return tester.widget<Container>(box).decoration as BoxDecoration;
}

void main() {
  group('附近每站是一张卡', () {
    testWidgets('卡片有圆角与底色，不是透明裸行', (WidgetTester tester) async {
      await _pump(
        tester,
        const NearbyStopCard(name: '喷水池', distanceMeters: 180, routeNames: <String>['248路', '27路']),
      );

      final BoxDecoration decoration = _cardDecorationOf(tester, '喷水池');
      expect(decoration.borderRadius, isNotNull, reason: '卡片要有圆角，与页面底分开');
      expect(decoration.color, isNotNull, reason: '卡片要有底色，不能是透明');
      expect(decoration.color, isNot(Colors.transparent));
    });

    testWidgets('两张卡之间留出间隔（不是首尾相接的长列表）', (WidgetTester tester) async {
      await _pump(
        tester,
        const Column(
          children: <Widget>[
            NearbyStopCard(name: '喷水池', distanceMeters: 180, routeNames: <String>['248路']),
            SizedBox(height: AppSpacing.sm),
            NearbyStopCard(name: '大十字', distanceMeters: 320, routeNames: <String>['27路']),
          ],
        ),
      );

      final Rect first = tester.getRect(find.text('喷水池'));
      final Rect second = tester.getRect(find.text('大十字'));
      expect(second.top, greaterThan(first.bottom), reason: '第二张卡要在第一张卡下方，且不重叠');
    });

    testWidgets('卡片显示站名、距离与线路徽标', (WidgetTester tester) async {
      await _pump(
        tester,
        const NearbyStopCard(name: '喷水池', distanceMeters: 180, routeNames: <String>['248路', '27路']),
      );

      expect(find.text('喷水池'), findsOneWidget);
      expect(find.text('180 米'), findsOneWidget);
      expect(find.text('248路'), findsOneWidget);
      expect(find.text('27路'), findsOneWidget);
    });

    testWidgets('超过 5 条线路折成 +N，不撑破卡片', (WidgetTester tester) async {
      await _pump(
        tester,
        const NearbyStopCard(
          name: '喷水池',
          distanceMeters: 180,
          routeNames: <String>['1路', '2路', '3路', '4路', '5路', '6路', '7路'],
        ),
      );

      expect(find.text('1路'), findsOneWidget);
      expect(find.text('6路'), findsNothing, reason: '第 6 条起折进 +N');
      expect(find.text('+2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('没有线路目录时不画徽标行，也不写「0 条线路」', (WidgetTester tester) async {
      await _pump(tester, const NearbyStopCard(name: '喷水池', distanceMeters: 180, routeNames: null));

      expect(find.textContaining('0 条'), findsNothing);
      expect(find.text('喷水池'), findsOneWidget);
    });

    testWidgets('点卡片回报这次点击', (WidgetTester tester) async {
      int taps = 0;
      await _pump(
        tester,
        NearbyStopCard(
          name: '喷水池',
          distanceMeters: 180,
          routeNames: const <String>['248路'],
          onTap: () => taps++,
        ),
      );

      await tester.tap(find.text('喷水池'));
      expect(taps, 1);
    });
  });

  // 用户 2026-12-13 第 10 条：「一个站有两个（本向、对向）甚至更多站台，
  // 为什么不能切换对向/其它站台？」—— 双向线路在卡片上摊成可点的方向行。
  group('方向切换行', () {
    PlatformServing serving(String name, List<Direction> directions, List<String?> terminuses) {
      return PlatformServing(routeName: name, directions: directions, terminuses: terminuses);
    }

    testWidgets('双向线路摊出两个方向，点哪个方向回报哪个方向', (WidgetTester tester) async {
      final List<(String, Direction, String)> opened = <(String, Direction, String)>[];
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper, Direction.down],
              <String?>['洛平公交枢纽', '花溪公园'],
            ),
          ],
          onOpenRoute: (String routeName, Direction direction, String stopName) =>
              opened.add((routeName, direction, stopName)),
        ),
      );

      expect(find.text('往 洛平公交枢纽'), findsOneWidget);
      expect(find.text('往 花溪公园'), findsOneWidget);

      await tester.tap(find.text('往 花溪公园'));
      expect(opened, <(String, Direction, String)>[('248路', Direction.down, '明珠大道')]);
    });

    testWidgets('单方向线路不摊方向行（也不写「方向未知」）', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['202路'],
          servings: <PlatformServing>[
            serving('202路', <Direction>[Direction.down], <String?>['花溪公园']),
          ],
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expect(find.text('往 花溪公园'), findsNothing);
      expect(find.text('方向未知'), findsNothing);
    });

    // 用户 2026-12-15 第 3 条：「你要不然就都搞双向，要不然就都不搞，
    // 一下有双向一下又没有是什么意思？？？」—— 一张卡要么整张都摊方向行，
    // 要么整张都不摊；不能「248 能选方向、202 不能」。
    testWidgets('一张卡里只要有一条双向线路，其余单方向线路也摊方向行', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['202路', '248路'],
          servings: <PlatformServing>[
            serving('202路', <Direction>[Direction.down], <String?>['花溪公园']),
            serving(
              '248路',
              <Direction>[Direction.upper, Direction.down],
              <String?>['洛平公交枢纽', '花溪公园'],
            ),
          ],
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      // 单方向的 202 也写出来，否则同一张卡一半有一半没有。
      expect(find.text('往 花溪公园'), findsNWidgets(2), reason: '202 一行 + 248 下行一行');
      expect(find.text('往 洛平公交枢纽'), findsOneWidget);
    });

    testWidgets('终点站缺失时写「方向未知」，不编方向名', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving('248路', <Direction>[Direction.upper, Direction.down], <String?>[null, null]),
          ],
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expect(find.text('方向未知'), findsNWidgets(2));
    });

    testWidgets('没有 onOpenRoute 时方向行只展示不可点', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper, Direction.down],
              <String?>['洛平公交枢纽', '花溪公园'],
            ),
          ],
        ),
      );

      expect(find.text('往 洛平公交枢纽'), findsOneWidget);
      // 不可点时没有「去查看」提示，也没 chevron。
      expect(find.byIcon(Icons.chevron_right), findsNothing);

      await tester.tap(find.text('往 洛平公交枢纽'));
      await tester.pump();
    });

    // 用户 2026-12-15：「你不觉得这很多余吗？」—— 徽标行与方向行写的是
    // 同一批线路名，方向行已经带了自己的徽标。
    testWidgets('有方向行时不再重复画徽标行', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper, Direction.down],
              <String?>['洛平公交枢纽', '花溪公园'],
            ),
          ],
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      // 方向行里那条徽标 + 方向文案各一份；徽标行让位后 `248路` 只剩 1 个。
      expect(find.text('248路'), findsOneWidget, reason: '方向行的徽标，不是徽标行的');
      expect(find.text('往 洛平公交枢纽'), findsOneWidget);
    });

    testWidgets('没有方向行时徽标行照旧（附近一行只查到线路名）', (WidgetTester tester) async {
      await _pump(
        tester,
        const NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: <String>['202路', '248路'],
        ),
      );

      expect(find.text('202路'), findsOneWidget);
      expect(find.text('248路'), findsOneWidget);
    });

    // 用户 2026-12-15 附图：`RIGHT OVERFLOWED BY 25 PIXELS` ——
    // 「往 龙里新客运站（龙里北…」撑破卡片。
    testWidgets('超长终点站名不撑破卡片（省略号截断，不溢出）', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '洛平公交枢纽',
          distanceMeters: 655,
          routeNames: const <String>['809路龙溪专线'],
          servings: <PlatformServing>[
            serving(
              '809路龙溪专线',
              <Direction>[Direction.upper, Direction.down],
              <String?>['龙里新客运站（龙里北站）方向', '洛平公交枢纽'],
            ),
          ],
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expect(tester.takeException(), isNull, reason: '长终点站名不得触发 RenderFlex overflow');
    });
  });

  // 用户 2026-12-19：「收藏与附近全部线路显示 ETA（不是前 3 条/最近一站）」。
  // 卡片上每条方向行右侧带该方向的 ETA；拿不到数字时**留白**，
  // 不写「查询中」也不写「暂无预测」（R2）。
  group('方向行 ETA', () {
    PlatformServing serving(
      String name,
      List<Direction> directions,
      List<String?> terminuses, {
      List<int>? stationIndexes,
    }) {
      return PlatformServing(
        routeName: name,
        directions: directions,
        terminuses: terminuses,
        stationIndexes: stationIndexes ?? const <int>[],
      );
    }

    StopEta etaIn(int minutes) {
      return StopEta(
        stationIndex: 0,
        estimates: <ArrivalEstimate>[
          ArrivalEstimate(
            p10: Duration(minutes: minutes),
            p50: Duration(minutes: minutes),
            p90: Duration(minutes: minutes),
            confidence: Confidence.high,
            basis: EtaBasis.upstreamPoint,
            computedAt: DateTime.utc(2026, 12, 19, 4),
          ),
        ],
        availability: EtaAvailability.available,
      );
    }

    void expectCompactEta(WidgetTester tester, String text) {
      final Finder eta = find.text(text);
      expect(eta, findsOneWidget);
      final TextStyle? style = tester.widget<Text>(eta).style;
      final TextStyle? title = tester.widget<Text>(find.text('明珠大道')).style;
      expect(style?.fontSize, lessThan(title?.fontSize ?? 0), reason: '附近的行内时间不能比站名醒目');
      expect(tester.getSize(eta).height, lessThan(tester.getSize(find.text('明珠大道')).height));
    }

    testWidgets('有结果时方向行以小于站名的字号写出分钟数', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper],
              <String?>['洛平公交枢纽'],
              stationIndexes: <int>[2],
            ),
          ],
          etas: <String, NearbyEtaState>{'248路/upper#2': NearbyEtaKnown(etaIn(6))},
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expectCompactEta(tester, '6 分钟');
    });

    testWidgets('还没查回来时不写「查询中」占位', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper],
              <String?>['洛平公交枢纽'],
              stationIndexes: <int>[2],
            ),
          ],
          etas: const <String, NearbyEtaState>{'248路/upper#2': NearbyEtaPending()},
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expect(find.textContaining('查询'), findsNothing);
      expect(find.textContaining('分钟'), findsNothing);
      expect(find.text('往 洛平公交枢纽'), findsOneWidget, reason: '方向行本身照常显示');
    });

    testWidgets('查询失败时不写「暂无预测」（失败不冒充没有车）', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper],
              <String?>['洛平公交枢纽'],
              stationIndexes: <int>[2],
            ),
          ],
          etas: <String, NearbyEtaState>{
            '248路/upper#2': NearbyEtaFailed(Failure.of(ErrorCodes.netTimeout)),
          },
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expect(find.text('暂无预测'), findsNothing);
      expect(find.text('往 洛平公交枢纽'), findsOneWidget);
    });

    testWidgets('首班未发车写「等待发车」，不写「暂无预测」', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            serving(
              '248路',
              <Direction>[Direction.upper],
              <String?>['洛平公交枢纽'],
              stationIndexes: <int>[2],
            ),
          ],
          etas: <String, NearbyEtaState>{
            '248路/upper#2': NearbyEtaKnown(
              StopEta(
                stationIndex: 2,
                estimates: const <ArrivalEstimate>[],
                availability: EtaAvailability.notDeparted,
              ),
            ),
          },
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expectCompactEta(tester, '等待发车');
      expect(find.text('暂无预测'), findsNothing);
    });

    testWidgets('站序未知（-1）时不画任何数字', (WidgetTester tester) async {
      await _pump(
        tester,
        NearbyStopCard(
          name: '明珠大道',
          distanceMeters: 395,
          routeNames: const <String>['248路'],
          servings: <PlatformServing>[
            // 缺省 `stationIndexes` = 站表对不上本站，不许拿 -1 去请求。
            serving('248路', <Direction>[Direction.upper], <String?>['洛平公交枢纽']),
          ],
          etas: <String, NearbyEtaState>{'248路/upper#-1': NearbyEtaKnown(etaIn(3))},
          onOpenRoute: (String routeName, Direction direction, String stopName) {},
        ),
      );

      expect(find.textContaining('分钟'), findsNothing);
    });
  });
}
