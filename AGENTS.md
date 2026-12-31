# 问津净途 · PureTransit Agent 工作指南

> 本文档面向 AI 编码代理（DeepSeek Harness、Codex 等），记录项目架构、规范与必须遵守的红线。
> **根据本项目[许可证](LICENSE)，Claude Code==不==被允许用于处理本项目文件。**
> **本文档只放「规则 + 链接」**，详细内容见各文档与 ADR。人类贡献者请读 [CONTRIBUTING.md](CONTRIBUTING.md)。
>
> 若你是在本仓库工作的 AI 代理，**先读完本文件再动手**。读完仍不确定的地方，停下来问，不要猜。

本项目是**个人项目**，与第三方数据服务商、公交运营企业、政府相关部门均无任何关联或授权关系。数据来源与合规声明见 [ATTRIBUTION.md](ATTRIBUTION.md)。

---

## 目录

- [1. 项目定位与架构](#1-项目定位与架构)
- [2. AI 辅助开发](#2-ai-辅助开发)
- [3. 目录结构](#3-目录结构)
- [4. 技术栈](#4-技术栈)
- [5. 启动与常用命令](#5-启动与常用命令)
- [6. 数据与契约](#6-数据与契约)
- [7. 版本控制与提交](#7-版本控制与提交)
- [8. AI 必须遵守的要求](#8-ai-必须遵守的要求)
- [9. 贡献流程与决策记录](#9-贡献流程与决策记录)
- [10. 安全模型](#10-安全模型)
- [11. CI/CD](#11-cicd)
- [12. 故障排查](#12-故障排查)
- [13. 参考文档](#13-参考文档)

---

## 1. 项目定位与架构

**维护范围**：这里是 PureTransit 客户端主仓。客户端、平台工程、测试、用户文档和发布记录在此维护；基于最新 `main` 开主题分支，不用其他工程整目录覆盖。更新内置包先读[交付检查](pipeline/README.md)，不要手改签名文件或转换换行。

**一句话**：纯净无广告的实时公交查询 App。Flutter 客户端，**无运行时后端**，数据来自第三方实时服务 + 离线管道产出的静态包。

```
┌──────────────────────────────────────────────────────────┐
│                      Flutter App                                                                                   │
│  features ──▶ domain ◀── data           core（无依赖）                                                        │
└──────────┬───────────────────────┬───────────────────────┘
                      │ HTTPS                                        │ 本地读取
                      ▼                                              ▼
   ┌───────────────┐       ┌──────────────────┐
   │ 第三方实时服务               │       │ 静态包（data-dist）                │
   │ （只读，无授权）             │       │ 线路/站点/统计                     │
   └───────────────┘       └────────▲─────────┘
                                                              │ 离线生成
                          ┌─────────────────┴──┐
                          │  离线数据管道（不公开）                │
                          └────────────────────┘
```

| 层 | 职责 | 运行时 | 约束 |
|---|---|---|---|
| `app/lib/core/` | 坐标、端点、限流、脱敏、错误模型 | Dart | **无任何上层依赖** |
| `app/lib/domain/` | 实体、用例、仓储接口 | 纯 Dart | **不得** import flutter/dio/http/drift |
| `app/lib/data/` | 上游客户端、Drift、静态包读取 | Dart + Flutter | 实现 `domain/` 的接口 |
| `app/lib/features/` | 地图、线路、站点、ETA、统计 UI | Flutter | **不得** import `data/` 具体实现 |
| `pipeline/` | [内置包校验说明](pipeline/README.md) | — | 离线数据管道因数据提供方相关要求不予公开，仅分发说明文件 |
| `data-dist/` | 可选静态包输出目录 | — | 内置包写入 `app/assets/staticpack/v1/`；`data-dist/` 不进版本库，见 `.gitignore` |

**没有服务端。** 不要提议加。见 [ADR-0002](docs/adr/0002-no-backend.md)。需要聚合数据时走离线管道 + 静态包，见 [ADR-0012](docs/adr/0012-history-static-pack.md)。

详细架构见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

---

## 2. AI 辅助开发

### 2.1 开工前必读

按顺序读，**不要跳**：

| # | 文件 | 为什么 |
|---|---|---|
| 1 | `AGENTS.md`（本文） | 红线与工作方式 |
| 2 | [docs/PRODUCT.md](docs/PRODUCT.md) | 做什么、不做什么 |
| 3 | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 分层与依赖方向 |
| 4 | [docs/DATA-CONTRACT.md](docs/DATA-CONTRACT.md) | 上游字段的真实语义 |
| 5 | [docs/ai/CONVENTIONS.md](docs/ai/CONVENTIONS.md) | 代码约定 |
| 6 | [docs/ROADMAP.md](docs/ROADMAP.md) | 当前阶段与计划 |
| 7 | [SECURITY.md](SECURITY.md) | 端点保护与脱敏 |
| 8 | [docs/ERRORS.md](docs/ERRORS.md) | 错误模型 |
| 9 | [docs/ai/README.md](docs/ai/README.md) | 公开维护记录与边界 |

**改哪层就读哪份 ADR。** 不要凭直觉决定架构。

### 2.2 按路径优先加载的文档

| 当前路径 | 优先加载 |
|---|---|
| 仓库根 | 本文档 |
| `app/lib/core/` | [SECURITY.md](SECURITY.md) §2–§5、[ADR-0007](docs/adr/0007-gcj02-internal.md)、[ADR-0011](docs/adr/0011-endpoint-protection.md) |
| `app/lib/domain/` | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) §3、[ADR-0008](docs/adr/0008-layered-architecture.md) |
| `app/lib/data/` | [docs/DATA-CONTRACT.md](docs/DATA-CONTRACT.md)、[ADR-0003](docs/adr/0003-local-database-drift.md)、[ADR-0010](docs/adr/0010-static-pack-format.md) |
| `app/lib/features/` | [docs/PRODUCT.md](docs/PRODUCT.md)、[docs/MAP.md](docs/MAP.md)、[docs/ERRORS.md](docs/ERRORS.md)、[ADR-0009](docs/adr/0009-state-riverpod.md) |
| `app/lib/router/` | [docs/UI-DESIGN.md](docs/UI-DESIGN.md) §2、[ADR-0014](docs/adr/0014-routing-go-router.md) |
| `app/lib/features/eta/` | [docs/ETA.md](docs/ETA.md)、[ADR-0006](docs/adr/0006-eta-upstream-point.md) |
| `pipeline/` | [ATTRIBUTION.md](ATTRIBUTION.md)、[ADR-0010](docs/adr/0010-static-pack-format.md)、[ADR-0012](docs/adr/0012-history-static-pack.md) |
| `docs/adr/` | 现有 14 份 ADR 的格式与编号连续性 |
| `.github/workflows/` | [CONTRIBUTING.md](CONTRIBUTING.md) §7.1 门禁清单 |

### 2.3 AI 的三条行为边界

1. **不得代人类做声明。** PR 模板里的「就绪声明」、代码评审结论，只能由人类负责人填写。见 [CONTRIBUTING.md](CONTRIBUTING.md) §8.2。
2. **不得把没跑过的检查写成通过。** 没验证就写「未验证」，写不出证据就写 `NOT_ENOUGH_INFO` 并说明缺口。
3. **不得把未知包装成已知。** 见 §8.1 的 R2 与 §8.4。

---

## 3. 目录结构

```
PureTransit/                      # 逻辑根目录，实际路径以当前工作区为准
├── app/                          # Flutter 应用
│   ├── lib/
│   │   ├── core/                 # 无依赖：坐标、端点、限流、脱敏、错误
│   │   ├── domain/               # 纯 Dart：实体、用例、仓储接口
│   │   ├── data/                 # 实现：实时客户端、Drift、静态包
│   │   ├── router/               # 路由表、启动重定向（ADR-0014）
│   │   ├── design_system/        # tokens → theme → foundation → primitives → catalog
│   │   └── features/             # UI：地图、线路、站点、ETA、统计
│   ├── test/
│   └── pubspec.yaml
├── pipeline/                     # 仅提供内置包校验说明
│   └── README.md
├── data-dist/                    # 可选静态包输出目录（不提交；默认内置包在 app/assets/staticpack/v1/）
├── config/
│   ├── dev.example.json          # 配置模板（提交）
│   ├── dev.json                  # 本地实配置（.gitignore，含地图 key）
│   └── prod.json                 # 正式发布配置（.gitignore，含发布地图 key 与可选 PACK_MANIFEST_URL）
├── tools/                        # 仓库级校验脚本（CI 的 docs job 调用）
│   ├── check_md_links.py         # 相对链接可解析
│   ├── check_agent_notes.py      # Agent Note 格式
│   ├── check_ci_yaml.py          # ci.yml 结构自检
│   ├── generate_sbom.py          # 本地 CycloneDX SBOM 生成
│   ├── prepare_pack_upload.py    # 离线包上传目录与 latest.json 生成（纯本地）
│   ├── verify_signature_job.sh   # signature job 的 shell 逻辑验证（本地用）
│   └── diagnose_ops_bash.js        # 沙箱子进程能否启动的回归
├── docs/
│   ├── adr/                      # 架构决策记录（14 份）
│   └── ai/                       # AI 代理专用：CONVENTIONS / notes
└── .github/                      # Issue/PR 模板、CI
```

可分发的来源说明见 [ATTRIBUTION.md](ATTRIBUTION.md)。

---

## 4. 技术栈

| 部分 | 关键依赖 | 备注 |
|---|---|---|
| 客户端框架 | Flutter，Dart `^3.13.0` | [工程约束](app/pubspec.yaml) · [ADR-0001](docs/adr/0001-client-flutter.md) |
| 状态管理 | Riverpod | [ADR-0009](docs/adr/0009-state-riverpod.md) |
| 路由 | `go_router` 15.1.2 | [ADR-0014](docs/adr/0014-routing-go-router.md) |
| 本地数据库 | Drift（SQLite） | [ADR-0003](docs/adr/0003-local-database-drift.md) |
| 地图 | `flutter_map` + 天地图瓦片 | [ADR-0004](docs/adr/0004-map-tianditu-fluttermap.md) |
| 坐标 | 内部统一 GCJ-02 | [ADR-0007](docs/adr/0007-gcj02-internal.md) |
| 网络 | `dio` + 自建 `RateLimiter` | 不用拦截器魔法；`dio` 只出现在 `dio_form_poster.dart` |
| 端点保护 | 字节分片 XOR（L1 已实现）；签名远程配置轮换（L2）与证书固定（L3）未实现 | [SECURITY.md](SECURITY.md) §2 · [ADR-0011](docs/adr/0011-endpoint-protection.md) |
| 仓库校验工具 | Python ≥3.10 | 工作流自检需 PyYAML |
| 静态包 | JSON + manifest + Ed25519 | 内置包在 `app/assets/staticpack/v1/`；在线更新走 `PACK_MANIFEST_URL`（[ADR-0013](docs/adr/0013-builtin-static-pack.md) 阶段二） |

**不使用**：freezed、`get`、`isar`、任何 code-gen 之外的框架。理由见 [docs/ai/CONVENTIONS.md](docs/ai/CONVENTIONS.md)。

完整客户端依赖清单以 `app/pubspec.yaml` 与 `app/pubspec.lock` 为准。

---

## 5. 启动与常用命令

### 5.1 环境

| 工具 | 版本 |
|---|---|
| Flutter | 随附 Dart 满足工程约束，开发组合见 [贡献指南](CONTRIBUTING.md) §5 |
| Dart | `^3.13.0` |
| JDK | 17 |
| Android SDK | 34+ |
| Python | ≥ 3.10 |

### 5.2 命令表

| 目的 | 命令 | 工作目录 |
|---|---|---|
| 装依赖 | `flutter pub get` | `app/` |
| 生成 Drift 代码 | `dart run build_runner build --delete-conflicting-outputs` | `app/` |
| 格式化 | `dart format --set-exit-if-changed lib test --line-length 100` | `app/` |
| 静态分析 | `flutter analyze` | `app/` |
| 全量测试 | `flutter test` | `app/` |
| 单文件测试 | `flutter test test/core/coord_test.dart` | `app/` |
| 覆盖率 | `flutter test --coverage` | `app/` |
| 运行 | `flutter run --dart-define-from-file=../config/dev.json` | `app/` |
| 打 debug APK（**验收一律用它**） | `flutter build apk --debug --dart-define-from-file=../config/dev.json` | `app/` |
| 打 release APK（ARM64） | `flutter build apk --release --target-platform android-arm64 --dart-define-from-file=../config/prod.json --obfuscate --split-debug-info=../.dsh-tmp/flutter-symbols/0.1.1-arm64` | `app/` |
| 校验内置包 | `flutter test test/data/staticpack/builtin_pack_real_stats_test.dart` | `app/` |
| 离线包上传目录与 `latest.json` 生成（纯本地） | `python tools/prepare_pack_upload.py --public-base-url https://你的分发域名` | 仓库根 |

### 5.3 禁止手拼命令

上表是**唯一权威入口**。不要手拼会遗漏环境配置的调用（例如跳过 `build_runner` 直接 `flutter test`，或在 `app/` 之外的目录跑 `dart format`）。

`dart format` 的行宽是 **100**，不是 Dart 默认的 80。忘了加 `--line-length 100` 会产生与 CI 不一致的结果。

Android release 命令中的 `0.1.1-arm64` 是符号目录示例，**不是版本名**；每次重打都必须使用
独立符号目录。Flutter 混淆只提高 Dart 符号的静态阅读成本，不会加密构建
注入值或阻止运行时提取。符号文件应按版本私密备份，不提交、不放入公开产物。

本机依赖缓存若使用工作区内的 `.dsh-tmp/pubcache`，运行前须在当前终端设置
`$env:PUB_CACHE = (Resolve-Path '.dsh-tmp/pubcache').Path`（Windows PowerShell），
不要把文件擅自移到工作区外。**严禁把 `flutter clean` 当作日常清理手段反复执行而不核对
`PUB_CACHE`**；清理构建产物前确认 `--split-debug-info` 符号已备份。

| 收尾规则 | 核对方式 |
|---|---|
| 未单独获准，不得改动真机全局设置；减弱动画优先用组件测试或模拟器 | 获准临时修改前先记录设置值和系统实际生效值，结束时复核两者。动画需看 `dumpsys window windows` 的 `Animation settings`；`settings get` 返回 `null` 不代表已恢复，未恢复要立即告知。 |
| 首页下拉同时检查出行公告，已读和未读时右侧图标不移位 | [首页交互回归](app/test/features/home/home_title_scale_test.dart)实际下拉、打开公告后返回，并核对不同屏宽下的按钮位置。 |
| 正式交付沿用 ARM64 单架构，包体小于 30 MB | [清单工具](tools/prepare_app_update.py)校验架构和大小；用[回归测试](tools/test_prepare_app_update.py)复核 |
| 本地配置不是构建产物，即使已被 Git 忽略也不得清理 | 清理前后仅用文件元数据核对 `config/dev.json`、`config/prod.json` 和签名配置是否仍在；禁止清理 `config/`、密钥目录或批量删除忽略项。发现配置缺失或意外变化立即停止并报告。 |
| 每次开发验收后清掉本次可再生成的产物，包括 debug 包、重复 APK、构建与测试缓存、临时日志及脚本 | 先核对实际路径、跟踪状态和符号备份，清理后复查成品摘要与源码差异。保留最终交付件、不可复现的符号、配置和用户文件；不跟随链接、不清全局缓存 |

Android 应用标识（`applicationId` / `namespace`）为 `com.puretransit.app`，应用显示名为「问津净途」；
`minSdkVersion` / `targetSdkVersion` 跟随 Flutter Gradle 插件（当前实测 `minSdk=24`、`targetSdk=36`）。
`AndroidManifest.xml` 已设 `android:allowBackup="false"`（卸载会永久清空收藏与偏好，不做云端备份）。
Android 正式构建默认读取 `app/android/key.properties`，隔离构建可按[发布配置说明](docs/RELEASE.md#2-版本号配置与密钥)指定受控外部配置。
未提供配置时 release 产未签名包，**不会退回 debug 签名**。

---

## 6. 数据与契约

上游字段的真实语义**以 [docs/DATA-CONTRACT.md](docs/DATA-CONTRACT.md) 为准**，不以你的直觉或字段名为准。

- 车辆状态、实时数据可用性、采集时间和 `busNumber` 的语义与边界条件都在那里。
- `busNumber` 是**字符串**，可能是 `"00712"`，不能当整数处理。
- 坐标系是 **GCJ-02**，转换只在 `core/coord/` 边界发生。
- 上游没给的字段，**保持 null**，不要填 0、不要填默认值。

**发现文档与实测不符时**：先改文档并附上证据（脱敏记录、源码位置、复现步骤），再改代码。顺序颠倒视为违反 R8。

数据来源的合法性与合规声明见 [ATTRIBUTION.md](ATTRIBUTION.md)。

---

## 7. 版本控制与提交

### 7.1 分支纪律

- `main` 是唯一集成分支，**禁止直接推送**。所有改动（含维护者自己的日常开发与缺陷修复）都从最新 `main` 派生主题分支，通过 PR 合入。
- `main` 必须始终保持可发布状态。
- AI 工具配置、编辑器配置、临时日志、备份文件不得提交。

### 7.2 提交信息

```
<type>(<scope>): <中文描述>
```

- `type`：`feat` `fix` `docs` `test` `refactor` `perf` `chore` `security`
- `scope`：`map` `line` `stop` `eta` `stats` `pipeline` `coord` `net` `core` `ci`
- 多模块改动用英文逗号分隔、不加空格：`feat(map,eta): ...`

### 7.3 项目语言

**提交描述、注释、文档、Issue、PR 一律中文；代码标识符用英文。**

变量名、类名、函数名、文件名保持英文；解释「为什么这么做」的注释用中文。

### 7.4 提交必须签名

**本仓库所有 commit 必须有可验证的 GPG 或 SSH 签名。未签名的提交不合入。**

| 项 | 要求 |
|---|---|
| 签名方式 | GPG 或 SSH，二选一 |
| 提交时 | `commit.gpgsign = true`，或每次 `git commit -S` |
| 公钥 | 已作为 **Signing Key** 上传到 GitHub（SSH 签名需单独添加，普通认证 key 不能当签名 key） |
| 检查 | 本地 `git log --format='%h %G? %s' origin/main..HEAD`；权威判定用 GitHub API 的 `commit.verification.verified` |
| 通过 | `G`（有效）、`U`（有效但本地密钥未受信任）、API `verified: true` |
| 失败 | `N`（无签名）、`B`（签名无效）、API `verified: false` |
| 不确定 | `E`——本地没有签名者公钥，不是提交的问题，改用 API 复核 |

```bash
# 自检：两条都要有输出，且第二条为 true
git config --get user.signingkey
git config --get commit.gpgsign

# 验证最近一条提交的签名
git log --show-signature -1

# 权威判定（CI 用的就是这个字段）
gh api repos/<owner>/<repo>/commits/<sha> --jq '.commit.verification | {verified, reason}'
```

完整配置步骤（含密钥生成、导出公钥、SSH 签名变体）见 [`CONTRIBUTING.md`](CONTRIBUTING.md) §9.1。

**AI 代理的三条限制**：

1. 不得替人类生成、持有或配置签名密钥。
2. 不得在未确认签名实际生效时声称提交「已签名」——没有跑过 `git log --format='%G?'` 或 API 复核就不要写结论。
3. 不得绕过签名要求（例如建议 `--no-gpg-sign`、建议关闭分支保护、建议改 `commit.gpgsign=false`）来让 CI 变绿。

CI 的 `signature` job 逐个提交调用 GitHub API 取 `commit.verification.verified`，任一为 `false` 即失败。**它不用本地 `%G?`**，因为 runner 上没有签名者公钥，合法签名也会返回 `E`。仓库还需在分支保护里开启 **Require signed commits**，这属于维护者在服务端的配置，不在仓库文件里。

---

## 8. AI 必须遵守的要求

### 8.1 十条红线

违反任何一条，改动必须回退。

#### R1 禁止明文端点

不得出现完整域名或 URL 字面量。见 [SECURITY.md](SECURITY.md) §2。

```dart
// ❌ 绝对禁止
const url = 'https://example.invalid/realtime';
// ✅ 唯一正确方式
final url = EndpointVault.reveal();
```

#### R2 禁止把未知包装成已知

上游没给的数据，不得用默认值、猜测值或 0 填充后当作事实。

```dart
// ❌ 无 ETA 时返回 0 分钟
Duration eta = upstreamEta ?? Duration.zero;
// ✅ 诚实表达缺失
ArrivalEstimate? eta = upstreamEta;  // null 表示未知
```

#### R3 禁止跨层调用

依赖方向固定：

```
features ──▶ domain ◀── data
                 ▲
               core（无依赖）
```

- `domain/` **不得** import `flutter/*`、`dio`、`http`、`drift`
- `features/` **不得** import `data/` 的具体实现
- `core/` **不得** import 任何上层

#### R4 禁止在测试中访问真实网络

测试用 fixture。CI 断网运行。见 [CONTRIBUTING.md](CONTRIBUTING.md) §10。

#### R5 禁止提交密钥

包括地图 key、政府数据 appkey、任何 token、签名私钥。
配置走 `--dart-define-from-file`，`.gitignore` 已排除 `config/*.json`（除 `*.example.json`）。

#### R6 禁止展示未脱敏的错误原文

`Failure.raw` 展示前必须过 `redact()`。见 [SECURITY.md](SECURITY.md) §4。

#### R7 禁止打印 URL 到日志

生产与 debug 构建都禁止。见 [SECURITY.md](SECURITY.md) §5。

#### R8 禁止修改上游语义

车辆状态、实时数据可用性、采集时间等字段的语义以 [docs/DATA-CONTRACT.md](docs/DATA-CONTRACT.md) 为准。
若发现文档与实测不符，**先改文档并说明证据**，再改代码。

#### R9 禁止坐标混用

内部统一 **GCJ-02**。WGS-84 只在 `core/coord/` 边界转换。
不得在 UI 层直接对经纬度做偏移。

#### R10 禁止静默失败

所有 `catch` 必须产生一个 `Failure` 或显式忽略并写明原因。

```dart
// ❌
try { ... } catch (_) {}
// ✅
try { ... } on FormatException catch (e, st) {
  return Failure.fromException('NON_JSON', e, st);  // 会走 redact()
}
```

### 8.2 编码规范

完整版见 [docs/ai/CONVENTIONS.md](docs/ai/CONVENTIONS.md)。摘要：

- 行宽 **100**（不是 80）
- **禁用 `dynamic`**；需要多态时用 sealed class 或泛型
- **禁用裸 `!`**；用模式匹配或提前 return
- **不用 `freezed`**；三态用 sealed class 建模
- **禁止手拼轮询**；用 `core/net/` 的 `PollScheduler`
- **禁用 `get` / `isar`**
- 错误一律 `Failure`，不抛裸 `Exception` 到 UI 层
- 日志生产环境自动脱敏，不得直接输出 URL、token、坐标精确值

### 8.3 修改前必读

进入任一目录前，先读 §2.2 表里对应的文档。

### 8.4 改动检查清单

提交 PR 前逐项确认：

- [ ] `dart format --set-exit-if-changed lib test --line-length 100` 通过
- [ ] `flutter analyze` 零 error 零 warning
- [ ] `flutter test` 全绿
- [ ] 新功能 / 修复有对应测试，且测试**能失败**（不是恒真断言）
- [ ] Drift schema 有变更时 `schemaVersion` 已递增且有迁移测试
- [ ] 新环境变量已加入 `config/dev.example.json`
- [ ] 未引入明文端点、密钥、URL 日志
- [ ] 未跨层调用（依赖方向见 R3）
- [ ] 行为有变更时，相关文档已同步（见 [CONTRIBUTING.md](CONTRIBUTING.md) §12）
- [ ] 非平凡变更已补 Agent Note（见 §9.2）
- [ ] **提交已签名**，`git log --format='%h %G? %s' origin/main..HEAD` 无 `N` 无 `B`（见 §7.4）
- [ ] 中文提交描述符合 Conventional Commits

### 8.5 测试执行要求

- 用 §5.2 的命令表，不要手拼。
- 测试中**禁止**发起真实 HTTP 请求，CI 断网运行。
- fixture 必须脱敏：不得把真实端点、key、token 写进测试文件。
- 覆盖率下限：`core/` ≥90%、`domain/` ≥80%，见 [CONTRIBUTING.md](CONTRIBUTING.md) §10。

### 8.6 搜索工具要求

- 搜索代码与文件内容**必须用 `rg`（ripgrep）**，不要用 `grep`。
- 仅当环境中不存在 `rg` 时，才允许回退到 `grep`。

### 8.7 不确定就停下

遇到以下情况，**停下来问，不要猜**：

- 上游字段语义不明（如新增的到站预测字段）
- 需要新增第三方依赖
- 需要修改数据契约
- 需要绕过任何红线
- 测试失败但你认为是测试写错了

### 8.8 区分事实、推断、未知

写文档与注释时，明确标注：

```markdown
- 事实：车辆采集时间为毫秒时间戳（数据契约 §2）
- 推断：新字段可能是折线（未见解析代码）
- 未知：新增字段的语义与单位
```

**推断不得写成事实。** 这条同样适用于提交说明、PR 描述与 Issue 回复。

---

## 9. 贡献流程与决策记录

### 9.1 PR 工作流

```bash
git fetch origin
git switch -c feat/<scope>-<desc> origin/main
# 修改、提交
git push -u origin feat/<scope>-<desc>
gh pr create --draft --base main
```

PR 要求、人类负责人制度与评审清单见 [CONTRIBUTING.md](CONTRIBUTING.md) §8。

**每个 PR 必须有一个人对完整改动负责**，包括由 AI 生成的所有论断。AI 代理不得代填就绪声明，也不得代人类确认评审。

### 9.2 Agent Notes（决策记录）

非平凡变更必须新增或更新 `docs/ai/notes/implemented/` 下的记录。完整规则见 [docs/ai/notes/README.md](docs/ai/notes/README.md)。

- **分类**：`feature` / `bug-fix` / `simplification` / `architecture` / `process` / `testing`
- **路径**：`docs/ai/notes/implemented/<分类>/yyyy-mm-dd-topic-title.md`
- **格式**：

  ```markdown
  # Agent Note: <标题>

  Status: implemented

  ## Problem
  ## Decision
  ## Alternatives considered
  ## Consequences
  ```

- **什么算非平凡**：改变分层或依赖方向、改变数据契约、改变测试策略、新增或替换第三方依赖、影响多个模块。
- **什么不算**：纯格式化、错别字、单个文件内的小重构。

### 9.3 失败即关闭

如果以下任一在合并前仍未解决，**不合并、不启用、不打包**：

- 是否属于本项目范围
- 数据来源的合法性与授权
- 副作用（网络、磁盘、权限、电量）是否被完整说明
- 验证是否足以证明它工作

把未知**写清楚**，不要写成「没有」。CI 通过、实现完整、上游流行、维护者沉默，都**不构成**范围批准。见 [CONTRIBUTING.md](CONTRIBUTING.md) §3.3。

---

## 10. 安全模型

完整版见 [SECURITY.md](SECURITY.md)。关键规则：

- **端点不明文**：字节分片 XOR 存储，运行时拼装（[ADR-0011](docs/adr/0011-endpoint-protection.md)）
- **证书固定**：规划中的 L3，当前未实现
- **限流**：单 IP 保守并发，429 进入冷却期，指数退避
- **错误脱敏**：`Failure.raw` 展示前过 `redact()`
- **日志脱敏**：不输出 URL、token、完整坐标
- **密钥不入库**：地图 key 只在本地 `config/*.json`，静态包签名私钥不得分发；Android 发布 keystore 放在仓库外，`app/android/key.properties` 不入库
- **静态包签名**：Ed25519，客户端验签后才加载

---

## 11. CI/CD

| Workflow | 职责 | 失败条件 |
|---|---|---|
| `ci.yml` / `dart` | 格式化、`flutter analyze`、`flutter test` | 任一非零退出 |
| `ci.yml` / `layering` | 依赖方向断言（R3） | grep 有命中 |
| `ci.yml` / `redline` | `app/lib` 无完整域名、URL 字面量和上游脚本名；`pipeline/` 仅含 README；无真实 `config/*.json`（R1、R5） | 任一命中（测试 URL 为告警） |
| `ci.yml` / `signature` | PR 中每个提交都有可验证的 GPG / SSH 签名（§7.4） | 存在未签名或签名损坏的提交 |
| `ci.yml` / `staticpack` | 客户端实包验签、校验摘要、导入和统计读出 | 任一测试失败 |
| `ci.yml` / `docs` | 必需文档与首页本地插图、图片检查离线回归、ADR 数量 ≥14、编号连续、相对链接、Agent Note 格式、`ci.yml` 结构自检 | 缺失或格式不符 |

**公开范围**：忽略规则不会移除已经跟踪的文件。发布前先核对实际文件清单，不能等 CI 报错后才排除私有文件。

完整门禁清单见 [CONTRIBUTING.md](CONTRIBUTING.md) §7.1。

---

## 12. 故障排查

| 现象 | 原因 | 处理 |
|---|---|---|
| `flutter analyze` 报未生成代码 | 忘了跑 `build_runner` | `dart run build_runner build --delete-conflicting-outputs` |
| 地图空白 | 缺 `TIANDITU_KEY` 或配额用尽 | 检查 `config/dev.json` |
| `dart format` 与 CI 结果不一致 | 漏了 `--line-length 100` | 见 §5.3 |
| 测试偶发失败 | 可能访问了真实网络 | 见 R4，改用 fixture |
| 静态包加载失败 | 签名校验不通过 | 用[内置包测试](pipeline/README.md)核对 manifest、文件摘要与客户端内置公钥 |
| 在线检查更新显示「未配置更新源」 | 未传 `PACK_MANIFEST_URL` 或值非 HTTPS | 在 `config/dev.json` / `prod.json` 配置合法 HTTPS 索引地址后重新构建 |
| 真机覆盖安装报 `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | 新旧 APK 签名证书不同（如 debug 签名换正式签名） | 必须先确认用户接受清空收藏与偏好后再卸载旧包，不得盲目卸载 |
| `flutter test` 报 `Building native assets failed`（`sqlite3` hook） | 直连 GitHub 下载预编译 `sqlite3.x64.windows.dll` 超时 | 使用本机已有 `sqlite3.dll` 的 hook `source: system` 配置或已缓存的 hook 产物 |
| 卸载重装后「附近」提示需要定位权限（权限已授予） | 手机系统「位置信息」总开关未开 | 区分应用权限与系统定位总开关（错误码 `LOCATION_SERVICE_DISABLED`） |

---

## 13. 参考文档

| 文档 | 路径 |
|---|---|
| 人类贡献指南 | [CONTRIBUTING.md](CONTRIBUTING.md) |
| 产品定义与边界 | [docs/PRODUCT.md](docs/PRODUCT.md) |
| 分层架构 | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| 数据契约 | [docs/DATA-CONTRACT.md](docs/DATA-CONTRACT.md) |
| 错误模型 | [docs/ERRORS.md](docs/ERRORS.md) |
| ETA 算法与置信度 | [docs/ETA.md](docs/ETA.md) |
| 地图与坐标 | [docs/MAP.md](docs/MAP.md) |
| 术语表 | [docs/GLOSSARY.md](docs/GLOSSARY.md) |
| 路线图 | [docs/ROADMAP.md](docs/ROADMAP.md) |
| 代码约定 | [docs/ai/CONVENTIONS.md](docs/ai/CONVENTIONS.md) |
| 路线图 | [docs/ROADMAP.md](docs/ROADMAP.md) |
| 维护记录 | [docs/ai/README.md](docs/ai/README.md) |
| 安全模型 | [SECURITY.md](SECURITY.md) |
| 数据来源与合规 | [ATTRIBUTION.md](ATTRIBUTION.md) |
| 平台支持 | [SUPPORT.md](SUPPORT.md) |
| Android 发布检查单与离线包托管 | [docs/RELEASE.md](docs/RELEASE.md) |
| Release 正式签名建库教程（keytool / Android Studio） | [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md) |
| 架构决策记录 | [docs/adr/](docs/adr/) |
| 第三方参考说明 | [数据来源与归属](ATTRIBUTION.md) · [第三方声明](NOTICE) |

---

**本文档是顶层 AI 入口。** 各层详细约定、上游字段语义、组件层级请参考上表对应文档；架构争议以 ADR 为准。
