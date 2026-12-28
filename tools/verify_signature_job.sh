#!/usr/bin/env bash
# 在临时仓库里验证 ci.yml signature job 的 shell 逻辑（不含 gh API 调用）。
set -euo pipefail

ROOT=$PWD
TMP=$(mktemp -d)
trap 'cd "$ROOT"; rm -rf "$TMP" 2>/dev/null || true' EXIT
cd "$TMP"

git init -q
git config user.email t@example.com
git config user.name t

for i in 1 2 3; do
  echo "$i" > "f$i.txt"
  git add .
  git commit -q -m "提交 $i"
done

BASE=$(git rev-list --max-parents=0 HEAD | tail -n 1)
HEAD=$(git rev-parse HEAD)
echo "base=$BASE head=$HEAD"

# --- 复刻 job 里的提交范围与字段解析逻辑 ---
FAIL=0
COUNT=0
SHAS=$(git rev-list "$BASE..$HEAD")
while read -r SHA; do
  [ -z "$SHA" ] && continue
  COUNT=$((COUNT + 1))
  SUBJECT=$(git log -1 --format='%h %s' "$SHA")

  # GitHub CLI 的 @tsv 使用真实 TAB（字节 0x09）。
  RESP=$(printf 'false\tunsigned')
  VERIFIED=$(printf '%s\n' "$RESP" | cut -f1)
  REASON=$(printf '%s\n' "$RESP" | cut -f2-)
  echo "  parsed: verified=$VERIFIED reason=$REASON subject=$SUBJECT"
  if [ "$VERIFIED" != "false" ] || [ "$REASON" != "unsigned" ]; then
    echo "FAIL: false API 响应解析错误"
    exit 1
  fi
  FAIL=1
done <<< "$SHAS"

echo "count=$COUNT fail=$FAIL"
[ "$COUNT" -eq 2 ] || { echo "FAIL: 期望 2 个提交，实际 $COUNT"; exit 1; }
[ "$FAIL" -eq 1 ] || { echo "FAIL: 未签名应判失败"; exit 1; }

# --- 验证真实 TAB 的 true 分支 ---
RESP=$(printf 'true\tverified')
VERIFIED=$(printf '%s\n' "$RESP" | cut -f1)
REASON=$(printf '%s\n' "$RESP" | cut -f2-)
[ "$VERIFIED" = "true" ] || { echo "FAIL: true 分支解析错误"; exit 1; }
[ "$REASON" = "verified" ] || { echo "FAIL: reason 字段解析错误"; exit 1; }
echo "  true 分支可达（$REASON）"

echo "OK: shell 逻辑验证通过"
