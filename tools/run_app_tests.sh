#!/usr/bin/env bash
# 在 DSH 沙箱内跑 app/test/ 下的纯 Dart 测试（清单见 tools/gen_test_runners.py）。
#
# 为什么不是一个 `dart test`：
#   - `dart` 在 PATH 上是 flutter/bin/dart.bat 包装器，起 VM 前就挂死；
#   - `dart test` / `dart run` 会触发 native assets 构建钩子，它 spawn
#     `cmd.exe` 被沙箱拒绝（CreateFile failed 5 / ProcessException: 拒绝访问）；
#   - `package:test` 自身要装 SIGINT handler，沙箱也不给（errno = 5）。
# 所以走 --disable-dart-dev + 直接 .dart 文件 + 手写 shim。
#
# 用法：bash tools/run_app_tests.sh [单个 runner 名字片段]
set -u

REPO="$(cd "$(dirname "$0")/.." && pwd)"
APP="$REPO/app"
DART="/c/Program Files/Flutter/bin/cache/dart-sdk/bin/dart.exe"
SHIM_CONFIG="tool/_testshim/package_config.json"
RUNDIR="$APP/tool/_testshim/runners"
# 日志目录放在工作区内（沙箱禁写 /tmp）。与 runners 同级的 _logs/。
RUNNER_LOG_DIR="$APP/tool/_testshim/_logs"
mkdir -p "$RUNNER_LOG_DIR"

if [ ! -x "$DART" ]; then
  echo "找不到 dart.exe: $DART" >&2
  exit 1
fi

FILTER="${1:-}"
cd "$APP" || exit 1

pass_files=0
fail_files=0
failed_names=""

for runner in "$RUNDIR"/*.dart; do
  name="$(basename "$runner" .dart)"
  case "$name" in
    *"$FILTER"*) ;;
    *) continue ;;
  esac

  # 输出必须落在工作区内：DSH 沙箱禁止写 /tmp（workspace-write 模式下
  # 写 /tmp 会直接 `[sandbox: file access denied]`，重定向会静默失败）。
  out="$RUNNER_LOG_DIR/runner_$name.txt"
  : > "$out"
  # runner 路径必须转成 Windows 形式再交给 dart.exe：dart 是原生 Windows
  # 程序，不认 MSYS 的 `/c/...`。前台执行时 bash 会在 exec 时顺手转换，但
  # **后台执行（`&`）不转换** —— 于是后台跑的每个 runner 都会报
  # `Error when reading '/c/...': No such file or directory`（rc=254），
  # 整批 17 个全「失败」而其实一个都没跑。用 cygpath 显式转换，两种
  # 执行方式就一致了。
  runner_win="$(cygpath -w "$runner")"
  "$DART" --disable-dart-dev --enable-asserts --packages="$SHIM_CONFIG" "$runner_win" \
    < /dev/null > "$out" 2>&1 &
  bg=$!
  # 每个文件给 120 秒；到点强杀，避免拖死整批。
  for _ in $(seq 1 24); do
    sleep 5
    kill -0 "$bg" 2>/dev/null || break
  done
  kill -9 "$bg" 2>/dev/null
  wait "$bg" 2>/dev/null
  rc=$?

  cat "$out"
  if [ "$rc" -eq 0 ]; then
    pass_files=$((pass_files + 1))
  else
    fail_files=$((fail_files + 1))
    failed_names="$failed_names $name(rc=$rc)"
    echo "  !! 该文件失败：$name (rc=$rc)"
  fi
  echo
done

echo "========== 汇总 =========="
echo "文件通过: $pass_files   文件失败: $fail_files"
if [ -n "$failed_names" ]; then
  echo "失败清单:$failed_names"
  exit 1
fi
exit 0
