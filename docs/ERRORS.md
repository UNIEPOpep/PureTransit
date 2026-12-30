# 错误模型与文案

> 版本 1.1 · 最后更新 2026-12-26
> **同步口径**：§3 各表的 `message` / `hint` / `severity` / `retryable` 与 `app/lib/core/error/error_codes.dart`（共 36 个 `ErrorSpec`）保持一致；UI 若另外包装错误文案，以实际控件为准。
> 用户需求（2026-10-30）：**错误信息 = 原始信息 + 中文翻译（双轨呈现）**。

---

## 1. 设计原则

### P1 双轨呈现

每个错误同时展示：

1. **中文翻译**：用户能看懂的、告诉他怎么办的一句话
2. **原始信息**：上游原文、异常类型、堆栈摘要，可折叠

**为什么**：这是个人项目，作者本人是主要用户，需要原始信息排查问题。但「原始信息」不能是唯一展示——否则每次出错都要去翻日志。

### P2 原始信息必须脱敏

上游原文可能包含完整 URL、token、设备指纹。

**红线（AGENTS.md R6）**：`raw` 展示前必须过 `redact()`。否则击穿 `EndpointVault` 的端点保护（见 `SECURITY.md` §4）。

### P3 不吞异常

每个 `catch` 必须产出 `Failure`，或在代码中显式注释为什么可以忽略（AGENTS.md R10）。

---

## 2. `Failure` 模型

```dart
final class Failure {
  /// 稳定错误码，用于 UI 分支与日志聚合。见 §3。
  final String code;

  /// 面向用户的中文文案。见 §3 表格。
  final String message;

  /// 用户可执行的下一步建议。可空。
  final String? hint;

  /// 脱敏后的原始信息。仅详情页展示。
  final String? raw;

  /// 发生时刻（本地时钟）。
  final DateTime at;

  /// 严重性，决定 UI 呈现强度。
  final Severity severity;

  /// 是否可重试（决定是否显示"重试"按钮）。
  final bool retryable;
}

enum Severity { info, warning, error, fatal }
```

---

## 3. 错误码表

### 3.1 网络层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `NET_OFFLINE` | 网络未连接 | 请检查网络设置 | warning | true |
| `NET_TIMEOUT` | 请求超时 | 网络较慢，请稍后重试 | warning | true |
| `NET_DNS` | 无法解析服务器地址 | 请检查网络或稍后重试 | error | true |
| `NET_TLS` | 安全连接失败 | 可能是网络中间人劫持，请勿在公共 Wi-Fi 下使用 | error | false |
| `NET_CONN_RESET` | 连接被中断 | 请稍后重试 | warning | true |

### 3.2 上游业务层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `UPSTREAM_DENIED` | 数据源拒绝访问 | 可能已被限制，请稍后再试 | error | false |
| `UPSTREAM_RATE_LIMITED` | 请求过于频繁 | 已进入冷却，请等待后再试 | warning | false |
| `UPSTREAM_STATUS_NOT_1` | 数据源返回失败 | — | error | true |
| `UPSTREAM_NO_DATA` | 该线路暂无实时数据 | 可能尚未发车或已收班 | info | true |
| `UPSTREAM_SCHEMA_CHANGED` | 数据格式已变化 | 请更新 App | error | false |
| `UPSTREAM_UNKNOWN_STATUS_TYPE` | 车辆状态未知 | — | info | true |

**`UPSTREAM_NO_DATA` 与 `UPSTREAM_STATUS_NOT_1` 必须分开。**
前者是「正常但没车」（如深夜），后者是真失败。合并会导致用户误以为服务坏了。

### 3.3 解析层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `PARSE_NON_JSON` | 返回数据无法解析 | — | error | true |
| `PARSE_MISSING_FIELD` | 数据缺少必要字段 | 数据格式可能已变化 | error | false |
| `PARSE_TYPE_MISMATCH` | 数据类型不符 | 数据格式可能已变化 | error | false |
| `PARSE_EMPTY_LIST` | 未获取到车辆 | 可能尚未发车 | info | true |

### 3.4 本地存储层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `DB_OPEN_FAILED` | 本地数据库打开失败 | 请重启 App | fatal | false |
| `DB_QUERY_FAILED` | 本地数据读取失败 | 请重启 App | error | true |
| `DB_MIGRATION_FAILED` | 数据升级失败 | 请重装 App（收藏将丢失） | fatal | false |
| `DB_DISK_FULL` | 存储空间不足 | 请清理设备空间 | error | false |

### 3.5 静态包层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `PACK_DOWNLOAD_FAILED` | 统计包下载失败 | 将使用已有数据 | warning | true |
| `PACK_CHECKSUM_MISMATCH` | 统计包校验失败 | 已拒绝该包，使用已有数据 | warning | true |
| `PACK_SIGNATURE_INVALID` | 统计包签名无效 | 已拒绝该包 | error | false |
| `PACK_IMPORT_FAILED` | 统计包导入失败 | 已回滚到上一版本 | warning | true |
| `PACK_VERSION_INCOMPATIBLE` | 统计包版本不兼容 | 请更新 App | error | false |
| `PACK_ABSENT` | 没有可用的离线数据包 | 请重新安装 App，或在设置里恢复离线数据包 | fatal | true |

> **在线检查更新的界面状态补充（`pack_update_controller.dart`，非新错误码）**：离线包在线检查失败时不会改动以上 `ErrorCodes` 的 `ErrorSpec`，而是把 `Failure.message` 拼接为「`<failure.message>` · 旧包仍可用」显示在设置页状态栏（未配置时 `PACK_UPDATE_NOT_CONFIGURED` 显示「未配置更新源」）。因此用户看到的是如「统计包下载失败 · 旧包仍可用」（message 里仍写「统计包」属历史命名，指代同一离线数据包）。`PACK_ABSENT` 在首次无包时进入 `/startup-failure` 页，该页提供「重置离线数据」（调用 `catalogDao.resetPackData()` 后重导内置包，不删收藏与偏好），而非在设置页恢复。

### 3.6 地图层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `MAP_KEY_MISSING` | 地图密钥未配置 | 请联系开发者 | fatal | false |
| `MAP_TILE_FAILED` | 地图瓦片加载失败 | 已降级为纯色底图 | warning | true |
| `MAP_QUOTA_EXCEEDED` | 地图配额已用尽 | 明日自动恢复 | warning | false |
| `MAP_LOCATION_DENIED` | 未授予定位权限 | 可在设置中开启，或手动搜索站点 | info | false |
| `LOCATION_SERVICE_DISABLED` | 手机定位服务未开启 | 请在系统设置里打开位置信息，或手动搜索站点 | info | false |
| `LOCATION_TIMEOUT` | 定位超时 | 换个位置再试，或手动搜索站点 | warning | true |
| `LOCATION_UNAVAILABLE` | 暂时无法定位 | 请稍后重试，或手动搜索站点 | warning | true |

### 3.7 客户端自身（构建与配置）

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `CLIENT_BUILD_INCOMPLETE` | 安装包不完整 | 请重新安装或联系开发者 | fatal | false |

**为什么需要这一层。** 2026-11-16 真机验收暴露出一条真实的坏路径：
`EndpointVault.reveal()` 在端点未生成时抛 `StateError`，而它不是 `Failure`，
于是一路冒到 `unawaited` 里，搜索框永久停在「正在搜索…」——**界面上看不出
任何失败**，这正是 R10 要禁的形态。

这类错误与网络、上游、解析都无关：请求根本没发出去，是**装机的那份二进制
缺了构建产物**（或端点未配置）。把它们塞进 `MAP_KEY_MISSING`（语义是地图
密钥）或 `UPSTREAM_SCHEMA_CHANGED`（文案是「数据格式已变化」，会把人引向
抓包）都会误导排查方向，所以单列一层。

`CLIENT_BUILD_INCOMPLETE` 用 `fatal` + `retryable: false`：重试同一份包
不会有任何不同结果，用户唯一能做的就是重装或联系开发者。

#### 应用更新（设置页局部错误）

更新失败不阻断查车。`APP_UPDATE_CHECK` 和 `APP_UPDATE_DOWNLOAD` 表示两处来源都未能给出可用结果，分别提供检查或下载重试；不可显示“已是最新”。`APP_UPDATE_INVALID` 拒绝无效目标，`APP_UPDATE_STORAGE` 提示检查可用空间，`APP_UPDATE_PLATFORM` 表示系统能力、安装包复核或交接失败，`APP_UPDATE_FAILED` 是未预期失败的兜底。`APP_UPDATE_CANCELLED` 是用户主动取消，恢复下载入口，不切换来源。上述状态不展示请求地址、系统文件路径、原始响应和临时参数。

安装来源许可和会话提交不代表更新完成；系统要求用户操作时仅在前台打开确认界面，取消可复用已经下载的 APK。系统阻止、空间不足、不兼容、冲突、无效包和超时分别提示，只有读取到真实安装版本才能确认版本变化。离线包的自动检查失败不弹窗且不覆盖旧包；若事务已经提交但内存目录重读失败，提示重启应用刷新目录，不声称已回滚。

### 3.8 输入校验层

| code | 中文文案 | hint | severity | retryable |
|---|---|---|---|---|
| `INPUT_EMPTY_QUERY` | 请输入搜索内容 | — | info | false |
| `INPUT_NO_RESULT` | 未找到匹配结果 | 试试更短的关键词 | info | false |
| `INPUT_TOO_MANY_ROUTES` | 最多同时显示 5 条线路 | 请先取消一条 | info | false |

---

## 4. 脱敏规则

### 4.1 `redact()` 实现要求

```dart
/// 脱敏。所有 Failure.raw 必须经过此函数。
String redact(String input) {
  return input
      // 完整 URL → 只保留路径
      .replaceAllMapped(
        RegExp(r'https?://[^\s"''<>]+'),
        (m) => _redactUrl(m[0]!),
      )
      // 长十六进制串（可能是 token / 密钥）
      .replaceAll(RegExp(r'\b[0-9a-fA-F]{16,}\b'), '<REDACTED_HEX>')
      // 常见敏感参数名
      .replaceAll(
        RegExp(r'(tk|key|token|appkey|sign|secret|password)=[^\s&"]+',
            caseSensitive: false),
        r'$1=<REDACTED>',
      );
}
```

### 4.2 URL 脱敏规则

```
https://example.invalid/query?token=private
  → <host-redacted>/query?token=<REDACTED>
```

**保留**：路径、全部 query key、**白名单 key 的 value**（见下）
**移除**：host、白名单之外的 query value

**为什么保留 query key**：排查时需要知道请求了哪项操作。value 才是敏感的。

**value 白名单**：只保留操作编号。它的值是一个 1–3 位整数，
本身不携带身份信息，却是定位「哪个接口出的错」的唯一线索；抹掉它，
`raw` 就只剩一串 `<REDACTED>`，排查价值归零。

**为什么不做成「保留所有 value」**：请求可能会把密钥、线路标识、经纬度
拼进 query。白名单是封闭集合，新增接口时漏配的后果只是「多抹掉一个 value」，
而不是「多泄漏一个 value」—— 两者代价不对称，所以选封闭集合。

> 本节曾在示例（保留白名单值）与正文（移除全部 value）之间自相矛盾。
> 2026-11-02 以白名单收敛，示例与正文自此一致。

### 4.3 禁止出现在 `raw` 中的内容

| 内容 | 处理 |
|---|---|
| 完整域名 | `<host-redacted>` |
| 地图 key / 政府 appkey | `<REDACTED>` |
| 设备 ID / IMEI / Android ID | 直接不采集 |
| 用户位置精确坐标 | 保留到小数点后 3 位（约 100 m 精度） |
| 完整响应体（> 2 KB） | 截断到 2 KB + `…[truncated]` |

**坐标舍入的边界（实现约定）**：

- 只处理「小数点后 ≥4 位」的数，`26.647` 这种已经 ≤3 位的原样保留。
- 坐标规则用后行断言 `(?<![\d.])` 排除小数中间段，用前行断言 `(?![\d])`
  排除更长的数被截半；否则 `26.6470123456789012345` 会被从中间切开。
- **长十六进制规则（§4.1 第 2 条）必须带同样的后行断言** `(?<![\d.])`。
  否则 `0.00669342162296594323` 的小数部分会被当成 23 位十六进制串整体
  替换成 `<REDACTED_HEX>`，坐标规则根本没机会跑。加了断言之后它走坐标规则，
  得 `0.007`——这是「≥4 位小数一律舍到 3 位」的正常结果，不是误伤。
- 整数、版本号（`v1.2.3`）、时间戳不受影响。

---

## 5. UI 呈现

### 5.1 三种强度

| severity | 呈现 | 示例场景 |
|---|---|---|
| `info` | 内联浅色条，3 秒自动消失 | 该线路暂无实时数据 |
| `warning` | 内联黄色条，需手动关闭 | 网络较慢、统计包下载失败 |
| `error` | 卡片，含「重试」按钮 | 数据获取失败 |
| `fatal` | 全屏，阻断操作 | 数据库打不开 |

### 5.2 双轨展示布局

```
┌─────────────────────────────────────────┐
│                                   ⚠ 数据获取失败                           [×] │
│                                                                                  │
│                              数据源返回失败，请稍后重试                          │
│                                                                                  │
│                                 [重试]  [查看详情 ▾]                            │
└─────────────────────────────────────────┘

点击「查看详情」展开：
┌─────────────────────────────────────────┐
│                            错误码    UPSTREAM_STATUS_NOT_1                       │
│                              时间      2026-11-01 08:15:23                       │
│ 原始信息  ┌────────────────────────────┐           │
│           │                 <host-redacted>/query                  │           │
│           │                        请求未成功                      │           │
│           │                       查询条件无效                     │           │
│           └────────────────────────────┘           │
│                                    [复制] [关闭]                                 │
└─────────────────────────────────────────┘
```

### 5.3 不可折叠的错误

`fatal` 级错误不提供「查看详情」的折叠，直接全屏展示原始信息——因为此时 App 已无法正常工作，用户需要完整信息来反馈。

---

## 6. 日志

### 6.1 分级

| 级别 | 生产构建 | 内容 |
|---|---|---|
| `debug` | 关闭 | 详细流程 |
| `info` | 开启（本地环形缓冲 500 条） | 状态转换 |
| `warning` | 开启 | 可恢复问题 |
| `error` | 开启 | 失败 |

### 6.2 红线

- **禁止打印 URL**（AGENTS.md R7）
- **禁止上传日志**（产品原则 P3：无埋点）
- 日志只在本地环形缓冲，用户可手动导出

### 6.3 导出格式

用户手动触发「导出诊断信息」时，生成脱敏后的文本文件：

```
=== 诊断信息 ===
App 版本：0.1.0 (1)
构建：release
平台：Android 14
时间：2026-11-01T08:20:00+08:00

=== 最近错误（最多 50 条）===
[08:15:23] UPSTREAM_STATUS_NOT_1
  <host-redacted>/query?token=<REDACTED>
  查询条件无效

=== 最近警告 ===
...
```

**导出内容必须再过一遍 `redact()`。**

---

## 7. 测试要求

| 测试 | 断言 |
|---|---|
| 每个错误码有中文文案 | 遍历 `code` 枚举，`message` 非空且非英文 |
| `redact()` 覆盖 | 输入含 URL/hex/token 的字符串，输出不含它们 |
| URL 脱敏保留路径 | `<host-redacted>/query?token=<REDACTED>` 含 `/query` |
| 双轨呈现 | Widget 测试：错误卡片含中文文案，展开后含原始信息 |
| `retryable` 一致 | `retryable == true` 的 UI 必须有重试入口 |
