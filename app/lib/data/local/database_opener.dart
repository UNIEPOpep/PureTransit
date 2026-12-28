/// 应用里打开数据库的唯一入口。
///
/// 单独拆出来是为了把 `drift_flutter` 隔离在一个文件里：
/// `app_database.dart` 只依赖 `drift`，测试可以直接传 `NativeDatabase.memory()`
/// 而完全不碰 Flutter 插件（`path_provider` 在纯 Dart 单测里没有平台实现）。
library;

import 'package:drift_flutter/drift_flutter.dart';

import 'app_database.dart';

/// 数据库文件名。改名字等于换库（旧数据留在旧文件里），**不要改**。
const String appDatabaseName = 'guiyang_transit';

/// 打开（必要时创建）本地数据库。
///
/// `drift_flutter` 的 `driftDatabase()` 负责把文件放到各平台的私有目录，
/// 因此不需要我们自己拼路径，也不需要 `path_provider` 的权限声明。
///
/// 失败时**不要**吞掉异常：调用方要把它映射成 `DB_OPEN_FAILED`
/// （`docs/ERRORS.md` 数据库组），并由 UI 显示「本地数据打不开」，
/// 而不是静默降级成空列表（AGENTS.md R10）。
Future<AppDatabase> openAppDatabase() async {
  final AppDatabase database = AppDatabase(
    driftDatabase(
      name: appDatabaseName,
      native: const DriftNativeOptions(shareAcrossIsolates: true),
    ),
  );

  // 触发一次真实连接：`beforeOpen`（开 `PRAGMA foreign_keys`）在这里才会执行。
  // 只构造对象而不连库的话，外键约束实际上没开，等到第一次写关联表才发现。
  await database.customSelect('SELECT 1').get();

  return database;
}
