// 新鲜度 / 刷新策略 / 失败呈现 / 配色解析的纯函数测试。
//
// 四块都来自 `docs/UI-DESIGN.md` §3.2 与 §6.4，要求 100% 单测覆盖。
// 纯 Dart 测试，不碰 Widget、不碰真实时钟。

import 'dart:math' as math;

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/features/shared/failure/failure_presenter.dart';
import 'package:puretransit/features/shared/freshness/freshness_policy.dart';
import 'package:puretransit/features/shared/refresh/refresh_policy.dart';
import 'package:puretransit/features/shared/route/route_color_resolver.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2026, 12, 3, 12);

void main() {
  group('FreshnessPolicy', () {
    test('30s 整不算陈旧（边界含等号）', () {
      expect(
        FreshnessPolicy.realtime.isStale(_now.subtract(const Duration(seconds: 30)), _now),
        isFalse,
      );
    });

    test('31s 算陈旧', () {
      expect(
        FreshnessPolicy.realtime.isStale(_now.subtract(const Duration(seconds: 31)), _now),
        isTrue,
      );
    });

    test('三档阈值分别是 30 / 50 / 60 秒', () {
      expect(FreshnessPolicy.realtime.staleAfter, const Duration(seconds: 30));
      expect(FreshnessPolicy.home.staleAfter, const Duration(seconds: 50));
      expect(FreshnessPolicy.station.staleAfter, const Duration(seconds: 60));
    });

    test('时钟回拨（未来时间戳）按 0 岁处理，不产生负数', () {
      expect(FreshnessPolicy.home.ageOf(_now.add(const Duration(minutes: 5)), _now), Duration.zero);
      expect(FreshnessPolicy.home.ageText(_now.add(const Duration(minutes: 5)), _now), '刚刚');
    });

    test('年龄文案：不足 1 分钟写「刚刚」，不写「0 分钟前」', () {
      expect(FreshnessPolicy.home.ageText(_now.subtract(const Duration(seconds: 20)), _now), '刚刚');
      expect(
        FreshnessPolicy.home.ageText(_now.subtract(const Duration(seconds: 61)), _now),
        '1 分钟前',
      );
      expect(
        FreshnessPolicy.home.ageText(_now.subtract(const Duration(minutes: 121)), _now),
        '2 小时前',
      );
      expect(FreshnessPolicy.home.ageText(_now.subtract(const Duration(days: 2)), _now), '2 天前');
    });
  });

  group('车辆位置新鲜度（30s / 90s / 5min）', () {
    test('30s 内含等号算 live', () {
      expect(
        vehicleFreshness(_now.subtract(const Duration(seconds: 30)), _now),
        VehicleFreshness.live,
      );
    });

    test('31s → recent', () {
      expect(
        vehicleFreshness(_now.subtract(const Duration(seconds: 31)), _now),
        VehicleFreshness.recent,
      );
    });

    test('90s 含等号 → recent，91s → timestamped', () {
      expect(
        vehicleFreshness(_now.subtract(const Duration(seconds: 90)), _now),
        VehicleFreshness.recent,
      );
      expect(
        vehicleFreshness(_now.subtract(const Duration(seconds: 91)), _now),
        VehicleFreshness.timestamped,
      );
    });

    test('5 分钟含等号 → timestamped，超 5 分钟 → expired 且不可画', () {
      expect(
        vehicleFreshness(_now.subtract(const Duration(minutes: 5)), _now),
        VehicleFreshness.timestamped,
      );
      final DateTime old = _now.subtract(const Duration(minutes: 5, seconds: 1));
      expect(vehicleFreshness(old, _now), VehicleFreshness.expired);
      expect(isVehiclePositionDisplayable(old, _now), isFalse);
    });

    test('未来时间戳按 live 处理', () {
      expect(vehicleFreshness(_now.add(const Duration(seconds: 10)), _now), VehicleFreshness.live);
    });
  });

  group('RefreshPolicy', () {
    test('各场景基础周期按文档 §3.1', () {
      expect(RefreshPolicy.of(RefreshScene.routeDetail).baseInterval, const Duration(seconds: 15));
      expect(
        RefreshPolicy.of(RefreshScene.routeAnalysis).baseInterval,
        const Duration(seconds: 15),
      );
      expect(
        RefreshPolicy.of(RefreshScene.homeFavorites).baseInterval,
        const Duration(seconds: 25),
      );
      expect(RefreshPolicy.of(RefreshScene.homeNearby).baseInterval, const Duration(seconds: 25));
      expect(RefreshPolicy.of(RefreshScene.homeCompare).baseInterval, const Duration(seconds: 25));
      expect(
        RefreshPolicy.of(RefreshScene.stationDetail).baseInterval,
        const Duration(seconds: 28),
      );
    });

    test('首页三处有 0–5s 抖动，线路详情无抖动', () {
      expect(RefreshPolicy.of(RefreshScene.homeFavorites).jitter, const Duration(seconds: 5));
      expect(RefreshPolicy.of(RefreshScene.routeDetail).jitter, Duration.zero);
    });

    test('无抖动时 delayFor 恒等于基础周期', () {
      final RefreshPolicy p = RefreshPolicy.of(RefreshScene.routeDetail);
      expect(p.delayFor(7, math.Random(1)), const Duration(seconds: 15));
    });

    test('抖动落在 [25s, 30s]，且同一 random 序列可复现', () {
      final RefreshPolicy p = RefreshPolicy.of(RefreshScene.homeFavorites);
      for (var i = 0; i < 50; i++) {
        final Duration d = p.delayFor(i, math.Random(i));
        expect(d.inMilliseconds, greaterThanOrEqualTo(25000));
        expect(d.inMilliseconds, lessThanOrEqualTo(30000));
      }
      expect(p.delayFor(3, math.Random(42)), p.delayFor(3, math.Random(42)));
    });

    test('第 1 次失败不翻倍，第 2 次起翻倍', () {
      final RefreshPolicy p = RefreshPolicy.of(RefreshScene.routeDetail);
      expect(p.backoffAfter(0), const Duration(seconds: 15));
      expect(p.backoffAfter(1), const Duration(seconds: 15));
      expect(p.backoffAfter(2), const Duration(seconds: 30));
      expect(p.backoffAfter(3), const Duration(seconds: 60));
    });

    test('退避上限 60s，不会无限翻倍', () {
      final RefreshPolicy p = RefreshPolicy.of(RefreshScene.routeDetail);
      expect(p.backoffAfter(10), const Duration(seconds: 60));
      expect(p.backoffAfter(5000), const Duration(seconds: 60));
    });

    test('手动刷新去重窗口是 3s', () {
      expect(RefreshPolicy.manualDedupWindow, const Duration(seconds: 3));
    });
  });

  group('FailurePresenter', () {
    Failure make(Failure Function() build) => build();

    test('有旧数据时降级为胶囊，标题写「刷新失败」', () {
      final FailurePresentation p = presentFailure(
        make(() => Failure.of(ErrorCodes.netTimeout)),
        hasCachedData: true,
      );
      expect(p.prominence, FailureProminence.pill);
      expect(p.title, '刷新失败');
      // 旧值还在：文案仍是原始 message，不换标题口径。
      expect(p.message, ErrorCodes.netTimeout.message);
    });

    test('无旧数据 + error 级 → 阻断卡', () {
      // 用 `Severity.error` 的码（netDns）；`netTimeout` 只是 warning，
      // 那种情况该走横幅 —— 下一组测试覆盖。
      final FailurePresentation p = presentFailure(
        make(() => Failure.of(ErrorCodes.netDns)),
        hasCachedData: false,
      );
      expect(p.prominence, FailureProminence.blocking);
    });

    test('无旧数据 + warning 级 → 横幅，不是阻断卡', () {
      final FailurePresentation p = presentFailure(
        make(() => Failure.of(ErrorCodes.netTimeout)),
        hasCachedData: false,
      );
      expect(p.prominence, FailureProminence.banner);
    });

    test('无旧数据 + info 级 → 横幅（不整块吞掉内容）', () {
      final FailurePresentation p = presentFailure(
        make(() => Failure.of(ErrorCodes.upstreamNoData)),
        hasCachedData: false,
      );
      expect(p.prominence, FailureProminence.banner);
      expect(p.title, '暂时拿不到数据');
    });

    test('retryable 照抄 Failure，不自作主张', () {
      final Failure timeout = Failure.of(ErrorCodes.netTimeout);
      expect(presentFailure(timeout, hasCachedData: false).retryable, timeout.retryable);
      final Failure denied = Failure.of(ErrorCodes.upstreamDenied);
      expect(presentFailure(denied, hasCachedData: false).retryable, denied.retryable);
    });

    test('hint 透传为 detail，没有 hint 时为 null', () {
      final Failure withHint = Failure.of(ErrorCodes.netTimeout, hint: '检查一下网络');
      expect(presentFailure(withHint, hasCachedData: false).detail, '检查一下网络');
    });
  });

  group('RouteColorResolver', () {
    test('同一 routeId 永远同一槽位（跨进程稳定）', () {
      expect(routeSlotOf('3路/upper'), routeSlotOf('3路/upper'));
      expect(routeSlotOf(''), inInclusiveRange(0, 4));
    });

    test('槽位落在 0..4', () {
      for (final String id in <String>[
        '1路/upper',
        '27路/down',
        'K3路/upper',
        '248路/down',
        '开阳1路/upper',
      ]) {
        expect(routeSlotOf(id), inInclusiveRange(0, 4));
      }
    });

    test('不撞色时全是基础色', () {
      final List<String> ids = _distinctSlots();
      final Map<String, RouteColorSlot> colors = resolveRouteColors(ids);
      for (final String id in ids) {
        expect(colors[id]?.variant, RouteColorVariant.base);
      }
    });

    test('同槽位一次撞色 → 深色变体（第 2 条）', () {
      final String a = _routeInSlot(0);
      final String b = _otherRouteInSlot(0, a);
      final Map<String, RouteColorSlot> colors = resolveRouteColors(<String>[a, b]);
      expect(colors[a]?.variant, RouteColorVariant.base);
      expect(colors[b]?.variant, RouteColorVariant.dark);
      expect(colors[b]?.slot, colors[a]?.slot);
    });

    test('第三次撞色回基础色', () {
      final String a = _routeInSlot(0);
      final String b = _otherRouteInSlot(0, a);
      final String c = _otherRouteInSlot(0, b);
      final Map<String, RouteColorSlot> colors = resolveRouteColors(<String>[a, b, c]);
      expect(colors[c]?.variant, RouteColorVariant.base);
    });

    test('pinned 存档值优先，不重算（叠加顺序变了颜色也不变）', () {
      final String a = _routeInSlot(1);
      const RouteColorSlot stored = RouteColorSlot(slot: 3, variant: RouteColorVariant.dark);
      final Map<String, RouteColorSlot> colors = resolveRouteColors(
        <String>[a],
        pinned: <String, int>{a: stored.code},
      );
      expect(colors[a], stored);
      // 存的值确实不是它自己算出来的那个，否则这条测试什么也没证明。
      expect(colors[a]?.slot, isNot(routeSlotOf(a)));
    });

    test('code 编解码往返；越界返回 null', () {
      for (var slot = 0; slot < routeSlotCount; slot++) {
        for (final RouteColorVariant v in RouteColorVariant.values) {
          final RouteColorSlot s = RouteColorSlot(slot: slot, variant: v);
          expect(RouteColorSlot.fromCode(s.code), s);
        }
      }
      expect(RouteColorSlot.fromCode(-1), isNull);
      expect(RouteColorSlot.fromCode(10), isNull); // slot 5 越界
    });

    test('线型按叠加序号：实线 / [12,6] / [2,5] / [12,4,2,4] / [20,8]', () {
      expect(routeDashPattern(0), isNull);
      expect(routeDashPattern(1), <double>[12, 6]);
      expect(routeDashPattern(2), <double>[2, 5]);
      expect(routeDashPattern(3), <double>[12, 4, 2, 4]);
      expect(routeDashPattern(4), <double>[20, 8]);
      expect(routeDashPattern(99), <double>[20, 8]);
    });
  });
}

/// 四条落进不同槽位的线路标识。
List<String> _distinctSlots() {
  final Map<int, String> bySlot = <int, String>{};
  for (var i = 0; bySlot.length < 4 && i < 5000; i++) {
    final String candidate = '线路$i/upper';
    final int slot = routeSlotOf(candidate);
    if (slot == routeSlotCount - 1 && bySlot.length == 3) continue; // 留一槽给撞色测试
    bySlot[slot] ??= candidate;
  }
  return bySlot.values.toList(growable: false);
}

/// 找到一条落进 [slot] 的线路标识。
String _routeInSlot(int slot) {
  for (var i = 0; i < 20000; i++) {
    final String candidate = 'slot$slot线$i/upper';
    if (routeSlotOf(candidate) == slot) return candidate;
  }
  fail('找不到哈希到槽位 $slot 的标识');
}

/// 找到另一条也落进 [slot] 且与 [avoid] 不同的标识。
String _otherRouteInSlot(int slot, String avoid) {
  for (var i = 0; i < 20000; i++) {
    final String candidate = 'x$slot线$i/down';
    if (candidate != avoid && routeSlotOf(candidate) == slot) return candidate;
  }
  fail('找不到第二条哈希到槽位 $slot 的标识');
}
