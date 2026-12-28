/// 路由参数解析与启动重定向的测试。`docs/UI-DESIGN.md` §2.2。
///
/// 这里守的是**回退规则本身**，不是「字符串能解析」。§2.2 的表格里每一条
/// 「缺省 / 越界 / 非法」都写了具体行为，而这类规则最容易的坏法不是崩溃，
/// 是**悄悄给一个看起来合理的默认值** —— 用户从收藏点进 `seq=12`，页面
/// 停在首站而不说一句，他会以为收藏记错了（AGENTS.md R2）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/router/router.dart';

void main() {
  group('HomeArgs：?tab= 缺省规则', () {
    test('有收藏且未给 tab → 打开收藏', () {
      expect(HomeArgs.parse(hasFavorites: true).tab, HomeTab.favorites);
    });

    test('没收藏且未给 tab → 打开附近', () {
      expect(HomeArgs.parse(hasFavorites: false).tab, HomeTab.nearby);
    });

    test('显式 tab 覆盖缺省', () {
      expect(HomeArgs.parse(tab: 'nearby', hasFavorites: true).tab, HomeTab.nearby);
      expect(HomeArgs.parse(tab: 'compare', hasFavorites: true).tab, HomeTab.compare);
      expect(HomeArgs.parse(tab: 'fav', hasFavorites: false).tab, HomeTab.favorites);
    });

    test('非法 tab 落回缺省规则，不是报错也不是固定值', () {
      // 这一条专门防「非法就一律给 nearby」这种写法：那样有收藏的用户
      // 点了一个坏链接就会莫名其妙被送到附近标签。
      expect(HomeArgs.parse(tab: 'nope', hasFavorites: true).tab, HomeTab.favorites);
      expect(HomeArgs.parse(tab: '', hasFavorites: false).tab, HomeTab.nearby);
      expect(HomeArgs.parse(tab: 'FAV', hasFavorites: false).tab, HomeTab.nearby);
    });
  });

  group('SearchArgs：mode 与 q', () {
    test('只有 mode=compare 是对比模式', () {
      expect(SearchArgs.parse(mode: 'compare').mode, SearchMode.compare);
      expect(SearchArgs.parse(mode: 'normal').mode, SearchMode.normal);
      expect(SearchArgs.parse(mode: 'COMPARE').mode, SearchMode.normal);
      expect(SearchArgs.parse().mode, SearchMode.normal);
    });

    test('q 作为初值保留，且去掉首尾空白', () {
      expect(SearchArgs.parse(query: ' 248 ').initialQuery, '248');
    });

    test('空 q 与纯空白都当作没有初值', () {
      expect(SearchArgs.parse(query: '').initialQuery, isNull);
      expect(SearchArgs.parse(query: '   ').initialQuery, isNull);
      expect(SearchArgs.parse().initialQuery, isNull);
    });

    test('对比选择模式下忽略 q（那个模式的输入来自已选集合）', () {
      expect(SearchArgs.parse(mode: 'compare', query: '248').initialQuery, isNull);
    });
  });

  group('StopDetailArgs：also 的拆分', () {
    test('逗号分隔、去重、保持顺序', () {
      final StopDetailArgs args = StopDetailArgs.parse(stopId: 's1', also: 's2,s3,s2');
      expect(args.alsoStopIds, <String>['s2', 's3']);
    });

    test('空串、首尾逗号与空格不产生空 id', () {
      final StopDetailArgs args = StopDetailArgs.parse(stopId: 's1', also: ' s2 , ,s3, ');
      expect(args.alsoStopIds, <String>['s2', 's3']);
    });

    test('未给 also 时是空列表而不是 null（页面不必空判）', () {
      expect(StopDetailArgs.parse(stopId: 's1').alsoStopIds, isEmpty);
    });

    test('alsoStopIds 不可变，页面不能顺手往里塞', () {
      final StopDetailArgs args = StopDetailArgs.parse(stopId: 's1', also: 's2');
      expect(() => args.alsoStopIds.add('s3'), throwsUnsupportedError);
    });

    test('空 stopId 判为非法（不能拿它去请求）', () {
      expect(StopDetailArgs.parse(stopId: '').isValid, isFalse);
      expect(StopDetailArgs.parse(stopId: 's1').isValid, isTrue);
    });
  });

  group('RouteDetailArgs：dir 缺省规则', () {
    test('显式 dir 直接采纳', () {
      expect(RouteDetailArgs.parse(routeId: 'r1', dir: 'down').direction, Direction.down);
      expect(RouteDetailArgs.parse(routeId: 'r1', dir: 'upper').direction, Direction.upper);
    });

    test('dir 缺省时优先取上次方向', () {
      expect(
        RouteDetailArgs.parse(routeId: 'r1', lastDirection: Direction.down).direction,
        Direction.down,
      );
    });

    test('dir 缺省且没有上次方向 → upper', () {
      expect(RouteDetailArgs.parse(routeId: 'r1').direction, Direction.upper);
    });

    test('非法 dir 也走「上次方向 → upper」这条链，不是直接给 upper', () {
      // 关键差异：`dir=sideways` 且有上次方向时必须给上次方向。
      expect(
        RouteDetailArgs.parse(
          routeId: 'r1',
          dir: 'sideways',
          lastDirection: Direction.down,
        ).direction,
        Direction.down,
      );
    });
  });

  group('RouteDetailArgs：seq 的 1 基 → 0 基换算与越界', () {
    test('合法 seq 换算成 0 基', () {
      final RouteDetailArgs args = RouteDetailArgs.parse(routeId: 'r1', seq: '12');
      expect(args.stationIndex, 11);
      expect(args.sequenceAdjustment, RouteSequenceAdjustment.asRequested);
      expect(args.requestedSequence, '12');
    });

    test('seq=1 是首站（不是「非法」）', () {
      expect(RouteDetailArgs.parse(routeId: 'r1', seq: '1').stationIndex, 0);
    });

    test('seq=0 判非法：站序是 1 基，0 不指向任何站', () {
      final RouteDetailArgs args = RouteDetailArgs.parse(routeId: 'r1', seq: '0');
      expect(args.stationIndex, isNull);
      expect(args.sequenceAdjustment, RouteSequenceAdjustment.invalid);
    });

    test('负数与非数字判非法', () {
      expect(
        RouteDetailArgs.parse(routeId: 'r1', seq: '-3').sequenceAdjustment,
        RouteSequenceAdjustment.invalid,
      );
      expect(
        RouteDetailArgs.parse(routeId: 'r1', seq: 'abc').sequenceAdjustment,
        RouteSequenceAdjustment.invalid,
      );
      expect(
        RouteDetailArgs.parse(routeId: 'r1', seq: '1.5').sequenceAdjustment,
        RouteSequenceAdjustment.invalid,
      );
    });

    test('超出站数判 outOfRange 并回退到默认候车站', () {
      final RouteDetailArgs args = RouteDetailArgs.parse(routeId: 'r1', seq: '11', stopCount: 10);
      expect(args.stationIndex, isNull);
      expect(args.sequenceAdjustment, RouteSequenceAdjustment.outOfRange);
    });

    test('站数未知（stopCount 为 null）时不判越界', () {
      // 目录还没读上来时不能把合法站序误杀成非法（R2）。
      final RouteDetailArgs args = RouteDetailArgs.parse(routeId: 'r1', seq: '99');
      expect(args.stationIndex, 98);
      expect(args.sequenceAdjustment, RouteSequenceAdjustment.asRequested);
    });

    test('正好等于站数是合法（末站）', () {
      final RouteDetailArgs args = RouteDetailArgs.parse(routeId: 'r1', seq: '10', stopCount: 10);
      expect(args.stationIndex, 9);
    });

    test('未给 seq 时 adjustment 是 missing 而不是 invalid', () {
      expect(
        RouteDetailArgs.parse(routeId: 'r1').sequenceAdjustment,
        RouteSequenceAdjustment.missing,
      );
      // 空白串同样按「没给」处理。
      expect(
        RouteDetailArgs.parse(routeId: 'r1', seq: '  ').sequenceAdjustment,
        RouteSequenceAdjustment.missing,
      );
    });

    test('outOfRange 时保留 seq 原文，供页面提示', () {
      expect(
        RouteDetailArgs.parse(routeId: 'r1', seq: '11', stopCount: 10).requestedSequence,
        '11',
      );
    });
  });

  group('RouteDetailArgs：view', () {
    test('只有 map 是地图，其余都是轨线', () {
      expect(RouteDetailArgs.parse(routeId: 'r1', view: 'map').view, RouteDetailView.map);
      expect(RouteDetailArgs.parse(routeId: 'r1', view: 'rail').view, RouteDetailView.rail);
      expect(RouteDetailArgs.parse(routeId: 'r1').view, RouteDetailView.rail);
      expect(RouteDetailArgs.parse(routeId: 'r1', view: 'MAP').view, RouteDetailView.rail);
    });
  });

  group('RouteInsightsArgs：tab', () {
    test('三个合法值', () {
      expect(RouteInsightsArgs.parse(routeId: 'r1').tab, InsightsTab.eta);
      expect(RouteInsightsArgs.parse(routeId: 'r1', tab: 'history').tab, InsightsTab.history);
      expect(RouteInsightsArgs.parse(routeId: 'r1', tab: 'overview').tab, InsightsTab.overview);
    });

    test('缺省与非法都给 eta', () {
      expect(RouteInsightsArgs.parse(routeId: 'r1', tab: 'nope').tab, InsightsTab.eta);
    });

    test('dir 与 seq 的规则与详情页一致', () {
      final RouteInsightsArgs args = RouteInsightsArgs.parse(routeId: 'r1', dir: 'down', seq: '4');
      expect(args.direction, Direction.down);
      expect(args.stationIndex, 3);
    });
  });

  group('启动重定向 §2.2', () {
    BootstrapStatus opening() => BootstrapStatus();
    BootstrapStatus ready() => BootstrapStatus()..markReady();
    BootstrapStatus broken(StartupFailureStage stage) =>
        BootstrapStatus()
          ..markUnavailable(stage: stage, failure: Failure.of(ErrorCodes.dbOpenFailed));

    test('opening 不重定向（启动页不进路由）', () {
      expect(TransitRouter.startupRedirect(opening(), '/'), isNull);
      expect(TransitRouter.startupRedirect(opening(), '/route/r1'), isNull);
    });

    test('ready 放行任意路径', () {
      expect(TransitRouter.startupRedirect(ready(), '/'), isNull);
      expect(TransitRouter.startupRedirect(ready(), '/stop/s1'), isNull);
    });

    test('unavailable 把任意路径送到失败页', () {
      final BootstrapStatus status = broken(StartupFailureStage.database);
      expect(TransitRouter.startupRedirect(status, '/'), TransitRouter.startupFailure);
      expect(
        TransitRouter.startupRedirect(status, '/route/r1?dir=down'),
        TransitRouter.startupFailure,
      );
    });

    test('unavailable 且已在失败页时不重定向（否则会自己套自己）', () {
      final BootstrapStatus status = broken(StartupFailureStage.database);
      expect(TransitRouter.startupRedirect(status, TransitRouter.startupFailure), isNull);
    });

    test('ready 且停在失败页 → 回首页（启动恢复后不让错误页残留）', () {
      expect(
        TransitRouter.startupRedirect(ready(), TransitRouter.startupFailure),
        TransitRouter.home,
      );
    });

    test('数据库失败时不给重置、给重试', () {
      final BootstrapStatus status = broken(StartupFailureStage.database);
      expect(status.allowsReset, isFalse);
      expect(status.allowsRetry, isTrue);
    });

    test('首次无包时不给重试、给重置', () {
      final BootstrapStatus status = broken(StartupFailureStage.missingPack);
      expect(status.allowsRetry, isFalse);
      expect(status.allowsReset, isTrue);
    });

    test('状态变更会通知监听者（refreshListenable 依赖这一点）', () {
      final BootstrapStatus status = BootstrapStatus();
      int notified = 0;
      status.addListener(() => notified++);
      status.markReady();
      status.markUnavailable(
        stage: StartupFailureStage.database,
        failure: Failure.of(ErrorCodes.dbOpenFailed),
      );
      expect(notified, 2);
    });
  });

  group('路径构造', () {
    test('routeId 含特殊字符时转义，不会拼出两个路径段', () {
      expect(TransitRouter.routeDetail('3路/夜间'), '/route/3%E8%B7%AF%2F%E5%A4%9C%E9%97%B4');
    });

    test('insights 路径挂在详情路径下（§2.2 的嵌套关系）', () {
      expect(TransitRouter.routeInsights('3路'), '/route/3%E8%B7%AF/insights');
    });

    test('stopDetail 路径转义 stopId', () {
      expect(TransitRouter.stopDetail('a b'), '/stop/a%20b');
    });
  });
}
