/// T1.9 车辆图层的单元测试。
///
/// 这里测的是**能在无网络、无真机的情况下断言的部分**：
///
/// - 新鲜度四档是否严格对应 `docs/DATA-CONTRACT.md` §7.2 的表格；
/// - 数据龄是否用上游 `_recTime`（`observedAt`）而不是本地拉取时间；
/// - 刷新控制器是否幂等、停止后不再触发、并把 `Failure` 与 `StateError`
///   **分别**折成「错误结果」与「配置问题」（R2：不把构建问题伪装成网络故障）；
/// - 文案里是否给出了 §7.2 要求的「具体时间」。
///
/// 不测的部分，以及为什么：
///
/// - `VehicleLayer` / `VehicleStatusBanner` 的实际渲染 —— `MarkerLayer` 需要
///   真实 `FlutterMap` 提供的 `MapCamera`，`VehicleStatusBanner` 的文案分支
///   已经通过 `_describe` 的输入（控制器状态）间接覆盖；纯视觉问题跑测试
///   看不出来，属 `docs/ai/TASKS.md` T1.9 的手工验证项。
/// - 15 秒定时器是否真的每 15 秒触发一次 —— 真等 15 秒会让测试变慢且脆弱；
///   这里只断言「start 幂等」与「stop 之后不再有请求」，即定时器生命周期
///   的两个真实故障模式（重复叠加、忘记取消）。
/// - 与「车来了」的米级偏差 —— 需要真机与真数据，见 T1.9 完成判据。
///
/// 运行前需先有 `.dart_tool/package_config.json`（`flutter pub get`）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/shared/map/layers/vehicle_layer.dart';

/// 一个固定时刻，避免测试对当前时间敏感。
final DateTime _now = DateTime.utc(2026, 11, 2, 12, 0, 0);

Vehicle _vehicle({
  String busNumber = '004657',
  VehicleStatus status = VehicleStatus.moving,
  String statusTypeRaw = '2',
  DateTime? observedAt,
  double lat = 26.6470,
  double lng = 106.6302,
}) {
  return Vehicle(
    busNumber: busNumber,
    status: status,
    statusTypeRaw: statusTypeRaw,
    position: GeoPoint(lat, lng),
    observedAt: observedAt ?? _now,
  );
}

void main() {
  group('classifyFreshness', () {
    test('classifyFreshness: 四档边界与 §7.2 表格逐行对应', () {
      // 表格：≤30 s 正常 / 30–90 s 稍旧 / >90 s 较旧 / >5 min 过期。
      expect(classifyFreshness(Duration.zero), DataFreshness.fresh);
      expect(classifyFreshness(const Duration(seconds: 30)), DataFreshness.fresh);
      expect(
        classifyFreshness(const Duration(seconds: 30, milliseconds: 1)),
        DataFreshness.slightlyStale,
      );
      expect(classifyFreshness(const Duration(seconds: 90)), DataFreshness.slightlyStale);
      expect(classifyFreshness(const Duration(seconds: 90, milliseconds: 1)), DataFreshness.stale);
      expect(classifyFreshness(const Duration(minutes: 5)), DataFreshness.stale);
      expect(classifyFreshness(const Duration(minutes: 5, milliseconds: 1)), DataFreshness.expired);
    });

    test('classifyFreshness: 负龄（observedAt 在未来）归 fresh，不归 expired', () {
      // 设备时钟被调回时会出现负龄。若实现按数值区间判断而不先挡负数，
      // 会全部落空并落到 expired 分支，把最新数据标成最旧 —— 方向反了。
      expect(classifyFreshness(const Duration(seconds: -5)), DataFreshness.fresh);
      expect(classifyFreshness(const Duration(hours: -3)), DataFreshness.fresh);
    });
  });

  group('vehicleAge', () {
    test('vehicleAge: 用 observedAt 而不是本地拉取时间', () {
      final observed = _now.subtract(const Duration(seconds: 42));
      final vehicle = _vehicle(observedAt: observed);
      expect(vehicleAge(vehicle, _now), const Duration(seconds: 42));
    });

    test('vehicleAge: observedAt 在未来时返回负值，由 classifyFreshness 兜底', () {
      final vehicle = _vehicle(observedAt: _now.add(const Duration(seconds: 8)));
      expect(vehicleAge(vehicle, _now), const Duration(seconds: -8));
      expect(classifyFreshness(vehicleAge(vehicle, _now)), DataFreshness.fresh);
    });
  });

  group('文案', () {
    test('freshnessShortLabel: 四档映射到三个短标签', () {
      expect(freshnessShortLabel(Duration.zero), '实时');
      expect(freshnessShortLabel(const Duration(seconds: 60)), '稍旧');
      expect(freshnessShortLabel(const Duration(seconds: 120)), '较旧');
      // 过期与「较旧」同短标签：自行车角标只能放两三个字，
      // 「过期」的处置写在横幅里（必须给具体时间并要求刷新）。
      expect(freshnessShortLabel(const Duration(minutes: 6)), '较旧');
    });

    test('freshnessBannerText: >90 s 与 >5 min 都必须给出具体时间', () {
      // §7.2 明确要求：>90 s 要「显示具体时间」；>5 min 不展示为实时。
      final observed = _now.subtract(const Duration(seconds: 120));

      expect(freshnessBannerText(Duration.zero, _now), contains('实时更新'));
      expect(freshnessBannerText(const Duration(seconds: 60), _now), contains('稍旧'));

      final stale = freshnessBannerText(const Duration(seconds: 120), observed);
      expect(stale, contains('较旧'));
      // 具体时间必须出现，否则用户无法判断到底停更了多久。
      expect(stale, matches(RegExp(r'\d{2}:\d{2}:\d{2}')));

      final expired = freshnessBannerText(const Duration(minutes: 6), observed);
      expect(expired, contains('过期'));
      // 过期文案必须含「刷新」这个词：告诉用户怎么办，而不是只报告状态。
      expect(expired, contains('刷新'));
      expect(expired, matches(RegExp(r'\d{2}:\d{2}:\d{2}')));
    });

    test('vehicleStatusLabel: statusType 未知时显示「状态未知」而不是编造语义', () {
      expect(vehicleStatusLabel(_vehicle()), '行驶中');
      expect(
        vehicleStatusLabel(_vehicle(status: VehicleStatus.arrived, statusTypeRaw: '0')),
        '已到站',
      );
      expect(
        vehicleStatusLabel(_vehicle(status: VehicleStatus.unknown, statusTypeRaw: '9')),
        '状态未知',
      );
    });
  });

  group('VehicleRefreshController', () {
    test('start: 立即拉一次，且重复调用不叠加请求', () async {
      var calls = 0;
      final controller = VehicleRefreshController(
        fetch: () async {
          calls += 1;
          return RealtimeSuccess([_vehicle()]);
        },
        // 用长间隔确保测试期间定时器不会自己触发，只观察 start 的那一次。
        interval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1, reason: 'start 应当立刻拉一次，否则用户先看一段空白');
      expect(controller.isRunning, isTrue);
      expect(controller.vehicles, hasLength(1));

      // 幂等：重复 start 不应产生第二个定时器，也不应再发一次请求。
      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
    });

    test('stop: 之后不再触发请求，且 isRunning 为 false', () async {
      var calls = 0;
      final controller = VehicleRefreshController(
        fetch: () async {
          calls += 1;
          return const RealtimeUnavailable();
        },
        interval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);

      controller.stop();
      expect(controller.isRunning, isFalse);

      controller.stop(); // 重复 stop 应安全
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
    });

    test('refreshNow: RateLimiter 冷却抛出的 Failure 折成 RealtimeError', () async {
      final failure = Failure.of(ErrorCodes.upstreamRateLimited);
      final controller = VehicleRefreshController(
        fetch: () async => throw failure,
        interval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();

      expect(controller.lastResult, isA<RealtimeError>());
      expect((controller.lastResult! as RealtimeError).failure.code, failure.code);
      // 冷却不是配置问题，configProblem 必须保持 null。
      expect(controller.configProblem, isNull);
      expect(controller.vehicles, isEmpty);
    });

    test('refreshNow: EndpointVault 未生成抛的 StateError 折成 configProblem', () async {
      final controller = VehicleRefreshController(
        fetch: () async => throw StateError('端点尚未生成'),
        interval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();

      // R2：构建问题不得伪装成网络故障，所以 lastResult 必须清空，
      // 而不是塞一个假的 RealtimeError。
      expect(controller.configProblem, '端点尚未生成');
      expect(controller.lastResult, isNull);
      expect(controller.vehicles, isEmpty);
    });

    test('refreshNow: 成功一次后 configProblem 被清掉', () async {
      var shouldFail = true;
      final controller = VehicleRefreshController(
        fetch: () async {
          if (shouldFail) {
            throw StateError('端点尚未生成');
          }
          return RealtimeSuccess([_vehicle(busNumber: '00712')]);
        },
        interval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      expect(controller.configProblem, isNotNull);

      shouldFail = false;
      await controller.refreshNow();
      expect(controller.configProblem, isNull);
      expect(controller.vehicles.single.busNumber, '00712');
    });

    test('refreshNow: 空列表仍是 success，vehicles 为空但 lastResult 不是 unavailable', () async {
      final controller = VehicleRefreshController(
        // RealtimeSuccess 的构造器不是 const（它要包一层 unmodifiable），
        // 所以这里不能写 const RealtimeSuccess(...)。
        fetch: () async => RealtimeSuccess(const <Vehicle>[]),
        interval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();

      expect(controller.lastResult, isA<RealtimeSuccess>());
      expect(controller.vehicles, isEmpty);
    });
  });

  group('补间', () {
    // 生产环境里快照的「到达本机」时刻是本机时钟，测试用一个可推进的假时钟
    // 模拟；上游 `_n` 与它无关（真机实测 `_n` 滞后数十秒，见
    // `vehicle_motion.dart` 文件头）。
    test('第一轮没有起点，motionsAt 返回观测位置', () async {
      final VehicleRefreshController controller = VehicleRefreshController(
        fetch: () async => RealtimeSuccess(<Vehicle>[_vehicle()]),
        clockNow: () => _now,
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();

      final motions = controller.motionsAt(_now);
      expect(motions, hasLength(1));
      expect(motions.single.latitude, closeTo(26.6470, 1e-9));
      expect(motions.single.travelling, isFalse);
      expect(controller.observedAt, _now);
    });

    test('两轮之间按本机到达时刻插值', () async {
      DateTime now = _now;
      int round = 0;
      final VehicleRefreshController controller = VehicleRefreshController(
        fetch: () async {
          round += 1;
          return RealtimeSuccess(<Vehicle>[
            _vehicle(lat: round == 1 ? 26.6470 : 26.6500, lng: 106.6302),
          ]);
        },
        clockNow: () => now,
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      now = _now.add(const Duration(seconds: 15));
      await controller.refreshNow();

      // 补间窗口是 [本轮到达, 本轮到达 + 两轮间隔]（见 `vehicle_motion.dart`
      // 文件头）：本轮到达在 t0+15s，间隔 15s，所以窗口中点在 t0+22.5s。
      final motions = controller.motionsAt(now.add(const Duration(milliseconds: 7500)));
      expect(motions.single.latitude, closeTo(26.6485, 1e-6));
      expect(motions.single.travelling, isTrue);
    });

    test('上游 _n 滞后数十秒也不影响插值（真机 SKEW 回归）', () async {
      // 真机实测：`fetchLag` 3.6–49 秒。若用 `_n` 当时间基准，`t` 一生成就
      // 已经 ≫ 1，车永远停在终点（用户看到的「闪现」）。
      DateTime now = _now;
      int round = 0;
      final VehicleRefreshController controller = VehicleRefreshController(
        fetch: () async {
          round += 1;
          return RealtimeSuccess(<Vehicle>[
            _vehicle(
              lat: round == 1 ? 26.6470 : 26.6500,
              lng: 106.6302,
              // 上游时刻比本机早一分钟，且两轮 `_n` 间隔也不是 15 秒。
              observedAt: now.subtract(const Duration(minutes: 1)),
            ),
          ]);
        },
        clockNow: () => now,
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      now = _now.add(const Duration(seconds: 15));
      await controller.refreshNow();

      // 补间窗口是 [本轮到达, 本轮到达 + 两轮间隔]；中点在 t0+22.5s。
      final motions = controller.motionsAt(now.add(const Duration(milliseconds: 7500)));
      expect(motions.single.latitude, closeTo(26.6485, 1e-6));
      expect(motions.single.travelling, isTrue);
    });

    test('失败的一轮不推进补间起点，车不会被往回拉', () async {
      DateTime now = _now;
      int round = 0;
      final VehicleRefreshController controller = VehicleRefreshController(
        fetch: () async {
          round += 1;
          if (round == 2) {
            throw Failure.of(ErrorCodes.netTimeout);
          }
          return RealtimeSuccess(<Vehicle>[
            _vehicle(lat: round == 1 ? 26.6470 : 26.6500, lng: 106.6302),
          ]);
        },
        clockNow: () => now,
      );
      addTearDown(controller.dispose);

      await controller.refreshNow();
      now = _now.add(const Duration(seconds: 15));
      await controller.refreshNow();
      // 失败后没有新坐标，motionsAt 为空（与 vehicles 同口径）。
      expect(controller.motionsAt(_now), isEmpty);
      // 到达时刻停在上一次成功的那一轮。
      expect(controller.observedAt, _now);
    });
  });

  group('shouldOfferRetry', () {
    test('shouldOfferRetry: 只有可重试且非拒绝访问才给按钮', () {
      // 还没结果：不该给按钮，否则点下去无事发生。
      expect(shouldOfferRetry(null), isFalse);

      // 「没车」不是错误。
      expect(shouldOfferRetry(const RealtimeUnavailable()), isFalse);

      // 可重试的失败 → 给按钮。
      final retryable = RealtimeError(Failure.of(ErrorCodes.upstreamStatusNot1));
      expect(shouldOfferRetry(retryable), isTrue);

      // 不可重试（数据格式变了，重试也没用）。
      final notRetryable = RealtimeError(Failure.of(ErrorCodes.upstreamSchemaChanged));
      expect(shouldOfferRetry(notRetryable), isFalse);

      // 拒绝访问即使 retryable 也不给：重试只会延长封禁。
      final denied = RealtimeError(Failure.of(ErrorCodes.upstreamDenied));
      expect(shouldOfferRetry(denied), isFalse);
    });
  });
}
