# ADR-0008：四层架构 features / domain / data / core

- 状态：已采纳
- 日期：2026-10-30
- 决策者：项目作者

---

## 背景

Flutter 项目常见的组织方式有三种：按类型分层（`models/` `services/` `widgets/`）、按功能分包（`features/route/`）、以及 Clean Architecture 式分层。

本项目特点：

- 单开发者，代码要能半年后还看得懂
- 数据源会变（MVP 第三方实时服务 → 二期可能加政府数据）
- 上游语义多变且部分未知，需要把「协议细节」隔离在一处
- 无后端，`data` 层职责重（网络 + 本地库 + 静态包）

---

## 候选方案

| 方案 | 优势 | 劣势 |
|---|---|---|
| **A. 四层：`core` / `domain` / `data` / `features`** | 依赖方向单向；协议隔离；UI 与数据解耦 | 文件数多；简单功能也要走三层 |
| B. 按类型分层（`models`/`services`/`widgets`） | 上手快 | 功能横跨多目录；改一个功能要动 5 个文件夹；无依赖约束 |
| C. 按功能分包（`features/route/{model,service,widget}`） | 功能内聚 | 跨功能共享的数据模型会重复；无强制依赖方向 |
| D. 完整 Clean Architecture（含 `presentation`/`application`/`domain`/`infrastructure`） | 最规范 | 单人项目过度设计；样板代码多 |

---

## 决策

**选 A：四层，依赖方向固定为**

```
features ──▶ domain ◀── data
                 ▲
               core（无依赖）
```

| 层 | 职责 | 允许依赖 |
|---|---|---|
| `core/` | 无业务的基础设施：坐标转换、端点保管、限流、错误模型、时间 | 无（只用 Dart SDK + 少量纯 Dart 包） |
| `domain/` | 实体、仓储接口、用例、业务策略 | `core` |
| `data/` | 仓储实现：上游客户端、Drift、静态包 | `core` + `domain` |
| `features/` | UI 与状态 | `core` + `domain`（**不得** import `data` 的实现） |

---

## 理由

1. **协议隔离是刚需**：上游字段语义多变（车辆状态、实时数据可用性、采集时间），且部分未知。把这些细节全部关在 `data/` 里，上层永远只看到 `Vehicle` 实体。上游改协议时只改一个目录。
2. **依赖方向强制可检查**：`domain` 不 import `flutter` 意味着领域逻辑可以用纯 Dart 测试，跑得飞快。这是单人项目保持测试意愿的关键。
3. **`features` 不 import `data`**：让「换数据源」不影响 UI。二期接政府数据时，UI 层零改动。
4. **`core` 无依赖**：坐标转换、脱敏这些必须能被任何层使用，且必须能被独立测试。
5. **比 Clean Architecture 少一层**：没有单独的 `presentation` / `application`。`features` 直接持有用例调用 + Riverpod provider。单人项目不需要那么多样板。

### 为什么不用按功能分包

共站计算、坐标转换、端点保护这些是**跨功能**的。按功能分包会导致要么重复实现，要么建一个隐式的 `shared/` 目录——那不如显式分层。

---

## 后果

### 正面

- 依赖方向可被 lint / 脚本检查
- 领域逻辑测试无需 Flutter 环境
- 换数据源不动 UI

### 负面

- **样板代码**：加一个功能要写实体、仓储接口、仓储实现、用例、provider、页面
- **简单功能也走三层**：例如「显示收藏列表」也要 `FavoriteRepository` + `GetFavorites` + provider
- **容易走形**：没有强制检查时，开发者会图省事在 `features` 里直接调 `data`

### 后续约束

- **必须有依赖检查**：CI 中加脚本，检查 `domain/` 无 `flutter`/`drift`/`dio` import，`features/` 无 `data/` import（AGENTS.md R3）
- 小功能可以合并用例与仓储（不为一个查询写三个类），但**层不能跨**
- `core/` 新增依赖需在 PR 中说明理由

---

## 目录映射

```
app/lib/
├── core/
│   ├── coord/        # GCJ-02 转换
│   ├── endpoint/     # EndpointVault
│   ├── net/          # RateLimiter
│   ├── error/        # Failure, redact
│   └── time/         # Clock（可注入，便于测试）
├── domain/
│   ├── entities/     # Route, Stop, Vehicle, ArrivalEstimate
│   ├── repositories/ # 抽象接口
│   ├── usecases/     # GetVehicles, GetEtaForStops...
│   └── policies/     # 共站判定、置信度分级
├── data/
│   ├── …             # 上游客户端 + 解析 + error_mapper
│   ├── local/        # Drift 表、DAO、迁移
│   ├── staticpack/   # 静态包下载、校验、导入
│   └── repositories/ # 实现 domain 的接口
└── features/
    ├── map/          # 地图 + 图层
    ├── route/        # 线路详情
    ├── stop/         # 站点详情
    ├── search/       # 搜索
    ├── favorites/    # 收藏
    ├── eta/          # ETA 展示组件
    └── stats/        # 历史统计
```

---

## 相关

- `ARCHITECTURE.md` §2：分层职责详表
- AGENTS.md R3：禁止跨层调用
