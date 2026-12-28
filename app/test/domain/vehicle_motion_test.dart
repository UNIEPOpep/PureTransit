// 车辆位置补间的单元测试。
//
// 测的是「两轮快照之间车该画在哪」，不测渲染 —— 补间把车从一个点挪到
// 另一个点，纯函数能验证的部分（时间比例、钳制、缺席车辆、非法窗口）都在这里断言。
//
// **时间基准**：快照的「到达本机时刻」在生产里取本机时钟（见
// `vehicle_motion.dart` 文件头），测试里直接给 [VehicleSnapshot] 传一个显式的
// `_receivedAt`，不使用上游 `_n`。`Vehicle.observedAt` 仍写真实上游时刻，
// 用来证明补间不看它。
//
// **补间窗口**：`[本轮到达时刻, 本轮到达时刻 + 两轮间隔]`。窗口必须落在
// 「本轮数据刚拿到」之后 —— 渲染帧的 `now` 永远晚于本轮到达时刻，窗口若
// 起于上一轮，`t` 从第一帧就已经 ≥ 1（2026-12-14 真机回归，见
// `docs/MAP.md` §4.5.1）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/domain/policies/vehicle_motion.dart';

final DateTime _t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);

/// 两轮之间的间隔。生产等于刷新间隔（15 秒），测试里显式写出来方便对齐窗口。
const Duration _gap = Duration(seconds: 10);

Vehicle _bus(String number, {required double lat, required double lng, required DateTime at}) {
  return Vehicle(
    busNumber: number,
    status: VehicleStatus.moving,
    statusTypeRaw: '2',
    position: GeoPoint(lat, lng),
    observedAt: at,
  );
}

VehicleSnapshot _snapshot(List<Vehicle> vehicles, {required DateTime receivedAt}) {
  final VehicleSnapshot? snapshot = VehicleSnapshot.fromVehicles(vehicles, receivedAt: receivedAt);
  if (snapshot == null) {
    throw StateError('测试里不该传空车队');
  }
  return snapshot;
}

void main() {
  group('VehicleSnapshot.fromVehicles', () {
    test('到达时刻原样保留，空车队返回 null', () {
      final snapshot = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      expect(snapshot.observedAt, _t0);
      expect(snapshot.vehicles, hasLength(1));

      expect(VehicleSnapshot.fromVehicles(const <Vehicle>[], receivedAt: _t0), isNull);
    });
  });

  group('interpolateVehicles', () {
    test('第一轮没有起点，全部停在观测位置且不算在动', () {
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0),
      ], receivedAt: _t0);

      final motions = interpolateVehicles(
        previous: null,
        current: current,
        now: _t0.add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.62, 1e-9));
      expect(motions.single.longitude, closeTo(106.64, 1e-9));
      expect(motions.single.travelling, isFalse);
    });

    test('收到新一轮后，在一个间隔之内从上一轮位置走到本轮位置', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      // 窗口 = [本轮到达, 本轮到达 + 间隔]。走一半。
      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(_gap).add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.61, 1e-9));
      expect(motions.single.longitude, closeTo(106.62, 1e-9));
      expect(motions.single.travelling, isTrue);
    });

    test('真机回归：帧时刻只比本轮到达晚几十毫秒也要补间，不能直接停在终点', () {
      // 2026-12-14 实测：连拍 10 帧，前 9 帧标记逐像素不动，第 10 帧才跳
      // 一下；logcat 1099 帧全是 moving=0。原因是窗口起于上一轮到达，帧的
      // now 永远晚于本轮到达，t 从第一帧就已经 ≥ 1。
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(_gap).add(const Duration(milliseconds: 20)),
        maxAge: const Duration(seconds: 15),
      );
      // 刚进入窗口 → 仍在起点附近，但必须「在动」。
      expect(motions.single.latitude, closeTo(26.60, 1e-3));
      expect(motions.single.travelling, isTrue);
    });

    test('窗口走完后停在终点，不外推', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        // 窗口已过：下一轮迟迟没来。
        now: _t0.add(_gap).add(const Duration(seconds: 30)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.62, 1e-9));
      expect(motions.single.longitude, closeTo(106.64, 1e-9));
      // 到终点后不再「在动」，否则 UI 会一直画运动指示。
      expect(motions.single.travelling, isFalse);
    });

    test('窗口开启之前的帧钳在起点，也不算在动', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(_gap).subtract(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.60, 1e-9));
      expect(motions.single.travelling, isFalse);
    });

    test('只在两轮都出现的车参与补间，新车停在观测位置', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap)),
        _bus('B', lat: 26.70, lng: 106.70, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(_gap).add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      final VehicleMotion a = motions.firstWhere((m) => m.vehicle.busNumber == 'A');
      final VehicleMotion b = motions.firstWhere((m) => m.vehicle.busNumber == 'B');
      expect(a.latitude, closeTo(26.61, 1e-9));
      // 新车没有起点，画在它被观测到的位置，不推测。
      expect(b.latitude, closeTo(26.70, 1e-9));
      expect(b.travelling, isFalse);
    });

    test('上一轮里消失的车不出现在结果里', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
        _bus('B', lat: 26.70, lng: 106.70, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(_gap).add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions, hasLength(1));
      expect(motions.single.vehicle.busNumber, 'A');
    });

    test('坐标没变时不算在动，即使还在窗口内', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0.add(_gap)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(_gap).add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.travelling, isFalse);
    });

    test('两轮到达时刻相隔过久（超过 2 倍刷新间隔）不补间', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      // 用户离开了页面 5 分钟，这中间没有任何运动信息。
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(const Duration(minutes: 5))),
      ], receivedAt: _t0.add(const Duration(minutes: 5)));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(const Duration(minutes: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.62, 1e-9));
      expect(motions.single.travelling, isFalse);
    });

    test('快照乱序到达（本轮早于上一轮）不补间，也不抛', () {
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0.add(const Duration(seconds: 30)));
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0),
      ], receivedAt: _t0);

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.62, 1e-9));
      expect(motions.single.travelling, isFalse);
    });

    test('上游 _n 滞后数十秒不影响插值（真机 SKEW 回归）', () {
      // 真机实测（2026-12-13，248 路）：`fetchLag` 3.6–49 秒。若拿本机 now
      // 去减上游 `_n` 求 `t`，`t` 一生成就已经 ≫ 1，车永远停在终点 ——
      // 正是用户看到的「闪现」。这里让两轮的 `_n` 都比到达时刻早一分钟，
      // 结果必须只由到达时刻决定。
      const Duration lag = Duration(minutes: 1);
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0.subtract(lag)),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(_gap).subtract(lag)),
      ], receivedAt: _t0.add(_gap));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        // 窗口（本轮到达 + 间隔）的中点。
        now: _t0.add(_gap).add(const Duration(seconds: 5)),
        maxAge: const Duration(seconds: 15),
      );
      expect(motions.single.latitude, closeTo(26.61, 1e-9));
      expect(motions.single.travelling, isTrue);
    });

    test('两轮间隔不等于刷新间隔时，按实际间隔走完', () {
      // 轮询偶尔会被限流或网络拖长；补间时长跟实际间隔，而不是写死 15 秒，
      // 否则车会以错误的速度「跑完」这段路。
      final previous = _snapshot(<Vehicle>[
        _bus('A', lat: 26.60, lng: 106.60, at: _t0),
      ], receivedAt: _t0);
      final current = _snapshot(<Vehicle>[
        _bus('A', lat: 26.62, lng: 106.64, at: _t0.add(const Duration(seconds: 8))),
      ], receivedAt: _t0.add(const Duration(seconds: 8)));

      final motions = interpolateVehicles(
        previous: previous,
        current: current,
        now: _t0.add(const Duration(seconds: 12)),
        maxAge: const Duration(seconds: 15),
      );
      // 窗口 = [8s, 16s]，12s 正好一半。
      expect(motions.single.latitude, closeTo(26.61, 1e-9));
      expect(motions.single.longitude, closeTo(106.62, 1e-9));
    });
  });
}
