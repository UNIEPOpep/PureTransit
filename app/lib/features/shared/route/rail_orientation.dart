// 轨线朝向的决策与持久化。`docs/UI-DESIGN.md` §4.2「轨线方向（D6）」。
//
// 规则（原文）：「正常字号默认横向。系统字号 ≥ 1.3× 或读屏开启时自动改为纵向，
// 横向选项置灰并说明原因。其余情况用户可以在 ⋯ 菜单中切换，选择会被记住。」
//
// 三件事分层，各有唯一出口：
// 1. [resolveRailOrientation] —— 纯函数，输入三个事实，输出「实际用哪个」；
// 2. `RailOrientationController` —— 持有用户选择，读写 `app_prefs`；
// 3. 页面 —— 只把 `MediaQuery` 的事实喂进去，再按结果画。
//
// 为什么要单独一个纯函数：这段规则有四种组合（大字/读屏 × 用户选横/选纵），
// 错一个就会出现「用户选了横向，但大字号下还硬上横向导致溢出」或者反过来
// 「小字号下用户明明选了纵向，却被默认值覆盖」。纯函数能在毫秒级断言全部
// 组合，widget 测试做不到这个密度。

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../core/error/failure.dart';
import '../../../domain/repositories/preferences_repository.dart';

/// 轨线朝向。
///
/// 与 `route_rail.dart` 的同名枚举是**同一个东西**：那个是绘制组件的入参，
/// 这个是决策层的输出。放在这里而不再定义一份，是为了让 `route_rail.dart`
/// 依赖决策层而不是反过来 —— 绘制不该决定规则。
enum RailOrientation { horizontal, vertical }

/// 系统字号达到这一倍率就强制纵向（D6 的 1.3×）。
///
/// 为什么是 1.3 而不是 1.5：横向轨线的站名是竖排单字，每个字占一行，
/// 128 字宽的名字在 1.3× 下就会撑破 56dp 的列宽；1.5× 已经肉眼可见地挤。
/// 文档选 1.3，这里只把数字提出来当常量，改阈值时不必翻页找魔数。
const double railForceVerticalTextScale = 1.3;

/// 用户选择在 `app_prefs` 里的键（命名约定见 `tables.dart` 的 `AppPrefs`）。
const String prefKeyRailOrientation = 'rail.orientation';

/// 实际该用哪个朝向。
///
/// [textScale] 是系统字号倍率，[screenReaderOn] 表示读屏在跑，[userChoice]
/// 是用户手动选过的（`null` = 从没选过，用默认横向）。
///
/// 大字或读屏时**无论用户选过什么都强制纵向**：这不是「偏好让位于辅助功能」，
/// 而是横向在这个条件下确实会坏（站名竖排 + 大字 = 溢出）。把置灰说清楚，
/// 用户就不会以为是设置没保存。
RailOrientation resolveRailOrientation({
  required double textScale,
  required bool screenReaderOn,
  required RailOrientation? userChoice,
}) {
  if (screenReaderOn) return RailOrientation.vertical;
  if (textScale >= railForceVerticalTextScale) return RailOrientation.vertical;
  return userChoice ?? RailOrientation.horizontal;
}

/// 横向选项此刻是否被强制条件禁用。
///
/// 与 [resolveRailOrientation] 用同一组判断，**不各写一份**：两份判断迟早
/// 会在某次阈值调整后对不上，出现「选项可用但选中后仍是纵向」的死界面。
bool railHorizontalAllowed({required double textScale, required bool screenReaderOn}) {
  return !screenReaderOn && textScale < railForceVerticalTextScale;
}

/// 被迫纵向的原因文案；没被强制时 `null`（菜单不显示说明）。
String? railForcedVerticalReason({required double textScale, required bool screenReaderOn}) {
  if (screenReaderOn) return '读屏已开启，轨线固定为纵向';
  if (textScale >= railForceVerticalTextScale) {
    return '系统字号 ${textScale.toStringAsFixed(1)}× ≥ '
        '${railForceVerticalTextScale.toStringAsFixed(1)}×，横向放不下';
  }
  return null;
}

/// 文本 → 朝向。未知值回落到 `null`（当作「没选过」），不编一个默认值当成
/// 用户的选择（AGENTS.md R2：偏好是偏好，读到不认识的值只能承认不认识）。
RailOrientation? railOrientationFromPref(String? raw) => switch (raw) {
  'horizontal' => RailOrientation.horizontal,
  'vertical' => RailOrientation.vertical,
  _ => null,
};

/// 朝向 → 文本。写库用。
String railOrientationToPref(RailOrientation orientation) => orientation.name;

/// 轨线朝向偏好控制器。
///
/// 与 `ThemeModeController` 同一形态：`ChangeNotifier` + 延迟绑定的
/// `PreferencesRepository`，不 import `data/`（AGENTS.md R3）。
///
/// 为什么允许「先建、后绑定」：线路详情页第一帧就要有朝向（默认横向），而
/// 数据库是异步打开的（`docs/ARCHITECTURE.md` §2.5 的启动状态机）。
final class RailOrientationController extends ChangeNotifier {
  RailOrientationController({PreferencesRepository? preferences}) : _preferences = preferences;

  PreferencesRepository? _preferences;

  RailOrientation? _userChoice;
  bool _loaded = false;
  Failure? _failure;

  /// 用户手动选过的朝向；`null` = 从没选过（或宿主没有持久化）。
  RailOrientation? get userChoice => _userChoice;

  /// 是否已经试过读库（成功或失败都算）。没读过就按默认横向画，
  /// 但 UI 不该说「用户选了横向」。
  bool get hasLoaded => _loaded;

  /// 偏好存储是否已接上。
  bool get canPersist => _preferences != null;

  /// 上次读/写失败。`null` = 一切正常。
  Failure? get failure => _failure;

  /// 接上偏好存储。启动流程在 `AppDependencies` 就绪后调用，之后才 [load]。
  void bindPreferences(PreferencesRepository preferences) {
    _preferences = preferences;
  }

  /// 从库里读用户选择。读失败**不**覆盖已有值，只记录失败。
  Future<void> load() async {
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) {
      _loaded = true;
      notifyListeners();
      return;
    }
    try {
      final String? raw = await preferences.read(prefKeyRailOrientation);
      _userChoice = railOrientationFromPref(raw);
      _failure = null;
    } on Failure catch (failure) {
      // 读失败不等于「没选过」：保留当前值，把失败说出来（R10）。
      _failure = failure;
    }
    _loaded = true;
    notifyListeners();
  }

  /// 写用户选择。写失败时回滚内存值，避免「界面显示已切换、下次进来又变回去」。
  ///
  /// 没有绑定存储时只改内存：本次会话有效，下次进来回到默认（不假装存了）。
  Future<void> select(RailOrientation next) async {
    final RailOrientation? previous = _userChoice;
    _userChoice = next;
    notifyListeners();
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) return;
    try {
      await preferences.write(prefKeyRailOrientation, railOrientationToPref(next));
      _failure = null;
    } on Failure catch (failure) {
      _userChoice = previous;
      _failure = failure;
      notifyListeners();
      return;
    }
    notifyListeners();
  }
}
