"""校验 ci.yml 可解析，并检查关键 job 与步骤没有在改动中丢失。

在仓库根目录运行：

    python3 tools/check_ci_yaml.py

为什么需要这个脚本：`.github/workflows/ci.yml` 是唯一无法用 `flutter test`
覆盖的配置文件。改动它时最常见的失误是删掉某个 job、丢掉 `fetch-depth: 0`
或把验签步骤换成不成立的写法——这些在本地都不会报错，直到 CI 跑起来才发现。
"""

import sys

import yaml

WORKFLOW = ".github/workflows/ci.yml"

# 门禁清单见 CONTRIBUTING.md §7.1，两边必须一致。
REQUIRED_JOBS = ("dart", "layering", "redline", "signature", "staticpack", "docs")

# signature job 少了任何一条都会让它静默失效。
SIGNATURE_MUST_CONTAIN = (
    "gh api",
    "verification.verified",
    "GITHUB_OUTPUT",
    "git rev-list",
)


def main() -> int:
    try:
        with open(WORKFLOW, encoding="utf-8") as fh:
            doc = yaml.safe_load(fh)
    except FileNotFoundError:
        print(f"ERROR: 找不到 {WORKFLOW}")
        return 1
    except yaml.YAMLError as exc:
        print(f"ERROR: {WORKFLOW} 不是合法 YAML：{exc}")
        return 1

    if not isinstance(doc, dict):
        print("ERROR: workflow 顶层必须是映射")
        return 1

    jobs = doc.get("jobs") or {}
    print("jobs:", list(jobs))
    for name, job in jobs.items():
        print(f"  {name}: steps={len(job.get('steps') or [])}")

    missing = [j for j in REQUIRED_JOBS if j not in jobs]
    if missing:
        print(f"ERROR: 缺少 job：{', '.join(missing)}")
        return 1

    if "pipeline" in jobs:
        print("ERROR: 公开版不得依赖未分发的离线管道")
        return 1
    pack = jobs["staticpack"]
    test = "flutter test --no-pub test/data/staticpack/builtin_pack_real_stats_test.dart"
    if pack.get("continue-on-error") or not any(
        step.get("working-directory") == "app" and step.get("run", "").strip() == test
        and not step.get("continue-on-error") for step in pack.get("steps", [])
    ):
        print("ERROR: staticpack 必须执行客户端的内置包实测，不能忽略失败")
        return 1
    for name, command in [("redline", "--pipeline"), ("docs", "--docs")]:
        if not any(
            step.get("run", "").strip() == f"python3 tools/check_public.py {command}"
            for step in jobs[name].get("steps", [])
        ):
            print(f"ERROR: {name} 缺少公开文件检查 {command}")
            return 1

    # 触发条件：必须同时覆盖 push 到 main 与 PR 到 main，否则门禁形同虚设。
    triggers = doc.get("on") or doc.get(True) or {}
    if not isinstance(triggers, dict):
        print("ERROR: 无法解析 on 触发条件")
        return 1
    for event in ("push", "pull_request"):
        if event not in triggers:
            print(f"ERROR: 缺少 {event} 触发")
            return 1

    sig = jobs["signature"]
    steps = sig.get("steps") or []
    names = [s.get("name", "<uses>") for s in steps]
    print("signature steps:", names)

    if not steps:
        print("ERROR: signature job 没有步骤")
        return 1

    checkout = steps[0]
    if checkout.get("with", {}).get("fetch-depth") != 0:
        print("ERROR: signature job 的 checkout 必须 fetch-depth: 0，否则拿不到 base 提交")
        return 1

    body = yaml.safe_dump(sig, allow_unicode=True)
    for needle in SIGNATURE_MUST_CONTAIN:
        if needle not in body:
            print(f"ERROR: signature job 缺少 {needle}")
            return 1

    # 本地 %G? 在 CI runner 上不可用（无签名者公钥，合法签名也返回 E），
    # 若有人把判定改回本地校验，这里会拦下。
    if "git log --format" in body and "gh api" not in body:
        print("ERROR: signature job 似乎改用了本地 %G? 判定，runner 上会误判")
        return 1

    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
