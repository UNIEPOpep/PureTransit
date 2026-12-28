/// 跳转语义的判定（`app/lib/router/navigation_intent.dart`）。
///
/// 钉的是真机缺陷（2026-12-11）：搜索页点一条线路进详情，按返回直接回首页，
/// 搜索词与结果列表都没了。根因是所有跳转都走 `router.go()`，而 `go` 会
/// 替换整个匹配栈。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/router/navigation_intent.dart';

void main() {
  group('详情页压栈', () {
    test('线路详情', () {
      expect(navigationIntentFor('/route/248路'), NavigationIntent.pushDetail);
    });

    test('线路详情带方向参数', () {
      expect(navigationIntentFor('/route/248路?dir=upper'), NavigationIntent.pushDetail);
    });

    test('站点详情带同站簇参数', () {
      expect(navigationIntentFor('/stop/s248?also=s202,s204'), NavigationIntent.pushDetail);
    });

    test('线路详情下的分析页也是下钻来的', () {
      expect(
        navigationIntentFor('/route/248路/insights?dir=upper&tab=eta'),
        NavigationIntent.pushDetail,
      );
    });

    test('线路地图同样压栈', () {
      expect(navigationIntentFor('/route/248路/map?dir=upper'), NavigationIntent.pushDetail);
    });

    test('关于从首页或设置下钻，不清空来源页', () {
      expect(navigationIntentFor('/about'), NavigationIntent.pushDetail);
      expect(navigationIntentFor('/about-other'), NavigationIntent.replaceStack);
    });
  });

  group('顶层页面替换栈', () {
    test('首页', () {
      expect(navigationIntentFor('/'), NavigationIntent.replaceStack);
    });

    test('首页带标签参数', () {
      expect(navigationIntentFor('/?tab=compare'), NavigationIntent.replaceStack);
    });

    test('搜索页', () {
      expect(navigationIntentFor('/search'), NavigationIntent.replaceStack);
    });

    test('搜索页带预填词', () {
      expect(navigationIntentFor('/search?q=248'), NavigationIntent.replaceStack);
    });

    test('设置页', () {
      expect(navigationIntentFor('/settings'), NavigationIntent.replaceStack);
    });

    test('统计页', () {
      expect(navigationIntentFor('/stats'), NavigationIntent.replaceStack);
    });

    test('启动失败页', () {
      expect(navigationIntentFor('/startup-failure'), NavigationIntent.replaceStack);
    });
  });

  group('边界', () {
    test('空串按顶层处理，不猜成详情', () {
      // 空地址不该被当成详情页压栈；宁可替换栈（可见地什么都没发生），
      // 也不要在栈上压一个打不开的路径。
      expect(navigationIntentFor(''), NavigationIntent.replaceStack);
    });

    test('只是前缀相似但不是详情路径', () {
      // `/routemap` 不是 `/route/`。前缀判定必须带斜杠，否则会误判。
      expect(navigationIntentFor('/routemap'), NavigationIntent.replaceStack);
      expect(navigationIntentFor('/stopover'), NavigationIntent.replaceStack);
    });
  });
}
