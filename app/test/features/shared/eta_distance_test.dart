// 双栏 ETA 的「距离」新行：`docs/ETA.md` §2.4 + `docs/UI-DESIGN.md` §4.2。
//
// 钉四件事，全部是 R2 的落点：
// 1. 米 / 公里的分界与写法固定（1000 米换算，恰好整公里不写 `.0`）；
// 2. `null` 与 `0` 都不许渲染成「0 米」或「— 米」；
// 3. 派生的 `0` / 负数在 `ArrivalEstimate` 构造器里就归一成 null；
// 4. 站数与距离同排一行，缺一个不影响另一个。
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/features/shared/eta/eta_formatter.dart';

ArrivalEstimate _estimate({int? meters, int? stops}) => ArrivalEstimate(
  p10: const Duration(minutes: 6),
  p50: const Duration(minutes: 6),
  p90: const Duration(minutes: 6),
  confidence: Confidence.low,
  basis: EtaBasis.upstreamPoint,
  computedAt: DateTime.utc(2026, 12, 10, 10),
  stopsAway: stops,
  metersAway: meters,
  busNumber: '贵A1234',
);

void main() {
  group('距离文案', () {
    test('不足 1 公里写米', () {
      expect(_estimate(meters: 590, stops: 3).metersAway, 590);
      expect(formatEtaUnit(_estimate(meters: 590, stops: 3)).distanceText, '590 米');
      expect(formatEtaUnit(_estimate(meters: 999, stops: 3)).distanceText, '999 米');
    });

    test('1000 米起写公里，一位小数', () {
      expect(formatEtaUnit(_estimate(meters: 1000)).distanceText, '1 公里');
      expect(formatEtaUnit(_estimate(meters: 2100)).distanceText, '2.1 公里');
      expect(formatEtaUnit(_estimate(meters: 3060)).distanceText, '3.1 公里');
      // 一位小数就是一位：3050 米按四舍五入写成 `3 公里`，不写 `3.05`。
      // 这不是精度损失，是钉死的展示粒度（`docs/ETA.md` §2.4）。
      expect(formatEtaUnit(_estimate(meters: 3050)).distanceText, '3 公里');
    });

    test('恰好整公里不写小数位', () {
      expect(formatEtaUnit(_estimate(meters: 3000)).distanceText, '3 公里');
    });

    test('没有距离时整段省略，不写 0 米也不写破折号', () {
      final EtaUnitDisplay display = formatEtaUnit(_estimate(stops: 3));
      expect(display.distanceText, isNull);
      expect(display.stopsText, '3 站');
      expect(display.headline.contains('米'), isFalse);
    });

    test('0 米与负数在构造器里归成 null（等待发车的占位 0 不得写成 0 米）', () {
      expect(_estimate(meters: 0).metersAway, isNull);
      expect(_estimate(meters: -5).metersAway, isNull);
      expect(formatEtaUnit(_estimate(meters: 0)).distanceText, isNull);
    });

    test('已到站（stopsAway == 0）不额外写距离', () {
      final EtaUnitDisplay display = formatEtaUnit(_estimate(stops: 0));
      expect(display.stopsText, '已到站');
      expect(display.distanceText, isNull);
    });

    test('站数缺失时只写距离，不反推站数', () {
      final EtaUnitDisplay display = formatEtaUnit(_estimate(meters: 590));
      expect(display.stopsText, isNull);
      expect(display.distanceText, '590 米');
    });

    test('读屏把站数与距离说成一句', () {
      final EtaUnitDisplay display = formatEtaUnit(_estimate(meters: 590, stops: 3));
      expect(display.semanticLabel.contains('距本站 3 站 590 米'), isTrue);
    });

    test('只有距离时读屏也说得通', () {
      final EtaUnitDisplay display = formatEtaUnit(_estimate(meters: 2100));
      expect(display.semanticLabel.contains('距本站 2.1 公里'), isTrue);
    });
  });
}
