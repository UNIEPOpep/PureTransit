# 问津净途 · PureTransit 变更日志

本文件记录本项目的所有重要变更。
格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，
版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## 0.2.2 · 出行公告改版

[发行说明与安装包校验信息](docs/RELEASE-0.2.2.md) · Android ARM64，版本码 `6`。

- **公告中心**：按生效状态分组，卡片展示有效时间、重要程度、未读标记和受影响线路；支持下拉刷新。
- **公告详情**：先读正文，突出原文中的时刻，再按双向、单向和站台查看影响范围。长清单可展开、收起；原文链接改为按需复制。

## 0.2.1 · 应用更新修复

[发行说明与安装包校验信息](docs/RELEASE-0.2.1.md) · Android ARM64，版本码 `5`。

- **Android 应用更新**：修复部分设备把已完整下载的安装包误判为已变更的问题。若旧版反复提示重新下载，请按[手动覆盖指引](docs/RIDER-GUIDE.md#更新应用)升级，不要卸载或清除数据。

## 0.2.0 · 出行公告

[发行说明与安装包校验信息](docs/RELEASE-0.2.0.md) · Android ARM64，版本码 `4`。

- **出行公告**：在首页查阅生效中、即将生效和历史公告。重要或紧急公告按全市范围或本地收藏提示，线路按起终点显示方向、合并站台按成员匹配。关闭仅针对当次修订。详情保留发布单位和时间，有原文链接时可复制，不据公告改写到站预测。
- **前台同步**：配置公告公钥后，首次进入首页或返回前台时自动检查，间隔至少 15 分钟。首页下拉或在公告中心点「刷新」可立即检查。未读数变化时，关于和设置图标保持右对齐。主源失败才尝试备用源，验签后缓存；不申请通知权限、不做后台推送。
- **维护工具**：新增[本机可视化编辑器](tools/announcements/README.md)，固定使用本机端口 `41735`，从仓库外只读加载发布配置。按起终点选方向，环线补充途经站，原文链接可留空。支持草稿、确认签名、双端回读和失败端补传。

## 0.1.2（2026-12-31）

[GitHub 发行说明](https://github.com/UNIEPOpep/PureTransit/releases/tag/v0.1.2) · 此版本未提供 APK。

- **应用安装**：改用 Android `PackageInstaller` 会话。用户点下载后，客户端验证目标包身份和写入内容，再由系统请求确认。取消后可以重试，系统阻止、存储不足、冲突等情况分别提示。
- **离线数据包**：配置更新源时默认开启自动更新。首页就绪或回到前台时每 24 小时最多自动尝试一次；发现新版会下载、验签、校验并导入，可能使用移动流量。可在设置里独立关闭，仍可手动更新。
- **数据一致性**：拒绝无法比较或与签名清单不一致的版本；导入后同步刷新线路目录、换乘和地铁接驳信息。

## 0.1.1

- **应用更新**：在设置中主动检查，或在应用打开、回到前台时自动检查。默认开启，自动检查每 24 小时最多一次；只提示，不会自行下载安装包。
- **应用内下载**：优先使用项目分发站，不可用时尝试 GitHub 正式发行。支持进度、取消和失败重试；校验通过后交给 Android 系统确认安装。离线数据包仍需手动更新。
- **版本显示**：应用版本名不带构建号，Android 的整数版本码独立递增。首版用户需要先手动覆盖一次，见[候车指南](docs/RIDER-GUIDE.md#更新应用)。

## MVP 0.1.0 发布

问津净途首个 Android 版本（`0.1.0+1`），目前仅支持贵州省贵阳市。

- **查车**：从附近站点、线路搜索或收藏进入，选择方向和候车站，查看车辆位置、剩余站数和预计到站时间。
- **选车**：最多同时对比 5 条线路，在地图上查看共站、共线段和在途车辆。
- **离线查询**：内置 `2026.12.26` 版数据包，收录 383 条线路、692 个线路方向。实时车辆和到站预测仍需联网。

[下载与安装说明](SUPPORT.md#android) · [候车指南](docs/RIDER-GUIDE.md) · [界面预览](README.md#界面预览)

### 2026-12-26 离线包全量更新、在线检查更新与正式签名

- **离线数据包在线检查更新（ADR-0013 阶段二落地）**：新增可选编译期配置 `PACK_MANIFEST_URL`（HTTPS 版本索引地址，未配置或非 HTTPS 时按钮禁用、状态显示「未配置更新源」，不发网络请求）。实现 `RemotePackUpdater`（`app/lib/data/staticpack/remote_pack_updater.dart`）：GET 索引比版本 → 拉 `manifest.json` 先用内置 Ed25519 公钥验签 → 按 `files[]` 下载到内存（单文件 ≤32MB、总量 ≤64MB、仅 HTTP 200）→ 复用 `PackInstaller` 二次验签 + SHA-256 + 单事务导入；失败保留旧包并在设置页如实显示失败原因。同步更新 `PRIVACY.md`、`config/dev.example.json` 与 Agent Note。
- **内置离线包更新至 `2026.12.26`**：线路目录（383 条，新增 `611路`、下线 `V6路` 等）、站表（692 个方向：309 条双向 + 74 条仅单方向）、时刻表（574 张），签名后写入 `app/assets/staticpack/v1/`。
- **正式签名与真机切换**：新增 [Release 签名超详细教程](docs/RELEASE_SIGNING.md)（终端 `keytool` 与 Android Studio 图形界面双路径）。维护者本人创建正式 keystore 与 `app/android/key.properties`、`config/prod.json` 并打出正式签名 APK（RSA 4096，证书 SHA-256 `238afbe19cc20f1837867a1d71a14972f8b20925d5ebb8e41ac30a42641d5154`，v2 签名与 16KB 对齐通过，内置 `2026.12.26` 包）。经用户明确授权卸载原 debug 重签包后，正式签名包已安装到自用真机，冷启动正常、设置页「检查更新」实测连远端 OSS 返回「最新（当前 2026.12.26 版）」。
- **上传目录工具**：新增纯本地脚本 `tools/prepare_pack_upload.py` 及测试，生成可直接上传对象存储的目录、`latest.json` 与含 Content-Type / Cache-Control / 上传顺序的 `upload_manifest.json`。
- **工作区清理与忽略规则**：删除 debug/release 构建产物、`dist/` 历史调试包、旧临时日志与截图、第三方参考工程构建目录及各类缓存（释放约 5.9 GiB）；混淆符号仍在 `.dsh-tmp/flutter-symbols/0.1.0+1/`，Pub 缓存在 `.dsh-tmp/pubcache`。`.gitignore` 补桌面端生成物、testshim 生成物与 `reference/**/build` 等规则。
- **文档同步与许可边界**：同步更正 README、AGENTS、RELEASE、ARCHITECTURE、UI-DESIGN、ROADMAP、PRODUCT、GLOSSARY、ERRORS、pipeline/README 等文档中已过时的「工程标识未迁移」「全零公钥」「未接线」等表述；明确 Android `applicationId` 为 `com.puretransit.app`、`android:allowBackup="false"`、端点保护 L2/L3 未实现。文档保留 `BY-NC-SA-NCA 1.0` 许可要求（含排除 Anthropic / 禁止 Claude Code 处理受约束材料的条款）。
- 客户端门禁（清理重建后实测）：`flutter analyze` 0 issue、`flutter test` **2025 项全过**、文档链接与 Agent Note 检查通过。

### 仓库与文档（早期记录）

- 2026-12-21：本项目有权许可的原创代码与文档从 CC BY-NC-SA 4.0 切换至独立的 [BY-NC-SA-NCA 1.0](LICENSE)，不撤回已合法取得的授权。第三方材料按原条款处理。
- ~~文档统一使用「问津净途 / PureTransit」，工程标识与安装包显示名称尚未迁移~~（2026-12-26 订正：显示名「问津净途」与 Android `namespace`/`applicationId` `com.puretransit.app` 均已迁移并随正式签名包安装到真机）。
- 更新项目首页、乘车指引、数据与隐私说明、贡献流程及反馈模板，区分客户端缺陷与线路数据偏差。
- 增加 GitHub Actions [工作流评审稿](docs/WORKFLOWS.md)，实际启用的检查见 [CI 配置](.github/workflows/ci.yml)。

### 新增

- 项目文档体系：产品、架构、数据契约、ETA、地图、错误模型、路线图、术语表
- 架构决策记录 ADR-0001 ~ ADR-0014（ADR-0013 阶段二在线更新于 2026-12-26 落地）
- AI 代理工作规范（`AGENTS.md`、`docs/ai/CONVENTIONS.md`、`docs/ai/notes/`）
- 贡献指南（`CONTRIBUTING.md`）：贡献范围、失败即关闭、PR 人类负责人制度
- [许可证](LICENSE)与第三方归属（`NOTICE`、`ATTRIBUTION.md`）
- 安全文档（`SECURITY.md`）：端点三层防护与威胁模型
- 平台支持策略（`SUPPORT.md`）：Android 积极支持，iOS/鸿蒙仅源码
- 仓库校验脚本（`tools/check_md_links.py`、`tools/check_agent_notes.py`），接入 CI 的 `docs` job
- 提交签名要求（`CONTRIBUTING.md` §9.1、`AGENTS.md` §7.4）：所有提交必须 GPG 或 SSH 签名
- CI 的 `signature` job：逐个提交调用 GitHub API 校验 `commit.verification.verified`，任一未签名即失败
- 校验脚本 `tools/check_ci_yaml.py`（ci.yml 结构自检）与 `tools/verify_signature_job.sh`（signature job 的 shell 逻辑验证）

### 实现

**`core/`（无依赖层）**

- `core/coord`：GCJ-02 ↔ WGS-84 转换（固定迭代 3 次）与 haversine 距离
- `core/error`：`Failure`（构造器内强制 `redact()`）、`ErrorSpec` 错误码表（现共 36 个；早期记录为 31 个）、严重级别、脱敏规则
- `core/endpoint`：`EndpointVault` 三段字节分片 XOR（L1），`reveal()` 不缓存、未生成抛 `StateError`
- `core/net`：令牌桶 `RateLimiter`（可注入时钟）
- `core/time`：`Clock` / `SystemClock` / `FakeClock`
- `core/log`：分级日志，禁 URL 进日志（R7）

**`domain/`（纯 Dart 层）**

- 实体：`Vehicle`、`RealtimeResult`（三态 sealed）、`Direction`、`Stop`、`Route`、`RouteDirection`、`SharedStop`、`SharedSegment`、`ArrivalEstimate`
- `domain/policies/shared_routes.dart`：站名规范化（剥括号与圈号）+ 50 m 容差共站聚类 + 共线段（种子与延伸两步法）
- `ArrivalEstimate`：三条不变式在工厂内强制（`p10 <= p50 <= p90` 断言、负数钳零、`upstreamRaw` 一致性只记录），`Confidence` 四档与 `presentationOf()` UI 映射（`low` 不显示小数）

**`data/`（实现层）**

- `data/`：实时客户端（限流 → 请求 → 业务校验 → 三态分类 → 解析）、`classify_realtime`、`error_mapper`（上游异常 → `Failure` 的唯一入口）、`dio_form_poster`（唯一 import `dio` 的文件）
- `data/` 线路搜索：`parseLineEntries` 兼容两种响应形态，`routeId` 的整数与字符串都收
- `domain/policies/line_search_filter.dart`：数字型查询走前导 token 相等（`3` 命中 `3路`、不命中 `13路` / `花溪13路`），非数字型走子串；写死 `[0-9]` 不用 `\d`，与 `display_line()` 的 ASCII 语义对齐
- `domain/entities/line_search_result.dart`：`sealed LineSearchResult`，把「0 条」与「查询失败」分成两个分支，不返裸 `List`
- `data/local`：Drift 8 表（时间一律存毫秒整数，缺失一律 nullable）、`app_database.g.dart` 提交入库、`favorites` 唯一索引用 `COALESCE(route_direction, '')` 规避 SQLite 对 NULL 的唯一性失效

**`features/`（UI 层）**

- `features/map`：天地图 WMTS 瓦片（L1）+ 标注层，`mapLatLng` / `geoPointFromMap` 是唯一坐标转换点
- 单线路车辆图层：`VehicleRefreshController`（15 s 轮询、四档数据新鲜度、`StateError` 折成配置问题而非网络错误）
- 多线路：`RouteLayerManager`（稳定配色，撞色第二档用深色变体）、`RouteSelection`（超 5 条抛 `INPUT_TOO_MANY_ROUTES`，不静默丢弃）、站点层 / 线路层 / 共站脉冲层（L2–L4）、线路选择器与图例
- `features/favorites`：收藏列表与取消、`FavoritesController`（读库失败不清空已有列表、切换失败不外抛）、`favorite_labels`、`FavoritesView`（首屏直显下一班 ETA；未发车 / 无预测 / 未关联线路 / 查询失败四种情形文案分开，不合并成「暂无数据」）

**`composition/`（装配，不属第五层）**

- `composition/favorites_composition.dart`：Drift → DAO → 仓储 → 用例 → 控制器的唯一装配点，纯 Dart 不 import `flutter/*`；`MapPage` 收到 `null` 时收藏面板如实显示「尚未接入」，不假装读过库

**测试基建**

- `tools/gen_test_runners.py`：生成纯 Dart 测试 runner（`tools/run_app_tests.sh` 是沙箱内唯一可执行的测试通道，`dart test` / `flutter test` 在当前环境会被子进程限制挡住）
- 16 个纯 Dart 测试文件、423 项断言全绿；另有 23 项需 Flutter 运行时（瓦片层与车辆图层），待真机/桌面环境代跑
- `test/data/local/favorites_dao_test.dart` 需要原生 sqlite3，登记在 `tools/gen_test_runners.py` 的 `NEEDS_SQLITE` 中

### 决策

- ADR-0001：客户端 Flutter（Dart）
- ADR-0002：无运行时后端，客户端直连
- ADR-0003：本地存储 Drift
- ADR-0004：地图用天地图 + flutter_map
- ADR-0005：MVP 数据源为第三方实时服务
- ADR-0006：ETA 先取上游点估计，算法后置
- ADR-0007：坐标系 GCJ-02 为内部标准
- ADR-0008：分层架构 `features / domain / data / core`
- ADR-0009：状态管理 Riverpod
- ADR-0010：静态数据包格式与校验
- ADR-0011：端点不以明文存在，且可远程轮换
- ADR-0012：历史统计用静态包，而非客户端本地累积

---

## 原规划里程碑

下表记录开发时的功能拆分。前五项的主要功能均已纳入 MVP 0.1.0，并非分五次发布。验收进度见[路线图](docs/ROADMAP.md)。

| 原里程碑 | 目标 |
|---|---|
| 0.1.0 | 骨架 + 地图 + 单线路实时车辆 |
| 0.2.0 | 多线路叠加 + 共站高亮 |
| 0.3.0 | 搜索 + 收藏 |
| 0.4.0 | 到站预测（ETA） |
| 0.5.0 | 历史准点率与出勤统计 |
| 1.0.0 | 日常通勤、性能与无障碍验收 |
