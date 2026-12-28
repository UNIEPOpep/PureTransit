import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:test/test.dart';

// `ArrivalEstimate.stopsAway` / `.busNumber` 的契约测试，对应 `docs/ETA.md` §2.3
// 与 `docs/UI-DESIGN.md` §8 基线决策 D1。
//
// 单独成文件而不是并进 `arrival_estimate_test.dart`：那一份钉的是分钟数与置信度
// 文案，这里钉的是「站数与车号在什么情况下可以是未知」。两者失败的排查方向不同。
//
// 这个文件守的底线是 AGENTS.md R2：`null` 表示「不知道」，不许被填成 `0` 或任何
// 猜测值；而 `0` 是一个确定事实（已到站），不许被折叠进 `null`。
void main() {
  final DateTime computedAt = DateTime.utc(2026, 12, 2, 4, 0);

  ArrivalEstimate estimate({int? stopsAway, String? busNumber}) => ArrivalEstimate(
    p10: const Duration(minutes: 2),
    p50: const Duration(minutes: 3),
    p90: const Duration(minutes: 5),
    confidence: Confidence.low,
    basis: EtaBasis.upstreamPoint,
    computedAt: computedAt,
    stopsAway: stopsAway,
    busNumber: busNumber,
  );

  group('stopsAway 归一化', () {
    test('0 保留为 0，且 hasArrived 为 true', () {
      final ArrivalEstimate value = estimate(stopsAway: 0);
      expect(value.stopsAway, 0);
      expect(value.hasArrived, isTrue);
    });

    test('正整数原样保留，hasArrived 为 false', () {
      final ArrivalEstimate value = estimate(stopsAway: 3);
      expect(value.stopsAway, 3);
      expect(value.hasArrived, isFalse);
    });

    test('-1（等待发车哨兵）归一成 null，不得被当成 0 站或已到站', () {
      final ArrivalEstimate value = estimate(stopsAway: -1);
      expect(value.stopsAway, isNull);
      expect(value.hasArrived, isFalse, reason: 'null 是「不知道」，不是「已到站」');
    });

    test('小于 -1 的脏数据同样归一成 null', () {
      expect(estimate(stopsAway: -7).stopsAway, isNull);
    });

    test('省略即 null，不去推算站数', () {
      final ArrivalEstimate value = estimate();
      expect(value.stopsAway, isNull);
      expect(value.hasArrived, isFalse);
    });
  });

  group('busNumber 归一化', () {
    test('正常车号原样保留', () {
      expect(estimate(busNumber: '贵A1234').busNumber, '贵A1234');
    });

    test('首尾空白被裁掉', () {
      expect(estimate(busNumber: '  贵A1234  ').busNumber, '贵A1234');
    });

    test('空串与纯空白都按「没给」处理', () {
      expect(estimate(busNumber: '').busNumber, isNull);
      expect(estimate(busNumber: '   ').busNumber, isNull);
    });

    test('省略即 null', () {
      expect(estimate().busNumber, isNull);
    });
  });

  test('unavailable() 的两个字段都是 null，不是 0', () {
    final ArrivalEstimate value = ArrivalEstimate.unavailable(computedAt: computedAt);
    expect(value.stopsAway, isNull);
    expect(value.hasArrived, isFalse);
    expect(value.busNumber, isNull);
  });

  group('两个新字段参与值语义', () {
    test('stopsAway 相同则相等', () {
      expect(estimate(stopsAway: 2), estimate(stopsAway: 2));
    });

    test('stopsAway 不同则不等', () {
      expect(estimate(stopsAway: 2), isNot(estimate(stopsAway: 3)));
    });

    test('busNumber 不同则不等', () {
      expect(estimate(busNumber: '贵A1'), isNot(estimate(busNumber: '贵A2')));
    });

    test('一个带车号一个不带则不等', () {
      expect(estimate(busNumber: '贵A1'), isNot(estimate()));
    });

    test('-1 归一后与省略相等（两者都是 null）', () {
      expect(estimate(stopsAway: -1), estimate());
    });

    test('hashCode 对相等的两个实例一致', () {
      expect(
        estimate(stopsAway: 4, busNumber: '贵A1').hashCode,
        estimate(stopsAway: 4, busNumber: '贵A1').hashCode,
      );
    });
  });
}
