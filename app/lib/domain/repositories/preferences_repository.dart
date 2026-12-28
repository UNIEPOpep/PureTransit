// 本地偏好存储接口（key-value）。
//
// 纯 Dart，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
// 实现放 `data/local/preferences_dao.dart`（Drift 的 `app_prefs` 表）。

/// 跨会话保留的用户偏好。
///
/// 为什么是 key-value 而不是一堆强类型方法：偏好项的形状各不相同（主题模式
/// 枚举名、布尔、每条线路的上次方向），而每一项的**解析规则**只该有一个出口。
/// 所以这里只提供最窄的读写原语，解析放在各自的功能侧（例如
/// `features/settings/theme_mode_preference.dart`），不要在 DAO 里长出
/// 十几个 `bool get something`。
///
/// 键的命名约定：`<域>.<项>`，如 `theme.mode`、`route.lastDirection.248`
/// （`data/local/tables.dart` 的 `AppPrefs` 注释）。
abstract interface class PreferencesRepository {
  /// 读一个偏好。**没设置过返回 `null`**，不返回空字符串（AGENTS.md R2）。
  ///
  /// 读失败抛 `Failure`（`dbQueryFailed`），不得把读失败伪装成「没设置过」：
  /// 那会让用户在设置页看到「跟随系统」，而他明明选过深色。
  Future<String?> read(String key);

  /// 写一个偏好。`value` 为 `null` 表示**删除**这一项（回到「没设置过」）。
  Future<void> write(String key, String? value);

  /// 全部偏好，用于一次性读取多项（例如启动时同时取主题与地图方式）。
  Future<Map<String, String>> readAll();
}
