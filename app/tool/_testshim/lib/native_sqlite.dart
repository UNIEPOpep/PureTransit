// 测试用：把本机现成的 sqlite3.dll 预先载入进程，让 `package:sqlite3`
// 的 process lookup 能找到 `sqlite3_*` 符号。
//
// 为什么需要：`package:sqlite3` 的原生库在本项目里是通过 native assets 下发的，
// 而本机从未成功下载过（`flutter test` 卡在 GitHub `errno=121`）。沙箱内
// `dart test` / `dart run` 又被 native assets 钩子挡住，所以那条路也走不通。
// 但 `package:sqlite3` 在拿不到 asset 时会回退到「已加载模块里找符号」，
// 因此只要进程里先有一个导出这些符号的 DLL 就能用（实测 sqlite 3.53.1 可用）。
//
// 只影响测试 runner，不进 `lib/`，不改变 App 的运行期依赖解析。
import 'dart:ffi';
import 'dart:io';

/// 依次尝试的 DLL 路径；可用环境变量 `SHIM_SQLITE3_DLL` 覆盖（最先尝试）。
final _fallbackDlls = <String>[
  if (Platform.environment['USERPROFILE'] case final home? when home.isNotEmpty) ...[
    '$home\\.dsh\\bili-duty\\uv-python\\cpython-3.12.16-windows-x86_64-none\\DLLs\\sqlite3.dll',
    '$home\\Documents\\mindplus-py\\environment\\Python3.8.5-64\\DLLs\\sqlite3.dll',
  ],
  r'C:\Program Files\Huawei\PCManager\sqlite3.dll',
  r'C:\Program Files\Huawei\Hiview\sqlite3.dll',
];

/// 返回成功载入的路径；全部失败时返回 null 并打印每个候选的失败原因。
///
/// 失败不抛异常：调用方（runner）会继续跑测试，让测试自己报出
/// `Couldn't resolve native function`，而不是让 runner 变成一个
/// 与测试无关的崩溃。
String? preloadSqlite3() {
  final candidates = <String>[
    if ((Platform.environment['SHIM_SQLITE3_DLL'] ?? '').isNotEmpty)
      Platform.environment['SHIM_SQLITE3_DLL']!,
    ..._fallbackDlls,
  ];

  for (final path in candidates) {
    if (!File(path).existsSync()) {
      stderr.writeln('[native_sqlite] 跳过（不存在）: $path');
      continue;
    }
    try {
      // 只要 load 成功，模块就驻留在进程里；句柄本身不需要保留。
      DynamicLibrary.open(path);
      stderr.writeln('[native_sqlite] 已载入: $path');
      return path;
    } on Object catch (e) {
      stderr.writeln('[native_sqlite] 载入失败: $path -> $e');
    }
  }
  stderr.writeln(
    '[native_sqlite] 没有可用的 sqlite3.dll；依赖它的用例会报 '
    "Couldn't resolve native function。",
  );
  return null;
}
