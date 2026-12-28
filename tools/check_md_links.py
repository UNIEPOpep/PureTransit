"""校验仓库内 Markdown 相对链接是否都指向真实存在的文件/目录。

用法：在仓库根目录执行 `python tools/check_md_links.py`
退出码：0 全部通过；1 有缺失。
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# `.dsh-tmp` 是本机调试产物（pub 缓存副本、构建临时文件），已在 .gitignore 中，
# CI 里不存在；不跳过它会把第三方包的 CHANGELOG 当成仓库文档去校验。
SKIP_DIRS = {".git", "reference", "build", ".dart_tool", "node_modules", ".dsh-tmp"}

LINK_RE = re.compile(r"\[([^\]]*)\]\(([^)]+)\)")
FENCE_RE = re.compile(r"```.*?```", re.S)


def collect_md(root):
    out = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for fn in filenames:
            if fn.endswith(".md"):
                out.append(os.path.join(dirpath, fn))
    return out


def main():
    files = collect_md(ROOT)
    checked = 0
    missing = []

    for path in files:
        rel = os.path.relpath(path, ROOT).replace(os.sep, "/")
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
        text = FENCE_RE.sub("", text)
        for match in LINK_RE.finditer(text):
            target = match.group(2).strip()
            if target.startswith(("http://", "https://", "mailto:", "#")):
                continue
            target = target.split("#")[0].strip()
            if not target:
                continue
            checked += 1
            resolved = os.path.normpath(os.path.join(os.path.dirname(path), target))
            if not os.path.exists(resolved):
                missing.append((rel, target))

    print("markdown files: %d" % len(files))
    print("relative links checked: %d" % checked)
    if missing:
        print("MISSING: %d" % len(missing))
        for src, tgt in missing:
            print("  %s  ->  %s" % (src, tgt))
        return 1
    print("all relative links resolve OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
