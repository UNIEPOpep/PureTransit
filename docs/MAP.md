# 地图与坐标

> 版本 1.0 · 最后更新 2026-11-01
> 涉及决策：ADR-0004（天地图 + flutter_map）、ADR-0007（GCJ-02 内部标准）

---

## 1. 为什么是天地图

| 候选 | 免费额度 | 商用限制 | 坐标系 | 结论 |
|---|---|---|---|---|
| **天地图** | 个人 10000 次/天/服务 | 需注明来源 | CGCS2000 ≈ WGS-84 | ✅ **选它** |
| 高德 | 有免费额度 | 需备案、商用授权 | GCJ-02 | ❌ 需企业资质 |
| 百度 | 有免费额度 | 需备案 | BD-09 | ❌ 坐标系又多一层 |
| OpenStreetMap | 无限（合理使用） | 无 | WGS-84 | ⚠️ 国内覆盖差、无中文注记 |
| Mapbox | 有免费额度 | 需信用卡 | WGS-84 | ❌ 国内访问不稳 |

**选天地图的理由**：
1. 个人可注册，免费额度对本项目（单用户）绰绰有余
2. 官方中文注记，本地数据完整
3. 本项目按 [BY-NC-SA-NCA 1.0](../LICENSE) 限定非商业使用；地图服务的使用与分发仍须单独符合服务条款
4. 瓦片协议标准 XYZ，`flutter_map` 直接支持

**义务**：必须在 App 内显著位置标注「地图数据 © 天地图」，并在 README 与 `NOTICE` 中声明。

---

## 2. 坐标系策略

### 2.1 内部统一 GCJ-02

**理由**：中国境内所有公开地图产品（高德、腾讯、以及用户手机上的其它 App）都用 GCJ-02。内部统一 GCJ-02，未来换地图供应商时改动最小。

### 2.2 三层坐标

```
上游原始 (GCJ-02)  ──原样透传──▶  内部 GCJ-02  ──转换──▶  天地图请求 (WGS-84)
      data/                       domain/UI            features/map/
```

**红线（AGENTS.md R9）**：转换只在 `core/coord/` 发生。UI 层不得做偏移运算。

### 2.3 上游坐标系已确认为 GCJ-02 [实测]

**结论：上游返回的就是 GCJ-02。** `data/` 层**不得做任何 WGS-84 → GCJ-02 变换**，直接透传。

验证方法与结论见 [ADR-0007](adr/0007-gcj02-internal.md)。要点：

- 取 1 路 的 277 个折线点，与 OpenStreetMap 的道路几何做最近距离比对（公交折线必然压在道路上）。
- 四向对照（中位距离）：上游当 GCJ-02 = **11.57 m**；当 WGS-84 = 36.78 m；误转一次 = 52.96 m；随机撒点基线 = 43.07 m。
- 「当 WGS-84」假设与随机基线之比 0.85（≈1，等于随便放点）；「当 GCJ-02」假设之比 **0.27**（显著贴合道路）。→ 判定上游为 GCJ-02。

**若判断错误会怎样**（实测数字，非估计）：

- 若上游是 GCJ-02 而误当 WGS-84 转换 → 中位偏移 **52.96 m**、最大 **227 m**。公交站距常 300–600 m，足以把车挪到隔壁站。
- 不转换 → 中位 11.57 m，属可接受的折线与道路几何误差。

**验证结果写入本文件 §2.4。**

### 2.4 验证结果

> 2026-11-01 完成。详见 `DATA-CONTRACT.md` §6.1。

| 项 | 结论 |
|---|---|
| 上游坐标系 | **GCJ-02**（[实测]，四向对照，GCJ-02 假设中位 11.57 m，WGS-84 假设 36.78 m 且与随机基线无差别） |
| 验证时间 | 2026-11-01 06:00–06:30（+08:00） |
| 验证方法 | 道路几何比对：277 折线点 vs OpenStreetMap 8,497 道路顶点最近距离；含随机撒点基线对照 |
| 代码要求 | `data/` 层**原样透传，不做转换**；**不得**保留 `assumeWgs84 = true` 默认值 |

---

## 3. 转换算法

### 3.1 GCJ-02 → WGS-84（迭代法）

```dart
/// GCJ-02 转 WGS-84。用迭代逼近，精度 < 1 米。
///
/// 不用解析式反解，因为 GCJ-02 的加密是分段非线性的，
/// 解析式反解误差可达数米。迭代 3 次足够。
LatLng gcj02ToWgs84(LatLng gcj) {
  var wgs = gcj;
  for (var i = 0; i < 3; i++) {
    final transformed = wgs84ToGcj02(wgs);
    wgs = LatLng(
      wgs.latitude + (gcj.latitude - transformed.latitude),
      wgs.longitude + (gcj.longitude - transformed.longitude),
    );
  }
  return wgs;
}
```

### 3.2 WGS-84 → GCJ-02（正向，标准算法）

标准公开算法，`a = 6378245.0`, `ee = 0.00669342162296594323`。

**境外不转换**（GCJ-02 只在中国境内生效）。判定：经度 72.004–137.8347，纬度 0.8293–55.8271。

### 3.3 测试要求

| 测试 | 断言 |
|---|---|
| 往返一致性 | `wgs → gcj → wgs` 误差 < 1 米 |
| 已知点 | 天安门 WGS-84 `(39.908692, 116.397477)` → GCJ-02 `(39.910092, 116.403744)`，误差 < 2 米 |
| 境外点 | 东京 `(35.6895, 139.6917)` 转换后不变 |
| 贵阳实测点 | 待用户提供后补充 |

---

## 4. 地图架构

### 4.1 图层栈

各页按需组合独立图层。下图列出可用图层，不表示每页全部绘制。

**对比地图**（`/compare/map`）：底图 → 共线通道 → 各方向线路 → 各方向车辆。
共站只在标题计数，不画站点、脉冲环或站间箭头。通道沿参与线路的道路折线，
按共站顺序向前匹配采样点并保留中间弯道；没有可匹配的折线时退回共站连线。
500 米是锚点与采样点允许的最大偏离，不改变共站判定半径。车辆标签直接写线路名和
字符串车号。底部移除操作按存储的线路标识和方向执行，保存失败恢复列表并提示失败。

```
┌─────────────────────────────────────┐
│                         L6  交互层（点击、长按）                         │
├─────────────────────────────────────┤
│                       L5  车辆层（每车一个 Marker，带补间）              │
├─────────────────────────────────────┤
│                       L4  共站标记层（由需要的页面选择）                 │
├─────────────────────────────────────┤
│                         L3.5 路况色带层（按路段划分）                    │
├─────────────────────────────────────┤
│                     L3  线路层（每条线一个 Polyline 图层）               │
│                         ├─ 线路 A（红）                                │
│                         ├─ 线路 B（蓝）                                │
│                         └─ 线路 C（绿）                                │
├─────────────────────────────────────┤
│                         L2  站点层（普通站点小圆点）                     │
├─────────────────────────────────────┤
│                            L1  底图（天地图瓦片）                        │
└─────────────────────────────────────┘
```

**路况色带（L3.5，2026-12-13）**：逐路段路况数组的长度必须
严格等于「站数 − 1」，第 i 项描述第 i 站到第 i+1 站的路段，颜色由
该段路况决定（`docs/DATA-CONTRACT.md` §2）。它画在
**折线之上、站点之下**：路况是路段属性，不能抹到站点圆点上；没有路况数据
时整条线按中性色画，不当作「畅通」（R2）。实现见
`app/lib/features/shared/map/layers/route_traffic_layer.dart`
（`buildTrafficBands` 按最近站归属切折线）。

**分层的理由**：
- 单图层内混绘多条线无法控制 z-order；按用途拆分才能独立控制显示。
- 线路、路况和共站的呈现取决于页面任务：对比地图只计共站，不画共站高亮层。

### 4.2 `RouteLayerManager`

```dart
final class RouteLayerManager {
  /// 最多同时显示 5 条线。
  /// 依据：超过 5 条时颜色难以区分，且地图视觉过载。
  static const int maxRoutes = 5;

  /// 稳定配色：同一 routeId 永远同色。
  /// 不得随机，否则每次打开颜色都变，用户无法建立记忆。
  Color colorFor(String routeId);

  /// 共站：在 >= 2 条选中线路中出现的站点。
  /// 判定用 (规范化站名, 50m 容差)。
  List<SharedStop> computeSharedStops(List<RouteDirection> routes);

  /// 共线段：连续相同的站点序列（>= 2 站）。
  List<SharedSegment> computeSharedSegments(List<RouteDirection> routes);
}
```

### 4.3 配色方案

**5 色，按 `routeId.hashCode % 5` 取**：

| # | 色值 | 说明 | 深色变体 |
|---|---|---|---|
| 0 | `#E65100` | 橙（深橙，hue 33°） | `#8D4E00` |
| 1 | `#827717` | 橄榄（hue 66°） | `#4E4A0F` |
| 2 | `#00695C` | 青绿（hue 174°） | `#00363A` |
| 3 | `#AD1457` | 品红（hue 330°） | `#78002E` |
| 4 | `#424242` | 石墨（中性灰，无彩度） | `#212121` |

> **历史**：2026-12-11 之前用的是红 `#E53935` / 蓝 `#1E88E5` / 绿 `#43A047` / 橙
> `#FB8C00` / 紫 `#8E24AA`。用户在真机上指出「地铁已经用了红绿蓝紫四色」
> ——轨道线路与公交线路同图时，同色会让用户以为它们是同一条
> 线的延伸。现方案与地铁红/绿/蓝/紫四色的色相距离分别 ≥21° / ≥54° / ≥37° /
> ≥26°，五色彼此 ≥27°。**不允许改回红/绿/蓝/紫**，回归测试见
> `app/test/features/map/route_palette_metro_separation_test.dart`（自算 HSL，
> 阈值 20°）。

**要求**：
- 色盲友好（五色两两色相 ≥20°，且有一档中性灰不参与色相判定）
- 线条宽 4 dp，白色描边 1 dp（提高在底图上的对比度）
- 透明度 0.85

**冲突处理**：若两条线哈希撞色，第 2 条起改用同色系的深色变体，并在图例中标注线路号。

### 4.3.1 底图层档（标准 / 卫星）

`TiandituMap` 的 `baseLayer` 参数取 `MapBaseLayer.standard`（默认）或
`MapBaseLayer.satellite`：

| 档位 | 底图图层 | 注记图层 |
|---|---|---|
| `standard` | `vec`（矢量，PNG） | `cva` |
| `satellite` | `img`（卫星影像，JPEG） | `cia` |

两档都用同一套 WMTS 模板（`_wmtsTemplate(layer)`），只是换 `LAYER=` 参数。
地图页右侧竖轴提供切换按钮（`MapViewToggles` 的 `_BaseLayerToggle`），切换是
**临时视图状态、不落盘**——它是看地图时的临时偏好，不是用户设定。

**装在哪两页（2026-12-19 修正）**：`RouteMapPage`（`/route/:routeId/map`）与
`CompareMapPage`（`/compare/map`）。此前这段写的是「地图页右上竖轴」，指的是
`MapPage`（`app/lib/features/map/map_page.dart`）—— 而 `MapPage` 在 App 里
**没有任何路由能进去**（路由表见 `docs/UI-DESIGN.md` §2.2），用户在真机上从
来没见过那个按钮。共享组件抽到 `app/lib/features/shared/map/map_view_toggles.dart`，
由三页共用；测试钉在两个可达页面上
（`app/test/features/map/map_view_toggles_reachable_test.dart`）。

**为什么底图只有两档**：标准、卫星是底图，交通流是独立覆盖层。2026-12-20
复核[天地图公开地图服务](https://lbs.tianditu.gov.cn/server/MapService.html)，没有找到
可直接使用的实时交通图层；[数据服务](https://lbs.tianditu.gov.cn/data/dataapi.html)
中的「交通要素」是 2017 版地形数据的铁路和公路。历史 404 不能证明账号权限。

同日核对[高德交通态势查询 API](https://lbs.amap.com/api/webservice/guide/api/trafficstatus)：
该接口的公开支持城市清单未列贵阳，提供的是道路或区域查询，不是可直接叠加的透明瓦片。
这只说明该接口不满足本项目当前接入条件，不代表其它产品没有贵阳路况。

### 4.3.2 全图路况与线路路况（2026-12-20）

线路地图和对比地图共用 `TransitMapView`。切换底图不重置路况，两类开关都不落盘：

- **全图路况**默认关闭。未接入时标明「未接入」，点按可查看说明，没有开启语义，
  不发路网请求。已配置时按视口覆盖，不看公交线路、站表或车辆回包；显示独立署名。
  图层在底图滤镜之上、公交线与共线段通道之下。瓦片失败只提示路况未加载，
  不推断畅通，也不改变底图的降级状态。关掉移除图层，离开前台暂停版本刷新。
- **线路路况**只在线路地图提供，默认开启。使用逐路段实时路况
  （§4.6 / `docs/DATA-CONTRACT.md` §2），按方向在对应线路上画色带。随车辆
  回包更新，不靠拖动地图触发。两类开关互不修改，不请求全市公交去拼路网。

**接入前提**：当前构建尚无已核实、允许在天地图上叠加且覆盖贵阳的实时交通图源。
确认许可、客户端分发、署名、覆盖、配额和刷新条款后，才可在本地构建配置中填
`TRAFFIC_TILE_TEMPLATE` 和 `TRAFFIC_TILE_CREDIT`。前者为 HTTPS 透明 256px XYZ
瓦片模板（与底图相同的 Web Mercator 网格，10–18 级，包含 `{z}`、`{x}`、`{y}`
和 `{minute}`，后者为 Unix 分钟缓存版本，不代表上游采样时刻）；后者为公开署名。
模板会进入安装包，不可包含私密凭证。只在开启时向该图源发送可见瓦片坐标，
缓存按分钟换代，不复制天地图请求头、密钥或公交端点。离线测试只证明图层接线，
不证明任何服务的可用性、实时性或坐标对齐。

### 4.4 共站判定

上游站名可能带括号、编号：`喷水池`、`大十字②`、`人民大道(中)`。

```dart
/// 规范化站名：剥离括号及其内容、剥离末尾序号。
String normalizeStopName(String raw) {
  return raw
      .replaceAll(RegExp(r'[（(].*?[）)]'), '')   // 去括号内容
      .replaceAll(RegExp(r'[①②③④⑤⑥⑦⑧⑨⑩]'), '')  // 去圈号
      .trim();
}
```

**判定规则**：
1. `normalizeStopName(a) == normalizeStopName(b)` 且
2. `distance(a.position, b.position) <= 50m`

**两条都满足才算共站。** 仅名字相同但相距 500 m 的是不同站点（同名不同址在贵阳存在）。

### 4.5 性能

| 场景 | 预算 |
|---|---|
| 5 条线 + 50 辆车渲染 | ≥ 55 FPS |
| 共站计算（5 条线，各 30 站） | < 10 ms |
| 首次瓦片加载 | < 2 s |

**优化手段**：
- 共站计算结果缓存（线路组合不变时复用）
- 车辆 Marker 用 `flutter_map` 的 `MarkerLayer`，不用逐个 Widget
- 瓦片本地缓存（`flutter_map_cache`）

### 4.5.1 车辆补间的时间基准（2026-12-14，同日修正窗口起点）

上游观测时刻与本机时钟不同步：实测 `fetchLag` 从
3.6 秒到 49.7 秒不等，两轮观测时刻之差与实际流逝时间相差 57 秒（`SKEW=57065`）。
**因此补间的 t 一律以「两轮数据到达本机的时刻」为分母**：

```dart
// app/lib/domain/policies/vehicle_motion.dart
final Duration gap = current.observedAt.difference(from.observedAt);
// 窗口 = [本轮到达, 本轮到达 + gap]
final double raw = now.difference(current.observedAt).inMilliseconds / gap.inMilliseconds;
final double t = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
```

`VehicleSnapshot.observedAt` 由 `VehicleSnapshot.fromVehicles(vehicles, receivedAt: clockNow())`
填，**不是上游观测时刻**。用观测时刻做基准会让 `t` 超过 1 被钳死，车辆停在终点不动
（真机现象：车辆「闪现」到终点后不再移动）。

**窗口必须在「本轮到达」之后**。第一版把窗口取成 `[上一轮到达, 本轮到达]`，
但渲染帧的 `now` 永远晚于本轮到达时刻（数据先到，才轮到下一帧画），`t` 从第
一帧就已经 ≥ 1：车停在终点一动不动，只在下次刷新时跳一下。2026-12-14 真机
证据（100 路）：连拍 10 帧，前 9 帧标记质心 `88.23,802.31` 逐像素完全相同，
第 10 帧（一次轮询）才跳到 `88.20,800.74`；`adb logcat` 60 秒 1099 帧全是
`moving=0`。窗口改为 `[本轮到达, 本轮到达 + gap]` 后 `t` 才真正推进。

窗口长度取**实际两轮间隔** `gap`，不写死刷新间隔：轮询被限流或网络拖长时，
车仍以真实速度走完这段路，而不是加速跑完再停住。

不补间的情形（各自如实停在该轮观测位置，`travelling: false`）：第一轮没有起点、
两轮间隔为负（乱序到达）、间隔为 0、间隔 > `2 × maxAge`。`double.clamp` 遇 `NaN`
返回 `NaN`（下游会抛 `UnsupportedError`），必须显式判 `isFinite`。`travelling`
只在 `0 < t < 1` 时为真 —— `t == 0` 是窗口还没开始，`t == 1` 是已经走完，
两种都不该画运动指示。

### 4.6 首页布局（地图优先：上组 50% / 下组 36% / 中间留给地图）【已过时】

`app/lib/features/map/map_page.dart` 的 `Stack` 分五层。**没有 `AppBar`** ——
应用名只在 `MaterialApp.title`，这一页的顶栏永久吃掉 56dp，而地图才是唯一主要内容。

```
┌──────────────────────────────┐
│ 搜索框                        │  ← Stack[1] 上组，maxHeight = 50%
│ 已选线路条 / 空态提示条         │     （单 Column，两个兄弟节点）
│                              │
│                              │
│        地图（≥14%）           │  ← Stack[0] 底图占满，被浮层压住的部分不可交互
│                              │
│                              │
│ 收藏面板            ⊕（FAB）  │  ← Stack[3] 下组 maxHeight = 36%
│                  地图数据 ©   │  ← Stack[4] 来源标注
└──────────────────────────────┘
```

**上组与下组的高度上限是确定值**（`map_page.dart:210-211`）：

```dart
final double topLimit    = viewport.maxHeight * 0.50;
final double bottomLimit = viewport.maxHeight * 0.36;
```

两者之和 86% < 100%，所以**地图恒有至少 14% 可见**，不依赖内容是多是少。
上限不是 `constraints.maxHeight`：2026-11-17 之前的版本用
`Positioned(top: 8, left: 8, right: 8)` 却没给 `bottom`，
`LayoutBuilder` 拿到的 `maxHeight` 是 `Infinity`，那句
`maxHeight: constraints.maxHeight * 0.42` 算出 `Infinity`，「最多占 42%」从未生效 ——
383 条线路 chip 撑开铺满整屏，地图只剩一条缝，收藏面板被压在 chip 下面。

**搜索面板用 `Flexible` 包，不给固定高度**：

```dart
Flexible(
  child: _SearchPanel(
    controller: widget.search!,
    maxResultHeight: (topLimit - 100).clamp(72.0, 260.0),
  ),
),
```

输入框与结果列表都是内容驱动的，任何写死的高度估算都会在某些字体/密度下
差几像素并触发 `RenderFlex overflowed`（实测 360×640 下先溢 8dp、改完溢 28dp）。
交给 flex 分配后溢出在结构上不可能发生，`maxResultHeight` 退化为「最多这么高」。
上组外层**不再套 `SingleChildScrollView`**：两层可滚动容器会让手势归属不可预测，
搜索结果该自己滚（`search_view.dart` 内部 `ListView`）。

**383 条线路不进首页**，进底部弹层（`_openRouteSelector` → `showModalBottomSheet`
+ `RouteSelector`，带筛选框）。首页只显示**已选**的那几条（`SelectedRouteStrip`）；
一条都没选时是一条可点提示条「点这里选择线路，选中后地图上会画出走向」。
主操作 `FloatingActionButton.small`（`Icons.add_road`）放在 `bottom: bottomLimit + 8`，
与收藏面板分列两侧。天地图来源标注仍在右下角 —— 它是使用义务，任何情况下都得可见。

**为什么不是各占一角的 `Positioned`**（2026-11-16 更早一轮教训）：

曾经四个浮层各自 `Positioned`：选择器 `left: 8, top: 8`、搜索 `right: 8, top: 8`、
收藏 `left: 8, bottom: 8`、标注 `right: 8, bottom: 8`。前两个都 `maxWidth: 300`，
而测试机是 **360 dp** 宽，`8 + 300 + 300 + 8 = 616 > 360` 装不下 ——
后画的搜索面板整个盖住选择器（截图里选择器只剩「线路…」几个字）。
现在同一区域里只有**一个**面板，横向够不够用不再取决于屏幕宽度。

**回归测试** `app/test/features/map/map_page_layout_test.dart`（把窗口设成真机 360×640 dp）：

1. 搜索面板与已选条**不重叠**（`search.overlaps(strip)` 为 false，`strip.top >= search.bottom`），
   上组底边不压收藏面板标题（`search.bottom <= favorites.top`、`strip.bottom <= favorites.top`）。
2. 地图可见区 ≥ 14%（`favorites.top - strip.bottom >= 640 * 0.14`）。
3. 五个浮层全在屏内；来源标注不被收藏面板遮住。
4. 383 条可选线路时首页**一个 `FilterChip` 都不出现**；点提示条打开的弹层里能筛选、能选中。

**在 `800×600` 的默认测试窗口下这些 bug 复现不出来** —— 800 宽装得下两个 300dp 面板，
这正是早先那个覆盖问题漏到真机才被发现的原因。新测试一律用 360×640。

**新增浮层时**：先想清楚它属于上组还是下组，然后进那一组的 `Column`（兄弟节点
在布局上不可能重叠），不要新开一个独立的 `Positioned`。确实必须叠在地图某个角时，
在 `map_page_layout_test.dart` 里同时加一条与相邻浮层不重叠的断言。

### 4.6.1 判断布局是否正确的手段

**2026-11-17 订正**：本节曾断言「这台模拟器的 `screencap` 整体发灰、读不出文字，
不要靠截图判断布局」。**该断言的结论是错的** —— 当时是把 `read_image` 的缩略图
当成了原图。原始截图正常可读（mean RGB ≈ [218, 218, 211]，unique 45000–65000 色），
`read_image` 直接打开 1080×2400 原图就能看清文字与线条；要更清楚就 1:1 裁剪后看，
或按 `.dsh-tmp` 配方增强（`autocontrast(cutoff=1)` + `Color 2.2` + `Contrast 1.3`
→ `resize(432, 960)`）。

三种手段各有边界，**不能互相替代**：

| 手段 | 给什么 | 给不了什么 |
|---|---|---|
| widget 测试的 `tester.getRect` | 精确几何（逻辑 px），可断言 | 真实设备上的字体、瓦片、链接后的行为 |
| `ext.flutter.debugDumpApp` | 元素在不在、文案是什么 | 构造参数（`StopDotLayer` 之类不打印 `focusedStopId`）、真实偏移 |
| `adb exec-out screencap -p` + `read_image` | 用户真正看到的画面、像素级重叠判定 | 结构（谁画了这个字、它在哪个 widget 里） |

`debugDumpRenderTree`（约 30M 字符）配合本地分析脚本可以反推
某段文字的绝对坐标与祖先链，但有三条已知陷阱：

1. **必须先确认文件是新写的**（`ls -l` 看 mtime）—— 曾有一个陈旧 dump 让我连续
   十几轮读到同一个恒定值并得出错误结论。
2. **`ListView` 的子节点位移在 `parentData: layoutOffset=` 里，不在
   `offset=Offset(...)` 里**。只累加 `offset` 会让多个列表项算出同一个 y，看起来
   像重叠。判断重叠必须用像素行带。
3. 渲染树里的 `╎`（U+254E）等前缀字符会让只认 `[\s│┎]` 的正则漏匹配，字符类要写
   `[\s\u2500-\u257f]*`。

**真机点击坐标换算：`物理y = 逻辑y × dpr`，`物理x = 逻辑x × dpr`。不要加状态栏。**

依据：`dumpsys window` 的 `FlutterView{... 0,0-1080,2256}` —— Flutter 视图从屏幕
y=0 起（高 2256 = 752×3），状态栏 72 物理像素是系统叠在它上面的，不占 Flutter
布局高度，`debugDumpRenderTree` 的坐标同样相对屏幕顶边。

**这条写错过一次**：先写成 `物理y = 逻辑y × dpr + 72`，于是每一次点击都整体偏下
72 像素；地图点击命中半径按 `hitRadiusMeters` 只有 150 米（zoom 12.85 下约 26 物理
像素），结果「点站点永远点不中」被误判成 `onTap` 没接通，排查了很久。判别方法：
在 state 里加计数器、用 VM Service 读字段，看回调到底有没有到达。

---

### 4.7 焦点站（收藏时带走哪一站）

`app/lib/features/map/station_focus.dart` + `MapPage._onMapTap`。

**要解决什么**：收藏一条线路方向时，用户等的是**某一站**的车。上游
按候车站站序查 ETA，站名作不了主键——环线
的「火车站」出现在序号 1 与 20（`docs/DATA-CONTRACT.md` §2）。所以「用户
在看哪一站」必须落成一个具体站序，这就是焦点站。

**交互**（产品负责人 2026-11-16 决定）：地图上点一下站点 → 该站成为焦点站
并高亮；点空白处 → 清除焦点。收藏那一刻的焦点站站序写进
`FavoriteKey.stationSequence`，收藏面板据此查那一站的下一班。

没有焦点站时**不写站序**（`null`），UI 显示「未选择具体站点」并提示
「在地图上点一下要等的站」。**不拿首站顶上**——那是在替用户回答一个他没
回答的问题（AGENTS.md R2）。

#### 命中半径为什么必须封顶

`hitRadiusMeters` 先按缩放算「22 像素代表多少米」，再夹在
`[12, 150]` 米之间。

| 缩放 | 每像素米数（贵阳 26.6°N） | 22 像素原值 | 夹取后 |
|---|---|---|---|
| 10 | 546 | 12017 m | **150 m** |
| 13 | 17.07 | 375 m | **150 m** |
| 15 | 4.27 | 94 m | 94 m |
| 16 | 2.13 | 47 m | 47 m |
| 18 | 0.53 | 11.7 m | **12 m** |
| 20 | 0.13 | 2.9 m | **12 m** |

上限 150 米是关键那条：**zoom 13 时 22 像素等于 375 米**，而公交站间距
常见 300–600 米——不封顶就会在真机上「点的明明是这站、收藏的却是上一站」，
且高亮跳到别处，用户只会以为程序乱点。下限 12 米防街道级缩放时容差过窄。

**踩过的坑**：第一版只写了 `touchPixels * metersPerPixel(...)` 并按「1 像素
约 1.9 米」估算，实际是 17 米（漏了 `2^zoom * 256` 里的 256）。测试里
`closeTo(42.0, 2.0)` 直接报 `Actual: 375.75`，才发现这个错。

#### 命中判定的两条硬规则

1. **半径外返回 `null`，不退化成「最近的站」**。用户点空白就是取消选择；
   硬给一个 300 米外的站会让收藏带上完全错误的站序。
2. **比 `Stop.id`，不比站名也不比站序数字**。3 路的第 5 站与 1 路的第 5 站
   是两个地方；环线的同名站靠 `id` 里的站序段区分。

#### 取消线路时的焦点清理

`_dropStaleFocus` 监听选择变化：焦点站不属于任何仍在选中的线路时清空。
不清的后果是「用户看 3 路时点了第 5 站、换到 1 路后收藏，1 路第 5 站被记
下来了」——用户没有任何办法看出这个错。

回归测试：`app/test/features/map/station_focus_test.dart`（18 条，纯 Dart，
含环线同名站、半径外返回 null、距离相同时按 id 稳定）。

#### Widget 层回归：点站 → 收藏带站序

上面那批只测到数学零件。**「点站之后 `MapPage` 有没有把站序写进收藏」**这
一环由 `app/test/features/map/focus_station_favorite_test.dart`（4 条）承担：
真实 `MapPage` + 真实 `FavoritesController`，只替换仓储（内存实现），点地图
中心 → 焦点落到中心那一站 → 点图例星标 → 断言写进仓储的
`FavoriteKey.stationSequence`。伪造验证：把 `stationSequence: sequence` 改回
`null` → 3 条立刻变红。

写这类测试有三个坑，都不是产品缺陷：

1. **测试里没有 `--dart-define`**，`TiandituMap` 渲染 `TiandituMissingKeyNotice`，
   根本没有地图可点。为此 `MapPage` 有 `hasMapKeyOverride`（生产不传，默认
   `null` 走真实判断），测试传 `true`。同 `TiandituMissingKeyNotice` 头注。
2. **不能直接 `tester.tapAt`**。flutter_map 用 `PositionedTapDetector2` 区分
   单击/双击，单击要等 `doubleTapDelay`（默认 250ms）超时才回调 `onTap`；
   `tapAt` 只 pump 一帧，回调不来，表现为「点了地图但焦点站一直是 null」，
   结束时还报 `A Timer is still pending even after the widget tree was
   disposed`。正确姿势：`startGesture` → `pump(40ms)` → `up()` →
   `pump(400ms)`。
3. **触点要用地图控件的中心**，不能写死屏幕坐标。地图从 AppBar 下面开始，
   屏幕正中比地图中心高 28dp；zoom 13 下 28dp ≈ 476 米，早已出 150 米命中
   半径。用 `tester.getCenter(find.byType(TiandituMap))`。

星标要用 `find.descendant(of: find.byType(RouteLegend), ...)` 限定范围：收藏
面板的空态说明也用 `Icons.star_border`（`favorites_view.dart:54`），裸
`find.byIcon` 会命中两个，点错不报错、只在别处失败。


## 5. 天地图接入

### 5.1 申请

1. 访问 `https://console.tianditu.gov.cn/`
2. 注册个人账号（**需实名认证**，要身份证；未实名不能创建应用）
3. 「创建新应用」表单按下面填（2026-11-15 实际填写记录）
4. 配额：**每个服务每天 10000 次**（个人）；`vec` 与 `cva` 算**两个**服务

| 字段 | 填什么 | 为什么 |
|---|---|---|
| 应用名称 | 实时公交查询软件 | 任意，只给自己看 |
| 行业类别 | 交通物流、生活服务 | 任意 |
| **应用类型** | **浏览器端** | 见下 |
| 域名白名单 | **留空** | 留空 = 不限制来源域名 |

**应用类型为什么选「浏览器端」，不选「安卓端」（历史实测记录）：**

- 2026-11-15 至 11-16 的控制台与请求实测记录为：**浏览器端**涉及域名白名单、
  **服务器端**涉及出口 IP、**安卓端**涉及「发布版 SHA1 + 包名」。这些是当时
  的项目实测记录，不是对当前控制台能力的保证；改 key 前应在控制台重新核对。
- 本项目的地图瓦片由 `flutter_map` 用**普通 HTTP GET** 直接拉
  （`app/lib/features/shared/map/tianditu_tile_layer.dart` 的 `_vecTemplate` / `_cvaTemplate`），
  不经过天地图的原生 Android SDK。这种请求**不携带** SHA1 与包名，
  所以「安卓端」类型的 key 校验不过。
- 当时实测的浏览器端配置允许留空域名白名单并用于移动端请求；不要把这理解为
  来源限制或安全保护。当前可用的绑定、限制、撤销与告警能力尚未由官方资料确认。
- **但「浏览器端」还要求 User-Agent 像浏览器** —— 这一条当初漏掉了，
  直接导致第一个测试包的地图全灰（见 §5.1.1）。

#### 5.1.1 浏览器端 key 强制校验 User-Agent

2026-11-16 真机复现：APK 装到 Android 14 上，每个瓦片都回
`403` + `{"resolve":"Key权限类型为:浏览器端，请使用浏览器访问！","code":301012}`。

在宿主机用 curl 隔离变量（同一张瓦片、同一个 key），得到矩阵：

| 请求头 | 结果 |
|---|---|
| 无 UA、无 Referer | **403** `code 301012` |
| 只加 `Referer` | 403 |
| `User-Agent: flutter_map (com.guiyangbus.guiyang_transit)` | **403** |
| `User-Agent: Dart/3.13` | **403** |
| `User-Agent: Mozilla/5.0` | **200**，17344 B PNG |
| 完整浏览器 UA | 200，17344 B PNG |

结论：**UA 是唯一被校验的那一项**，`Referer` 完全不管用。

`flutter_map` 8.3.2 的 `TileLayer` 构造时会执行
`tileProvider.headers.putIfAbsent('User-Agent', () => 'flutter_map ($userAgentPackageName)')`
（`tile_layer.dart:282-284`），所以**只传 `userAgentPackageName` 是拦不住的**：
默认值就是那条 403 的 UA。必须预先在 `tileProvider.headers` 里放好
`User-Agent`，让 `putIfAbsent` 无值可补。

实现见 `app/lib/features/shared/map/tianditu_tile_layer.dart`：

- `tiandituBrowserUserAgent` —— UA 常量，形态是 Android 上的 WebKit/Chrome；
- `tiandituTileProvider()` —— 返回带该 UA 的 `NetworkTileProvider`，两个图层共用一份；
- `TiandituMap` 里两个 `TileLayer` 都传 `tileProvider:`。

回归测试在 `app/test/features/map/tianditu_tile_layer_test.dart` 的
「瓦片请求必须伪装成浏览器」组，其中「两个图层都拿到带浏览器 UA 的 provider」
这一条**必须依赖 `TiandituMap(hasKeyOverride: true)`**：没有 key 时会走
`TiandituMissingKeyNotice` 分支、不建 `TileLayer`，断言就永远跑不到。

**如果日后瓦片返回 403**，按这个顺序查，不要再改代码：

1. UA 是否被改回了 `flutter_map (...)` 或 `Dart/...`；
2. key 拼错 / 带空格（`hasTiandituKey` 用 `trim()` 判空，但拼进 URL 的是原值）；
3. 当日配额（个人**每服务** 10000/天，`vec` 与 `cva` 算两个服务）；
4. 白名单被误填过。

> 另注：UA 里**不得出现协议或域名**，CI 的 redline job 会拦 `https?://`
> 与域名形状。UA 本身（`Mozilla/5.0 (...) AppleWebKit/537.36`）不触发。

### 5.2 瓦片 URL

```
https://t{s}.tianditu.gov.cn/vec_w/wmts?
  SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0
  &LAYER=vec&STYLE=default&TILEMATRIXSET=w
  &FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}
  &tk={key}
```

| 图层 | LAYER 值 | 用途 |
|---|---|---|
| 矢量底图 | `vec` | 默认底图 |
| 矢量注记 | `cva` | 地名文字（叠加在 vec 上） |
| 影像底图 | `img` | 卫星图（可选） |
| 影像注记 | `cia` | 卫星图注记 |

`s` 子域：`0`–`7`，用于并发。

### 5.3 key 管理

**红线（AGENTS.md R5）**：key 不进 git。

```bash
# 开发
flutter run --dart-define-from-file=config/dev.json

# config/dev.json（.gitignore 已排除）
{ "TIANDITU_KEY": "你的key" }
```

```dart
const tiandituKey = String.fromEnvironment('TIANDITU_KEY');
```

发布构建使用仓库忽略的本地 `config/prod.json`。**不要把 key 写在命令行参数**、
源码、公开 Issue 或日志中：命令行可能进入 shell 历史或进程列表。Android release 应额外启用 Dart 混淆，并为每个版本
使用不同的符号目录（从 `app/` 执行）：

```bash
flutter build apk --release --target-platform android-arm64 \
  --dart-define-from-file=../config/prod.json \
  --obfuscate \
  --split-debug-info=../.dsh-tmp/flutter-symbols/0.1.0+1
```

把示例目录名替换成唯一的发布版本标识。符号文件用于还原混淆堆栈，应离线、
私密、按版本备份；不要提交或公开上传。根目录 `.gitignore` 忽略 `.dsh-tmp/`，
但忽略规则不等于备份，也不会解除已跟踪文件的跟踪。正式打包的签名、`prod.json`、
包体与真机验收完整步骤见 [Android 发布检查单](RELEASE.md)。

**安全边界**：`String.fromEnvironment` 的值会进入客户端二进制，并随瓦片请求发送；
任何拿到 APK、控制设备或观察运行时流量的人都可能提取它。Dart 混淆只提高
静态阅读成本，不加密 key，也不防反编译或运行时观察。因此这里的 key 是
**可提取的客户端凭据**，不是秘密；泄露影响应由维护者按其服务条款与实际
业务风险评估，本文不作配额、法律后果或服务商限制能力的保证。

如怀疑泄露，应在服务商控制台核对可用的停用/替换和用量能力；能力不明时先
联系服务商确认。更换后更新本地发布配置并重新构建。旧 APK 中的 key 无法
远程收回；不要继续把旧 key 用于新版本。

### 5.3.1 拿到 key 后怎么验（不跑 App 也能先验）

先用一条瓦片请求确认 key 本身有效。`tk` 换成你的 key，用浏览器或 `curl` 都行：

```
https://t0.tianditu.gov.cn/vec_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=vec&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX=12&TILEROW=1560&TILECOL=3324&tk=你的key
```

| 返回 | 含义 |
|---|---|
| 一张 PNG 图片 | key 有效，可以填进配置 |
| 一段 XML，含 `<ExceptionText>` | key 无效或配额用尽，看 XML 里的文字 |

再确认构建参数真的传进去了：

```bash
cd app
flutter run --dart-define-from-file=../config/dev.json
```

key 缺失或为空白时，`TiandituMap` 会显示 [TiandituMissingKeyNotice]
（`app/lib/features/shared/map/tianditu_tile_layer.dart`），**不会**退化成空白地图 ——
看到那个提示就说明是配置没生效，不是地图坏了。

### 5.4 配额保护

| 措施 | 说明 |
|---|---|
| 本地瓦片缓存 | 已下载瓦片不再请求，命中率通常 > 80% |
| 缩放级别限制 | 只允许 10–18 级（再低无意义，再高无数据） |
| 失败退避 | 瓦片 404/403 时指数退避，不重试到底 |
| 配额监控 | 记录当日请求数，超 8000 时降级为纯色底图并提示 |

---

## 6. 地图交互

| 手势 | 行为 |
|---|---|
| 单指拖动 | 平移 |
| 双指捏合 | 缩放（10–18 级） |
| 点击车辆 | 弹出车辆卡片（车号、状态、下一站、距离） |
| 点击站点 | 弹出站点卡片（站名、经停线路、各线 ETA） |
| 长按地图 | 显示该点坐标（调试用，release 关闭） |
| 双击 | 放大一级 |

**首次进入**：定位到用户当前位置（需权限）；无权限时定位到贵阳市中心 `(26.6470, 106.6302)`（GCJ-02）。

---

## 7. 无障碍

| 要求       | 实现                                       |
| ---------- | ------------------------------------------ |
| 色盲可辨   | 线路同时用颜色 + 线型区分（实线/虚线交替） |
| 大字体     | 支持系统字体缩放至 200%                    |
| 屏幕阅读器 | 车辆 Marker 有语义标签                     |
| 对比度     | 文字与底图对比度 ≥ 4.5:1                  |

---

## 8. 离线降级

| 状态 | 表现 |
|---|---|
| 无网络，有缓存瓦片 | 显示缓存瓦片 + 「离线模式」横幅 |
| 无网络，无缓存 | 纯色底图 + 站点与线路仍绘制 |
| 配额耗尽 | 纯色底图 + 提示「地图配额已用尽，明日恢复」 |

**站点与线路数据来自本地数据库，不依赖地图瓦片。** 因此即使底图不可用，功能仍可用。

---