<div align="center">

<img src="app/assets/brand_launcher.png" width="76" height="76" alt="问津净途标志">

# 问津净途 · PureTransit

**轻量、纯净、无广告的实时公交查询与多线路对比**
### **目前仅支持【贵州省贵阳市】。**


<p>
  <a href="SUPPORT.md#支持矩阵"><img src="docs/images/readme/android.png" height="23" alt="平台：Android"></a>
  <a href="app/pubspec.yaml"><img src="docs/images/readme/flutter.png" height="23" alt="客户端：Flutter"></a>
  <a href="https://github.com/UNIEPOpep/PureTransit/releases/latest"><img src="https://img.shields.io/github/v/release/UNIEPOpep/PureTransit?logo=github&amp;label=Release" height="23" alt="GitHub 最新正式版"></a>
  <a href="LICENSE"><img src="docs/images/readme/license.png" height="23" alt="许可：BY-NC-SA-NCA 1.0"></a>
</p>

<p align="center">
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-BY--NC--SA--NCA 1.0-blue" alt="License"></a>
  <a href="https://github.com/UNIEPOpep/PureTransit/actions/workflows/ci.yml"><img src="https://github.com/UNIEPOpep/PureTransit/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/UNIEPOpep/PureTransit"><img src="https://img.shields.io/github/stars/UNIEPOpep/PureTransit?style=social" alt="Stars"></a>
  <img src="https://img.shields.io/badge/Flutter-%E2%89%A53.47.9-339933" alt="Flutter">
</p>

[界面预览](#界面预览) · [候车指南](docs/RIDER-GUIDE.md) · [从源码运行](#从源码运行) · [项目文档](docs/README.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/cover-dark.webp">
  <img src="docs/images/readme/cover-light.webp" width="100%" alt="">
</picture>

</div>

## 项目简介

你是否厌倦了公交 APP 满屏乱飞的广告？

你是否误触过闪现突脸的跳转式广告，耽误宝贵的查车时间？

你是否疑惑过“为什么一个查公交的 APP 能占用 1GB 的手机空间"？

问津净途（PureTransit）是一款轻量、纯净、无广告的实时公交查询应用。**仅约 25MB，无广告，1秒级启动，打开就能查车。** 

如果需要换乘，还可以在[地图上对比](docs/images/readme/compare-dark.webp)多条线路的走向和共线段。

[最新发行说明](https://github.com/UNIEPOpep/PureTransit/releases/latest) · [下载 Android 安装包](https://github.com/UNIEPOpep/PureTransit/releases) · [变更日志](CHANGELOG.md)

请在发行列表中选择最近一个附带 `.apk` 的正式版。部分版本只发布源码和说明，安装前请[核对版本与签名](SUPPORT.md#android)。

## 界面预览

<table>
  <tr>
    <td align="center" width="25%"><a href="docs/images/readme/home.webp"><img src="docs/images/readme/home.webp" width="220" alt="首页、收藏与线路对比"></a><br><sub>公交首页</sub></td>
    <td align="center" width="25%"><a href="docs/images/readme/route.webp"><img src="docs/images/readme/route.webp" width="220" alt="线路详情"></a><br><sub>线路详情</sub></td>
    <td align="center" width="25%"><a href="docs/images/readme/map.webp"><img src="docs/images/readme/map.webp" width="220" alt="线路地图，查看在途车辆、候车站和线路区间路况"></a><br><sub>在途车辆</sub></td>
    <td align="center" width="25%"><a href="docs/images/readme/station.webp"><img src="docs/images/readme/station.webp" width="220" alt="站点详情，按到站顺序排列的各路来车"></a><br><sub>站点详情</sub></td>
  </tr>
  <tr>
    <td align="center"><a href="docs/images/readme/search.webp"><img src="docs/images/readme/search.webp" width="220" alt="搜索、展开线路查看两个方向和首末班时间"></a><br><sub>线路搜索</sub></td>
    <td align="center"><a href="docs/images/readme/settings.webp"><img src="docs/images/readme/settings.webp" width="220" alt="外观、深色地图滤镜与离线数据包版本"></a><br><sub>应用设置</sub></td>
    <td align="center"><a href="docs/images/readme/route-dark.webp"><img src="docs/images/readme/route-dark.webp" width="220" alt="深色模式"></a><br><sub>深色线路</sub></td>
    <td align="center"><a href="docs/images/readme/compare-dark.webp"><img src="docs/images/readme/compare-dark.webp" width="220" alt="深色地图对比，三线路的车辆按线路分色"></a><br><sub>地图对比</sub></td>
  </tr>
</table>

<sub>Android 真机截图 · 2026 年 12 月 27 日 · 点击图片放大。已裁去系统栏并隐去定位距离。各图截取时刻不同，来车信息仅供演示。地图数据 © 天地图。</sub>

## 功能

<table>
  <tr>
    <td width="50%" valign="middle">
      <h3>公交首页</h3>
      <p>从 0.2.0 起，首页下拉也会刷新「出行公告」。全市或与收藏相关的重要、紧急公告会在搜索框下提示，不发系统通知。<a href="docs/RIDER-GUIDE.md#出行公告">了解公告范围与时效</a></p>
      <p>收藏的是<b>线路方向</b>，候车站每次可另选。长按拖动排序，原地松手可置顶、加入对比或取消收藏。</p>
      <p>允许定位后可展开“附近”站点。不开定位，搜线路或站名也能查。</p>
    </td>
    <td width="50%"><a href="docs/images/readme/find.webp"><img src="docs/images/readme/find.webp" width="100%" alt="首页收藏与搜索结果对照"></a></td>
  </tr>
  <tr>
    <td><a href="docs/images/readme/arrive.webp"><img src="docs/images/readme/arrive.webp" width="100%" alt=""></a></td>
    <td valign="middle">
      <h3>线路与站点</h3>
      <p>对照站牌选方向，点站名查看<b>还差几站、预计时间和距离</b>。站序图标出车辆和地铁换乘站。</p>
      <p>站点页可按到站时间或线路号排序。</p>
    </td>
  </tr>
  <tr>
    <td valign="middle">
      <h3>多线路对比</h3>
      <p>在站点页点「选择对比」，或在线路页点「对比」，最多可选 <b>5 个线路方向</b>。</p>
      <p>这次三线对比有 7 个共站、2 段共线。至少两条线停靠就算共站。图中这 4 站，三条线都停。</p>
    </td>
    <td><a href="docs/images/readme/shared.webp"><img src="docs/images/readme/shared.webp" width="100%" alt="三线同向经过紫林庵、瑞金南路（北）、次南门、河滨公园。此后 1 路去新路口，15 路去邮电大楼，16 路去箭道街路口。站序示意，非地理比例。"></a></td>
  </tr>
  <tr>
    <td><a href="docs/images/readme/theme.webp"><img src="docs/images/readme/theme.webp" width="100%" alt="应用可跟随系统或切到浅色、深色；另有三档深色地图滤镜"></a></td>
    <td valign="middle">
      <h3>地图与外观</h3>
      <p>线路地图看车和沿线路况，对比地图按颜色认线路。展开图例可暂时隐藏某条线，无需移除。</p>
      <p>可切换标准和卫星底图。外观可跟随系统，深色模式另有三档地图滤镜。</p>
    </td>
  </tr>
</table>

### 搜索、分析与其他

- **搜索**：输入线路号，展开方向查看首末班；搜站名则从经停线路反查车辆。环线同名站可能出现多次，注意站序。
- **线路分析**：从「线路详情」查看到站分析、历史发车和线路概况。点「查看实时到站」返回原方向和候车站。统计**只反映包内观测**，缺少班次记录时不补画发车表。
- **关于与反馈**：「关于」里可以核对版本和运行环境，点复制不会自动提交。线路页的「反馈」会先确认，再打开浏览器。

[完整候车指南](docs/RIDER-GUIDE.md) · [到站预测的含义](docs/ETA.md) · [常见问题](SUPPORT.md#常见问题)

## 工程结构

```text
app/
├── lib/
│   ├── core/            坐标、限流、脱敏与错误模型
│   ├── domain/          实体、仓储接口、共站与共线段判定
│   ├── data/            上游客户端、Drift 与静态包导入
│   ├── features/        首页、搜索、线路、站点、地图与统计
│   ├── design_system/   主题、线路色板和通用组件
│   └── router/          页面路由与启动重定向
├── assets/staticpack/   随应用分发的签名数据包
└── test/                单元、组件与架构测试
pipeline/                离线数据管道说明（仅 README）
config/                  本地构建配置模板
docs/                    使用指南、数据契约与架构决策
tools/                   文档检查与发布辅助工具
└── announcements/       维护者本机公告编辑器（Node.js 22）
```

项目无后端/服务器，客户端直接查询第三方实时服务。`features` 依赖 `domain` 的接口，由 `data` 提供实现。[离线数据管道](pipeline/README.md)因数据提供方相关要求不予公开，只通过静态包与客户端交接，**运行应用不需要部署后端，也不需要启动采集器**。

[系统架构](docs/ARCHITECTURE.md) · [架构决策](docs/adr/) · [数据契约](docs/DATA-CONTRACT.md) · [界面设计](docs/UI-DESIGN.md)

## 技术栈

| 模块 | 实现 |
| --- | --- |
| 客户端 | Flutter、Dart、Material，中文界面与深浅主题 |
| 状态与路由 | Riverpod、go_router |
| 本地数据 | Drift、SQLite；收藏、对比和偏好保存在设备上 |
| 地图与定位 | flutter_map、天地图、geolocator；内部统一使用 GCJ-02 |
| 实时查询 | Dio、请求限流与轮询调度；到站预测由上游提供 |
| 离线数据 | JSON、Ed25519 签名与 SHA-256 文件校验 |

依赖版本见 [pubspec.yaml](app/pubspec.yaml) 和 [pubspec.lock](app/pubspec.lock)。

## 构建与运行

### 环境要求

准备 Android SDK、JDK 17、Flutter 和一台 Android 设备或模拟器。Dart 需满足 `^3.13.0`，项目使用过的组合为 Flutter `3.47.9` / Dart `3.13.7`。只运行客户端无需 Python。

### 从源码运行

**1. 在仓库根目录创建本机配置。** 已有配置无需覆盖，按终端任选一条：

```powershell
# PowerShell
if (!(Test-Path config/dev.json)) { Copy-Item config/dev.example.json config/dev.json }
```

```sh
# macOS / Linux
test -f config/dev.json || cp config/dev.example.json config/dev.json
```

**2. 填写地图配置。** 按[示例配置](config/dev.example.json)设置自己的 `TIANDITU_KEY`。更新源和全图路况均可留空，详见[地图与数据配置](#地图与数据配置)。不要提交本机配置。

**3. 连接设备，在同一终端执行：**

```sh
cd app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run --dart-define-from-file=../config/dev.json
```

<details>
<summary><b>常用命令：本地缓存、代码检查和调试 APK</b></summary>

若依赖缓存已放在工作区的 `.dsh-tmp/pubcache`，在进入 `app/` 前，从仓库根目录执行：

```powershell
$env:PUB_CACHE = (Resolve-Path '.dsh-tmp/pubcache').Path
```

依赖安装和代码生成完成后，在 `app/` 下执行：

```sh
dart format --output=none --set-exit-if-changed lib test --line-length 100
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=../config/dev.json
```

调试包位于 `app/build/app/outputs/flutter-apk/app-debug.apk`。测试使用本地样例，不请求真实公交服务。详见[环境与测试要求](CONTRIBUTING.md#5-本地环境)。

</details>


<details>
<summary><b>发布构建与签名</b></summary>

正式构建使用独立配置、正式签名和按版本保存的混淆符号。未配置正式签名不会回退到调试签名。调试包不能直接覆盖签名不同的正式包；卸载前请注意，本机收藏和设置不会自动恢复。

[Android 发布检查单](docs/RELEASE.md) · [正式签名建库教程](docs/RELEASE_SIGNING.md)

</details>


## 地图与数据配置

- **出行公告**：`ANNOUNCEMENT_PUBLIC_KEY` 填公告专用 Ed25519 公钥（32 字节原始公钥的标准 Base64）。留空时不请求公告，不影响查车。启用后优先读取项目分发站；失败时，若 `PACK_MANIFEST_URL` 指向另一有效 HTTPS 源，则尝试同源的公告副本。签名私钥和上传凭据仅供[本机编辑器](tools/announcements/README.md)使用，不放入客户端配置。

- **底图**：`TIANDITU_KEY` 填天地图浏览器端密钥。缺少有效密钥时，标准和卫星底图无法正常加载。
- **全图路况**：仅在取得兼容图源授权后，配套填写 `TRAFFIC_TILE_TEMPLATE` 和 `TRAFFIC_TILE_CREDIT`。留空时显示「未接入」，不影响已有的线路区间路况。
- **离线包更新**：`PACK_MANIFEST_URL` 填版本索引的 HTTPS 地址。留空时「检查更新」禁用，不请求远端索引。

地图密钥会进入安装包，不能当作可保密的服务端凭证。不要把密码、政府开放数据凭据或签名私钥编进客户端。见[天地图接入](docs/MAP.md#53-key-管理)。

### 实时查询与离线包

- **实时车辆、到站预测**需要联网。线路区间色带不代表全城路况，车标在两次更新之间平滑移动也不等于收到了一次新定位。
- **线路、站序和历史统计**来自签名静态包。内置 `2026.12.26` 版收录 **383 条线路、692 个线路方向**。包版本不一定是观测日期；本包历史样本只覆盖 **2026 年 12 月 9 日**，观测到的车号数不等于实际配车数。
- **在线更新**：从 0.1.2 起，配置更新源后默认在首页就绪或返回前台时检查，每 24 小时最多自动尝试一次。有新版会自动下载、验签并导入，可能使用移动流量。可在「设置 → 离线数据包」关闭自动更新或手动检查，导入失败保留旧包。这一开关不控制应用安装包。


<details>
<summary><b>维护者：校验内置包</b></summary>

完成依赖安装和代码生成后，在 `app/` 下执行[内置包测试](pipeline/README.md#校验内置包)：

```sh
flutter test test/data/staticpack/builtin_pack_real_stats_test.dart
```

签名验证文件的来源和完整性，不授予数据再分发权。详见[静态包格式](docs/adr/0010-static-pack-format.md)与[内置包和更新流程](docs/adr/0013-builtin-static-pack.md)。

</details>


## 其他平台

Android 是当前持续开发和真机验证的平台。

iOS 工程仅供参考，尚未验证构建与运行；

HarmonyOS 需要额外适配，目前不提供安装包。

详见[平台支持矩阵](SUPPORT.md#支持矩阵)。

## 免责声明与隐私

问津净途是个人独立项目，与第三方数据服务商、公交运营企业及相关政府主管部门无隶属、合作或授权关系。

实时信息来自第三方只读接口，预测可能延迟或缺失，请以现场站牌和运营方公告为准。共站与共线段仅供对照，不提供换乘路径规划。

本项目不提供账号云同步。收藏、对比和偏好保存在本机未加密数据库，Android 云备份已关闭，卸载或清除存储会丢失这些内容。公交查询和地图请求仍会访问第三方服务，可能透露查询目标或所在区域。

[数据与隐私](PRIVACY.md) · [数据来源与归属](ATTRIBUTION.md) · [安全问题请私下报告](SECURITY.md)

## 致谢

感谢 [BusFleetTracker-GuiYang-Public-Transit](https://github.com/mage802/BusFleetTracker-GuiYang-Public-Transit) 提供的协议参考，以及 Flutter、flutter_map、Riverpod 和 Drift 等项目的维护者。

感谢 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) 提供的开源、强大、易用的 Harness。

感谢 GPT-6.2-Sol & GPT-6.3-Astra 防御龙、DeepSeek-V4.1-Flash-1017 大肥鱼参与开发。~~虽然大肥鱼白费我很多Tokens还只能让防御龙来擦屁股~~ 你能见到的本文和其它文档中浓浓的防御味就出自防御龙之手。

地图数据 © 天地图

第三方材料的权利与许可见 [NOTICE](NOTICE)。

## 许可证

本项目有权许可的代码与文档采用

[BY-NC-SA-NCA 1.0](LICENSE)（[Attribution - NonCommercial - ShareAlike - NO CLAUDE AND ANTHROPIC License v1.0](https://github.com/UNIEPOpep/by-nc-sa-no-claude-anthropic/blob/v1.0/LICENSE)）。

**须署名、限非商业性使用、改编作品按相同方式共享。Anthropic 等被排除主体不获授权；严禁使用 Claude、Claude Code 等受限系统处理受约束材料。**

这是独立限制性许可，不是标准 CC 许可或 OSI 开源许可证。使用自动化工具前请核对实际处理及回退路径，适用范围、限制和法定例外以 [LICENSE](LICENSE) 第 2–5、7 条为准。

第三方组件及参考实现保留各自许可；本项目不授予第三方接口访问权、地图使用权或数据再分发权。

## 参与贡献

本项目欢迎 Issue、PR 及其它形式的贡献。

欢迎您接手 iOS、Harmony OS 的维护，请先查看[各平台说明](SUPPORT.md#各平台说明)。

参与贡献前请先阅读[贡献指南](CONTRIBUTING.md)。

## 相关链接

- **使用与反馈**：[候车指南](docs/RIDER-GUIDE.md) · [常见问题](SUPPORT.md#常见问题) · [反馈问题](SUPPORT.md#反馈问题)
- **进度与协作**：[产品定义](docs/PRODUCT.md) · [路线图](docs/ROADMAP.md) · [变更日志](CHANGELOG.md) · [贡献指南](CONTRIBUTING.md) · [行为准则](CODE_OF_CONDUCT.md)
