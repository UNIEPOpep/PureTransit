# 问津净途 · Android 发布检查单

> 面向维护者的上线前逐项核对清单。CI（`.github/workflows/ci.yml`）只检查源码与提交，**不产出发布 APK，也不校验 Android 发布签名**。
> 本文中的「已通过」必须指**本次正式签名产物**的实测；拿调试证书重签的测试包验证只证明代码与包结构，不证明正式签名与覆盖升级链路。

## 1. 发布前硬门禁（任一未满足则不发布）

| 项 | 检查方法 | 阻断条件 |
|---|---|---|
| 源码门禁 | `dart format --output=none --set-exit-if-changed lib test --line-length 100`（`app/`） | 非零退出 |
| 静态分析 | `flutter analyze`（`app/`） | 任何 error / warning |
| 单元与 Widget 测试 | `flutter test --coverage`（`app/`） | 非全绿；测试访问真实网络 |
| 行覆盖率下限 | 统计 `app/coverage/lcov.info` | `core/` < 90%，`domain/` < 80%（`CONTRIBUTING.md` §10） |
| 分层与红线 | CI `layering` / `redline`（或本地同正则） | `app/lib` 出现完整域名、URL 字面量、上游脚本名，或跨层 import |
| 公开范围 | 在拟发布的干净副本中运行 `python tools/check_public.py --pipeline` | `pipeline/` 中除说明外还有其它内容，或说明缺失 |
| 内置静态包 | `flutter test test/data/staticpack/builtin_pack_real_stats_test.dart`（`app/`） | 验签、摘要校验、导入或统计测试失败 |
| 提交签名 | CI `signature` job / GitHub API `commit.verification.verified` | 任一合入提交未验证通过 |

`build_runner` 生成后若本地 `dart format` 版本把 `app/lib/data/local/app_database.g.dart` 重排成非 100 列格式，先对该生成文件按 100 列格式化再跑格式门禁，保证本地与 CI 命令一致。

## 应用版本与更新清单

应用、出行公告和离线数据包分别发布。[首页](../README.md)的 Release 徽章根据 [GitHub Latest Release](https://github.com/UNIEPOpep/PureTransit/releases/latest) 自动更新，可能有短暂缓存。徽章不读取开发分支版本，也不检查是否存在 APK。只发布源码和说明时，请在发行页明确标注不提供安装包，不要更新主站的 APK 清单。以下步骤用于附带 APK 的正式发行。

本版使用 `0.2.1`、Android 版本码 `5` 和标签 `v0.2.1`。[本版发行说明](RELEASE-0.2.1.md)列出了最终签名包的大小、文件摘要和证书指纹。发布前请逐项比对：同版本重打的文件名和大小可能完全相同，不能代替 SHA-256 核对。若更换附件，须重新验签、核对摘要并同步更新发行说明和下载清单。

在 GitHub 创建正式发行时，确认标签所指提交包含本版变更。上传验收过的 APK，勿勾选预发布，选择 **Set as the latest release**。发布后核对 [Latest 入口](https://github.com/UNIEPOpep/PureTransit/releases/latest) 指向本版，并检查附件名称和摘要；徽章缓存刷新后会跟随该入口。

后续同时递增三段版本名与平台版本码，同步 `app/pubspec.yaml`、`app/lib/core/app_info.dart` 和 `app/android/app/build.gradle.kts`，不要给新版本名加构建后缀。首版 `v0.1.0+1` 的历史标签和附件不改。

1. 按下文验证**正式签名的 ARM64 APK**、版本名、版本码、包名、签名证书、覆盖升级和对齐。正式附件须小于 30,000,000 字节，命名为 `puretransit-release-v0.2.1.apk`，放在仓库外的空分发目录。仅对核验过的最终文件生成清单。例如在仓库根执行：

   ```bash
   python tools/prepare_app_update.py ../dist/puretransit-release-v0.2.1.apk --version 0.2.1 --notes "修复部分 Android 设备误报安装包不完整的问题。若旧版仍提示重新下载，请从正式发行页下载 APK 直接覆盖安装，无需卸载。" --output ../dist/latest.json
   ```

   工具只写新文件，不签名、不上传、不替代 APK 验签。输出 UTF-8 对象：`version` 为三段数字字符串，`size` 为 APK 实际字节数，`sha256` 为 64 位十六进制，`notes` 为可选纯文本（最多 600 字符）。不要上传示例摘要或给清单添加可执行下载地址。
2. 在项目 HTTPS 分发站的 `/app/` 下提供该文件，路径为 `/app/puretransit-release-v0.2.1.apk`；GitHub 同名正式标签挂载逐字节相同的附件。确认 GitHub 正式发行有对应 APK、正确的 `size` 和 `digest`，不要选草稿、预发布或数据包附件。
3. 确认两个来源都能下载且摘要相同，**最后**更新主站 `/app/latest.json`，设 JSON 类型和短缓存或重新验证。主站直接返回 200，不依赖网页或跳转；应用清单上限 1 MiB，APK 上限 256 MiB。清单勿覆盖离线包索引。未上线前不得声称双源已实测。
4. 从同证书旧版本验证前台检查、取消、同版切源、授权拒绝与恢复、系统安装确认和收藏保留。**执行校验的是发起升级的版本**：0.1.0 没有更新入口，0.1.1 和 0.2.0 在部分设备上会误判缓存路径，遇到反复重新下载时请[手动覆盖](RIDER-GUIDE.md#更新应用)。验证本次修复时，须从包含修复的版本发起更新，目标为同证书、更高版本码的 APK，安装后重启并回读版本。不得以卸载、清数据或调试签名覆盖正式版来代替升级验收。

缓存路径回归：使用单独的 Android 模拟器，不连接装有正式版的设备。在 `app/` 完成依赖、生成代码和调试构建后，于 `app/android/` 执行 `./gradlew :app:connectedDebugAndroidTest`（Windows 用 `gradlew.bat`）运行 [AppUpdateCacheTest](../app/android/app/src/androidTest/kotlin/com/puretransit/app/AppUpdateCacheTest.kt)。确认系统缓存根别名可用、更新目录链接被拒绝、目录不可用时能返回错误。另用同签升级包验证 APK 文件链接被拒绝，普通文件能进入系统确认；调试测试不替代正式签名验收。

## 出行公告分发检查

- 核对来源、分发权和[编辑器说明](../tools/announcements/README.md)。客户端仅配置 `ANNOUNCEMENT_PUBLIC_KEY` 公钥，未配置的构建不联网。不得将签名私钥或两个存储桶的凭据放进构建参数、客户端或公开附件。
- 核对 R2 主域名及 `PACK_MANIFEST_URL` 同源 OSS 备站的 `/announcements/latest.json`，确保两端都有可验签、序号相同、逐字节一致的快照。无公告时使用已签名的空数组。不要覆盖应用清单或离线索引。
- 在 `tools/announcements/` 执行 `npm ci --ignore-scripts` 和 `npm test`。日常运行 `npm start`，确认终端报告已启动后打开 `http://127.0.0.1:41735/`。密钥和上传配置只从仓库外的专用目录读取，见[一次性配置](../tools/announcements/README.md#发布前准备)。
- 模拟测试不能代替生产验收。核对两端回读和公网缓存，验证冷启动、首页下拉、公告中心刷新、断网、主源失败、已读后更正和撤回。用一条没有原文链接的样例检查预览和详情，确保不显示无效复制入口。只有备站更新时必须补传主站。确认无通知权限或后台接收。

## 1.1 离线数据包托管与版本清单格式（阶段二）

- 离线包目录 `app/assets/staticpack/v1/` 直接原样上传到对象存储的 `/v1/` 前缀（`manifest.json`、`routes.json`、`stops.json`、`stats/*.json` 等保持相对结构不变），再在同桶或同前缀放一个 `latest.json`（内容就是喂给 `PACK_MANIFEST_URL` 的索引）：
  ```json
  {"version":"2026.12.26","manifestUrl":"https://你的自定义域名/v1/manifest.json"}
  ```
- 客户端先拉 `latest.json` 比对版本，再拉 `manifest.json` **先验 Ed25519 签名**，通过后下载其余文件并复用 `PackInstaller` 逐文件验 SHA-256 与事务导入；失败保留旧包。
  - 索引与包文件地址要求：必须是 HTTPS 且最终请求返回 **HTTP 200**（`remote_pack_updater.dart` 只把 200 判为成功，最多跟随 3 次跳转；单文件上限 32 MB、整包上限 64 MB、单次连接/读取超时 20 秒）。`manifestUrl` 支持绝对 URL 或相对索引地址解析出的路径。
  - 0.1.2 起配置后默认在首屏就绪或恢复前台时自动检查、下载并安装更高版本，每 24 小时至多自动尝试一次，失败也计入间隔。验收独立开关、重启限频、手动检查、索引与已签名版本不一致时拒绝导入。
- **一键生成上传目录与 `latest.json`（纯本地脚本，不联网、不需要对象存储密钥）**：`python tools/prepare_pack_upload.py --public-base-url https://你的分发域名`（若 `latest.json` 放在桶根 `v1/` 同级目录，也可不传 `--public-base-url` 生成相对路径 `manifestUrl`，客户端会自动按 `latest.json` 所在地址解析）。默认输出到 `.dsh-tmp/pack-upload/`（已被 `.gitignore` 忽略），其中的 `upload_manifest.json` 列出每个文件的桶内 key、Content-Type、Cache-Control 和**上传顺序（`latest.json` 必须最后传）**。改传子目录加 `--prefix mypack`。
- 对象存储注意：**腾讯云 COS 2024-01-01 后创建的桶用默认域名不支持下载 apk/ipa**；**阿里云 OSS 2025-03-20 后新用户大陆地域默认外网域名收紧直链分发**；大陆地域绑定自定义域名必须 ICP 备案。想免备案可用**中国香港地域桶 + 绑定自定义域名（不套中国大陆 CDN 节点）**，并关闭桶的公共列举。

## 2. 版本号、配置与密钥

以已通过检查的客户端提交为构建基线。构建机可以通过 `--dart-define-from-file` 指向受控配置文件；下文以构建环境中的相对路径为例。仅在正式构建环境提供签名配置，不要在日常开发目录长期保留发布凭据。
发布时记录提交号、应用版本、内置包版本及每个附件的 SHA-256。APK 和压缩包作为发布附件分发，不加入源码提交。

1. **版本号**：首版 `0.1.0+1` 对应 `versionName=0.1.0`、`versionCode=1`。从 0.1.1 起构建清单只写三段版本名，Android 版本码在 Gradle 中独立递增，见[应用版本与更新清单](#应用版本与更新清单)。
2. **发布配置 `config/prod.json`**：仓库当前没有提交该文件（也不应提交，`/config/**/*.json` 已被 `.gitignore` 忽略）。从 `config/dev.example.json` 复制并在本地创建 `config/prod.json`，字段含义：
   - `TIANDITU_KEY`：发布专用天地图浏览器端 key（**可提取凭据**，不是秘密，见 `docs/MAP.md` §5.3）；
   - `TRAFFIC_TILE_TEMPLATE` / `TRAFFIC_TILE_CREDIT`：可选路况图层，未获准授权则留空；
   - `PACK_MANIFEST_URL`：可选远端离线包版本清单索引地址（HTTPS，JSON 形如 `{"version":"2026.12.26","manifestUrl":"https://自定义域名/v1/manifest.json"}`），留空时设置页「检查更新」禁用、状态显示「未配置更新源」；托管域名与对象存储选择见上文 §1.1 与下文「隐私与合规要点」；
   - `ANNOUNCEMENT_PUBLIC_KEY`：公告专用的 32 字节原始 Ed25519 公钥，以标准 Base64 编码。留空不请求公告；备用站仅复用 `PACK_MANIFEST_URL` 的有效 HTTPS 主机和端口。不得复用离线包公钥或填写私钥。
   - 上游端点不是 `--dart-define-from-file` 读取的键，不要手改端点配置生成物。
3. **Android 发布签名**（超详细双路径教程见 [docs/RELEASE_SIGNING.md](RELEASE_SIGNING.md)）：
   - 默认读取 `app/android/key.properties`；发布机也可仅在本次构建进程中以 `PURETRANSIT_SIGNING_PROPERTIES` 指定已受控的外部配置文件绝对路径。显式路径无效会停止构建，未指定且默认配置不存在时产物未签名，不能直接安装。不要将真实路径或签名字段放进 Dart 构建参数。
   - 正式签名需维护者自行准备 JKS/keystore（keystore 文件本身放在仓库目录**之外**），创建已被 Git 忽略的 `app/android/key.properties`（UTF-8 无 BOM），含四项：`storeFile`、`storePassword`、`keyAlias`、`keyPassword`。`storeFile` 相对签名配置文件所在目录解析，建议写正斜杠绝对路径；密码不加引号、行尾不留空格。
   - `key.properties`、keystore 文件、密钥库口令不得进入聊天、日志、截图或仓库。代理不代建、不持有签名密钥。
4. **混淆符号备份**：每次发布用独立目录保存 `--split-debug-info` 符号文件并离线私密备份。`.gitignore` 忽略 `.dsh-tmp/` 只是不提交，**不等于已备份**；清理 `.dsh-tmp/` 前先把当版符号复制到安全位置，否则线上混淆堆栈无法还原。

## 3. 正式构建命令（从 `app/` 执行）

```bash
flutter build apk --release --target-platform android-arm64 \
  --dart-define-from-file=../config/prod.json \
  --obfuscate \
  --split-debug-info=../.dsh-tmp/flutter-symbols/<发布版本标识>
```

默认交付与首版一致的 ARM64 单架构 APK，仅支持具备 `arm64-v8a` 的设备。不要省略 `--target-platform android-arm64`：Flutter 默认会打入三套应用和引擎。清单生成工具检查应用、引擎和 SQLite 库的实际架构，并执行[包体预算](ARCHITECTURE.md#7-性能预算)（小于 30,000,000 字节）。更改支持范围需另行确认。

## 4. 正式产物的离线核验（不要跳）

设 `APK=app/build/app/outputs/flutter-apk/app-release.apk`：

1. **签名证书核对**：用 `apksigner verify --print-certs "$APK"` 确认退出码 0。首版核对维护者留存的正式证书 SHA-256 与[签名记录](../CHANGELOG.md)；后续还要与上一正式版完全一致（换证书会导致老用户无法直接覆盖升级）。
2. **16 KB 页对齐**：用 `zipalign -c -P 16 -v 4 "$APK"` 确认 `Verification successful`。
3. **合并后 Manifest**：`aapt dump xmltree "$APK" AndroidManifest.xml` 检查：
   - 包名 `com.puretransit.app`、`versionCode`、`versionName` 符合本次发布；
   - `android:allowBackup` 为 `0x0`（false）：本地收藏/对比/偏好存于未加密 SQLite，禁止 Auto Backup 上传到云端或跨机恢复；
   - 存在 `INTERNET`、`ACCESS_COARSE_LOCATION`、`ACCESS_FINE_LOCATION`；不存在 `ACCESS_BACKGROUND_LOCATION` 与 `usesCleartextTraffic=true`。
4. **包内敏感信息扫描**：
   - 不得包含 `assets/flutter_assets/...` 下的 `dev.json` / `prod.json` 或 `key.properties`；
   - 不得包含 Ed25519 私钥文件或口令字符串；
   - 上游主机和路径的明文字节不应直接出现在 `libapp.so`（XOR 分片生效）；`TIANDITU_KEY` 字节出现在 `libapp.so` 属预期行为，不可据此宣称 key 保密。
5. **Dart 混淆与第三方许可**：`libapp.so` 中 `StartupLoadingPage` 等业务类名已被混淆；APK 内存在 `assets/flutter_assets/NOTICES.Z`，应用内「关于 → 开源许可证」可正常打开并浏览许可证条目。

## 5. 真机验收（最终正式签名包）

MVP 0.1.0 是首个 Android 发行版，先验证全新安装；后续版本还须在**安装过上一正式版的真机**上做覆盖升级（不卸载、不清数据）。

1. 全新安装用未装过该应用的设备执行 `adb install --no-incremental "$APK"`；覆盖升级执行 `adb install -r --no-incremental "$APK"`。两者均须输出 `Success`。升级后核对 `firstInstallTime` 不变、版本号更新，收藏与偏好保留。
2. 冷启动连续测 4–5 次 `am start -W -n com.puretransit.app/.MainActivity`，记录 `TotalTime`，核对产品目标 `< 1.5s`（`docs/PRODUCT.md`）。注意：用 `dev.json` 测试时首屏即达，不代表用 `prod.json` 全新安装时的首次静态包导入耗时；首次安装首跑也要单独计时一次。
3. 肉眼核对启动画面：系统启动底色与首页背景一致，无「大图标跳小图标」闪变（ADB `screencap` 可能抓不到系统 SplashScreen 窗口，不能代替肉眼）。
4. 核心链路：收藏线路的增删、置顶与重启保留；搜索 `248`（及新线 `611`）并进入实时到站；线路详情「地图」「对比」；「关于」页打开开源许可证与 GitHub 入口；「设置 → 离线数据包」显示当前版本与方向数，配置了 `PACK_MANIFEST_URL` 时「检查更新」可点击并能返回明确状态。
   - 注意：要测通「在线下载并替换」分支，需让远端 `latest.json` 的 `version` **严格大于**手机当前生效包版本（同版本只会返回「最新」，不会下载文件）。验证完成后检查新包导入且收藏/对比/偏好未丢失。
5. 外观与无障碍：系统深色模式（或应用内设置深色）首屏背景为深色；开启「移除动画」后启动等待页无站点行进动画。
6. 日志检查：`adb logcat` 中无 `FATAL EXCEPTION`、无 `Unhandled Exception`、无带完整 URL 或 token 的日志输出。

## 6. 数据与权限变更声明

- 本地数据库（Drift）未加密，保存收藏、对比条目、界面偏好和最近观测增量；应用无自建后端。
- `android:allowBackup="false"` 的取舍：保护本机偏好与行程意图不被云端备份或跨机恢复到不兼容环境，代价是**卸载或清数据会永久丢失收藏与设置**，换机不会自动迁移。此取舍已写入 `PRIVACY.md`，不要改成「收藏会自动云同步」之类的误导文案。
- 车辆状态、实时数据可用性与车号的语义仍以[数据契约](DATA-CONTRACT.md#车辆实时位置)为准，发布前若改过协议解析须确认文档先行更新（R8）。
