// §4.3 三张「缺字段」图的 domain 承载（B）。
//
// 这些字段目前**包里没有数据**，所以全部可空/可为空列表：加它们是为了让
// 图表组件有真实的类型去接 fixture，等 pipeline 产出后自动点亮；为 null/
// 空时页面保持空态，**不造 0**（R2）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/domain/entities/route_insights.dart';

void main() {
  group('TravelDurationPoint', () {
    test('hasValue 要求中位数非 null 且样本达到阈值', () {
      const TravelDurationPoint enough = TravelDurationPoint(
        period: '06:00-10:00',
        medianMinutes: 28,
        samples: 46,
      );
      const TravelDurationPoint fewSamples = TravelDurationPoint(
        period: '10:00-16:00',
        medianMinutes: 22,
        samples: 3,
      );
      const TravelDurationPoint noMedian = TravelDurationPoint(period: '16:00-20:00', samples: 20);

      expect(enough.hasValue, isTrue);
      expect(fewSamples.hasValue, isFalse); // 样本不足 → 画空心点
      expect(noMedian.hasValue, isFalse); // 没有中位数 → 断线
    });
  });

  group('FirstDeparturePoint', () {
    test('clockLabel 把分钟数格式化成 HH:mm', () {
      expect(
        const FirstDeparturePoint(date: '2026-12-07', minutesFromMidnight: 1015).clockLabel,
        '16:55',
      );
      expect(
        const FirstDeparturePoint(date: '2026-12-07', minutesFromMidnight: 375).clockLabel,
        '06:15',
      );
    });

    test('null 分钟数没有 clockLabel（不知道，不是 00:00）', () {
      expect(const FirstDeparturePoint(date: '2026-12-07').clockLabel, isNull);
    });
  });

  group('DeparturePeriod', () {
    test('班数即 departures 长度，中位间隔可空', () {
      const DeparturePeriod period = DeparturePeriod(
        label: '16:00-20:00',
        departures: <String>['16:09', '16:19', '16:27'],
      );
      expect(period.tripCount, 3);
      expect(period.medianIntervalMinutes, isNull);
      expect(period.isEmpty, isFalse);
    });

    test('空 departures 视为空', () {
      expect(const DeparturePeriod(label: 'x').isEmpty, isTrue);
    });
  });

  group('RouteInsights 新字段默认空且不改变旧行为', () {
    test('默认构造：三个新字段为空，isEmpty 仍只看准点率与出勤', () {
      const RouteInsights insights = RouteInsights(punctuality: <PunctualityBucket>[]);
      expect(insights.travelDurations, isEmpty);
      expect(insights.firstDepartures, isEmpty);
      expect(insights.departurePeriods, isEmpty);
      expect(insights.isEmpty, isTrue);
    });

    test('只填新字段时 isEmpty 仍为真（不影响旧语义）', () {
      const RouteInsights insights = RouteInsights(
        punctuality: <PunctualityBucket>[],
        travelDurations: <TravelDurationPoint>[
          TravelDurationPoint(period: '06:00-10:00', medianMinutes: 28, samples: 46),
        ],
      );
      // isEmpty 的口径不变：只由准点率与出勤决定，避免把整页空态判据搅乱。
      expect(insights.isEmpty, isTrue);
      expect(insights.travelDurations, hasLength(1));
    });
  });
}
