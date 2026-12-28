import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/policies/service_window.dart';
import 'package:test/test.dart';

// T4.2 ArrivalEstimate。这个文件钉住 `docs/ETA.md` §2.1 的三条不变式与 §3.2 的
// UI 文案映射——这两处都是产品底线（数据诚实性，AGENTS.md R2）：
//
// - 顺序被破坏时 debug 必须断言失败，不许悄悄画成一个数字；
// - 负数时长必须钳到 0，不许出现「-1 分钟」；
// - `unavailable` 的三条 `Duration.zero` 是占位，不是「车马上到」，UI 分支必须能区分；
// - `low` 只能给粗粒度，不得出现小数（`docs/ETA.md:147`）。
//
// 注意：release 下「降级为 p10 = p50 = p90」那条分支在本文件里测不到——runner 用
// `--enable-asserts` 跑，走到降级之前 assert 已经抛出。降级逻辑靠 code review 守。
void main() {
  final DateTime computedAt = DateTime.utc(2026, 11, 8, 2, 0);

  ArrivalEstimate estimate({
    Duration p10 = const Duration(minutes: 2),
    Duration p50 = const Duration(minutes: 3),
    Duration p90 = const Duration(minutes: 5),
    Confidence confidence = Confidence.low,
    EtaBasis basis = EtaBasis.upstreamPoint,
    int? sampleSize,
    num? upstreamRaw,
  }) => ArrivalEstimate(
    p10: p10,
    p50: p50,
    p90: p90,
    confidence: confidence,
    basis: basis,
    sampleSize: sampleSize,
    computedAt: computedAt,
    upstreamRaw: upstreamRaw,
  );

  group('ArrivalEstimate 不变式 1：p10 <= p50 <= p90', () {
    test('合法三元组原样保留', () {
      final e = estimate();
      expect(e.p10, const Duration(minutes: 2));
      expect(e.p50, const Duration(minutes: 3));
      expect(e.p90, const Duration(minutes: 5));
    });

    test('三点相等合法（MVP 的点估计就是 p10 == p50 == p90）', () {
      final e = estimate(
        p10: const Duration(minutes: 3),
        p50: const Duration(minutes: 3),
        p90: const Duration(minutes: 3),
      );
      expect(e.p10, e.p50);
      expect(e.p50, e.p90);
    });

    test('p10 > p50 时 assert 失败', () {
      expect(
        () => estimate(
          p10: const Duration(minutes: 5),
          p50: const Duration(minutes: 3),
          p90: const Duration(minutes: 5),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('p50 > p90 时 assert 失败', () {
      expect(
        () => estimate(
          p10: const Duration(minutes: 2),
          p50: const Duration(minutes: 6),
          p90: const Duration(minutes: 5),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('完全颠倒（p10 > p90 > p50）时 assert 失败', () {
      expect(
        () => estimate(
          p10: const Duration(minutes: 9),
          p50: const Duration(minutes: 1),
          p90: const Duration(minutes: 5),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('随机 1000 组有序三元组：构造后全部满足有序', () {
      // 线性同余发生器，固定种子 —— 每次跑同一组数，失败可复现。
      var seed = 20261108;
      int next(int modulus) {
        seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
        return seed % modulus;
      }

      for (var i = 0; i < 1000; i++) {
        final a = next(120);
        final b = a + next(120);
        final c = b + next(120);
        final e = estimate(
          p10: Duration(minutes: a),
          p50: Duration(minutes: b),
          p90: Duration(minutes: c),
        );
        expect(e.p10 <= e.p50, isTrue, reason: '第 $i 组：p10 应 <= p50（$a, $b, $c）');
        expect(e.p50 <= e.p90, isTrue, reason: '第 $i 组：p50 应 <= p90（$a, $b, $c）');
      }
    });
  });

  group('ArrivalEstimate 不变式 2：全部 >= Duration.zero', () {
    test('p10 为负时钳到 0', () {
      final e = estimate(
        p10: const Duration(minutes: -5),
        p50: const Duration(minutes: 3),
        p90: const Duration(minutes: 5),
      );
      expect(e.p10, Duration.zero);
      expect(e.p50, const Duration(minutes: 3));
    });

    test('三个都为负时全部钳到 0，且不触发顺序断言', () {
      final e = estimate(
        p10: const Duration(minutes: -9),
        p50: const Duration(minutes: -3),
        p90: const Duration(minutes: -1),
      );
      expect(e.p10, Duration.zero);
      expect(e.p50, Duration.zero);
      expect(e.p90, Duration.zero);
    });

    test('毫秒级负数也钳到 0', () {
      final e = estimate(
        p10: const Duration(milliseconds: -1),
        p50: Duration.zero,
        p90: Duration.zero,
      );
      expect(e.p10, Duration.zero);
    });

    test('顺序检查在钳零之后：p50 被钳到 0 后小于 p10，仍要 assert 失败', () {
      // 钳零前 5 > -1 已经违序，钳零后 5 > 0 依旧违序 —— 这一例钉的是
      // `arrival_estimate.dart:73-77` 的先后顺序：钳零不掩盖顺序问题。
      expect(
        () => estimate(
          p10: const Duration(minutes: 5),
          p50: const Duration(minutes: -1),
          p90: const Duration(minutes: 5),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('负数钳零后顺序恢复时不误报（-5 / -1 / 5 钳成 0 / 0 / 5 合法）', () {
      final e = estimate(
        p10: const Duration(minutes: -5),
        p50: const Duration(minutes: -1),
        p90: const Duration(minutes: 5),
      );
      expect(e.p10, Duration.zero);
      expect(e.p50, Duration.zero);
      expect(e.p90, const Duration(minutes: 5));
    });
  });

  group('ArrivalEstimate 不变式 3：upstreamRaw 与 p50 一致性', () {
    test('basis == upstreamPoint 且一致时不改写 p50', () {
      final e = estimate(
        p10: const Duration(minutes: 5),
        p50: const Duration(minutes: 7),
        p90: const Duration(minutes: 9),
        upstreamRaw: 7,
      );
      expect(e.p50, const Duration(minutes: 7));
      expect(e.upstreamRaw, 7);
    });

    test('不一致时以 p50 为准，upstreamRaw 原样保留', () {
      final e = estimate(
        p10: const Duration(minutes: 5),
        p50: const Duration(minutes: 7),
        p90: const Duration(minutes: 9),
        upstreamRaw: 9,
      );
      expect(e.p50, const Duration(minutes: 7));
      expect(e.upstreamRaw, 9);
    });

    test('basis != upstreamPoint 时不做一致性要求', () {
      final e = estimate(
        p10: const Duration(minutes: 5),
        p50: const Duration(minutes: 7),
        p90: const Duration(minutes: 9),
        basis: EtaBasis.none,
        upstreamRaw: 9,
      );
      expect(e.p50, const Duration(minutes: 7));
    });
  });

  group('null 与 unavailable 是两件事', () {
    test('unavailable 的三个时长是占位 0，不是「马上到」', () {
      final e = ArrivalEstimate.unavailable(computedAt: computedAt);
      expect(e.p10, Duration.zero);
      expect(e.p50, Duration.zero);
      expect(e.p90, Duration.zero);
      expect(e.confidence, Confidence.unavailable);
      expect(e.basis, EtaBasis.none);
    });

    test('unavailable 的 isAvailable 为 false', () {
      expect(ArrivalEstimate.unavailable(computedAt: computedAt).isAvailable, isFalse);
    });

    test('0 分钟的 low 估计仍然是「有预测」，不得混同 unavailable', () {
      final arrived = estimate(
        p10: Duration.zero,
        p50: Duration.zero,
        p90: Duration.zero,
        confidence: Confidence.low,
      );
      expect(arrived.isAvailable, isTrue);
      expect(arrived.confidence, isNot(Confidence.unavailable));
      // 两者时长相同但语义不同 —— 这正是 docs/ETA.md §5.3 要求 UI 分支分开的依据。
      final none = ArrivalEstimate.unavailable(computedAt: computedAt);
      expect(arrived.p50, none.p50);
      expect(arrived.confidence == none.confidence, isFalse);
    });

    test('unavailable 的 upstreamRaw / sampleSize 都是 null（未知，不是 0）', () {
      final e = ArrivalEstimate.unavailable(computedAt: computedAt);
      expect(e.upstreamRaw, isNull);
      expect(e.sampleSize, isNull);
    });
  });

  group('hasEnoughSamples 与 medium 的样本量门槛', () {
    test('sampleSize 为 null 时不算「样本足」', () {
      expect(estimate(sampleSize: null).hasEnoughSamples, isFalse);
    });

    test('sampleSize 29 不够，30 才算够（docs/ETA.md §3.1）', () {
      expect(estimate(sampleSize: 29).hasEnoughSamples, isFalse);
      expect(estimate(sampleSize: 30).hasEnoughSamples, isTrue);
      expect(estimate(sampleSize: 31).hasEnoughSamples, isTrue);
    });

    test('sampleSize 为 0 时不算「样本足」', () {
      expect(estimate(sampleSize: 0).hasEnoughSamples, isFalse);
    });

    test('sampleSize < 30 时无法满足 medium 的前提，因此不得判 medium', () {
      // 判 medium 的唯一入口是 hasEnoughSamples（docs/ETA.md §3.1）；
      // 这里把「样本不足就不能是 medium」这条约束钉在门槛值上。
      const int threshold = confidenceSampleThreshold;
      expect(threshold, 30);
      for (var size = 0; size < threshold; size++) {
        expect(
          estimate(sampleSize: size).hasEnoughSamples,
          isFalse,
          reason: 'sampleSize=$size 不应被当成样本充足',
        );
      }
    });
  });

  group('presentationOf 对照 docs/ETA.md §3.2', () {
    test('high：纯数字 + 分钟，无说明文字', () {
      final p = presentationOf(
        estimate(
          p10: const Duration(minutes: 2),
          p50: const Duration(minutes: 3),
          p90: const Duration(minutes: 5),
          confidence: Confidence.high,
        ),
      );
      expect(p.headline, '3 分钟');
      expect(p.note, '');
      expect(p.hasNote, isFalse);
    });

    test('medium：数字 + 区间，区间用 en dash（U+2013）不是 ASCII 连字符', () {
      final p = presentationOf(
        estimate(
          p10: const Duration(minutes: 2),
          p50: const Duration(minutes: 3),
          p90: const Duration(minutes: 5),
          confidence: Confidence.medium,
        ),
      );
      expect(p.headline, '3 分钟（2\u20135）');
      expect(p.headline.contains('\u2013'), isTrue);
      expect(p.headline.contains('-'), isFalse);
      expect(p.note, '');
    });

    test('上游点估计：低置信度用约数，不断言统计样本不足', () {
      for (final n in <int?>[null, 0, 29, 30]) {
        final p = presentationOf(estimate(sampleSize: n));
        expect(p.headline, '约 3 分钟');
        expect(p.hasNote, isFalse, reason: '上游直接给出，并未用本地样本 n=$n 计算');
      }
    });

    test('低置信度历史校准值：仅明确低于门槛时提示样本不足', () {
      final p = presentationOf(estimate(basis: EtaBasis.calibrated, sampleSize: 29));
      expect(p.headline, '约 3 分钟');
      expect(p.note, '估算，样本不足');
      expect(p.hasNote, isTrue);
      for (final n in <int?>[null, -1, 30, 31]) {
        expect(
          presentationOf(estimate(basis: EtaBasis.calibrated, sampleSize: n)).hasNote,
          isFalse,
          reason: 'n=$n 不能推出样本不足',
        );
      }
    });

    test('low：文案不含小数点（docs/ETA.md:147 红线）', () {
      final p = presentationOf(
        estimate(
          p10: const Duration(minutes: 2, seconds: 40),
          p50: const Duration(minutes: 3, seconds: 20),
          p90: const Duration(minutes: 5, seconds: 50),
          confidence: Confidence.low,
        ),
      );
      expect(p.headline.contains('.'), isFalse);
      expect(p.headline, '约 3 分钟');
    });

    test('low：59 秒也要取整成 1 分钟，不出现小数或 0.98', () {
      final p = presentationOf(
        estimate(
          p10: const Duration(seconds: 40),
          p50: const Duration(seconds: 59),
          p90: const Duration(minutes: 2),
          confidence: Confidence.low,
        ),
      );
      expect(p.headline, '约 1 分钟');
    });

    test('unavailable：只显示「暂无预测」，不出现任何数字', () {
      final p = presentationOf(
        ArrivalEstimate.unavailable(computedAt: computedAt),
        service: ServiceWindow.inService,
      );
      expect(p.headline, '暂无预测');
      expect(p.note, '车辆在途但无预测数据');
      expect(RegExp(r'\d').hasMatch(p.headline), isFalse);
    });

    test('unavailable 的说明文字随运营时段变，收车后不许说「车辆在途」', () {
      final unavailable = ArrivalEstimate.unavailable(computedAt: computedAt);
      expect(presentationOf(unavailable, service: ServiceWindow.closed).note, '今日班次已结束');
      expect(presentationOf(unavailable, service: ServiceWindow.inService).note, '车辆在途但无预测数据');
    });

    test('不传 service 时按未知处理：既不写「在途」也不写「已结束」', () {
      final p = presentationOf(ArrivalEstimate.unavailable(computedAt: computedAt));
      expect(p.note, '暂无实时车辆数据');
      expect(p.note.contains('在途'), isFalse);
    });

    test('medium 的区间端点也取整（不出现小数）', () {
      final p = presentationOf(
        estimate(
          p10: const Duration(minutes: 1, seconds: 50),
          p50: const Duration(minutes: 3),
          p90: const Duration(minutes: 5, seconds: 20),
          confidence: Confidence.medium,
        ),
      );
      expect(p.headline.contains('.'), isFalse);
      expect(p.headline, '3 分钟（2\u20135）');
    });

    // 2026-11-17 新增：上游 `busToStationCount == 0`（已到站）或 `== 1` 且
    // 站名相等（即将到站）时 `busToStationTime` 都是 `0.0`，取整后为 0。
    // 直接套模板会写出「约 0 分钟」，读起来像数据缺失（`docs/ETA.md` §3.2）。
    group('取整为 0 分钟时不得写「0 分钟」', () {
      test('low：0.0 分钟给「约 1 分钟内」，不是「约 0 分钟」', () {
        final p = presentationOf(
          estimate(
            p10: Duration.zero,
            p50: Duration.zero,
            p90: Duration.zero,
            confidence: Confidence.low,
          ),
        );
        expect(p.headline, '约 1 分钟内');
        expect(p.headline, isNot(contains('0 分钟')));
        expect(p.note, isEmpty);
      });

      test('high：0.0 分钟给「小于 1 分钟」', () {
        final p = presentationOf(
          estimate(
            p10: Duration.zero,
            p50: Duration.zero,
            p90: const Duration(minutes: 1),
            confidence: Confidence.high,
          ),
        );
        expect(p.headline, '小于 1 分钟');
        expect(p.headline, isNot(contains('0 分钟')));
      });

      test('medium：0.0 分钟不给区间（否则「小于 1 分钟（0–1）」自相矛盾）', () {
        final p = presentationOf(
          estimate(
            p10: Duration.zero,
            p50: Duration.zero,
            p90: const Duration(minutes: 1),
            confidence: Confidence.medium,
          ),
        );
        expect(p.headline, '小于 1 分钟');
        expect(p.headline, isNot(contains('\u2013')));
      });

      test('29 秒（取整为 0）走「小于 1 分钟」', () {
        final p = presentationOf(
          estimate(
            p10: Duration.zero,
            p50: const Duration(seconds: 29),
            p90: const Duration(seconds: 50),
            confidence: Confidence.high,
          ),
        );
        expect(p.headline, '小于 1 分钟');
      });

      test('30 秒（取整为 1）仍走「1 分钟」，不被误伤', () {
        final p = presentationOf(
          estimate(
            p10: const Duration(seconds: 20),
            p50: const Duration(seconds: 30),
            p90: const Duration(minutes: 2),
            confidence: Confidence.high,
          ),
        );
        expect(p.headline, '1 分钟');
        expect(p.headline, isNot(contains('小于')));
      });

      test('unavailable 不受影响：仍是「暂无预测」，不出现「小于 1 分钟」', () {
        final p = presentationOf(ArrivalEstimate.unavailable(computedAt: computedAt));
        expect(p.headline, '暂无预测');
        expect(p.headline, isNot(contains('小于')));
      });
    });
  });

  group('EtaPresentation 值语义', () {
    test('相等性按 headline + note', () {
      const a = EtaPresentation(headline: '3 分钟', note: '');
      const b = EtaPresentation(headline: '3 分钟', note: '');
      const c = EtaPresentation(headline: '3 分钟', note: '估算，样本不足');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });

    test('hasNote 按 note 是否为空串', () {
      expect(const EtaPresentation(headline: 'x', note: '').hasNote, isFalse);
      expect(const EtaPresentation(headline: 'x', note: 'y').hasNote, isTrue);
    });

    test('toString 含 headline', () {
      expect(
        const EtaPresentation(headline: '约 3 分钟', note: '').toString().contains('约 3 分钟'),
        isTrue,
      );
    });
  });

  group('etaRangeOf', () {
    test('区间宽度是 p90 - p10', () {
      expect(etaRangeOf(estimate()), const Duration(minutes: 3));
    });

    test('点估计的区间宽度为 0', () {
      expect(
        etaRangeOf(
          estimate(
            p10: const Duration(minutes: 3),
            p50: const Duration(minutes: 3),
            p90: const Duration(minutes: 3),
          ),
        ),
        Duration.zero,
      );
    });

    test('unavailable 的区间宽度是 0（占位，不代表确定）', () {
      expect(etaRangeOf(ArrivalEstimate.unavailable(computedAt: computedAt)), Duration.zero);
    });
  });

  group('ArrivalEstimate 值语义', () {
    test('八个字段全等则相等，hashCode 相同', () {
      final a = estimate(sampleSize: 40, upstreamRaw: 3);
      final b = estimate(sampleSize: 40, upstreamRaw: 3);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('任一字段不同则不等（sampleSize 差异）', () {
      expect(estimate(sampleSize: 40) == estimate(sampleSize: 41), isFalse);
    });

    test('任一字段不同则不等（confidence 差异）', () {
      expect(
        estimate(confidence: Confidence.low) == estimate(confidence: Confidence.high),
        isFalse,
      );
    });

    test('任一字段不同则不等（basis 差异）', () {
      expect(estimate(basis: EtaBasis.none) == estimate(basis: EtaBasis.upstreamPoint), isFalse);
    });

    test('任一字段不同则不等（computedAt 差异）', () {
      final a = estimate();
      final b = ArrivalEstimate(
        p10: a.p10,
        p50: a.p50,
        p90: a.p90,
        confidence: a.confidence,
        basis: a.basis,
        computedAt: computedAt.add(const Duration(seconds: 1)),
      );
      expect(a == b, isFalse);
    });

    test('toString 含三档分钟与置信等级', () {
      final text = estimate(confidence: Confidence.medium).toString();
      expect(text.contains('2-3-5'), isTrue);
      expect(text.contains('medium'), isTrue);
    });
  });

  group('Confidence / EtaBasis 枚举契约', () {
    test('Confidence 四档齐全（docs/ETA.md §3）', () {
      expect(Confidence.values.length, 4);
      expect(Confidence.values.contains(Confidence.low), isTrue);
      expect(Confidence.values.contains(Confidence.medium), isTrue);
      expect(Confidence.values.contains(Confidence.high), isTrue);
      expect(Confidence.values.contains(Confidence.unavailable), isTrue);
    });

    test('EtaBasis 四档齐全，MVP 只用 upstreamPoint 与 none（docs/ETA.md §4）', () {
      expect(EtaBasis.values.length, 4);
      expect(EtaBasis.values.contains(EtaBasis.upstreamPoint), isTrue);
      expect(EtaBasis.values.contains(EtaBasis.calibrated), isTrue);
      expect(EtaBasis.values.contains(EtaBasis.fused), isTrue);
      expect(EtaBasis.values.contains(EtaBasis.none), isTrue);
    });
  });
}
