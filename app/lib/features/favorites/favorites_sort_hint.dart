// 收藏排序一次性提示的持久化（`docs/UI-DESIGN.md` §4.1「收藏排序（D2）」）。
//
// 设计原文：「收藏达到 3 条及以上时，标签行下方出现一次可关闭的提示『前 2 条
// 显示在首屏 · 长按拖动调整顺序』」。
//
// 「一次」必须是**跨会话**的一次：存在内存里的话，每次冷启动都会再教一遍，
// 用户会以为这个提示永远关不掉。所以落 `app_prefs`（D7 的偏好存储），键走
// `tables.dart` 的 `<域>.<项>` 命名约定。
//
// 这条提示的**触发条件**（条数 ≥ 3）留在 UI 层判断，不在这里：控制器只回答
// 「用户关过没有」这一个事实，不掺业务判断，两边才不会各写一份阈值。

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../core/error/failure.dart';
import '../../domain/repositories/preferences_repository.dart';

/// 提示是否被关过，在 `app_prefs` 里的键。
const String prefKeyFavoritesSortHint = 'favorites.sortHintDismissed';

/// 文本 → 「关过没有」。
///
/// 只有明确的 `'true'` 算关过。其余（`null`、`'false'`、读不懂的值）都当
/// **没关过**：提示多出现一次的代价是用户再点一次关闭，而误判成「关过」会让
/// 需要这条提示的人再也看不到它。这不是 R2 的「把未知包装成已知」——偏好
/// 没有「真值」可言，这是选择最不容易造成不可逆伤害的默认值。
bool sortHintDismissedFromPref(String? raw) => raw == 'true';

/// 「关过」→ 文本。
String sortHintDismissedToPref(bool dismissed) => dismissed ? 'true' : 'false';

/// 一次性提示的显示状态。
final class FavoritesSortHintController extends ChangeNotifier {
  FavoritesSortHintController({PreferencesRepository? preferences}) : _preferences = preferences;

  PreferencesRepository? _preferences;

  bool _dismissed = false;
  bool _loaded = false;
  Failure? _failure;

  /// 用户是否已经关过这条提示。
  bool get dismissed => _dismissed;

  /// 是否已经从存储读过一次。
  ///
  /// 没读之前 [dismissed] 是 `false`，但那是**初始值**不是结论 —— UI 用它决定
  /// 要不要先显示提示。读失败时也置 `true`（读过了，只是没读到），同时把
  /// [failure] 说出来，不让「没读出来」伪装成「没关过」或「关过」。
  bool get hasLoaded => _loaded;

  /// 读失败时的原因（[dismissed] 保持读之前的值）。
  Failure? get failure => _failure;

  /// 接上存储。启动流程装配完数据库后调用。
  void bindPreferences(PreferencesRepository preferences) {
    _preferences = preferences;
  }

  /// 读一次。已读过则不再读（避免每次重建界面都打一次库）。
  Future<void> load() async {
    if (_loaded) return;
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) {
      // 没接存储：本次会话按「没关过」处理，但**不**声称已加载 —— 接上之后
      // 还要再读一次，否则接上之前的「关过」会被永久忽略。
      return;
    }
    try {
      _dismissed = sortHintDismissedFromPref(await preferences.read(prefKeyFavoritesSortHint));
      _failure = null;
    } on Failure catch (failure) {
      _failure = failure;
    }
    _loaded = true;
    notifyListeners();
  }

  /// 用户点了关闭。界面必须立刻收起来，写失败时回滚 —— 否则「关掉后重启
  /// 又出现」会被当成 bug 而不是存储失败。
  Future<void> dismiss() async {
    if (_dismissed) return;
    final PreferencesRepository? preferences = _preferences;
    _dismissed = true;
    _failure = null;
    notifyListeners();
    if (preferences == null) return;
    try {
      await preferences.write(prefKeyFavoritesSortHint, sortHintDismissedToPref(true));
    } on Failure catch (failure) {
      _dismissed = false;
      _failure = failure;
      notifyListeners();
    }
  }

  /// 把提示放回来（设置页「重新显示提示」用，也让测试能重置状态）。
  Future<void> reset() async {
    final PreferencesRepository? preferences = _preferences;
    _dismissed = false;
    _loaded = true;
    _failure = null;
    notifyListeners();
    if (preferences == null) return;
    try {
      await preferences.write(prefKeyFavoritesSortHint, null);
    } on Failure catch (failure) {
      _failure = failure;
      notifyListeners();
    }
  }
}
