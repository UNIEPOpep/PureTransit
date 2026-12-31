# 问津净途 · PureTransit 系统架构

> 版本 1.0 · 最后更新 2026-11-01
> 决策理由见 `adr/`。数据字段见 `DATA-CONTRACT.md`。

---

## 1. 全景

```
┌─────────────────────────────────────────────────────────────┐
│                                              离线数据管道                                                                │
│                                                                                                                          │
│                                       因数据提供方相关要求不予公开                                                       │
│                                      交付物：签名静态包，客户端只读                                                      │
└─────────────────────────────────────────────────────────────┘
                                                    │
                                        静态包（json + manifest）
                                                    │
                                                    ▼
┌─────────────────────────────────────────────────────────────┐
│                                                Flutter 客户端（Android）                                                 │
│                                                                                                                          │
│  ┌───────────┐   ┌───────────┐   ┌───────────┐                                    │
│  │        features/     │──▶│      domain/      │◀──│      data/         │                                    │
│  │          UI 层       │   │         纯业务       │   │        实现层        │                                    │
│  └───────────┘   └───────────┘   └───────────┘                                    │
│              │                            ▲                          │                                                │
│              └──────────────┴─────────────┘                                                │
│                                            │                                                                            │
│                                  ┌────┴────┐                                                                  │
│                                  │       core/      │  坐标/端点/限流/脱敏/错误                                        │
│                                  └─────────┘                                                                  │
│                                                                                                                          │
│  本地存储：Drift (SQLite)                                                                                                │
│  实时请求：第三方实时服务（EndpointVault 保护）                                                                          │
└─────────────────────────────────────────────────────────────┘
```

**没有服务端。** 客户端直连上游（ADR-0002），历史数据靠静态包（ADR-0012）。

---

## 2. 分层

### 2.1 `core/` —— 无依赖基础层

**约束**：不得 import `flutter/*`（除 `dart:ui` 的 `Offset` 等纯值类型）、不得 import 任何上层。

| 模块 | 职责 |
|---|---|
| `core/coord/` | GCJ-02 ↔ WGS-84 转换、距离计算 |
| `core/endpoint/` | `EndpointVault`，端点分片与运行时拼装 |
| `core/net/` | 全局请求调度与冷却策略、超时策略 |
| `core/error/` | `Failure` 模型、`redact()` |
| `core/time/` | 时钟抽象（便于测试） |

### 2.2 `domain/` —— 纯业务层

**约束**：纯 Dart。不得 import `flutter/*`、`dio`、`http`、`drift`。

| 模块 | 职责 |
|---|---|
| `domain/entities/` | `Route`、`Stop`、`Vehicle`、`ArrivalEstimate`、`RouteDirection` |
| `domain/repositories/` | 仓储**接口**（抽象类），无实现 |
| `domain/usecases/` | `GetVehicles`、`GetEta`、`SearchRoutes`、`ToggleFavorite` |
| `domain/policies/` | 置信度分级、样本量判定、数据新鲜度 |

### 2.3 `data/` —— 实现层

| 模块 | 职责 |
|---|---|
| `data/` 实时服务 | 上游客户端、响应解析、`error_mapper.dart` |
| `data/local/` | Drift 数据库、DAO、迁移 |
| `data/staticpack/` | 静态包校验（Ed25519 + SHA-256）、导入、内置包安装（`builtin_pack.dart`）与远端检查更新（`remote_pack_updater.dart`） |
| `data/repositories/` | `domain/repositories` 的实现 |

### 2.4 `features/` —— UI 层

> **第 7 步已全部落地**，当前磁盘现状：
> `features/{app,compare,favorites,home,map,route_detail,route_insights,search,settings,shared,stats,stop_detail}`。
> 没有仍标「未建」的 feature 目录（`features/insights/` 最终以 `features/stats/` 落地，T5.3 于 2026-12-09 完成）。

| 模块 | 职责 | 现状 |
|---|---|---|
| `features/app/` | 启动流程（装配组合根、启动中/失败态）、持有 `MaterialApp.router` 与路由表的页面实现、应用关于页 | 已落地 |
| `features/shared/` | 跨 feature 复用：`eta/`、`failure/`、`freshness/`、`map/`（含 `layers/` 九图层）、`refresh/`、`route/`（含 `rail_model` + `route_rail`） | 已落地 |
| `features/map/` | 地图页、`RouteLayerManager`、车辆图层 | 已落地（图层已迁至 `shared/map/layers/`） |
| `features/search/` | 搜索 | 已落地 |
| `features/favorites/` | 收藏 | 已落地 |
| `features/home/` | 首页三标签面板 + `HomeDock`（mini / peek / full 三档拖拽） | 已落地（第 7 步） |
| `features/route_detail/` | 线路详情、站序轨、双栏 ETA、换向 | 已落地（第 7 步第 1 页） |
| `features/stats/` | 统计页（线路 × 方向准点率与出勤列表，T5.3；由 `/stats` 渲染，控制器自持） | 已落地（2026-12-09） |
| `features/stop_detail/` | 站点详情、经停线路、单次刷新逐线路发请求（同时提交，放行由 `RateLimiter` 串行） | 已落地（第 7 步） |
| `features/route_insights/` | 线路分析（准点率 / 出勤卡片，控制器由页面自持） | 已落地（第 7 步） |
| `features/compare/` | 线路对比集合（`CompareController`） | 已落地 |
| `features/settings/` | 设置（外观 / 离线包 / 关于页入口）与主题模式持久化 | 已落地（第 7 步） |
| `router/` | 路由表、启动重定向、URL 参数解析（见 §2.5） | 已落地 |

`features/shared/project_actions.dart` 供线路反馈与关于页共用。`puretransit/app` 平台通道承接两个固定 GitHub 页面的外部浏览器分发、本机版本与设备类别读取，以及应用更新的缓存目录、来源授权和系统安装交接。剪贴板由用户主动触发，不把运行环境附到外链上。

应用更新独立于离线包。组合根注入 `AppUpdatePort`，首页就绪后和恢复前台时由 `AppUpdateController` 读取本地偏好 `appUpdate.auto`、`appUpdate.lastAttempt`，控制自动检查间隔。`data/app_update` 优先请求项目静态清单，失败才访问 GitHub Releases API；下载只取指定版本的 APK，切源重置进度，读取过程限制大小并计算摘要。Android 使用 `PackageInstaller.Session`，限定本应用包名并核对签名、版本和递增版本码；写入会话时核对字节数与摘要，前台提交，由系统请求用户确认。显式回调发给非导出接收器并按会话编号匹配，最终版本以系统回读为准。见[分发约定](RELEASE.md#应用版本与更新清单)。

**`features/app/` 为什么存在**：数据库打开、组合根装配都是**可能失败**的异步操作，
而 `main()` 里 `runApp()` 之前不能 `await`（会白屏且没有失败态可显示）。所以
启动流程要落在一个 Widget 里，用状态机表达「启动中 / 启动失败 / 就绪」三态。
在这之前 `main.dart` 直接 `runApp` 并把 `favorites` 恒传 `null`，
导致收藏功能虽然代码完整却在运行时不可用（2026-11-15 复核发现）。

第 6 步之后，三态由 `router/bootstrap_status.dart` 的 `BootstrapStatus` 持有，
`AppRoot` 在 `initState` 里启动装配、成功时 `attach(deps)` + `markReady()`、失败时
`markUnavailable(...)`；`AppRoot` 同时持有 `MaterialApp.router`（主题与路由都只在
这一处定义，`main.dart` 只剩 `runApp(const AppRoot())`）。
**不用 `FutureBuilder` 的原因**：`FutureBuilder` 的 `snapshot` 无法在第一帧之前
喂给 `GoRouter.redirect`，而启动重定向必须在第一次导航时就有答案。

**依赖方向**：`features → domain ← data`，`core` 被所有层依赖但自己不依赖任何层。

**例外：`features/app/` 可以 import `data/`**。它是组合根，职责就是「把 `data/` 的
具体实现装进 `domain/` 的接口再交给其它 UI 层」；不依赖 `data/` 它就无法装配。
其它 `features/*` 子目录仍受 R3 约束。

### 2.5 `router/` —— 唯一路由层

**状态：已落地**（ADR-0014；§8 第 6 步，2026-12-03）。`app/lib/router/` 五文件：
`route_args.dart`（参数解析）、`bootstrap_status.dart`（启动三态）、
`app_router.dart`（路由表 + `startupRedirect` + `RouterPages` 接口）、
`placeholder_pages.dart`（第 7 步逐个替换的占位页）、`router.dart`（barrel）。

| 项 | 决定 |
|---|---|
| 库 | `go_router`，精确版本 `15.1.2`（要求 Flutter ≥ 3.22，兼容文档声明的 ≥ 3.24） |
| 位置 | `app/lib/router/`，不放进 `features/` |
| 职责 | 路由表、启动重定向、URL 参数解析与校验 |
| 不做 | 不持有业务状态，不读 `data/` 具体实现（与 `features/` 同级受 R3 约束） |
| 依赖方向 | `router/` **不 import 任何 feature**（`architecture_test` 反向守住）；`features/app/app_root.dart` 反向 import 它来建路由表，不成环 |

**为什么单独成层而不是塞进 `features/app/`**：启动重定向要在第一帧之前决定去
首页还是引导页，而 `features/app/` 是「启动中 / 失败 / 就绪」三态的持有者 ——
两者都会在启动路径上做决定，混在一起会让「到底谁先跑」变成隐式约定。
路由层只回答「当前 URL 对应哪一页」，启动三态仍归 `features/app/`。

**启动三态的渲染**：`opening` 时 `/` 渲染启动页（**不**进 `/startup-failure`，
那会让「正在打开」看起来像「已经失败」）；`unavailable` 重定向到
`/startup-failure`；`ready` 时深链直接可用。`BootstrapStatus extends
ChangeNotifier` 同时是状态机与 `GoRouter.refreshListenable`，所以启动完成的
那一刻重定向会自动重跑（有测试锁住这条）。`opening` 的默认等待页是
`router/startup_loading_page.dart` 的 `StartupLoadingPage`，仅做品牌标志、
名称、加载说明和站点动效，不决定何时进入首页。真实组合根通过
`pages.startupLoading` 接入它；测试可替换这个工厂，不必绕过路由等待真实存储。
Android 原生启动主题与 `NormalTheme` 都使用 `launch_background.xml`，其底色
由 `pt_launch_bg` 跟随系统日夜模式取浅色 `#F6F7FB`、深色 `#0F1115`。不在
Activity 视图树里叠原生静态图片：Flutter 首帧绘制前的预绘制拦截与
`SurfaceView` 会遮住它；Android 12 的 `windowSplashScreenAnimatedIcon` 设为
`@android:color/transparent`，避免系统启动画面把方形位图放大后形成大图标跳变。
衔接靠同色原生背景过渡到 Flutter 的 `StartupLoadingPage`。

**URL 约定**（`docs/UI-DESIGN.md` §2）：

| 路径 | 页面 | 参数 |
|---|---|---|
| `/` | 首页 | `?tab=favorites\|nearby\|compare` |
| `/route/:routeId` | 线路详情 | `?dir=upper\|down&seq=<1 基站序>&view=rail\|map` |
| `/route/:routeId/insights` | 历史统计 | `?tab=eta\|history\|overview&seq=` |
| `/stop/:stopId` | 站点详情 | `?also=<逗号分隔的共站 id>` |
| `/search` | 搜索 | `?mode=compare&q=<关键词>` |
| `/settings` | 设置 | — |
| `/startup-failure` | 启动失败（重试 / 重置离线数据） | 只能由 redirect 进入 |

参数非法（`seq=0`、`dir=sideways`）必须落到明确空态，不得把 `null` 透传给 ETA 请求。
`seq` 是 **1 基**（`seq=0` 判为 `invalid`，防 0 基下标误用）；`stopCount` 未知时
**不判越界**（目录没读上来不能误杀合法站序，R2）。

**换向不带站序，除非匹配上了。** `RouteDetailPage.onSwitchDirection` 的签名是
`void Function(Direction direction, int? stationIndex)`：页面按**站点身份**在反方向
里找对侧站（`features/shared/route/direction_switch.dart`），证据充分才传索引，
`app_root` 再换算成 1 基 `seq`。同名多候选、候选缺坐标、最近超过 500 m 时弹选层
让用户点；找不到就不带 `seq`，由用户重新点站。**直接把旧 `seq` 带过去是编数据**
（环线首尾同名、反向不经过本站都会换错站）。

**启动失败页的两个动作**（`docs/UI-DESIGN.md` §2.2 / §4.7）：

| 动作 | 何时给 | 做什么 |
|---|---|---|
| 重试 | `allowsRetry`（数据库阶段） | `markOpening()` 后重跑 `_start()`，失败页回到加载态 |
| 重置离线数据 | `allowsReset`（无包阶段） | `AlertDialog` 二次确认 → `CatalogDao.resetPackData()` → 重新装配 |

数据库阶段**不给**重置：库都打不开时分不清表和用户偏好，提供这个按钮等于诱导用户
删掉自己的收藏，且大概率修不好（库坏了是文件系统的事）。无包阶段**不给**重试：
本机一个包都没有，重试也变不出一个 —— 除非重新导内置包，而那正是「重置」会做的事。

`resetPackData()` 删目录四表 + 三张统计表 + `pack_meta`，**保留** `favorites` /
`compare_entries` / `app_prefs` / `eta_history` / `vehicle_cache`，单事务（删一半会
留下「有线路没站点」的库，比没包更难诊断）。

**「一个包都没有」是成功装配，不是异常。** `_start()` 在 `markReady()` 之前检查
`deps.activePackVersion == null`，命中则 `await deps.dispose()` +
`markUnavailable(missingPack, Failure.of(ErrorCodes.packAbsent))`。错误码
`PACK_ABSENT` 是 fatal + **可重试**（重试会重导内置包，装上了就恢复），与
`PACK_IMPORT_FAILED`（「已回滚到上一版本」）是两个不同的事实。

---

## 3. 数据流

### 出行公告（0.2.0）

维护者在[本机编辑器](../tools/announcements/README.md)内确认后生成独立签名静态快照。客户端通过 `AnnouncementPort` 读取，不需要在线管理后端。组合根连接 `AnnouncementRepository`、偏好表和 `AnnouncementController`。首屏就绪或恢复前台时自动检查，间隔至少 15 分钟。首页下拉与公告中心的「刷新」共用手动检查，不受自动间隔限制；3 秒内重复下拉合并，正在执行的同步由两个入口共享。离开前台撤回排队和后续回退请求，取消本地时效计时器，不做网络轮询。

两个源分别限流，不跟随重定向。先验签再解析，按公钥隔离保存快照、版本水位与最近成功同步时间；已读按公告标识和修订保存在本机。不新增表。过期按设备时钟判断，日期显示为北京时间。相关性只在本地计算，不改变车辆、站序、ETA 和离线包更新链路。

### 3.1 实时车辆

```
用户打开线路页
  → features/route 调用 GetVehicles usecase
  → domain 调用 VehicleRepository 接口
  → data 层实现：
      1. RateLimiter.acquire()          # 令牌桶
      2. EndpointVault.reveal()         # 拼装端点
      3. 查询实时车辆
      4. 校验业务状态
      5. 解析车辆列表 → Vehicle 实体
      6. 坐标原样透传（上游已是 GCJ-02）
      7. 写入 Drift 缓存
  → 返回 List<Vehicle>
  → features 渲染到地图
```

**第 6 步为什么不是「坐标转换」**：2026-11-01 实测确认上游坐标**本身就是 GCJ-02**
（`docs/DATA-CONTRACT.md` §6.1）。对本项目内部标准而言，这一步的正确动作是**原样透传、不做数值变换**。
误按「上游是 WGS-84」再转一次会引入中位 52.96 m、最大 227 m 的偏差（公交站距常 300–600 m，
足以把点挪到隔壁站），因此 `core/coord/` 的转换函数**不得**出现在这条链路上。
转换能力保留给政府数据等确认为 WGS-84 的来源。

**失败路径**：任一步失败 → `error_mapper` 映射为 `Failure` → UI 按 `ERRORS.md` 展示。

### 3.2 静态包

当前实际流程（`app/lib/composition/app_composition.dart` 与 `remote_pack_updater.dart`）：

```
【阶段一：每次启动装配 composeApp】
  → installBuiltinPack：读 assets/staticpack/v1/manifest.json
  → 与 pack_meta 生效版本比较（本机无包或内置版本更新才动；本机版本 >= 内置则不动）
  → 走 PackInstaller：验 Ed25519 签名 → 逐文件 SHA-256 → Drift 单事务导入（失败回滚）
  → 若导入后仍无任何可用包：app_root 跳 `/startup-failure`（PACK_ABSENT），不放进空目录首页

【阶段二：首屏就绪或返回前台自动检查，或用户在设置页点「检查更新」】
  → RemotePackUpdater 仅允许 HTTPS 索引地址（未配置/非 HTTPS → 「未配置更新源」，不发请求）
  → GET 索引 latest.json（含 version、manifestUrl；manifestUrl 支持相对路径按索引 URL 解析）
  → comparePackVersions：无法比较则报错；远端版本不高于本机时不再下载
  → 版本更新才 GET manifest.json，先用内置 releasePublicKeyBase64 验 Ed25519（不信任索引哈希）
  → 验签通过且签名版本与索引一致才按 files[] 下载各 JSON 文件到内存（单文件 ≤32MB、总量 ≤64MB，HTTP 200 才收）
  → 交给同一个 PackInstaller 二次验签 + SHA-256 + Drift 单事务导入
     （成功后 isActive 切到新版本，旧 pack_meta 行保留；不触碰收藏/对比/偏好表）
  → 下载、校验或导入失败保留旧包；提交后重读目录失败时提示重启，不声称回滚
```

0.1.2 起独立记录 `packUpdate.auto` 和 `packUpdate.lastAttempt`。已配置时默认开启，自动尝试间隔 24 小时，失败也计入；读写偏好失败不自动联网。手动检查不受间隔限制，两个入口不能并发安装。新包提交后重读目录、接驳和版本并重建换乘与终点索引。客户端不下载 zip 包，而是下载 `manifest.json` 及其 `files[]` 列出的 JSON 文件。远端包目录需保持文件相对路径与 `manifest.json` 所在目录一致。

### 3.3 ETA

```
用户查看某站 ETA
  → GetEta usecase
  → 检查本地是否有该线路的历史偏差分布
      ├─ 有且样本足 → 上游点估计 + 历史分布 → p10/p50/p90
      └─ 无 → 上游点估计，confidence = low
  → 返回 ArrivalEstimate
```

**当前状态**：上游 ETA 的单位和语义已确认（`ETA.md`），此流程为设计目标。

---

## 4. 关键组件

### 4.1 `RouteLayerManager`（多线路渲染）

核心需求：多条线不同颜色 + 共站高亮。

```dart
final class RouteLayerManager {
  /// 最多同时显示 5 条线（性能与可读性平衡）
  static const maxRoutes = 5;

  /// 稳定配色：按 routeId 哈希到调色板，同一线路永远同色
  Color colorFor(String routeId);

  /// 计算共站：返回出现次数 >= 2 的站点
  List<SharedStop> computeSharedStops(List<RouteDirection> routes);

  /// 计算共线段：连续相同站点序列
  List<SharedSegment> computeSharedSegments(List<RouteDirection> routes);
}
```

**约束**：
- 配色**稳定**（同一线路跨会话同色），不得随机
- 共站判定用 `(stopName, 坐标容差 50m)`，因上游站名可能有括号差异（`头桥②` vs `头桥`）
- 超过 5 条时提示用户减少选择，不静默丢弃

### 4.2 `EndpointVault`（端点保护）

见 `SECURITY.md` §2。**所有网络请求必须经过它。**

### 4.3 `RateLimiter`（限流）

```dart
final class RateLimiter {
  /// 客户端以 50–500ms 随机间隔错开发送；全局队列保留优先级与去重。
  /// 遇 429 进入冷却，冷却期拒绝新请求，不积压等待回放。
  Future<void> acquire({RateLimitPriority priority = RateLimitPriority.foreground});
  void onRateLimited(Duration cooldown);
}
```

**红线**：任何绕过 `RateLimiter` 的直接请求都是缺陷。

**请求调度（2026-12-20；间隔实现 2026-12-21 更新）**：搜索、站表补查和线路详情候车站优先，其次是展开站点、普通刷新（含收藏）、附近预取。同级先进先出。只在发起请求时取当前最高优先级，不抢占已开始的网络操作。客户端通过默认构造的 `RateLimiter(staggerStarts: true)` 发起相邻请求：首条可立即启动，之后每次放行独立随机等待 50–500 ms；不再使用每秒令牌配额或突发容量，等待不取决于前一请求响应。显式传入的旧令牌桶模式仍供现有定向调用方使用。429 冷却独立保留，新请求与队列等待者按既有规则失败，不在冷却结束后积压回放。间隔上限是客户端请求启动节奏，不是上游不触发限流的保证。调度实现细节见代码和测试；本工作区的 50–500 ms 行为仅作代码核对，未在本轮重测。

**共享到站读取**：同一客户端以 `(线路原名去首尾空格, 方向参数, 1 基站序)` 合并排队和在途的到站请求。`SharedReads` 按仍在等待的最高优先级竞争一枚令牌。最后一个订阅撤回才取消排队；已发送的请求结束即移除，失败也不缓存。车辆查询不参与合并。

**调用侧可以并发提交（2026-12-16）**：令牌等待本来就是串的，逐条 `await` 只是把网络往返也串起来，N 条线路要等 N 个往返。现在用例层（`GetEtaForStops`）与三个控制器（`StopDetailController._refresh`、`RouteDetailController._refreshSameStationEtas`、`FavoritesController.refreshEta`）都用 `Future.wait` 同时提交，实际放行顺序与速率仍由 `RateLimiter` 决定 —— **并发的是「提交」，不是「打上游」**。红线相应从「不得并发打 N 个请求」改写为「不得绕过 `RateLimiter`」，见 `docs/ETA.md` §5.1。

**按页面撤回**：线路与站点详情、线路和对比地图在隐藏或被其它路由盖住时停表。`RequestScope` 用 Dart 异步作用域把一组请求关联到同一段可见期，撤销时只移除该作用域在全局桶中尚未放行的条目。已发送的网络操作不强行断开，旧响应不写回或继续触发下一步；撤回不算网络失败，也不重置 429 冷却。

### 4.4 `Failure`（错误模型）

见 `ERRORS.md`。**上游异常到 `Failure` 的映射只允许在数据层的 `error_mapper.dart` 一个文件。**

---

## 5. 存储

### 5.1 Drift 表设计（概要）

| 表 | 用途 | 来源 |
|---|---|---|
| `routes` | 线路目录 | 静态包 |
| `route_directions` | 线路方向（含站序） | 静态包 |
| `stops` | 站点 | 静态包 |
| `route_stops` | 线路-站点关联（含站序） | 静态包 |
| `route_polylines` | 线路方向走向折线（编码串） | 静态包 |
| `metro_links` | 公交站 ↔ 地铁站接驳（换乘标志） | 静态包 |
| `punctuality_buckets` | 准点率（线路 × 方向 × 时段） | 静态包 |
| `attendance_days` | 出勤（线路 × 方向 × 日期） | 静态包 |
| `attendance_summaries` | 出勤中位数（线路 × 方向） | 静态包 |
| `favorites` | 用户收藏（含可拖拽顺序 `sort_order`） | 本地 |
| `compare_entries` | 线路对比集合（槽位、颜色变体、显隐） | 本地 |
| `app_prefs` | 通用键值偏好（主题、地图方式、上次方向等） | 本地 |
| `vehicle_cache` | 实时车辆快照 | 实时请求 |
| `eta_history` | 本机观测的 ETA 偏差（个人增量） | 实时观测 |
| `pack_meta` | 静态包版本与校验信息 | 静态包 |

**注意**：`eta_history` 是**个人增量**，不承担历史统计职责（那是静态包的事，见 ADR-0012）。

三条统计相关的设计约束（§6.2 / §6.3 的红线在存储层的落点）：

- `punctuality_buckets` 的 `on_time_ratio` / `median_deviation_seconds` /
  `p90_deviation_seconds` **可空**。`null` 表示「样本不足或未采集」，与
  `0`（真实的 0% 准点）是两件事。**不要**用 `has_enough_samples` 之类的
  布尔列代替 —— 布尔与数值可以由两处各写一半而互相矛盾。
- `attendance_summaries` 单独一张表，不把中位数复制进 `attendance_days`：
  复制会产生每天一行中位数，一旦不一致就无法判断哪个是对的。
- `attendance_days.date` 用 `yyyy-mm-dd` 文本，不用毫秒时间戳。日历日没有
  时区；存毫秒就得选一个时区，而用户设备时区各不相同。

`schemaVersion` 当前为 **8**：

| 版本 | 变更 |
|---|---|
| v2 | 新增三张统计表（`punctuality_buckets` / `attendance_days` / `attendance_summaries`） |
| v3 | `favorites` 加 `station_sequence` —— 收藏那一刻地图上的焦点站站序，1 基，NULL 表示收藏时没有选中任何站。见 `docs/MAP.md` §4.7 |
| v4 | `favorites` 加 `sort_order`；新增 `compare_entries` 与 `app_prefs` |
| v5 | 新增 `route_polylines`（线路走向折线，编码串，让地图贴着道路画，见 `docs/UI-DESIGN.md` §8 第 5 步与本文 §6.5） |
| v6 | `route_directions` 加 `first_time` / `last_time` / `segment_count`（运营首末班与段数，见 §6.5） |
| v7 | 新增 `metro_links`（公交站 ↔ 地铁站接驳，见 §6） |
| v8 | 新增 `route_fares`（线路票价，`fare_yuan` 可空，NULL 表示认不出金额，见 §6） |

v4 的两条约定（D2 / D7，见 `docs/UI-DESIGN.md` §8 第 2 步）：

- **`sort_order` 是收藏展示顺序的唯一权威**。升序即展示顺序，0 在最前。
  迁移时按当时的展示顺序（`created_at_ms DESC`，同毫秒按 `id ASC`）
  回填 `0..n-1`，所以升级不会让用户看到顺序变化。新收藏取
  `MAX(sort_order) + 1` 追加到末尾；删除不重排，允许间隙；拖拽落位时在
  一个事务里统一重写 `0..n-1`。`created_at_ms` 仍保留，但只作为身份与
  缺序时的兜底，**不再是排序依据**。
- **`compare_entries` 的 `direction` 存 `Direction` 枚举名**（`upper` /
  `down`），不存上游的 `"1"` / `"2"`；`color_variant` 存撞色深色档的**序号**
  而非色值（色值会随主题调整，序号不会）；`slot` 是叠加槽位，决定线型。

`app_prefs` 是 key-value 表，不是 JSON blob：单键读写、单键失效，不必为了
改一个主题模式重写整块。缺失即「没有这一行」，不写空串 —— 空串与未设置
在语义上不同，会让「没设置过就用系统默认」变成「设置过空值」。

### 5.2 迁移策略

- 每次 schema 变更必须写 migration
- 破坏性变更需提供数据迁移，不得直接 drop
- 迁移测试：用旧版 fixture 数据库跑迁移，断言数据完整
- 迁移测试的旧库**必须来自 schema 快照**，不要手写建表语句：手写的
  DDL 一旦与真实历史版本有偏差，测的就是「我以为的 v3」，而不是用户
  手机上的 v3。`app/drift_schemas/` 保存每个已发布版本的快照（v3–v8），
  由 `drift_dev schema dump` 从**未修改的**源码导出，再用
  `drift_dev schema generate` 生成 `app/test/generated_migrations/` 里的
  版本化表定义与 `SchemaVerifier` 入口。新增版本时两份都要重新生成，
  `GeneratedHelper.versions` 会随之扩成 `[3, 4, ...]`。
- `SchemaVerifier.migrateAndValidate` 只比对表/列/约束，**不比对索引**。
  表达式唯一索引（如 `favorites_identity`）必须由迁移测试自己断言存在且
  仍然拦得住重复插入。
- `onUpgrade` 里做数据回填时**自己开事务**：drift 调用 `onUpgrade` 时并不
  替调用方开事务，而 `transaction()` 在迁移阶段不可用（Migrator 的 DDL 与
  回调不在同一执行器上）。回填中途失败又没有 ROLLBACK 的话，下次启动会在
  `addColumn` 上撞 "duplicate column"，用户会永久卡在旧版本。

---

## 6. 静态包格式

内置包在 `app/assets/staticpack/v1/`。以当前内置包 `2026.12.26` 为例，`manifest.json` 的 `files` 共 **10 个文件**（连同 `manifest.json` 自身共 11 个 JSON 文件）：

```
app/assets/staticpack/v1/
├── manifest.json          # 版本、文件清单、SHA-256、字节数、Ed25519 签名（自身不在 files 内）
├── routes.json            # 线路目录（当前 383 条；id 为线路名兜底，id_is_fallback=true）
├── stops.json             # 站点
├── route_stops.json       # 线路-站点关联（direction 为 upper / down）
├── polylines.json         # 方向走向折线（encoded + point_count）
├── route_first_last.json  # 方向首末班与分段运营时段
├── metro_links.json       # 站点关联地铁线路（station_sequence 为 1 基）
├── route_fares.json       # 票价与原文说明（fare_yuan + fare_raw）
├── stats/
│   ├── punctuality.json   # 准点率聚合
│   └── attendance.json    # 出勤统计
└── meta.json              # 生成时间、数据覆盖区间、样本量
```

> **pubspec assets 声明注意**：Flutter 资源目录不递归，`app/pubspec.yaml` 必须同时声明 `assets/staticpack/v1/` 和 `assets/staticpack/v1/stats/`。

**manifest.json 结构**：

```json
{
  "version": "2026.11.01",
  "generated_at": "2026-11-01T03:00:00Z",
  "coverage": { "from": "2026-10-01", "to": "2026-10-31" },
  "files": [
    { "path": "routes.json", "sha256": "...", "bytes": 12345 }
  ],
  "signature": "base64(ed25519(sha256(canonical(manifest_without_signature))))"
}
```

**`version` 是日期字符串，不是整数。** 客户端只把它当快照标识比较，不做数值运算；
`pack_meta.version` 因此是 `text` 列。以 `ADR-0010` 为准（本节早先误写为数字 `1`，
2026-11-02 订正）。

**红线**：签名校验失败 → 整包拒绝，保留旧版。

签名对象以 `ADR-0010` 为准：先对 `manifest.json` 去掉 `signature` 字段后的**规范
序列化**（键排序、无空格、UTF-8、不转义非 ASCII）算 SHA-256，再对这个 32 字节
摘要做 Ed25519 签名。上一段示例早先简写成 `ed25519(manifest_without_signature)`，
2026-11-12 按 ADR 订正 —— 客户端（T5.2）必须用同一种算法，否则验签永远失败。

### 6.1 `meta.json`

包的身份证。它本身也在 `manifest.files` 里，所以签名覆盖它。

```json
{
  "schema_version": 1,
  "version": "2026.11.01",
  "generated_at": "2026-11-01T03:00:00Z",
  "coverage": { "from": "2026-10-01", "to": "2026-10-31" },
  "source": {
    "city_name": "贵阳市",
    "commands": []
  },
  "samples": {
    "days": 31,
    "direction_rounds": 56,
    "observations": 1204,
    "vehicles": 87
  },
  "min_samples": 30
}
```

| 字段 | 含义 |
|---|---|
| `schema_version` | 本 schema 的版本，整数。加字段不递增，改字段语义才递增 |
| `version` | 与 `manifest.version` 必须逐字相同 |
| `coverage` | 与 `manifest.coverage` 必须逐字相同；`null` 表示包内没有统计 |
| `source.city_name` | 静态包对应的城市名 |
| `source.commands` | 来源元数据，示例省略具体取值 |
| `samples.days` | `coverage` 覆盖的日历天数 |
| `samples.direction_rounds` | 成功的「线路方向 × 轮」次数 |
| `samples.observations` | 观测记录的行数 |
| `samples.vehicles` | 去重后的车号数 |
| `min_samples` | 低于此值的桶不得给出比率，见 §6.2 |

`coverage` 为 `null` 时，`stats/` 下两个文件仍是合法 JSON，但 `routes` 为空数组
—— 「没有统计」与「统计是 0」在类型上就分开了（R2）。

### 6.2 `stats/punctuality.json`

准点率按 **线路 × 方向 × 时段** 聚合。时段是北京时间（东八区）的固定四段，
分桶规则见 §6.2.1。

```json
{
  "schema_version": 1,
  "coverage": { "from": "2026-10-01", "to": "2026-10-31" },
  "min_samples": 30,
  "on_time_threshold_seconds": 180,
  "periods": ["06:00-10:00", "10:00-16:00", "16:00-20:00", "20:00-24:00"],
  "routes": [
    {
      "line": "1路",
      "direction": "upper",
      "buckets": [
        {
          "period": "06:00-10:00",
          "samples": 42,
          "undecided_samples": 5,
          "on_time_ratio": 0.81,
          "median_deviation_seconds": 30,
          "p90_deviation_seconds": 120
        },
        {
          "period": "10:00-16:00",
          "samples": 12,
          "undecided_samples": 2,
          "on_time_ratio": null,
          "median_deviation_seconds": null,
          "p90_deviation_seconds": null
        }
      ]
    }
  ]
}
```

**红线（对应 `PRODUCT.md` §6「出勤统计样本不足」一行）**：`samples < min_samples`
时，`on_time_ratio` / `median_deviation_seconds` / `p90_deviation_seconds`
**必须为 `null`**，客户端据此显示「样本不足（12 班）」。填 0 或填 1.0 都是在
把未知包装成已知（R2）—— 这也是为什么这三个字段是「可空的三个」而不是「配一个
`has_enough_samples` 布尔」：布尔与数值可以由两个地方各写一半，然后互相矛盾。

`on_time_ratio` 的定义：偏差绝对值 `<= on_time_threshold_seconds` 的样本占比，
`0.0` 到 `1.0`。偏差 = 实际到站时刻 − 计划到站时刻，正数表示晚到
（与 `EtaHistory.deviation_seconds` 同向）。「计划到站时刻」取自
计划时刻表，**不是**用 ETA 反推。

#### 6.2.1 配对口径（2026-11-14 补充）

上面那句「实际到站 − 计划到站」在本项目的数据条件下**只能部分实现**，
口径必须写清楚，否则实现者会自己补假设：

- **计划时刻只有首站。** 现有的是**首站计划发车时刻表**，上游不提供
  区间运行时间，因此**无法**推导第 N 站的计划到站时刻。假设「每段耗时相同」
  再乘段数，是把未知包装成已知（R2）。所以配对**只在首站做**，样本 = 「首站
  实际发车 vs 首站计划发车」。区间准点率不在本版本的统计范围内。
- **实际发车时刻只能得到区间。** 轮询是离散的，只能观测到「某时刻它还在首站」
  与「下一次轮询它已在第 2 站或更后」，真实发车时刻落在
  `(departed_after, departed_by]` 内。因此偏差也是一个区间
  `(after − planned, by − planned]`。
- **只有区间整体落在阈值同一侧才计为已判定样本。** 区间跨越 ±阈值时该样本
  **不可判定**，不取中点、不取上界充数，只计入 `undecided_samples`。
- **已判定样本的偏差点估计取区间中点。** 中点使最大误差最小（区间宽度的一半），
  且不引入方向性偏差；取 `departed_by` 会系统性高估晚点。报告面同时给出
  `undecided_samples`，读者据此知道有多少样本被挡在判定之外。
- **分桶按计划时刻的时段。** 一条 07:00 计划的车即使 10:30 才发，也计入
  `06:00-10:00` 桶 —— 桶的含义是「这个班次该在什么时候发」，而不是「实际
  什么时候到」。计划时刻落在 00:00–06:00（任何时段之外）的样本不进入统计。
- **配对规则（这是推断，不是观测，所以必须写成规则并计数）。** 上游不告诉我们
  「这辆车跑的是哪一班」。本版本采用**容差内的唯一候选配对**：对一个发车窗口
  `(departed_after, departed_by]`，把每个计划班次的偏差区间
  `(after − 计划, by − 计划]` 与 `±容差` 求交；偏差区间整体落在容差内才算候选。
  恰好一个 → 配成一对；一个都没有 → 计入 `unmatched_samples`。
  用「最近的一班」做配对是**错的**：班距约 7 分钟时，晚点 10 分钟的车会被配到
  下一班，偏差被算成「早到 3 分钟」，把晚点系统性抹平。
- **配对容差（2026-11-14 订正）。** 容差取 `min(600 秒, 最密班距 / 2)`。
  两条约束各有理由，缺一不可：
  - **不超过最密班距的一半**：容差一旦超过班距的一半，相邻两班的候选区间就
    重叠，同一辆车被两班同时认领，唯一候选规则失效。按**全天最小**相邻间隔
    取（高峰最密）是保守选择。取 `gap/2` 时候选区间恰好首尾相接，整个时间轴
    被无重叠、无空隙地划给各班次，等价于「就近归属」。
  - **不超过 600 秒**：平峰班距可能长达 30 分钟，若容差跟着 `gap/2` 一起放大，
    一辆晚点十几分钟的车会被当成准点。600 秒把「允许的晚点」上界钉住，
    超出的窗口计入 `unmatched_samples` 而不是硬配。
- **已知偏差：密集班次下，晚点超过半个班距的车会被算成下一班早发。**
  这是本数据条件下**无法消除**的歧义，必须写清楚而不是掩盖。班距 8 分钟时
  容差为 240 秒：一辆 `07:06` 才离开首站的车，对 `07:00` 班次的偏差是 360 秒
  （超出容差，不成候选），对 `07:08` 班次的偏差是 −105 秒（在容差内）——于是
  被记为一个「早到 105 秒」的样本，而它真实身份可能是 `07:00` 那个班次晚点
  6 分钟。
  误差有明确上界：`|偏差误差| <= 最密班距 / 2`，且方向固定为**晚点被显示成
  早到**。因此当某条线路的 `median_deviation_seconds` 明显为负、或早到样本
  占比异常高时，应先怀疑这个效应，而不是直接得出「这条线路普遍早发」的结论。
  **本版本不提供逐样本的可疑标记**：被错配的样本在数值上与正常样本无法区分
  （错配的偏差本来就落在容差内），任何标记都只能是猜。跨班次的真实归因需要
  上游给出「车辆—班次」绑定关系，上游没有（见本节开头「计划时刻只有首站」）。

因此 `buckets[]` 除文档原有字段外，多三个计数：

```json
{ "period": "06:00-10:00", "samples": 42,
  "undecided_samples": 5, "unmatched_samples": 8, "ambiguous_samples": 2,
  "on_time_ratio": 0.81, "median_deviation_seconds": 30, "p90_deviation_seconds": 120 }
```

`samples` 只计**已判定**样本（即比率的分母）；另外三个是**被排除**的样本，互
不重叠，也不与 `samples` 相加成「总样本」。客户端可以忽略它们，但不得把它们
当 0 —— 缺失与 0 的含义不同（R2）。

**已知局限（必须随包一起被读到）**：唯一候选配对会漏掉偏离计划超过配对容差
的班次，因此 `on_time_ratio` 的偏差方向是**偏乐观**。三个排除计数就是这个
偏差的可见度：`unmatched_samples` 相对 `samples` 很小时，比率才值得看。
这是本版本能给出的最强口径，不是准点率的完整测量。

### 6.3 `stats/attendance.json`

出勤按 **线路 × 方向 × 日期** 聚合。

```json
{
  "schema_version": 1,
  "coverage": { "from": "2026-10-01", "to": "2026-10-31" },
  "routes": [
    {
      "line": "1路",
      "direction": "upper",
      "days": [
        { "date": "2026-10-01", "vehicles": 12, "observations": 340 }
      ],
      "median_vehicles_per_day": 12
    }
  ]
}
```

`days[].vehicles` 是当天在这条线路方向上**被观测到的不同车号数量**。它不是
「配车数」，也不是「出勤率」—— 采样断了的车不算缺席。两条判据：
未被观测到不等于未出勤，连续采样不等于 GPS 轨迹。`days` 只列
**确实有观测**的日期，缺的日期不补 0（补 0 等于断言那天没车）。
`median_vehicles_per_day` 在有观测的日期上取中位数，`days` 为空时为 `null`。

---

### 6.4 目录文件（`routes.json` / `stops.json` / `route_stops.json`）

这三个文件承载静态目录，与 `stats/` 互不依赖：`stats/` 可以整包缺失统计（`coverage`
为 `null`），目录文件也允许是空数组 —— 空数组表示「这次没采集目录」，不是「城市里
没有线路」（R2）。

```json
// routes.json
{
  "schema_version": 1,
  "routes": [
    {
      "id": "11",
      "name": "1路",
      "display_name": "1",
      "first_stop": "火车站",
      "last_stop": "贵阳北站",
      "id_is_fallback": false
    }
  ]
}
```

```json
// stops.json
{
  "schema_version": 1,
  "stops": [{ "id": "1001", "name": "火车站", "lat": 26.5682, "lng": 106.7054 }]
}
```

```json
// route_stops.json
{
  "schema_version": 1,
  "route_stops": [
    { "line": "1路", "direction": "upper", "stop_id": "1001", "sequence": 1 }
  ]
}
```

| 文件 | 字段 | 说明 |
|---|---|---|
| `routes.json` | `id` | 上游 `routeId`；上游不给时用线路名兜底，此时 `id_is_fallback` 为 `true` |
| | `name` | 带「路」的请求值，**不是**展示名 |
| | `display_name` | 展示名（去「路」），只用于显示，不得拿去发请求 |
| | `first_stop` / `last_stop` | 首末站名，缺失时为 `null` |
| `stops.json` | `lat` / `lng` | **GCJ-02**，不得在这里做任何偏移转换（AGENTS.md R9） |
| `route_stops.json` | `line` + `direction` | 与 `routes.json` 的键一致；`direction` 只有 `upper` / `down` |
| | `sequence` | **1 基**，在数据边界与客户端的 0 基站序转换 |

`direction` 用 `upper` / `down` 表示上行、下行。上行只是线路的方向标识，
不代表地理方向（`GLOSSARY.md` 词条），包里存枚举名，映射留在客户端
数据层。

### 6.5 走向折线（`polylines.json`）

地图上画线路必须**贴着道路**，不能用站点坐标连直线 —— 直线会横穿街区，看起来
像线路绕过了半个城。折线随静态包分发。

```json
// polylines.json
{
  "schema_version": 1,
  "polylines": [
    {
      "line": "248路",
      "direction": "upper",
      "encoded": "kwvm@cAb@..."
    }
  ]
}
```

| 字段 | 说明 |
|---|---|
| `line` + `direction` | 与 `route_stops.json` 的键一致；`direction` 只有 `upper` / `down` |
| `encoded` | Google Polyline Algorithm 编码串（精度 `1e5`），**GCJ-02**，在客户端解码 |

**为什么存编码串而不是点数组**：一条 40 站的线路折线常有 300–600 个点，点数组
展开成 JSON 后每个点约 40 字节，编码串只要约 6 字节/点。383 条线路方向全量展开
会让包体积翻倍，而编码串把同一份几何压到 1/6 左右。解码在客户端
`features/shared/map/route_polyline_decoder.dart`，只在真正画线时发生。

**缺失语义**：某条方向没有折线时**不写这一行**，不要写空数组或直连站点。客户端
读到缺失要如实说「这条线路暂无走向数据」（R2），不要退回去连直线冒充。

### 6.6 方向首末班（`route_first_last.json`）

首末班是**方向**的属性，不是线路的属性：实测 308 条双方向线路里 **175 条两个方向
的首末班不同**（B272 上行 `07:40-20:00`、下行 `08:00-19:00`）。挂在线路级就只能存
一个值，必然让一半方向显示错的班次。

```json
// route_first_last.json
{
  "schema_version": 1,
  "route_first_last": [
    {
      "line": "B272路",
      "direction": "upper",
      "first": "07:40",
      "last": "20:00",
      "segments": [{"first": "07:40", "last": "20:00"}]
    },
    {
      "line": "60路",
      "direction": "upper",
      "first": "06:40",
      "last": "16:50",
      "segments": [
        {"first": "06:40", "last": "07:00"},
        {"first": "15:30", "last": "16:50"}
      ]
    }
  ]
}
```

| 字段 | 说明 |
|---|---|
| `line` + `direction` | 与 `route_stops.json` 的键一致 |
| `first` / `last` | 全天首班 / 末班，`HH:MM` 24 小时制**本地时间**（Asia/Shanghai） |
| `segments` | 实际运营时段，至少一段；`first` = 第一段起点、`last` = 最后一段终点 |
| | `segments.length > 1` 表示**分段运营**，界面必须说出来 |

**为什么 `segments` 不能省**：实测 653 个方向的时刻表里 **12 个方向是两段**
（`60·高铁快车` 早 `06:40-07:00`、晚 `15:30-16:50`）。只写 `首 06:40 · 末 16:50`
会让人以为这条线全天都在跑 —— 那是把事实讲错，不是简化。

**校验规则**：`first` / `last` / 每段端点都
必须是合法 `HH:MM` 且 `first < last`（同一天内，不跨零点）；不满足的方向整行跳过，
**不写进包**。跨零点的夜班线路当前上游不提供，遇到时留空而不是猜。

**缺失语义**：没有首末班数据的方向不写这一行；客户端读到缺失显示「首末班未知」，
不得填 `00:00` 冒充（R2）。

### 6.7 其它目录/票价扩展文件（`polylines.json` / `metro_links.json` / `route_fares.json`）

这三个文件都在 `manifest.files` 内、带 `schema_version: 1`、同样受签名与 SHA-256 保护：

| 文件 | 顶层数组键 | 单项字段 | 说明 |
|---|---|---|---|
| `polylines.json` | `polylines` | `line`（原名）、`direction`（`upper`/`down`）、`encoded`（非空折线编码串）、`point_count`（整数 `>= 2`） | 客户端 `staticpack_importer.dart` 校验 `encoded` 非空、`point_count` 为整数且 `>= 2` |
| `metro_links.json` | `metro_links` | `line`、`direction`（`upper`/`down`）、`station_sequence`（**1 基**整数 `>= 1`）、`metro_line`（非空，如 `1号线`）、`metro_color`（可选字符串，如 `39c547`） | 原始站序 是 **0 基**，打包时已转成 1 基 `station_sequence`；客户端校验必须 `>= 1`，且 `line` 必须在 `routes.json` 中存在 |
| `route_fares.json` | `route_fares` | `line`、`direction`（`upper`/`down`）、`fare_yuan`（数值或 `null`）、`fare_raw`（上游原文说明） | 票价原文含换乘优惠说明时展示原文，不自行推算优惠后价格 |

---

## 7. 性能预算

| 项                        | 预算                                                                                                                                                  |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| 冷启动到首屏可交互        | < 1.5 s（预算目标；真机实测未稳定达标：release 冷启 `am start -W` 约 606 ms 为本次正式包值，debug 包约 2.4–3.3 s，受环境波动影响，持续按预算项跟踪） |
| 单次实时请求（含解析）    | < 800 ms                                                                                                                                              |
| 地图渲染 5 条线 + 50 辆车 | ≥ 55 FPS                                                                                                                                             |
| 静态包全量导入            | < 3 s                                                                                                                                                 |
| APK 体积                  | < 30 MB（单 ABI `android-arm64` release 包实测约 21.5 MB，达标；默认三 ABI 包约 59.4 MB）                                                             |
| 静态包体积                | < 15 MB                                                                                                                                               |

---

## 8. 测试策略

| 层 | 方式 | 覆盖目标 |
|---|---|---|
| `core/` | 单测 | ≥ 90% |
| `domain/` | 单测（fake repository） | ≥ 80% |
| `data/` | 契约测试（fixture，断网） | 关键路径 100% |
| `features/` | Widget 测试 | 主要交互 + 全部错误态 |
| 集成 | 手动 + 少量 e2e | 关键流程 |

**红线**：测试中禁止真实网络请求（AGENTS.md R4）。
