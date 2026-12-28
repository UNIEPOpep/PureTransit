# ADR-0009：状态管理选 Riverpod

- 状态：已采纳
- 日期：2026-10-30
- 决策者：项目作者

---

## 背景

需要状态管理方案处理：

- 实时车辆列表（定时刷新，需自动释放订阅）
- 选中线路集合（最多 5 条，多个页面共享）
- 收藏（持久化，变更后要通知多个页面）
- 静态包导入进度
- 地图图层配置

特点：**存在大量「依赖上游异步数据 + 需要跨页面共享 + 需要定时轮询」的状态**。

---

## 候选方案

| 方案 | 优势 | 劣势 |
|---|---|---|
| **A. Riverpod** | 编译期安全；无 `BuildContext` 依赖；`AsyncValue` 原生支持加载/错误/数据三态；`autoDispose` 自动清理 | 概念多（Provider/Notifier/Ref）；学习曲线 |
| B. Provider（官方推荐入门） | 简单；文档多 | 运行时错误（ProviderNotFound）；异步需自己封装；无编译期安全 |
| C. BLoC | 事件驱动清晰；可测试性强 | 样板代码极多（每个状态要 Event/State/Bloc 三个类） |
| D. `setState` + `InheritedWidget` | 零依赖 | 跨页面共享困难；定时刷新管理混乱 |
| E. GetX | 代码量少 | 隐式依赖、难以测试、社区争议大 |

---

## 决策

**选 A：Riverpod（`flutter_riverpod` + `riverpod_annotation`）。**

---

## 理由

1. **`AsyncValue` 直接匹配本项目需求**：每个数据请求都有「加载中 / 成功 / 失败」三态，且失败时要用 `Failure` 双轨呈现（`ERRORS.md`）。`AsyncValue` 天生表达这三态，不需要自己写 `sealed class Loading/Success/Error`。
2. **编译期安全**：Provider 声明错会在编译时报错，而不是运行时 `ProviderNotFoundException`。单人项目没有 code review 兜底，编译期检查很重要。
3. **`autoDispose` 解决轮询泄漏**：车辆数据用 `StreamProvider.autoDispose`，离开地图页自动取消定时器。这是最容易出 bug 的地方。
4. **不依赖 `BuildContext`**：`domain` 层用例可以在 provider 里组合，测试时用 `ProviderContainer` 直接测，不需要 `pumpWidget`。
5. **`ref.watch` 精确重建**：多线路叠加时，改一条线的颜色不应重建整张地图。

### 为什么不选 BLoC

每个异步状态要写 Event + State + Bloc 三个类。5 个功能就是 15 个类。对单人项目，这些样板代码是纯负担。

### 为什么不选 Provider

运行时错误 + 异步要手写封装。Riverpod 是同一个作者为解决 Provider 的这些问题而做的，没有理由选旧方案。

---

## 后果

### 正面

- 三态处理标准化
- 自动释放，无泄漏
- 测试友好（`ProviderContainer` 直接测，不用 widget test）

### 负面

- **概念多**：`Provider` / `NotifierProvider` / `FutureProvider` / `StreamProvider` / `AsyncNotifierProvider`，选错会别扭
- **代码生成**：用 `riverpod_annotation` 需要 `build_runner`，与 Drift 共用同一次生成
- **`ref` 生命周期**：在 `initState` 里用 `ref` 会出错，需要 `ConsumerStatefulWidget`

### 后续约束

- 一律用代码生成写法（`@riverpod`），不手写 `Provider(...)`，保持风格统一
- 数据请求一律用 `AsyncNotifierProvider` 或 `StreamProvider`，不用 `FutureProvider` + 手动 `setState`
- **禁止**在 `features` 里 `ref.watch` 一个 `data` 层的具体实现，只能 watch `domain` 层的仓储接口对应的 provider
- Provider 文件放在 `features/<name>/<name>_provider.dart`

---

## 与其他决策的关系

- 与 ADR-0008 配合：provider 是 `features` 层的入口，它依赖 `domain` 的用例，不直接依赖 `data`
- 与 ADR-0003 配合：Drift 的 `AppDatabase` 通过 `Provider` 注入，便于测试时替换成内存库
- 与 `ARCHITECTURE.md` §4 配合：`RateLimiter`、`EndpointVault` 都是单例，用 `Provider` 保证全局唯一（限流必须是全局的，不能每页一个）
