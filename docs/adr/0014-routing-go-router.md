# ADR-0014：引入 go_router 作为唯一路由层

- 状态：已采纳
- 日期：2026-12-03
- 决策者：项目作者

---

## 背景

`docs/UI-DESIGN.md` §2 定义了完整的导航结构（首页 / 线路详情 / 站点详情 / 搜索 / 统计 / 设置），
并明确要求以下四条能力，它们都不是「一个 Navigator.push 能搞定」的东西：

1. **URL 可寻址**：`/route/:routeId?dir=&seq=`、`/stop/:stopId`、`/search?q=`。收藏卡、
   分享、通知跳转都要能直接构造目标地址；页面自己拼 push 栈会把「从哪来的」烧死在
   `Navigator` 里。
2. **启动重定向**：§8 第 8 步的验收项里有三种启动状态（旧包可用 / 首次无包 / 数据库打不开），
   其中「首次无包」必须先落到引导页而不是首页。这要求路由层在**第一帧之前**做判断，
   而不是首页 `initState` 里再 `pushReplacement`（那会先闪一下首页）。
3. **参数解析与校验**：`?dir=&seq=` 的非法值（`seq=0`、`dir=sideways`）必须落到明确的
   空态，而不是把 `null` 一路透传到 ETA 请求里。
4. **深层返回栈**：从收藏 → 线路详情 → 站点详情 → 换向，返回要回到正确的层。

当前项目**没有任何路由层**：`app/lib/main.dart` 只有一个 `home:`，页面之间靠
`Navigator.of(context).push(MaterialPageRoute(...))` 手拼（见 `features/map/map_page.dart`）。
随着 §8 第 7 步的页面陆续落地，这种方式会有三个具体问题：URL 无法表达、启动重定向无处安放、
每个页面的参数校验各写一遍。

## 决策

**引入 `go_router`，锁定精确版本 `15.1.2`，作为唯一路由层。** 不再保留手写 `Navigator.push` 路径。

### 版本选择

| 候选 | Flutter 下限 | Dart 下限 | 传递依赖 | 结论 |
|---|---|---|---|---|
| 15.1.2 | ≥ 3.22 | ^3.4.0 | 1 个（`flutter_web_plugins`） | **采纳** |
| 18.1.5（当前最新） | ≥ 3.44 | ^3.12.0 | 4 个 | 否决，见下 |

**决策依据是设计文档的明文约束**：`docs/UI-DESIGN.md` §8 第 3 步写的是

> **引入依赖**：`go_router` 锁精确版本，**确认兼容 Flutter ≥ 3.24** 后写入决策记录。

18.1.5 要求 Flutter ≥ 3.44，**不满足**这条约束。15.1.2 要求 Flutter ≥ 3.22，满足。

**为什么不把「本机是 3.47.9」当作可以选 18.1.5 的理由**：本机版本决定「这次能不能跑」，
设计文档的 ≥3.24 决定「这个 App 声称支持什么」。两者不是一回事。`AGENTS.md` §5.1 与
`docs/UI-DESIGN.md` 都写着 Flutter ≥ 3.24，在没有任何一处被改成 ≥3.44 之前，选一个
要求 3.44 的依赖就是让文档与代码脱节 —— 而 §8 第 3 步恰好把「确认兼容」写成了前置条件。
先按文档选，再谈要不要抬下限；不能因为「反正我自己机器够新」就跳过这一步。

**15.1.2 的附带优势**：它只引入 `flutter_web_plugins`（SDK 自带）一个传递依赖；
18.1.5 会额外拉进 `material_ui`、`cupertino_ui`、`flutter_localizations` 三个
（前两个是 Flutter 3.44 起从 SDK 拆出的官方包）。对只做 Android 单平台的项目，
少三个依赖是实打实的收益。

**如果将来要抬到 18.x**：前提是先把 `docs/UI-DESIGN.md` §8、`AGENTS.md` §5.1、
`CONTRIBUTING.md` 的 Flutter 下限统一改成 ≥3.44，并确认 CI 的 `channel: stable`
（`.github/workflows/ci.yml` 第 18 行，未锁版本）不会解析到 3.44 以下。这是独立变更。

### 为什么是 go_router 而不是别的

- **`Navigator 2.0` 手写**：`RouterDelegate` + `RouteInformationParser` 要自己实现 URL
  解析、深层链接、返回栈同步。代码量是本项目的数倍，且每一处都要自己写测试。
  go_router 正是这层的成熟封装。
- **`auto_route`**：依赖代码生成（本项目已用 build_runner，不是硬伤），但它的强项是
  「按目录自动生成路由表」，而本项目的路由只有 6 条、且每条都要自定义 redirect 与
  参数校验，生成器带来的收益抵不过多一个 code-gen 依赖。
- **`beamer`**：声明式嵌套路由很强，但嵌套深度对 6 个平级页面是过度设计，且社区规模
  与 go_router 差一个量级（出问题时查得到答案也是选型标准）。

### 锁精确版本，不用 `^`

`dart pub add` 默认写 `^x.y.z`，本次写入的 `^15.1.2` 已手动改为 `15.1.2`。本项目 `pubspec.yaml` 的既有约定
就是精确版本（`flutter_riverpod: 3.4.3`、`drift: 2.35.3` …），理由写在那里：上游
接口，行为已在具体版本上验证过，不希望某次 `pub get` 悄悄改行为。路由层同理 ——
go_router 在 14 → 15 之间改过 `redirect` 的返回值语义，这种改动不该由解析器替我们决定。

### 新增的传递依赖

`go_router 15.1.2` 只引入 1 个传递依赖，且来自 Flutter SDK：

| 包 | 来源 | 说明 |
|---|---|---|
| `flutter_web_plugins` | Flutter SDK | Web 平台插件注册，SDK 自带，无版本风险 |

`pub add --dry-run` 的输出里既有包版本零变动。这一点在引入前后都核对过，不是推测。

（对比：18.1.5 会额外拉进 `flutter_localizations`、`material_ui` 1.12.0、`cupertino_ui` 1.1.7。
后两个是 flutter/packages 官方仓库的包，不是可疑第三方 —— 但那三个依赖本轮不需要。）

## 备选方案

- **不引入路由库，继续 `Navigator.push`**。否决：§8 第 8 步的三态启动重定向无处安放；
  `?dir=&seq=` 的校验会散落在每个页面。
- **引入但用 `^15.1.2`**。否决：与本项目既有精确版本约定冲突，且路由语义变更的影响面
  比普通 UI 库大。
- **退到 15.1.2 保 Flutter 3.24**。否决：见「版本选择」。

## 后果

- 新增 1 个直接依赖 + 4 个传递依赖；`pubspec.lock` 相应更新。既有依赖版本零变动。
- `app/lib/` 下将出现 `router/` 层，页面不再自己 `push`。§8 第 6 步（路由骨架）落地时
  统一改造，本轮只做依赖引入，**不动任何现有页面** —— 提前改页面会让「引入依赖」这个
  可回滚的原子动作变成跨多文件的大改。
- **`environment.sdk: ^3.13.0` 与 Flutter ≥3.24 之间没有形式化约束**：`pubspec.yaml` 只
  声明 Dart 下限，Flutter 下限仅存在于 `AGENTS.md` / `docs/UI-DESIGN.md` 的文字里。
  go_router 15.1.2 自身要求 Flutter ≥3.22，与文档一致；但「文档说 3.24」这件事没有被
  `pubspec.yaml` 或 CI 强制。要彻底消除，需在 CI 里显式锁 Flutter 版本，作为独立变更
  （当时 `.github/workflows/ci.yml` 用的是 `channel: stable`，后来已固定 Flutter 3.47.9）。
- **本机验证的局限**：当时 `flutter test` / `flutter analyze` 在沙箱里跑不起来，
  本轮用 shim runner + 进程内 analyzer 代替，两条都过了。
  依赖解析用的是 `dart pub get`（可运行），但没有跑 `flutter build apk` —— 也就是说
  **「能解析、能分析、纯 Dart 测试通过」已验证，「能打 APK」未验证**。
- 沙箱里 `PUB_CACHE` 指向 `.dsh-tmp/pubcache`（AppData 下的真实缓存不可写，`_temp` 目录
  `errno 5`）。`.dsh-tmp/` 已在 `.gitignore` 第 98 行，不进仓库；但 `.dart_tool/package_config.json`
  里的 `rootUri` 因此指向 `.dsh-tmp`，换机器重新 `pub get` 即可恢复。
