# AI 代码约定

> 版本 1.0 · 最后更新 2026-11-01
> 这是本项目的代码风格与实现约定。**与通用 Dart 风格冲突时，以本文为准。**

---

## 1. 命名

| 类型 | 约定 | 例 |
|---|---|---|
| 类 / 枚举 / typedef | `PascalCase` | `Vehicle`、`EtaBasis` |
| 变量 / 函数 / 参数 | `lowerCamelCase` | `busNumber`、`computeSharedStops` |
| 常量（含 `static const`） | `lowerCamelCase` | `maxRoutes`、`defaultTimeout` |
| 私有成员 | 前缀 `_` | `_clock`、`_p1` |
| 文件 | `snake_case.dart` | `route_layer_manager.dart` |
| 测试文件 | `<被测文件>_test.dart` | `rate_limiter_test.dart` |
| 错误码常量 | `SCREAMING_SNAKE_CASE`，带域前缀 | `NET_TIMEOUT`、`PACK_CHECKSUM_MISMATCH` |
| 数据库表 | `snake_case` 复数 | `route_directions` |
| 数据库列 | `snake_case` | `bus_number` |

**禁止**：
- 缩写除非是公认的（`url`、`id`、`http` 可以；`veh`、`est` 不行）
- 匈牙利命名（`strName`、`iCount`）
- 单字母变量（循环计数器 `i` 除外）

---

## 2. 类型

### 2.1 严格模式

`analysis_options.yaml` 必须开启：

```yaml
analyzer:
  language:
    strict-casts: true
    strict-inference: true
    strict-raw-types: true
```

### 2.2 禁止 `dynamic`

```dart
// ❌
dynamic parseResponse(String json) { ... }
// ✅
Map<String, Object?> parseResponse(String json) { ... }
```

JSON 解析必须显式声明类型。用 `Object?` 而非 `dynamic`。

### 2.3 禁止裸 `!`

```dart
// ❌ 崩溃风险
final name = map['name']!;
// ✅
final name = map['name'];
if (name is! String) throw const FormatException('name is not String');
```

**例外**：`late final` 已确保初始化的字段、测试代码。

### 2.4 值对象用 `@immutable`

实体类必须：

```dart
@immutable
final class Vehicle {
  const Vehicle({required this.busNumber, ...});
  final String busNumber;
  ...
  @override
  bool operator ==(Object other) => ...;
  @override
  int get hashCode => ...;
}
```

用 `freezed` 也可以，但本项目**不用**（减少代码生成复杂度），手写 `==` / `hashCode` / `copyWith`。

### 2.5 `sealed class` 表达互斥状态

```dart
// ✅ 编译器强制 switch 穷尽
sealed class RealtimeResult {}
final class RealtimeSuccess extends RealtimeResult { ... }
final class RealtimeUnavailable extends RealtimeResult { ... }
final class RealtimeError extends RealtimeResult { final Failure failure; }
```

[车辆实时位置](../DATA-CONTRACT.md#车辆实时位置)的三态必须这样建模，**不得**用 `null` + `bool` 组合。

---

## 3. 异步与错误

### 3.1 每个 `catch` 必须产 `Failure`

```dart
// ❌
try { ... } catch (_) { return null; }
// ✅
try { ... } on SocketException catch (e, st) {
  return Failure.fromException(ErrorCodes.netOffline, e, st);
}
```

若确实要忽略，必须写明原因：

```dart
// 忽略：清理临时文件失败不影响主流程
try { await tmp.delete(); } catch (_) { /* 见上 */ }
```

### 3.2 `Future` 必须有超时

```dart
// ✅
await dio.post(url, data: form, options: Options(
  sendTimeout: const Duration(seconds: 10),
  receiveTimeout: const Duration(seconds: 10),
));
```

### 3.3 禁止 `.then` 链

统一 `async` / `await`。`.then` 会让错误传播路径难追。

### 3.4 禁止 `Future.delayed` 做轮询

轮询用 `Timer.periodic` + `Stream`，且必须在 `dispose` 时取消。见 `ADR-0009` 的 `autoDispose`。

---

## 4. 分层规则（强制）

| 规则 | 检查方式 |
|---|---|
| `domain/` 不得 import `flutter/*`、`drift`、`dio` | CI 脚本 grep |
| `features/` 不得 import `data/` | CI 脚本 grep |
| `core/` 不得 import `domain/` `data/` `features/` | CI 脚本 grep |
| 坐标转换只在 `core/coord/` | code review |
| `Failure` 映射只在数据层的 `error_mapper.dart` | code review |

CI 脚本（`.github/workflows/ci.yml`）：

```bash
# domain 不得依赖 flutter
if grep -rn "import 'package:flutter/" app/lib/domain/; then
  echo "ERROR: domain must not import flutter"; exit 1
fi
# features 不得直接依赖 data
if grep -rn "import 'package:.*\/data\/" app/lib/features/; then
  echo "ERROR: features must not import data"; exit 1
fi
```

---

## 5. 日志

### 5.1 禁止 `print`

用 `core/log/log.dart` 的 `log.d/i/w/e`。

### 5.2 禁止打印 URL

```dart
// ❌ 击穿端点保护
log.d('requesting $url');
// ✅
log.d('requesting ${EndpointVault.tag()}');  // 只打标记，不打值
```

### 5.3 禁止打印完整响应体

超过 2 KB 必须截断，且过 `redact()`。

---

## 6. 测试

### 6.1 命名

```dart
test('parseVehicles: arrival maps to arrived', () { ... });
```

格式：`<被测函数>: <场景> <预期>`

### 6.2 结构

```dart
group('RateLimiter', () {
  late FakeClock clock;
  late RateLimiter limiter;

  setUp(() {
    clock = FakeClock();
    limiter = RateLimiter(clock: clock);
  });

  test('burst of 3 passes immediately', () async { ... });
});
```

### 6.3 禁止真实网络

```dart
// ❌
final response = await dio.get('https://...');
// ✅
final response = await dio.get('https://...', 
  options: Options(...)); // 用 MockDio 或 fixture
```

CI 环境无网络（`AGENTS.md` R4）。

### 6.4 禁止真实等待

时间相关测试必须注入 `FakeClock`。

```dart
// ❌ 测试跑 15 秒
await Future.delayed(const Duration(seconds: 15));
// ✅
clock.advance(const Duration(seconds: 15));
```

### 6.5 覆盖要求

| 层 | 覆盖率 |
|---|---|
| `core/` | ≥ 90% |
| `domain/` | ≥ 80% |
| `data/` 关键路径（解析、映射、校验） | 100% |
| `features/` | 主交互 + **全部错误态** |

### 6.6 每个 fixture 必须脱敏

测试用的响应 JSON 里的 host、token 必须替换成占位符。**不得把真实端点写进测试文件**（那等于把端点提交进仓库）。

---

## 7. 注释

### 7.1 只写「为什么」，不写「是什么」

```dart
// ❌ 废话
// 遍历所有车辆
for (final v in vehicles) { ... }

// ✅ 解释原因
// 上游状态除到站和行驶外还有其它值，语义未知，
// 故归为 unknown 而非猜测（DATA-CONTRACT.md §2）
final status = switch (state) {
  State.arrived => VehicleStatus.arrived,
  State.moving => VehicleStatus.moving,
  _ => VehicleStatus.unknown,
};
```

### 7.2 未知项必须标 `TODO` + 引用文档

```dart
// TODO(DATA-CONTRACT §7.3): 上游未给的字段保持 null，不得填 0 或默认值。
// 例：无 ETA 时返回 null，不得返回 Duration.zero。
```

### 7.3 公开 API 必须有 `///`

`domain/` 与 `core/` 的所有公开成员必须有文档注释。

---

## 8. 依赖

### 8.1 新增依赖需要理由

PR 描述中说明：为什么现有依赖不够、包体积影响、维护状态、是否有原生代码。

### 8.2 优先纯 Dart 包

有原生代码的包会破坏 iOS/鸿蒙的可编译性（ADR-0001）。

### 8.3 禁止的包

| 包 | 原因 |
|---|---|
| `get` / `getx` | 隐式依赖，难测试（ADR-0009） |
| `isar` | 维护不稳定，有数据损坏报告（ADR-0003） |
| 任何需要改 `android/` 或 `ios/` 原生配置的包 | 破坏可编译性 |

---

## 9. 提交

Conventional Commits：

```
<type>(<scope>): <subject>

<body>

<footer>
```

| type | 用途 |
|---|---|
| `feat` | 新功能 |
| `fix` | 修复 |
| `docs` | 文档 |
| `refactor` | 重构（不改行为） |
| `test` | 测试 |
| `chore` | 构建/工具 |
| `perf` | 性能 |

`scope` 用层名或功能名：`core/coord`、`features/map`、`data`、`docs`。

示例：

```
feat(data): 解析实时车辆列表

车辆状态有未知值时归为 VehicleStatus.unknown。
采集时间用毫秒（DATA-CONTRACT §2）。

Closes #12
```

---

## 10. 格式化

```bash
dart format lib test --line-length 100
```

行宽 **100**（默认 80 对 Dart 偏窄）。

---

## 11. 禁止清单（速查）

| ❌ 禁止 | ✅ 替代 |
|---|---|
| 明文 URL 字面量 | `EndpointVault.reveal()` |
| `dynamic` | `Object?` |
| 裸 `!` | 类型检查 |
| `print` | `log.d/i/w/e` |
| `catch (_) {}` | 产 `Failure` 或写明原因 |
| `.then` 链 | `async`/`await` |
| `Future.delayed` 轮询 | `Timer.periodic` + `dispose` 取消 |
| 测试访问网络 | fixture + mock |
| 测试真实等待 | `FakeClock` |
| 猜上游字段语义 | 标 `TODO` + 引用文档 |
| 用默认值填缺失数据 | 返回 `null` / `unavailable` |
| 在 `features` import `data` | 通过 `domain` 接口 |
| 在 `domain` import `flutter` | 纯 Dart |
| 坐标在 UI 层偏移 | `core/coord/` |
