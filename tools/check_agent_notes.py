"""校验 docs/ai/notes/ 下每条 Agent Note 的路径、Status 与四段结构。

用法：在仓库根目录执行 `python tools/check_agent_notes.py`
退出码：0 全部通过；1 有格式问题。
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NOTES_DIR = os.path.join(ROOT, "docs", "ai", "notes", "implemented")

CATEGORIES = {
    "feature",
    "bug-fix",
    "simplification",
    "architecture",
    "process",
    "testing",
}
STATUSES = {"implemented", "superseded", "reverted"}

# implemented/<分类>/yyyy-mm-dd-topic-title.md
NAME_RE = re.compile(r"^\d{4}-\d{2}-\d{2}-[a-z0-9]+(?:-[a-z0-9]+)*\.md$")
STATUS_RE = re.compile(r"^Status:\s*(\S+)\s*$", re.M)

REQUIRED_SECTIONS = [
    "## Problem",
    "## Decision",
    "## Alternatives considered",
    "## Consequences",
]


def main():
    if not os.path.isdir(NOTES_DIR):
        print("docs/ai/notes/implemented/ 不存在，跳过（尚无 Agent Note）")
        return 0

    problems = []
    count = 0

    for dirpath, dirnames, filenames in os.walk(NOTES_DIR):
        for fn in sorted(filenames):
            if not fn.endswith(".md"):
                continue
            count += 1
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, ROOT).replace(os.sep, "/")

            # 1. 分类目录合法
            category = os.path.basename(dirpath)
            if dirpath != NOTES_DIR and category not in CATEGORIES:
                problems.append("%s: 分类目录 '%s' 不在允许集合 %s 内"
                                % (rel, category, sorted(CATEGORIES)))

            # 2. 文件名格式
            if not NAME_RE.match(fn):
                problems.append("%s: 文件名须为 yyyy-mm-dd-topic-title.md" % rel)

            with open(full, encoding="utf-8") as fh:
                text = fh.read()

            # 3. Status 行
            match = STATUS_RE.search(text)
            if not match:
                problems.append("%s: 缺少 'Status:' 行" % rel)
            elif match.group(1) not in STATUSES:
                problems.append("%s: Status '%s' 不在 %s 内"
                                % (rel, match.group(1), sorted(STATUSES)))

            # 4. 四段结构
            for section in REQUIRED_SECTIONS:
                if section not in text:
                    problems.append("%s: 缺少 '%s'" % (rel, section))

    print("agent notes: %d" % count)
    if problems:
        print("PROBLEMS: %d" % len(problems))
        for p in problems:
            print("  " + p)
        return 1
    print("all agent notes OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
