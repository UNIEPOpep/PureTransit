// `EtaFormatter` 的单测。`docs/UI-DESIGN.md` §6.4：纯函数层要求 100% 单测。
//
// 覆盖重点是**边界**而不是「正常值」：29/30/59 秒、`stopsAway` 的
// null/0/1/负数、`low` 不得出区间、陈旧不改数字。
//
// 纯 Dart 测试（不 import flutter_test）：满足 R3，也跑得更快。

import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/policies/service_window.dart';
import 'package:puretransit/features/shared/eta/eta_formatter.dart';
import 'package:test/test.dart';

ArrivalEstimate _estimate({
  required Duration p50,
  Duration? p10,
  Duration? p90,
  Confidence confidence = Confidence.high,
  EtaBasis basis = EtaBasis.upstreamPoint,
  int? sampleSize,
  int? stopsAway,
  String? busNumber,
}) {
  return ArrivalEstimate(
    p10: p10 ?? p50,
    p50: p50,
    p90: p90 ?? p50,
    confidence: confidence,
    basis: basis,
    sampleSize: sampleSize,
    computedAt: DateTime.utc(2026),
    stopsAway: stopsAway,
    busNumber: busNumber,
  );
}

void main() {
  group('分钟数与区间', () {
    test('high 只给整数分钟，不带区间', () {
      final EtaUnitDisplay d = formatEtaUnit(_estimate(p50: const Duration(minutes: 6)));
      expect(d.headline, '6 分钟');
      expect(d.rangeText, isNull);
      expect(d.note, isNull);
    });

    test('medium 的区间已经写进 headline，不再重复给 rangeText', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(
          p50: const Duration(minutes: 6),
          p10: const Duration(minutes: 4),
          p90: const Duration(minutes: 8),
          confidence: Confidence.medium,
        ),
      );
      expect(d.headline, '6 分钟（4\u20138）');
      // 同一句里不要再出现一遍「4–8」。
      expect(d.rangeText, isNull);
    });

    test('medium 上下限相等时不写区间', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(
          p50: const Duration(minutes: 6),
          p10: const Duration(minutes: 6),
          p90: const Duration(minutes: 6),
          confidence: Confidence.medium,
        ),
      );
      expect(d.headline, '6 分钟（6\u20136）');
      expect(d.rangeText, isNull);
    });

    test('low 给「约」并且不带区间（粗粒度才诚实）', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(
          p50: const Duration(minutes: 6),
          p10: const Duration(minutes: 2),
          p90: const Duration(minutes: 15),
          confidence: Confidence.low,
        ),
      );
      expect(d.headline, '约 6 分钟');
      expect(d.rangeText, isNull);
      expect(d.note, isNull);
      // 红线：low 不得显示小数。
      expect(d.headline.contains('.'), isFalse);
    });

    test('unavailable 只写「暂无预测」，不给任何数字', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(p50: Duration.zero, confidence: Confidence.unavailable),
        service: ServiceWindow.inService,
      );
      expect(d.headline, '暂无预测');
      expect(d.note, '车辆在途但无预测数据');
    });

    test('unavailable 收车后说「今日班次已结束」', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(p50: Duration.zero, confidence: Confidence.unavailable),
        service: ServiceWindow.closed,
      );
      expect(d.headline, '暂无预测');
      expect(d.note, '今日班次已结束');
      expect(d.semanticLabel, '下一班，暂无预测，今日班次已结束');
    });
  });

  group('29 / 30 / 59 秒的取整边界', () {
    test('29 秒取整为 0 → high 写「小于 1 分钟」', () {
      final EtaUnitDisplay d = formatEtaUnit(_estimate(p50: const Duration(seconds: 29)));
      expect(d.headline, '小于 1 分钟');
    });

    test('30 秒取整为 1 → high 写「1 分钟」', () {
      final EtaUnitDisplay d = formatEtaUnit(_estimate(p50: const Duration(seconds: 30)));
      expect(d.headline, '1 分钟');
    });

    test('59 秒取整为 1 → high 写「1 分钟」，不是「小于 1 分钟」', () {
      final EtaUnitDisplay d = formatEtaUnit(_estimate(p50: const Duration(seconds: 59)));
      expect(d.headline, '1 分钟');
    });

    test('low 且不足 30 秒 → 「约 1 分钟内」', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(p50: const Duration(seconds: 10), confidence: Confidence.low),
      );
      expect(d.headline, '约 1 分钟内');
    });
  });

  group('stopsAway（D1）', () {
    test('3 站写「3 站」', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 6), stopsAway: 3)).stopsText,
        '3 站',
      );
    });

    test('0 站写「已到站」，不改写成「即将进站」', () {
      expect(formatEtaUnit(_estimate(p50: Duration.zero, stopsAway: 0)).stopsText, '已到站');
    });

    test('1 站仍写「1 站」——上游站名无法核对，不写「即将到站」', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 1), stopsAway: 1)).stopsText,
        '1 站',
      );
    });

    test('null 不渲染这一行，也不写「-- 站」', () {
      expect(formatEtaUnit(_estimate(p50: const Duration(minutes: 6))).stopsText, isNull);
    });

    test('负数（脏数据）当作没有', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 6), stopsAway: -3)).stopsText,
        isNull,
      );
    });
  });

  group('车号', () {
    test('有车号就带出', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 6), busNumber: '贵A1234')).busNumber,
        '贵A1234',
      );
    });

    test('没车号就是 null', () {
      expect(formatEtaUnit(_estimate(p50: const Duration(minutes: 6))).busNumber, isNull);
    });
  });

  group('色调（§3.2）', () {
    test('low 一律中性，不用绿色暗示确定', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(p50: const Duration(minutes: 1), confidence: Confidence.low, stopsAway: 1),
      );
      expect(d.tone, EtaTone.neutral);
    });

    test('stopsAway <= 1 用 go 绿', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 9), stopsAway: 1)).tone,
        EtaTone.imminent,
      );
    });

    test('p50 <= 3 分钟用 go 绿', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 3), stopsAway: null)).tone,
        EtaTone.imminent,
      );
    });

    test('普通预测用中性色', () {
      expect(
        formatEtaUnit(_estimate(p50: const Duration(minutes: 9), stopsAway: 4)).tone,
        EtaTone.neutral,
      );
    });

    test('陈旧时降为 muted，但数字不变', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(p50: const Duration(minutes: 6), stopsAway: 1),
        stale: true,
      );
      expect(d.tone, EtaTone.muted);
      expect(d.headline, '6 分钟');
    });

    test('unavailable 用 muted', () {
      expect(
        formatEtaUnit(_estimate(p50: Duration.zero, confidence: Confidence.unavailable)).tone,
        EtaTone.muted,
      );
    });
  });

  group('读屏整句', () {
    test('字段齐全时按文档示例拼', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(
          p50: const Duration(minutes: 6),
          p10: const Duration(minutes: 4),
          p90: const Duration(minutes: 8),
          confidence: Confidence.medium,
          stopsAway: 3,
          busNumber: '贵A1234',
        ),
      );
      expect(d.semanticLabel, '下一班，车辆贵A1234，距本站 3 站，预计 6 分钟，范围 4 到 8 分钟');
    });

    test('缺失字段整段省略，不留空档', () {
      final EtaUnitDisplay d = formatEtaUnit(_estimate(p50: const Duration(minutes: 6)));
      expect(d.semanticLabel, '下一班，预计 6 分钟');
      expect(d.semanticLabel.contains('，，'), isFalse);
    });

    test('上游分钟和不足一分钟的读屏都不补样本提示，旧值也一样', () {
      for (final stale in [false, true]) {
        for (final seconds in [15, 360]) {
          final d = formatEtaUnit(
            _estimate(
              p50: Duration(seconds: seconds),
              confidence: Confidence.low,
              busNumber: '00712',
            ),
            stale: stale,
          );
          expect(d.note, isNull);
          expect(d.semanticLabel, '下一班，车辆00712，预计 ${seconds == 15 ? '约 1 分钟内' : '约 6 分钟'}');
        }
      }
    });

    test('已知历史样本不足时读屏与徽标一致', () {
      final EtaUnitDisplay d = formatEtaUnit(
        _estimate(
          p50: const Duration(minutes: 6),
          confidence: Confidence.low,
          basis: EtaBasis.calibrated,
          sampleSize: 12,
        ),
      );
      expect(d.note, '估算，样本不足');
      expect(d.semanticLabel, '下一班，预计 约 6 分钟，估算，样本不足');
    });
  });
}
