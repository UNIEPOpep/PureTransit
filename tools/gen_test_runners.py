#!/usr/bin/env python3
"""为每个纯 Dart 测试文件生成一个 runner，使其在 `package:test` 不可用时
仍能真实执行。

用法（必须传 --packages，且必须直接给 .dart 文件，不能走 `dart run`）：

    cd app
    DART="/c/Program Files/Flutter/bin/cache/dart-sdk/bin/dart.exe"
    "$DART" --disable-dart-dev --packages=tool/_testshim/package_config.json \
        tool/_testshim/runners/<name>_test.dart

本脚本只生成 runner 文件，不执行任何东西。
"""

from __future__ import annotations

import os
import sys

TESTS = [
    "test/core/coord/gcj02_test.dart",
    "test/core/endpoint/endpoint_vault_test.dart",
    "test/core/error/error_codes_test.dart",
    "test/core/error/failure_test.dart",
    "test/core/error/redact_test.dart",
    "test/core/net/rate_limiter_test.dart",
    "test/core/time/clock_test.dart",
    "test/data/local/app_database_test.dart",
    "test/data/local/favorites_dao_test.dart",
    "test/data/local/migration_v3_test.dart",
    "test/data/local/migration_v4_test.dart",
    "test/data/mygolbs/vehicles_parser_test.dart",
    "test/data/mygolbs/read_commands_contract_test.dart",
    "test/data/mygolbs/search_filter_test.dart",
    "test/domain/arrival_estimate_test.dart",
    "test/features/map/route_layer_manager_test.dart",
    "test/features/map/route_selection_test.dart",
    "test/features/favorites/favorite_order_test.dart",
]

# 需要原生 sqlite3 的测试：本机从未下载过 package:sqlite3 的原生资产，
# 只能预先载入一个现成的 sqlite3.dll 让 process lookup 找得到符号。
# 见 app/tool/_testshim/lib/native_sqlite.dart。
NEEDS_SQLITE = {
    "test/data/local/app_database_test.dart",
    "test/data/local/favorites_dao_test.dart",
    "test/data/local/migration_v3_test.dart",
    "test/data/local/migration_v4_test.dart",
}

TEMPLATE = """// 由 tools/gen_test_runners.py 生成，请勿手改。
//
// 目标测试：{target}
// 运行方式见脚本头部说明。

import 'dart:io';

{nativeImport}import 'package:test/test.dart' as shim;

import '{rel}' as target;

Future<void> main() async {{
{preload}
  // 测试文件的 main() 声明为 `void`，不能把返回值赋给变量（Dart 会报
  // "This expression has type 'void' and can't be used"）。所以只能直接调。
  try {{
    target.main();
  }} catch (e, st) {{
    // 测试文件的 main() 只应做注册；这里抛错说明注册期就坏了。
    stderr.writeln('注册阶段异常：$e\\n$st');
    exit(2);
  }}

  final failed = await shim.runAll(label: '{target}');
  if (shim.registeredCount == 0) {{
    stderr.writeln('没有注册任何用例：import 是否解析到了测试文件？');
    exit(3);
  }}
  exit(failed == 0 ? 0 : 1);
}}
"""


def main() -> int:
    app = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    app = os.path.join(app, "app")  # repo/ -> repo/app/
    out_dir = os.path.join(app, "tool", "_testshim", "runners")
    os.makedirs(out_dir, exist_ok=True)

    written = []
    for t in TESTS:
        abs_src = os.path.join(app, t.replace("/", os.sep))
        if not os.path.isfile(abs_src):
            print(f"missing: {t}", file=sys.stderr)
            return 1
        name = t.replace("test/", "").replace("/", "_").replace(".dart", "")
        # runner 在 app/tool/_testshim/runners/，到 app/ 是三层
        rel = "../../../" + t
        needs_sqlite = t in NEEDS_SQLITE
        preload = (
            "  // 这个测试要开真数据库：先载入一个现成的 sqlite3.dll。\n"
            "  native.preloadSqlite3();\n"
            if needs_sqlite
            else ""
        )
        # 只有真正用到 sqlite 的 runner 才导入它：
        # analysis_options.yaml 把 unused_import 设为 error，多余就会挂 analyze。
        # 注意：这里必须是 `package:test/...`，由 --packages 指向手写 shim，
        # 与测试文件里的 `package:test/test.dart` 解析到同一份 library ——
        # 否则两边各自维护一份注册表，shim.registeredCount 永远是 0。
        # runners 因此在 analysis_options.yaml 里被 exclude（见该文件说明）。
        native_import = (
            "import 'package:test/native_sqlite.dart' as native;\n"
            if needs_sqlite
            else ""
        )
        content = TEMPLATE.format(
            target=t, rel=rel, preload=preload, nativeImport=native_import
        )
        out = os.path.join(out_dir, name + ".dart")
        with open(out, "w", encoding="utf-8", newline="\n") as f:
            f.write(content)
        written.append(os.path.relpath(out, app))

    for w in written:
        print(w)
    print(f"runners: {len(written)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
