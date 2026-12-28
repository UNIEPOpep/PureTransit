// 深色地图方式偏好的解析与持久化（`docs/UI-DESIGN.md` §4.6 设置页 / D5）。
//
// 只做三件事：把 `map.darkFilter` 的文本 ↔ `MapTileFilter` 对应起来、读出当前
// 选择、写入新选择。渲染在 `features/shared/map/bus_map.dart` 的
// `mapTileFilterFor` —— 它需要知道用户选的是哪套滤镜，所以由组合根把这个
// 控制器解析出的滤镜往下传。
//
// 与 `theme_mode_controller.dart` 同一形状：先建、后 `bindPreferences`、再
// `load`。理由是首页地图第一帧就要有值，而数据库是异步打开的。
//
// 为什么存 `id` 而不是 `label`：label 是给人看的文案，改一个字就会让老用户
// 的偏好读不回来；`id` 是稳定标识（`MapTileFilter.id`）。

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../core/error/failure.dart';
import '../../design_system/tokens/map_tile_filter.dart';
import '../../domain/repositories/preferences_repository.dart';

/// 深色地图方式在 `app_prefs` 里的键（命名约定见 `tables.dart` 的 `AppPrefs`）。
const String prefKeyDarkMapFilter = 'map.darkFilter';

/// 文本 → 滤镜。
///
/// 未知值与 `null` 都回落 [MapTileFilter.nightBlend]（默认、已定型）：
/// 这是**偏好**不是事实，读到不认识的值时取最不会让用户困惑的默认，并且
/// [DarkMapFilterController.failure] 会把读失败如实带出来。
MapTileFilter darkMapFilterFromPref(String? raw) {
  if (raw == null) return MapTileFilter.nightBlend;
  for (final MapTileFilter filter in MapTileFilter.presets) {
    if (filter.id == raw) return filter;
  }
  return MapTileFilter.nightBlend;
}

/// 滤镜 → 文本。
String darkMapFilterToPref(MapTileFilter filter) => filter.id;

/// 深色地图方式控制器。
final class DarkMapFilterController extends ChangeNotifier {
  DarkMapFilterController({PreferencesRepository? preferences}) : _preferences = preferences;

  PreferencesRepository? _preferences;
  MapTileFilter _filter = MapTileFilter.nightBlend;
  bool _loaded = false;
  Failure? _failure;

  /// 当前所选滤镜。默认 [MapTileFilter.nightBlend]。
  MapTileFilter get filter => _filter;

  /// 是否已经读过一次（无论成功失败）。
  bool get isLoaded => _loaded;

  /// 最近一次读或写的失败；成功后清空。
  Failure? get failure => _failure;

  /// 偏好存储是否已接上。
  bool get canPersist => _preferences != null;

  /// 接上偏好存储。启动流程在 `AppDependencies` 就绪后调用，之后才 [load]。
  void bindPreferences(PreferencesRepository preferences) {
    _preferences = preferences;
  }

  /// 读一次已保存的偏好。可重复调用。
  Future<void> load() async {
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) {
      _loaded = true;
      notifyListeners();
      return;
    }
    try {
      final String? raw = await preferences.read(prefKeyDarkMapFilter);
      _filter = darkMapFilterFromPref(raw);
      _failure = null;
    } on Failure catch (error) {
      // 读失败：保留当前值（第一帧是 nightBlend），把原因带出去。
      _failure = error;
    }
    _loaded = true;
    notifyListeners();
  }

  /// 选一个新滤镜并写回偏好。写失败回滚到旧值。
  Future<void> select(MapTileFilter next) async {
    if (_filter.id == next.id) return;

    final MapTileFilter previous = _filter;
    final PreferencesRepository? preferences = _preferences;
    if (preferences == null) {
      // 没接上存储时仍然让本次会话生效：用户点了一下，界面必须立刻变。
      _filter = next;
      notifyListeners();
      return;
    }

    _filter = next;
    notifyListeners();

    try {
      await preferences.write(prefKeyDarkMapFilter, darkMapFilterToPref(next));
      _failure = null;
    } on Failure catch (error) {
      _filter = previous;
      _failure = error;
      notifyListeners();
    }
  }
}
