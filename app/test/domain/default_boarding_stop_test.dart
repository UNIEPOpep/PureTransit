// 默认候车站规则（`docs/UI-DESIGN.md` §4.2 第 2 条）。
//
// 这条规则此前**没有实现**：`app_root.dart` 只处理了第 1 条（收藏/深链带来的
// seq），第 2 条完全缺失，于是「定位在 1.5km 内」的用户进线路页永远看到
// 「未选择候车站 / 点选下方站点查看到站预测」，而掌上公交会直接选中最近站
// 并给出到站时间。
//
// 这些测试钉死四类边界：选中、太远、并列、坐标不可靠。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/default_boarding_stop.dart';
import 'package:test/test.dart';

/// 贵阳某处的基准点（约 1 公里 ≈ 0.009 度纬度）。
const GeoPoint user = GeoPoint(26.6470, 106.6302);

/// 在 [user] 正北方向 [meters] 米处造一个站。
///
/// 1 度纬度 ≈ 111320 m，所以偏移量 = meters / 111320。
Stop stopAt(int sequence, double meters, {String? name, GeoPoint? position}) => Stop(
  id: 's$sequence',
  name: name ?? '站$sequence',
  position: position ?? GeoPoint(user.latitude + meters / 111320.0, user.longitude),
  sequence: sequence,
);

void main() {
  group('选中最近站', () {
    test('半径内取最近的那个，返回 0 基下标与距离', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 800), stopAt(2, 300), stopAt(3, 1200)],
        position: user,
      );
      expect(result, isA<DefaultBoardingChosen>());
      final DefaultBoardingChosen chosen = result as DefaultBoardingChosen;
      expect(chosen.index, 1, reason: '第 2 站（300 m）最近');
      expect(chosen.distanceMeters, closeTo(300, 1));
    });

    test('顺序不影响结果：最近站排最后也选它', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 1200), stopAt(2, 800), stopAt(3, 200)],
        position: user,
      );
      expect((result as DefaultBoardingChosen).index, 2);
    });

    test('恰好等于半径仍算命中（边界包含）', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, defaultBoardingRadiusMeters)],
        position: user,
      );
      expect(result, isA<DefaultBoardingChosen>());
    });
  });

  group('不猜的情况', () {
    test('没有定位时不猜', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 100)],
        position: null,
      );
      expect(result, isA<DefaultBoardingNoCandidate>());
    });

    test('最近的站也超过 1.5km 时不猜', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 1600), stopAt(2, 3000)],
        position: user,
      );
      expect(result, isA<DefaultBoardingNoCandidate>());
    });

    test('空站表不猜', () {
      expect(
        resolveDefaultBoarding(stops: const <Stop>[], position: user),
        isA<DefaultBoardingNoCandidate>(),
      );
    });

    test('两个站一样近时判为并列，不替用户选', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 400), stopAt(2, 400)],
        position: user,
      );
      expect(result, isA<DefaultBoardingAmbiguous>());
      expect((result as DefaultBoardingAmbiguous).distanceMeters, closeTo(400, 1));
    });

    test('差 1 米以内算并列（GPS 噪声，不是「更近」）', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 400), stopAt(2, 401)],
        position: user,
      );
      expect(result, isA<DefaultBoardingAmbiguous>());
    });

    test('差得超过容差就正常选近的那个', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 400), stopAt(2, 420)],
        position: user,
      );
      expect((result as DefaultBoardingChosen).index, 0);
    });

    test('并列只发生在最近的这一档，远处并列不影响', () {
      // 300 m 唯一最近；600/600 并列但更远。
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 600), stopAt(2, 300), stopAt(3, 600)],
        position: user,
      );
      expect((result as DefaultBoardingChosen).index, 1);
    });
  });

  group('坐标可靠性', () {
    test('(0, 0) 视为不可靠，不参与选址', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[
          stopAt(1, 0, position: const GeoPoint(0, 0)),
          stopAt(2, 900),
        ],
        position: user,
      );
      // (0,0) 距贵阳一万多公里，本来也会被半径挡掉；但就算半径调到极大，
      // 也必须靠可靠性判断挡住 —— 下面那条测试证明这一点。
      expect((result as DefaultBoardingChosen).index, 1);
    });

    test('半径放大到全球时，(0, 0) 依然不能被选中', () {
      // 只有 (0,0) 一个站、半径放到 1e9 m（一万公里）：没有可靠性判断时
      // 它会被当成「最近的站」选中 —— 反向验证的落点就在这里。
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 0, position: const GeoPoint(0, 0))],
        position: user,
        radiusMeters: 1e9,
      );
      expect(result, isA<DefaultBoardingNoCandidate>());
      expect(hasReliableStopPosition(stopAt(1, 0, position: const GeoPoint(0, 0))), isFalse);
      expect(hasReliableStopPosition(stopAt(2, 900)), isTrue);
    });

    test('全是不可靠坐标时返回没有候选', () {
      final DefaultBoarding result = resolveDefaultBoarding(
        stops: <Stop>[stopAt(1, 0, position: const GeoPoint(0, 0))],
        position: user,
      );
      expect(result, isA<DefaultBoardingNoCandidate>());
    });
  });
}
