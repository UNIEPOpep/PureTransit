# 问津净途 · PureTransit 工作流评审稿

**待批准，未启用。** 本文提供两份候选配置。当前生效文件仍是 [ci.yml](../.github/workflows/ci.yml)，现有检查范围见[贡献指南 §7.1](../CONTRIBUTING.md#71-门禁清单)。

| 环节 | 当前配置 | 候选配置 |
| --- | --- | --- |
| 合并检查 | 六个任务，Flutter 固定为 3.47.9 | 保留任务 ID，固定项目记录的 SDK 组合，显式只读权限与超时 |
| 提交验签 | 首次推送用根提交作排除基线，会漏掉根提交 | 首次推送遍历全部可达提交，PR 查实际提交而非临时合并提交 |
| 内置静态包 | 用客户端验签、导入并读取统计 | 保留实包测试，不依赖未公开的离线管道 |
| 文档 | 检查公开文档、首页图片、ADR 连号、链接、笔记与 CI 结构 | 增加模板元数据检查 |
| 调试包 | 没有独立工作流 | 从 main 手动构建，不注入私有配置、不自动发行 |

## 1. 合并检查：候选 `.github/workflows/ci.yml`

只使用 `pull_request` 和主线推送，不以 `pull_request_target` 运行贡献者代码。仅取消同一 PR 的过期运行，主线保留每次推送的验签范围。签名任务不执行项目脚本。以下 action 版本标签供评审，启用前应固定到已核准的完整提交 SHA。

```yaml
name: PureTransit CI
on:
  push:
    branches: [main]
  pull_request:
    branches: [main]
permissions:
  contents: read
concurrency:
  group: puretransit-ci-${{ github.event.pull_request.number || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
defaults:
  run:
    shell: bash
env:
  PUB_HOSTED_URL: https://pub.flutter-io.cn
jobs:
  dart:
    name: Flutter 分析与测试
    runs-on: ubuntu-24.04
    timeout-minutes: 30
    defaults:
      run:
        working-directory: app
    steps:
      - uses: actions/checkout@v4
        with: {persist-credentials: false}
      - uses: subosito/flutter-action@v2
        with: {flutter-version: '3.47.9', channel: stable}
      - run: flutter pub get --enforce-lockfile
      - run: dart run build_runner build --delete-conflicting-outputs
      - run: dart format --line-length 100 lib/data/local/app_database.g.dart
      - run: dart format --output=none --set-exit-if-changed lib test --line-length 100
      - run: git diff --exit-code -- pubspec.lock lib test
      - run: flutter analyze
      - run: flutter test --coverage

  layering:
    name: 分层依赖检查
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v4
        with: {persist-credentials: false}
      - uses: subosito/flutter-action@v2
        with: {flutter-version: '3.47.9', channel: stable}
      - working-directory: app
        run: |
          flutter pub get
          dart run build_runner build --delete-conflicting-outputs
          flutter test test/architecture_test.dart
      - name: 核心层与领域层导入
        run: |
          python3 - <<'PY'
          from pathlib import Path
          import re
          lib = Path('app/lib').resolve()
          for layer in ('core', 'domain'):
              files = list((lib / layer).rglob('*.dart'))
              assert files, layer
              for f in files:
                  for uri in re.findall(r'''^\s*(?:import|export)\s+['"]([^'"]+)''', f.read_text(encoding='utf-8'), re.M):
                      if uri.startswith('dart:'):
                          continue
                      if uri.startswith('package:'):
                          pkg, _, rest = uri[8:].partition('/')
                          if pkg in {'flutter', 'drift', 'dio', 'http'}:
                              raise SystemExit(f.relative_to(lib))
                          if pkg != 'guiyang_transit':
                              continue
                          target = lib / rest
                      else:
                          target = f.parent / uri
                      if target.resolve().relative_to(lib).parts[0] not in {'core', layer}:
                          raise SystemExit(f.relative_to(lib))
          PY

  redline:
    name: 红线检查
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - uses: actions/checkout@v4
        with: {persist-credentials: false}
      - run: python3 tools/check_public.py --pipeline
      - name: 仅报告文件名，不输出命中内容
        run: |
          python3 - <<'PY'
          import re, subprocess
          from pathlib import Path
          paths = subprocess.check_output(['git', 'ls-files', '-z']).decode().split('\0')
          bad = []
          endpoint = re.compile(r'https?://|[a-z0-9.-]+\.(?:com|cn|net|org)(?::\d+)?/', re.I)
          for path in filter(None, paths):
              if (path.startswith('config/') and path.endswith('.json') and not path.endswith('.example.json')) or path.endswith(('.key', '.pem', '.jks', '.keystore', '/key.properties')):
                  bad.append(path)
              elif path.startswith(('app/lib/', 'app/test/')) and path.endswith('.dart'):
                  if endpoint.search(Path(path).read_text(encoding='utf-8')):
                      bad.append(path)
          if bad:
              raise SystemExit('请复核：' + ', '.join(bad))
          PY

  signature:
    name: 提交签名检查
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
          persist-credentials: false
      - id: range
        env:
          BASE: ${{ github.event.pull_request.base.sha || github.event.before }}
          TIP: ${{ github.event.pull_request.head.sha || github.event.after }}
        run: |
          set -euo pipefail
          [[ "$TIP" =~ ^[0-9a-f]{40}$ && "$BASE" =~ ^[0-9a-f]{40}$ ]]
          git cat-file -e "$TIP^{commit}"
          if [[ "$BASE" =~ ^0+$ ]]; then
            git rev-list "$TIP" > "$RUNNER_TEMP/commits"
          else
            git rev-list "$BASE..$TIP" > "$RUNNER_TEMP/commits"
          fi
          echo "count=$(wc -l < "$RUNNER_TEMP/commits")" >> "$GITHUB_OUTPUT"
      - name: 核对 GitHub 的逐提交验签结果
        env:
          GH_TOKEN: ${{ github.token }}
          COUNT: ${{ steps.range.outputs.count }}
        run: |
          set -euo pipefail
          echo "待核对提交数：$COUNT"
          while read -r sha; do
            result=$(gh api "repos/$GITHUB_REPOSITORY/commits/$sha" --jq '.commit.verification.verified')
            [[ "$result" == true ]] || { echo "::error::提交 $sha 未通过验签"; exit 1; }
          done < "$RUNNER_TEMP/commits"

  staticpack:
    name: 内置静态包验签与导入
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v4
        with: {persist-credentials: false}
      - uses: subosito/flutter-action@v2
        with: {flutter-version: '3.47.9', channel: stable}
      - working-directory: app
        run: flutter pub get --enforce-lockfile
      - working-directory: app
        run: flutter test --no-pub test/data/staticpack/builtin_pack_real_stats_test.dart

  docs:
    name: 文档完整性
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - uses: actions/checkout@v4
        with: {persist-credentials: false}
      - uses: actions/setup-python@v5
        with: {python-version: '3.12'}
      - run: python -m pip install PyYAML
      - run: python3 tools/check_public.py --docs
      - run: |
          python - <<'PY'
          from pathlib import Path
          import yaml
          for key in ('bug_report', 'data_discrepancy', 'feature_request', 'documentation'):
              text = Path(f'.github/ISSUE_TEMPLATE/{key}.md').read_text(encoding='utf-8')
              _, header, body = text.split('---', 2)
              meta = yaml.safe_load(header)
              assert meta['name'] and meta['about'] and body.strip(), key
          PY
          python tools/check_md_links.py
          python tools/check_agent_notes.py
          python tools/check_ci_yaml.py
```

## 2. 手动调试构建：候选 `.github/workflows/android-debug.yml`

只允许从 `main` 生成短期开发产物。示例配置不含真实地图密钥，不能用于验证地图。临时运行器的调试证书与开发机可能不同，不能保证覆盖安装。**未确认内置静态包等内容的分发权前，不启用产物上传。**

```yaml
name: PureTransit Android Debug
on: workflow_dispatch
env:
  PUB_HOSTED_URL: https://pub.flutter-io.cn
permissions:
  contents: read
jobs:
  debug:
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-24.04
    timeout-minutes: 35
    steps:
      - uses: actions/checkout@v4
        with: {persist-credentials: false}
      - uses: actions/setup-java@v4
        with: {distribution: temurin, java-version: '17'}
      - uses: subosito/flutter-action@v2
        with: {flutter-version: '3.47.9', channel: stable}
      - name: 构建不含本机配置的调试包
        working-directory: app
        run: |
          test ! -e ../config/dev.json
          cp ../config/dev.example.json ../config/dev.json
          flutter pub get
          dart run build_runner build --delete-conflicting-outputs
          flutter build apk --debug --dart-define-from-file=../config/dev.json
      - uses: actions/upload-artifact@v4
        with:
          name: PureTransit-debug-${{ github.sha }}
          path: app/build/app/outputs/flutter-apk/app-debug.apk
          if-no-files-found: error
          retention-days: 3
```

## 启用前的交接清单

1. **首提交前**：逐项审查本地文件，尤其是截图、设备导出、个人路径、临时脚本、静态包和第三方资料。使用签名提交，不批量暂存整个目录。
2. **审核环境**：确认 Flutter 版本在目标 runner 可安装，核对 action 来源与 SHA、Python 依赖版本、Gradle 环境及生成物。示例中的 `puretransit` 是现有 Dart 包名，不能按文档名替换。
3. **独立试跑**：覆盖首次推送、普通 PR、来自 fork 的 PR、未签名提交、空范围与 API 失败。缺失历史或 API 出错应失败；测试用离线 fixture，安装依赖仍需要网络。
4. **切换门禁**：核对存量告警、扫描误报和分支保护引用的检查名，再由维护者决定启用。切换失败时回退工作流变更，保留签名要求。
5. **发行另审**：本稿不创建 Release、不推送标签、不签发正式 APK，也不改仓库权限。正式发行另需核实许可证、数据和地图授权、升级兼容与证书指纹。
