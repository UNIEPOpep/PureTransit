# 参与问津净途 · PureTransit

第一次参与？先选择贡献路径。每项改动都要说明**解决谁的问题、如何复现、如何知道已经修好**。

| 目标 | 入口 | 最小材料 |
| --- | --- | --- |
| 反馈应用或数据问题 | [问题分流](SUPPORT.md#反馈问题) | 一条线路或一组步骤、预期与实际 |
| 改文档 | [文档索引](docs/README.md) | 原文位置、建议改法、核对依据 |
| 开发客户端 | [本地环境](#5-本地环境) · [系统架构](docs/ARCHITECTURE.md) | 受影响页面、数据边界、回归用例 |
| 校验内置包 | [管道说明](pipeline/README.md) | 脱敏样例、包格式兼容性与校验结果 |
| 提交变更 | [PR 模板](.github/PULL_REQUEST_TEMPLATE.md) | 实测结果、未验证范围、签名与人类负责人 |

---

## 0. 当前阶段

> [最新正式版](https://github.com/UNIEPOpep/PureTransit/releases/latest) · [变更日志](CHANGELOG.md)。欢迎提交 Issue 和 PR。反馈问题时请注明应用版本；涉及线路、站序或时刻表时，也请附上「设置 → 离线数据包」中的数据版本。

当前进度与下一步见 [`docs/ROADMAP.md`](docs/ROADMAP.md)。

---

## 1. 行为准则

参与本项目即表示同意遵守 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。

---

## 2. 从哪里开始

1. **先搜索**已有 Issue 与 Pull Request，避免重复工作。
2. 缺陷用[缺陷报告模板](.github/ISSUE_TEMPLATE/bug_report.md)，功能建议用[功能建议模板](.github/ISSUE_TEMPLATE/feature_request.md)。
3. 安全漏洞**不要**开公开 Issue，见 [SECURITY.md](SECURITY.md)。
4. 进入 `app/` 前，先读 [AGENTS.md](AGENTS.md) 与 [`docs/ai/CONVENTIONS.md`](docs/ai/CONVENTIONS.md)。
5. 不确定改动边界时**先开 Issue 讨论**；小而明确的修复可以直接提 PR。

报告缺陷时请给出：实际结果、你跑过的最短复现步骤、版本与环境、最小可用的输出或截图。预期行为尽量引用文档或源码，不要只写「应该正常」。**不需要**你给出根因分析或修复方案。

---

## 3. 贡献范围

本项目聚焦一件事：**用最少点击看到下一班车还有多久到。**

判断一个提案是否属于本项目，看它的**实际行为、副作用、默认值与完整流程**，不看它叫什么名字。

### 3.1 接受的贡献

- 实时车辆地图、多线路叠加与共站高亮
- 线路 / 站点搜索与收藏
- 到站预测（ETA）与置信度呈现
- 历史准点率与出勤统计（离线管道 + 静态包）
- 坐标转换、端点保护、限流、错误模型等基础设施
- 文档、测试、可访问性、性能优化
- 缺陷修复与其对应的回归测试

### 3.2 不接受的贡献

对应 [`docs/PRODUCT.md`](docs/PRODUCT.md) §4「不做什么」：

- 账号系统、云同步、跨设备数据
- 移动支付、票务
- 社交、众包上报、评论
- 广告、埋点、推送营销
- **任何形式的后端服务**，见 [ADR-0002](docs/adr/0002-no-backend.md)
- **任何绕过端点保护、伪造数据、批量爬取并再分发上游数据的行为**

### 3.3 边界不明时：失败即关闭

如果以下任何一项在合并前仍未解决，**不合并、不启用、不打包**：

- 是否属于本项目范围
- 数据来源的合法性与授权
- 副作用（网络、磁盘、权限、电量）是否被完整说明
- 验证是否足以证明它工作

把未知**写清楚**，不要写成「没有」。CI 通过、实现完整、上游流行、维护者沉默，都**不构成**范围批准。

需要新增数据源、新增网络目标或改变采集行为的提案，请**先**在 Issue 里取得维护者的范围决定，再开始实质实现。小的探索性原型与草稿 PR 可以用来支撑这个讨论，但它们本身不授权合并。

---

## 4. 平台支持策略（重要）

| 平台 | 维护者 | 贡献者 |
|---|---|---|
| Android | ✅ 积极开发、测试、发版 | 欢迎 |
| iOS | ⚠️ 不测试、不承诺修复 | **欢迎接手** |
| HarmonyOS | ⚠️ 不测试、不承诺修复 | **欢迎接手** |

提交 iOS / HarmonyOS 相关 PR 时，请在描述中**附上你的构建环境与实测结果**，否则不予合并。详见 [SUPPORT.md](SUPPORT.md)。

维护者没有 Mac，**无法验证 iOS「能编译」**。这一点写在 [ADR-0001](docs/adr/0001-client-flutter.md) 的负面后果里，不掩饰。

---

## 5. 本地环境

| 工具 | 版本 | 用途 |
|---|---|---|
| Flutter | SDK 记录的开发组合为 3.47.9 | 使用满足下列 Dart 约束的版本 |
| Dart | `^3.13.0` | 以 [pubspec.yaml](app/pubspec.yaml) 为准 |
| JDK | 17 | Android 构建 |
| Android SDK | 34+ | Android 构建 |
| Python | ≥ 3.10 | 文档校验与客户端 SBOM |
| 天地图 key | 浏览器端，按服务条款申请 | 底图；构建注入后可从 APK/运行时请求提取，不是可保密的服务端密钥；[申请入口](https://console.tianditu.gov.cn) |

不要提交 `.env`、本地配置、签名文件、日志或构建产物。不要把政府数据凭据、服务端密码等真正私密凭证编入客户端。天地图 key 为维持直连而放入发布包，属于可提取的客户端凭据；发布加固步骤见 [`docs/MAP.md`](docs/MAP.md#53-key-管理)。见 [`.gitignore`](.gitignore)。

---

## 6. 启动开发环境

**客户端**：从已取得的仓库根目录开始，按[从源码运行](README.md#从源码运行)创建本地配置并生成代码。目录名不参与构建。当前 Android `namespace` / `applicationId` 为 `com.puretransit.app`（包名已迁移完毕）；不要混淆本机可能同时存在的旧测试包，也不要自行更改包名或应用 ID。若将 Pub 缓存放在工作区内（如 `.dsh-tmp/pubcache`），运行命令前先在终端设置 `$env:PUB_CACHE = (Resolve-Path '.dsh-tmp/pubcache').Path`。

**文档**：在独立的 Python 环境中安装 `PyYAML`，以下命令均从仓库根目录执行，不要求安装 Flutter。

```sh
python -m pip install PyYAML
python tools/test_check_public.py
python tools/check_public.py --docs
python tools/check_md_links.py
python tools/check_agent_notes.py
python tools/check_ci_yaml.py
```

**管道**：离线数据管道因数据提供方相关要求不予公开。`pipeline/` 仅分发 [README](pipeline/README.md)。忽略规则不会移除已跟踪的文件，请在提交前核对实际文件清单。

**注意**：不要手改端点配置生成物，也不要把生成时读取的原始配置提交上去。

---

## 7. 测试与检查

优先用下表命令，不要手拼会漏掉配置的调用。

| 范围 | 快速检查 | 完整测试 |
|---|---|---|
| `app/` | `flutter analyze` | `flutter test` |
| 格式化 | `dart format --set-exit-if-changed lib test --line-length 100` | 同上 |
| 代码生成 | `dart run build_runner build --delete-conflicting-outputs` | 同上 |
| 内置静态包 | — | `flutter test test/data/staticpack/builtin_pack_real_stats_test.dart`（在 `app/` 下执行） |

> 行宽是 **100**，不是 Dart 默认的 80。见 [`docs/ai/CONVENTIONS.md`](docs/ai/CONVENTIONS.md) §10。

**客户端提交前必跑**（工作目录 `app/`，先生成代码）：

```bash
dart format --set-exit-if-changed lib test --line-length 100
flutter analyze                     # 必须 0 error 0 warning
flutter test                        # 必须全绿
```

### 7.1 门禁清单

当前 [CI 配置](.github/workflows/ci.yml)针对发往 `main` 的 PR 和推送到 `main` 的提交。表中描述作业退出条件，不代表远端已配置分支保护。拟议调整单列在[工作流评审稿](docs/WORKFLOWS.md)。

| Job | 检查内容 | 失败条件 |
|---|---|---|
| `dart` | 客户端 SBOM、格式化、`flutter analyze`、`flutter test` | 任一非零退出 |
| `layering` | 依赖方向：`domain` 不 import flutter/drift/dio；`features` 不 import `data/`；`core` 不 import 上层 | grep 有命中 |
| `redline` | 客户端明文端点、`pipeline/` 下除说明外的内容（含私钥）和非示例配置；测试 URL 仅告警 | 禁止项命中 |
| `signature` | PR 中每个提交都有可验证的 GPG / SSH 签名 | 存在未签名或签名损坏的提交 |
| `staticpack` | 用客户端核对内置包的签名、摘要、导入版本及统计 | 测试失败 |
| `docs` | 公开文档、首页本地图片、ADR、Markdown 相对路径、Agent Note 格式、CI 结构 | 缺失或格式不符；外部 HTTPS 徽章不做联网检查 |

**在 PR 描述中记录你实际跑过的命令与结果。** 不要把没跑过的检查写成通过。

---

## 8. 分支与 Pull Request

### 8.1 分支

| 分支 | 用途 |
|---|---|
| `main` | 唯一集成分支，应配置保护，**禁止直接 push** |
| `feat/<scope>-<desc>` | 新功能 |
| `fix/<scope>-<desc>` | 修复 |
| `docs/<desc>` | 文档 |

有远端基线后，所有改动（含维护者自己的日常开发与缺陷修复）都从最新 `main` 派生主题分支，通过 PR 合入。以下示例假定你对 `origin` 有写权限。仅初始化本地仓库时，不存在 `origin/main`；首提交必须由维护者核对文件清单、许可和签名，不要整目录暂存。

```bash
git fetch origin
git switch -c feat/map-multi-route origin/main
# 修改并提交后
git push -u origin feat/map-multi-route
gh pr create --draft --base main
```

### 8.2 PR 的人类负责人

**AI 辅助贡献欢迎，但每个 PR 必须有一个人对完整改动负责**，包括代码、测试、文档，以及由 AI 生成的所有论断。

- PR 作者即负责人，除非在 PR 中明确指定另一位人类并得到其接受。
- 这条规则对维护者自己的 PR **同样适用**。
- **AI 代理不得代填人类的就绪声明，也不得代表人类确认已评审。**

请求评审前，负责人必须完成三件事：

1. **读过最终 diff 与相关既有代码。** 能解释问题、所选方案、它如何融入本项目、以及有意义的边界情况。
2. **提供它能工作的证据。** 说明检查了什么、观察到什么结果、还有哪些缺口。用针对性测试、代表性运行输出、CI 产物或截图。修缺陷时展示原始失败，以及为什么新增的回归测试能抓住它。**不要把没跑过的检查写成通过。**
3. **完成 PR 模板里的「就绪声明」**，明确写出这个 PR 已准备好接受初次评审。

维护者可以在以下情况退回或关闭 PR：问题不成立、缺少验证、或负责人无法解释改动。**CI 全绿或自动评审通过，都不能替代人类负责与人类评审。**

草稿 PR 是可选状态：可以带着未解决的问题和未完成的检查请求早期反馈。AI 代理不得擅自改变 PR 的草稿状态。

### 8.3 PR 要求

- [ ] 一个 PR 只做一件事
- [ ] 描述包含：改了什么、为什么、怎么验证
- [ ] 关联 Issue（`Closes #123`）
- [ ] 已填「就绪声明」
- [ ] **所有提交已 GPG / SSH 签名**（`git log --format='%h %G? %s' origin/main..HEAD` 无 `N`、无 `B`；出现 `E` 时按 §9.1 用 API 复核）
- [ ] CI 全绿
- [ ] 至少 1 名维护者 approve
- [ ] 新增 / 修改了数据契约 → 同步更新 [`docs/DATA-CONTRACT.md`](docs/DATA-CONTRACT.md)
- [ ] 新增网络调用 → 通过 `EndpointVault` + `RateLimiter`
- [ ] 无明文端点、无密钥、无 URL 日志

---

## 9. 提交信息

Conventional Commits，**强制**。

```
<type>(<scope>): <中文描述>

<body 可选>
```

| type | 用途 |
|---|---|
| `feat` | 新功能 |
| `fix` | 修复 |
| `docs` | 文档 |
| `test` | 测试 |
| `refactor` | 重构（不改行为） |
| `perf` | 性能 |
| `chore` | 构建 / 依赖 |
| `security` | 安全相关 |

`scope`：`map` `line` `stop` `eta` `stats` `pipeline` `coord` `net` `core` `ci`

示例：

```
feat(map): 支持多线路共站高亮
fix(net): 修复 429 后未进入冷却期
security(net): 端点改为分片拼装，移除明文字面量
```

**项目语言**：提交描述、注释、文档、Issue、PR 一律中文；代码标识符用英文。

### 9.1 提交必须使用 GPG 或 SSH 签名

**所有提交到本仓库的 commit 都必须有可验证的签名，未签名的提交不会被合并。**

签名不是形式主义。本仓库的每一次提交都在改变一个会向第三方接口发请求的客户端的行为，签名让「谁在什么时候改了哪一行」可以被独立验证，也让分支保护能够拒绝任何冒用身份的直接推送。

签名方式二选一，GPG 或 SSH 都可以，GitHub 对两者一视同仁。

**方式一：GPG 签名（推荐）**

```bash
# 1. 生成密钥（RSA 4096 或 ed25519 均可）
gpg --full-generate-key

# 2. 取出密钥 ID（第二列 / 那串 40 位指纹的末 16 位）
gpg --list-secret-keys --keyid-format LONG
#   sec   rsa4096/3AA5C34371567BD2 2026-11-01 [SC]
#         完整指纹...
#   uid   [ultimate] 你的名字 <you@example.com>

# 3. 告诉 git 用哪把密钥
git config --global user.signingkey 3AA5C34371567BD2

# 4. 默认签名所有提交（也可用 -S 逐次签名）
git config --global commit.gpgsign true

# 5. 导出公钥，粘进 GitHub → Settings → SSH and GPG keys
gpg --armor --export 3AA5C34371567BD2
```

**方式二：SSH 签名**

```bash
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519.pub
git config --global commit.gpgsign true
```

然后在 GitHub 的 SSH keys 里以 **Signing Key** 类型添加同一把公钥（注意：普通认证 key 不能当签名 key 用，需要单独添加一次）。

**自检**：提交前确认下面两条都有输出，且 `commit.gpgsign` 为 `true`：

```bash
git config --get user.signingkey
git config --get commit.gpgsign
```

**验证**：本地查看最近提交的签名状态，或检查整条分支：

```bash
git log --show-signature -1
git log --format='%h %G? %s' origin/main..HEAD   # 每行第二个字段应为 G
```

`%G?` 的含义：

| 值 | 含义 | 结论 |
|---|---|---|
| `G` | 签名有效，且密钥在本地 keyring 中受信任 | 通过 |
| `U` | 签名有效，但密钥未在本地受信任 | 通过（签名本身没问题） |
| `N` | 没有签名 | **失败** |
| `B` | 有签名但无效（内容被改或签名损坏） | **失败** |
| `E` | 无法校验——本地没有签名者的公钥 | **不确定，需用下面的 API 复核** |

`E` 不是提交的问题，是你本机没导入对方公钥。别人分支上全是 `E` 时不要判成失败，用 API 看：

```bash
gh api repos/<owner>/<repo>/commits/<sha> \
  --jq '.commit.verification | {verified, reason}'
```

`verified: true` 才是 GitHub 认可的签名（要求签名有效、密钥属于某个 GitHub 账号、且提交邮箱与该账号一致）。

若你已经在用未签名的分支，可以只补签最近一条并强制推送（个人分支才这么做，`main` 上永远不要 force push）：

```bash
git commit --amend --no-edit -S
git push --force-with-lease
```

**CI 会检查。** `ci.yml` 的 `signature` job 对本次改动范围内的每个提交逐个调用 GitHub API 取 `commit.verification.verified`，任一提交为 `false` 即阻断合并。

> 为什么 CI 不用 `%G?`：GitHub 的 runner 上没有签名者的公钥，`%G?` 对**合法签名**也会返回 `E`，会把有效提交误判为失败。API 的 `verified` 才是权威判定。

GitHub 仓库还需要开启分支保护里的 **Require signed commits**，让服务端也拒绝未签名推送——这一步由维护者配置，不在仓库文件里。

**代理注意**：AI 代理不得替人类生成、持有或配置签名密钥，也不得在未确认签名已生效时声称提交「已签名」。

---

## 10. 测试要求（硬性）

| 改动位置 | 最低要求 |
|---|---|
| `core/` | 单测，行覆盖 ≥ 90% |
| `domain/` | 单测，行覆盖 ≥ 80% |
| `data/` | 契约测试，用 fixture，**禁止访问真实网络** |
| `features/` | Widget 测试覆盖主要交互与全部错误态 |
| 静态包 | 内置真实资产验签与导入测试 |

**禁止**在测试中发起真实 HTTP 请求。CI 会断网运行测试。

fixture 必须脱敏：不得把真实端点、key、token 写进测试文件。脱敏规则见 [`docs/ERRORS.md`](docs/ERRORS.md) §4。

---

## 11. 代码评审清单

维护者按此清单逐项检查。

**架构**

- [ ] 依赖方向正确（`features → domain ← data`，`core` 无依赖）
- [ ] `domain/` 无 Flutter / HTTP 依赖
- [ ] 无跨层调用

**数据诚实性**

- [ ] 未知 / 缺失数据有诚实表达，未包装成确定值
- [ ] 坐标转换只在边界发生
- [ ] 车辆编号保持字符串（`busNumber` 可能是 `"00712"`）

**安全**

- [ ] 无明文端点
- [ ] 错误 `raw` 经过 `redact()`
- [ ] 无新增 URL 日志

**质量**

- [ ] 无魔法数字
- [ ] 无空 `catch`
- [ ] 有测试，且测试**能失败**（不是恒真断言）

---

## 12. 文档与决策记录

文档与代码同等重要。**修改行为必须同步修改文档，否则 PR 不合并。**

| 改了什么 | 必须同步 |
|---|---|
| 上游字段语义 | [`docs/DATA-CONTRACT.md`](docs/DATA-CONTRACT.md) |
| 分层或依赖方向 | [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) + 对应 ADR |
| 产品边界 | [`docs/PRODUCT.md`](docs/PRODUCT.md) |
| 错误码 | [`docs/ERRORS.md`](docs/ERRORS.md) |
| 坐标策略 | [`docs/MAP.md`](docs/MAP.md) + [ADR-0007](docs/adr/0007-gcj02-internal.md) |
| 静态包格式或离线包在线更新 | [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) §6 + [ADR-0010](docs/adr/0010-static-pack-format.md) + [ADR-0013](docs/adr/0013-builtin-static-pack.md) |

**架构决策**写进 [`docs/adr/`](docs/adr/)，沿用现有格式：状态 / 背景 / 候选对比 / 决策 / 理由 / 后果 / 约束。推翻既有决策时**新开一个 ADR**，不要改旧的。

Markdown 相对链接必须指向仓库内真实存在的文件与标题。
Android 正式打包、签名核验与真机验收逐项见 [`docs/RELEASE.md`](docs/RELEASE.md)（维护者发布检查单）；建库双路径步骤见 [`docs/RELEASE_SIGNING.md`](docs/RELEASE_SIGNING.md)。
AI 代理运行本仓库文件前，还须遵守许可 [`LICENSE`](LICENSE) 对排除主体与受限系统（含 Claude Code）的使用限制；代理不得代人类做就绪声明、不得擅自把文件移出工作区。

---

## 13. 许可证

提交 PR 即表示你有权并同意按 [BY-NC-SA-NCA 1.0](LICENSE) 授权你的原创贡献：署名、非商业性使用、相同方式共享。既有授权与第三方权利不因本次切换而改变。

**接入工具前先确认处理链路。** Anthropic 等被排除主体不获授权；不得依据本许可通过 Claude、Claude Code 等受限系统处理受约束材料。请检查编辑器、代码审查、插件、中转及备用模型；仍有具体疑点时停止相关处理。适用范围及法定例外见许可第 2–4、7 条。

若你的贡献包含第三方代码，必须在 PR 中声明来源与许可证，并同步更新 [NOTICE](NOTICE) 与 [ATTRIBUTION.md](ATTRIBUTION.md)。
