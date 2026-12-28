// 收藏排序一次性提示的持久化（`docs/UI-DESIGN.md` §4.1「收藏排序（D2）」）。
//
// 这条提示的规格是「出现**一次**」。测的重点因此是三个跨会话事实：
// 1. 关过之后重启还认（不是每次冷启动都再教一遍）；
// 2. 没关过 / 没读过时默认出现（宁可多教一次，也不能让需要它的人看不到）；
// 3. 写失败时界面回滚，不假装已保存。
//
// 触发条数（≥ 3）刻意**不**在这里测：那是 UI 的判断，测在这里会让两边各写
// 一份阈值。

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';
import 'package:puretransit/features/favorites/favorites_sort_hint.dart';
import 'package:test/test.dart';

void main() {
  group('文本 ↔ 关过', () {
    test("只有 'true' 算关过", () {
      expect(sortHintDismissedFromPref('true'), isTrue);
      expect(sortHintDismissedFromPref('false'), isFalse);
      expect(sortHintDismissedFromPref(null), isFalse, reason: '没设置过 = 没关过');
      expect(
        sortHintDismissedFromPref('TRUE'),
        isFalse,
        reason: '大小写不当同类值：写进去的是我们自己写的字符串，读不懂就当没关过',
      );
      expect(sortHintDismissedFromPref('1'), isFalse);
    });

    test('写回去的文本能被读回来', () {
      expect(sortHintDismissedFromPref(sortHintDismissedToPref(true)), isTrue);
      expect(sortHintDismissedFromPref(sortHintDismissedToPref(false)), isFalse);
    });

    test('键名符合 `<域>.<项>` 约定', () {
      expect(prefKeyFavoritesSortHint, 'favorites.sortHintDismissed');
      expect(prefKeyFavoritesSortHint.split('.'), hasLength(2));
    });
  });

  group('控制器', () {
    test('没接存储时不声称已加载（接上之后还要再读）', () async {
      final FavoritesSortHintController controller = FavoritesSortHintController();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.hasLoaded, isFalse);
      expect(controller.dismissed, isFalse);
    });

    test('读到 true ⇒ 已关过', () async {
      final _FakePreferences prefs = _FakePreferences()..stored[prefKeyFavoritesSortHint] = 'true';
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.hasLoaded, isTrue);
      expect(controller.dismissed, isTrue);
    });

    test('读到 null ⇒ 没关过（默认出现）', () async {
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: _FakePreferences(),
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.hasLoaded, isTrue);
      expect(controller.dismissed, isFalse);
    });

    test('读失败：带上 Failure，且不把失败说成「关过」', () async {
      final _FakePreferences prefs = _FakePreferences()
        ..readFailure = Failure.of(ErrorCodes.dbQueryFailed);
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.failure, isNotNull);
      expect(controller.dismissed, isFalse, reason: '读不出来 ≠ 用户关过');
      expect(controller.hasLoaded, isTrue, reason: '读过了，只是没读到');
    });

    test('dismiss 立刻生效并落盘', () async {
      final _FakePreferences prefs = _FakePreferences();
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);
      await controller.load();

      await controller.dismiss();

      expect(controller.dismissed, isTrue);
      expect(prefs.stored[prefKeyFavoritesSortHint], 'true');
    });

    test('dismiss 写失败时回滚（不假装保存成功）', () async {
      final _FakePreferences prefs = _FakePreferences()
        ..writeFailure = Failure.of(ErrorCodes.dbQueryFailed);
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);
      await controller.load();

      await controller.dismiss();

      expect(controller.dismissed, isFalse, reason: '写失败就还是「没关过」，否则重启会再出现被当成 bug');
      expect(controller.failure, isNotNull);
    });

    test('关过一次后再 dismiss 不重复落盘', () async {
      final _FakePreferences prefs = _FakePreferences()..stored[prefKeyFavoritesSortHint] = 'true';
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);
      await controller.load();
      final int before = prefs.writeCalls;

      await controller.dismiss();

      expect(prefs.writeCalls, before);
    });

    test('reset 把提示放回来，并删除那行偏好（不是写 false）', () async {
      final _FakePreferences prefs = _FakePreferences()..stored[prefKeyFavoritesSortHint] = 'true';
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);
      await controller.load();

      await controller.reset();

      expect(controller.dismissed, isFalse);
      expect(prefs.stored.containsKey(prefKeyFavoritesSortHint), isFalse);
    });

    test('load 只读一次库（界面重建不该每次打库）', () async {
      final _FakePreferences prefs = _FakePreferences();
      final FavoritesSortHintController controller = FavoritesSortHintController(
        preferences: prefs,
      );
      addTearDown(controller.dispose);

      await controller.load();
      await controller.load();

      expect(prefs.readCalls, 1);
    });
  });
}

final class _FakePreferences implements PreferencesRepository {
  final Map<String, String> stored = <String, String>{};
  Failure? readFailure;
  Failure? writeFailure;
  int readCalls = 0;
  int writeCalls = 0;

  @override
  Future<String?> read(String key) async {
    readCalls += 1;
    final Failure? failure = readFailure;
    if (failure != null) throw failure;
    return stored[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    writeCalls += 1;
    final Failure? failure = writeFailure;
    if (failure != null) throw failure;
    if (value == null) {
      stored.remove(key);
    } else {
      stored[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(stored);
}
