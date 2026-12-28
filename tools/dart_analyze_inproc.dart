// 在进程内跑分析器（`dart analyze` / `flutter analyze` 的替代方案）。
//
// 为什么需要它：`dart analyze` 会 spawn `dartaotruntime.exe` 起
// `analysis_server_aot.dart.snapshot`，本机沙箱禁止创建子进程，
// 于是必然死在 `CreateFile failed 5 (拒绝访问。)` /
// `ProcessException ... process_win.cc:744`。本脚本直接调用
// `package:analyzer` 的 `AnalysisContextCollection`，在同一个 Dart VM 内
// 完成解析与诊断，不起任何子进程。
//
// 用法（在仓库根执行）：
//   "/c/Program Files/Flutter/bin/cache/dart-sdk/bin/dart.exe" \
//     --disable-dart-dev --packages=app/.dart_tool/package_config.json \
//     tools/dart_analyze_inproc.dart [--sdk <dart-sdk-path>] [<path> ...]
//
// 默认分析 app/lib 与 app/test。首个非空参数起视为要分析的路径。
//
// 退出码：0 = 无 error/warning（info 不算失败，与 `flutter analyze`
// 默认策略一致——它只在有 error 或 warning 时返回非 0）。
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/error/error.dart';
import 'package:path/path.dart' as p;

const String _defaultSdkRelative = r'bin\cache\dart-sdk';

Future<void> main(List<String> args) async {
  String? sdkOverride;
  final roots = <String>[];

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--sdk') {
      if (i + 1 >= args.length) {
        stderr.writeln('--sdk 缺少参数');
        exit(64);
      }
      sdkOverride = args[++i];
      continue;
    }
    roots.add(arg);
  }

  final repoRoot = _findRepoRoot();
  if (repoRoot == null) {
    stderr.writeln('找不到仓库根（向上找不到同时含 app/ 与 tools/ 的目录）。');
    exit(66);
  }

  final sdkPath = sdkOverride ?? _guessSdkPath();
  if (sdkPath == null || !Directory(sdkPath).existsSync()) {
    stderr.writeln('找不到 Dart SDK，请用 --sdk 指定（要指到含 lib/ 的那一层）。');
    exit(66);
  }

  final targets = roots.isEmpty
      ? <String>[
          p.join(repoRoot, 'app', 'lib'),
          p.join(repoRoot, 'app', 'test'),
        ]
      : roots.map((r) => p.normalize(p.absolute(r))).toList();

  for (final t in targets) {
    if (!Directory(t).existsSync() && !File(t).existsSync()) {
      stderr.writeln('路径不存在：$t');
      exit(66);
    }
  }

  stdout.writeln('repo: $repoRoot');
  stdout.writeln('sdk:  $sdkPath');
  stdout.writeln('roots: ${targets.join(', ')}');
  stdout.writeln('');

  // analyzer 13.3.0 的 AnalysisContextCollection 只有四个具名参数
  // （includedPaths / excludedPaths / resourceProvider / sdkPath），没有 optionsFile。
  // analysis_options.yaml 由 collection 按 includedPaths 就近自动发现：
  // 传入 app/lib 与 app/test 时，向上找到 app/analysis_options.yaml。
  final collection = AnalysisContextCollection(
    includedPaths: targets,
    sdkPath: sdkPath,
  );

  var errors = 0;
  var warnings = 0;
  var infos = 0;
  var analyzed = 0;
  final failures = <String>[];

  for (final context in collection.contexts) {
    for (final path in context.contextRoot.analyzedFiles()) {
      if (!path.endsWith('.dart')) {
        continue;
      }
      // AnalysisSession.getErrors 返回 Future<SomeErrorsResult>；
      // 只有 ErrorsResult 带 diagnostics（InvalidResult 之类不带）。
      final result = await context.currentSession.getErrors(path);
      if (result is! ErrorsResult) {
        failures.add('无法取诊断：$path');
        continue;
      }
      analyzed++;
      for (final d in result.diagnostics) {
        final sev = d.diagnosticCode.severity;
        final label = switch (sev) {
          Severity.error => 'error',
          Severity.warning => 'warning',
          Severity.info => 'info',
          _ => 'other',
        };
        if (sev == Severity.error) {
          errors++;
        } else if (sev == Severity.warning) {
          warnings++;
        } else {
          infos++;
        }
        final loc = d.offset >= 0 ? '${p.relative(path, from: repoRoot)}:${d.offset}' : p.relative(path, from: repoRoot);
        final code = d.diagnosticCode.name;
        stdout.writeln('$label  $loc  $code  ${d.message}');
      }
    }
  }

  stdout.writeln('');
  if (failures.isNotEmpty) {
    stdout.writeln('取不到诊断的文件：');
    for (final f in failures) {
      stdout.writeln('  $f');
    }
    stdout.writeln('');
  }
  stdout.writeln('analyzed=$analyzed errors=$errors warnings=$warnings infos=$infos');
  exit(errors + warnings > 0 ? 1 : 0);
}

String? _findRepoRoot() {
  var dir = Directory.current.absolute.path;
  for (var i = 0; i < 8; i++) {
    if (Directory(p.join(dir, 'app')).existsSync() &&
        Directory(p.join(dir, 'tools')).existsSync()) {
      return dir;
    }
    final parent = p.dirname(dir);
    if (parent == dir) {
      break;
    }
    dir = parent;
  }
  return null;
}

/// 从 `Platform.resolvedExecutable` 反推 SDK 根：它是
/// `<sdk>/bin/dart.exe`，SDK 根就是 `bin` 的上一级。
String? _guessSdkPath() {
  final exe = Platform.resolvedExecutable;
  final binDir = p.dirname(exe);
  if (p.basename(binDir).toLowerCase() == 'bin') {
    return p.dirname(binDir);
  }
  // 兜底：Flutter 的默认安装位置。
  final flutterSdk = Platform.environment['FLUTTER_ROOT'];
  if (flutterSdk != null) {
    final candidate = p.join(flutterSdk, _defaultSdkRelative);
    if (Directory(candidate).existsSync()) {
      return candidate;
    }
  }
  return null;
}
