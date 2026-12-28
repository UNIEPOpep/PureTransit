// 轨线朝向决策与偏好持久化的测试。`docs/UI-DESIGN.md` D6 / §4.2。
//
// 为什么这些规则值得单独测：四种组合（大字/读屏 × 用户选横/选纵）错一个
// 就会表现为「用户选了横向，大字号下仍硬上横向导致站名溢出」或反过来
// 「小字号下用户选的纵向被默认值覆盖」。widget 测试跑不全这个密度，
// 纯函数可以。
library;

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';
import 'package:puretransit/features/shared/route/rail_orientation.dart';
import 'package:test/test.dart';

void main() {
  group('resolveRailOrientation：D6 的朝向规则', () {
    test('正常字号、无读屏、没选过 → 横向（D6 的默认）', () {
      expect(
        resolveRailOrientation(textScale: 1.0, screenReaderOn: false, userChoice: null),
        RailOrientation.horizontal,
      );
    });

    test('正常字号下用户选纵向 → 尊重用户', () {
      expect(
        resolveRailOrientation(
          textScale: 1.0,
          screenReaderOn: false,
          userChoice: RailOrientation.vertical,
        ),
        RailOrientation.vertical,
      );
    });

    test('系统字号 ≥ 1.3× → 强制纵向，即使没选过', () {
      expect(
        resolveRailOrientation(
          textScale: railForceVerticalTextScale,
          screenReaderOn: false,
          userChoice: null,
        ),
        RailOrientation.vertical,
      );
    });

    test('系统字号 ≥ 1.3× → 强制纵向，即使用户选过横向', () {
      // 这一条是重点：偏好必须让位于「横排放不下」这个客观事实，
      // 否则用户会看到一个溢出报错的界面。
      expect(
        resolveRailOrientation(
          textScale: 1.5,
          screenReaderOn: false,
          userChoice: RailOrientation.horizontal,
        ),
        RailOrientation.vertical,
      );
    });

    test('读屏开启 → 强制纵向，即使正常字号且用户选过横向', () {
      expect(
        resolveRailOrientation(
          textScale: 1.0,
          screenReaderOn: true,
          userChoice: RailOrientation.horizontal,
        ),
        RailOrientation.vertical,
      );
    });

    test('刚好低于 1.3× 时不强制（边界不能提前触发）', () {
      expect(
        resolveRailOrientation(textScale: 1.29, screenReaderOn: false, userChoice: null),
        RailOrientation.horizontal,
      );
    });
  });

  group('railHorizontalAllowed：横向选项何时置灰', () {
    test('正常条件允许横向', () {
      expect(railHorizontalAllowed(textScale: 1.0, screenReaderOn: false), isTrue);
    });

    test('大字号禁用横向', () {
      expect(railHorizontalAllowed(textScale: 1.3, screenReaderOn: false), isFalse);
    });

    test('读屏禁用横向', () {
      expect(railHorizontalAllowed(textScale: 1.0, screenReaderOn: true), isFalse);
    });

    test('允许性与实际朝向一致（不能出现「选项可用但仍是纵向」）', () {
      // 遍历四种组合，确保两个函数不会各自漂移。
      for (final double scale in <double>[1.0, 1.29, 1.3, 2.0]) {
        for (final bool reader in <bool>[false, true]) {
          for (final RailOrientation? choice in <RailOrientation?>[
            null,
            RailOrientation.horizontal,
            RailOrientation.vertical,
          ]) {
            final bool allowed = railHorizontalAllowed(textScale: scale, screenReaderOn: reader);
            final RailOrientation actual = resolveRailOrientation(
              textScale: scale,
              screenReaderOn: reader,
              userChoice: choice,
            );
            if (!allowed) {
              expect(
                actual,
                RailOrientation.vertical,
                reason: 'scale=$scale reader=$reader choice=$choice 横向应被禁用却仍是横向',
              );
            }
          }
        }
      }
    });
  });

  group('railForcedVerticalReason：置灰要说原因', () {
    test('没被强制时不显示说明', () {
      expect(railForcedVerticalReason(textScale: 1.0, screenReaderOn: false), isNull);
    });

    test('读屏的原因先说读屏', () {
      expect(railForcedVerticalReason(textScale: 1.0, screenReaderOn: true), contains('读屏'));
    });

    test('大字号的原因带出实际倍率，用户能对上设置里的值', () {
      final String? reason = railForcedVerticalReason(textScale: 1.5, screenReaderOn: false);
      expect(reason, contains('1.5'));
      expect(reason, contains('1.3'));
    });
  });

  group('偏好文本往返', () {
    test('两个朝向都能往返（改一个忘了另一个会静默丢设置）', () {
      for (final RailOrientation orientation in RailOrientation.values) {
        final String raw = railOrientationToPref(orientation);
        expect(railOrientationFromPref(raw), orientation);
      }
    });

    test('没设置过与无法识别都回落到「没选过」', () {
      expect(railOrientationFromPref(null), isNull);
      expect(railOrientationFromPref(''), isNull);
      expect(railOrientationFromPref('sideways'), isNull);
    });
  });

  group('RailOrientationController', () {
    test('load 读到已存的值', () async {
      final _FakePreferences prefs = _FakePreferences(<String, String>{
        prefKeyRailOrientation: 'vertical',
      });
      final RailOrientationController controller = RailOrientationController(preferences: prefs);
      await controller.load();

      expect(controller.userChoice, RailOrientation.vertical);
      expect(controller.hasLoaded, isTrue);
      expect(controller.failure, isNull);
    });

    test('load 遇到不认识的值当作没选过，不编一个默认选择', () async {
      final _FakePreferences prefs = _FakePreferences(<String, String>{
        prefKeyRailOrientation: 'diagonal',
      });
      final RailOrientationController controller = RailOrientationController(preferences: prefs);
      await controller.load();

      expect(controller.userChoice, isNull);
    });

    test('select 写库成功后就记住了', () async {
      final _FakePreferences prefs = _FakePreferences(<String, String>{});
      final RailOrientationController controller = RailOrientationController(preferences: prefs);
      await controller.select(RailOrientation.vertical);

      expect(controller.userChoice, RailOrientation.vertical);
      expect(prefs.values[prefKeyRailOrientation], 'vertical');
    });

    test('写库失败时回滚内存值，避免「界面已切换、下次回来又变»', () async {
      final _FakePreferences prefs = _FakePreferences(<String, String>{}, failOnWrite: true);
      final RailOrientationController controller = RailOrientationController(preferences: prefs);
      await controller.select(RailOrientation.vertical);

      expect(controller.userChoice, isNull);
      expect(controller.failure, isNotNull);
    });

    test('没有绑定存储时只改内存，不假装存了', () async {
      final RailOrientationController controller = RailOrientationController();
      expect(controller.canPersist, isFalse);

      await controller.select(RailOrientation.vertical);

      expect(controller.userChoice, RailOrientation.vertical);
      expect(controller.failure, isNull);
    });
  });
}

/// 内存偏好存储。
final class _FakePreferences implements PreferencesRepository {
  _FakePreferences(this.values, {this.failOnWrite = false});

  final Map<String, String> values;
  final bool failOnWrite;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (failOnWrite) {
      throw Failure.of(ErrorCodes.dbQueryFailed);
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(values);
}
