// 应用自身的静态信息（版本号等）。
//
// 关于页优先读取已安装包的真实版本，平台不可用时才标明并显示内置版本。
// `test/core/app_info_test.dart` 比对构建清单，防止回退值与项目版本漂移。

/// 当前应用版本，必须与 `app/pubspec.yaml` 的 `version:` 一致。
const String kAppVersion = '0.1.0+1';

/// 应用展示名（关于页与许可页用）。
const String kAppName = '问津净途';
