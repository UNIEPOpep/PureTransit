# ADR-0010：静态包格式与签名

- 状态：已采纳
- 日期：2026-10-30
- 决策者：项目作者

---

## 背景

离线管道（ADR-0012）产出的聚合数据需要一种格式交给客户端。要求：

1. **可校验完整性**：传输中损坏要能发现
2. **可校验来源**：防止中间人替换成伪造数据
3. **可增量更新**：不能每次全量下载
4. **可版本共存**：新包坏了要能回退到旧包
5. **体积可控**：目标 < 15 MB（`ARCHITECTURE.md` §7）

---

## 候选方案

| 方案 | 完整性 | 来源验证 | 增量 | 备注 |
|---|---|---|---|---|
| **A. JSON + manifest + Ed25519 签名** | SHA-256 | ✅ 非对称签名 | 按文件级 | 实现简单，纯 Dart 可验签 |
| B. SQLite 文件直接分发 | 需外部校验 | 需外部签名 | ❌ 全量 | 简单但无增量、无版本共存 |
| C. ZIP + 签名 | 每文件 CRC | ✅ | ❌ 全量 | 解压后仍需校验 |
| D. Protobuf + 签名 | 需外部校验 | ✅ | 按字段 | 需 schema 管理，调试困难 |
| E. 无签名，仅 HTTPS | 传输层 | ❌ 依赖 TLS | — | 一旦静态托管被攻破无法发现 |

---

## 决策

**选 A：JSON 文件集 + `manifest.json` + Ed25519 签名。**

### 包结构

> 2026-12-26 补充：除最初列出的 `routes/stops/route_stops/stats/meta` 外，现行包还包含 `polylines.json`、`route_first_last.json`、`metro_links.json`、`route_fares.json`（共 10 个数据文件写入 `manifest.files`，字段契约见 `docs/ARCHITECTURE.md` §6.5–§6.7）。内置包输出在 `app/assets/staticpack/v1/`；`data-dist/v1/` 只是可选输出目录。阶段二在线更新按 `files[]` 逐文件 HTTPS 下载 JSON（非 zip），目前客户端一次性下载全部文件而非增量下载。

```
v1/（内置包位于 app/assets/staticpack/v1/，或自定义 --out 目录）
├── manifest.json
├── routes.json
├── stops.json
├── route_stops.json
├── polylines.json
├── route_first_last.json
├── metro_links.json
├── route_fares.json
├── stats/
│   ├── punctuality.json
│   └── attendance.json
└── meta.json
```

### manifest.json 格式

```json
{
  "version": "2026.11.01",
  "generated_at": "2026-11-01T03:00:00Z",
  "coverage": { "from": "2026-08-01", "to": "2026-10-31" },
  "files": [
    { "path": "routes.json", "sha256": "a1b2...", "bytes": 48210 },
    { "path": "stops.json", "sha256": "c3d4...", "bytes": 152300 }
  ],
  "signature": "base64(ed25519(sha256_of_canonical_manifest_without_signature))"
}
```

---

## 理由

1. **Ed25519 而非 HMAC**：HMAC 需要客户端持有密钥，而客户端二进制可被逆向提取密钥，等于没有验证。Ed25519 客户端只需公钥（公钥泄露无害），私钥只在作者手里。
2. **JSON 而非二进制**：单人项目，出问题时能用文本编辑器直接看。调试成本远低于 protobuf。
3. **文件级 SHA-256**：可以只重新下载变化的文件（`routes.json` 变化频率远低于 `stats/*.json`）。
4. **`version` 用日期**：数据包是快照，语义化版本无意义。日期能直接看出新鲜度。
5. **签名覆盖 manifest 而非每个文件**：manifest 里包含所有文件的 SHA-256，验签 manifest 即间接验证所有文件。减少签名次数。

### 为什么不用 SQLite 直接分发

无法做文件级增量，且客户端要替换整个数据库文件（导入期间数据库不可用）。

### 为什么不用 ZIP

ZIP 的 CRC 是防损坏不是防篡改，仍需额外签名。既然要签名，不如直接用 JSON 保持可读性。

---

## 后果

### 正面

- 来源可验证（Ed25519）
- 完整性可验证（SHA-256）
- 文件级增量
- 人类可读，易调试

### 负面

- **JSON 体积比二进制大 2–3 倍**：需要 gzip 压缩传输（HTTP `Content-Encoding`）
- **客户端需 Ed25519 实现**：用 `cryptography` 包（纯 Dart）
- **签名验证失败必须整包拒绝**：不能部分导入，否则数据不一致

### 校验流程（客户端）

1. 下载 `manifest.json`
2. 取 `signature` 字段，去掉后用规范 JSON 序列化（键排序、无空格）计算 SHA-256
3. 用内置公钥验证 Ed25519 签名 → 失败则**整包拒绝，保留旧版**
4. 逐个文件校验 SHA-256 → 任一失败则整包拒绝
5. 全部通过后在**单个事务**内导入 Drift → 失败则回滚
6. 更新 `pack_meta` 记录版本与导入时间

对应错误码：`PACK_SIGNATURE_INVALID`、`PACK_CHECKSUM_MISMATCH`、`PACK_IMPORT_FAILED`、`PACK_VERSION_INCOMPATIBLE`（`ERRORS.md` §3.5）。

> 订正（2026-11-15）：此处原写作 `PACK_VERSION_TOO_OLD`，但 `docs/ERRORS.md` §3.5
> 与 `app/lib/core/error/error_codes.dart` 里实际定义的 code 是
> `PACK_VERSION_INCOMPATIBLE`，并漏掉了 `PACK_IMPORT_FAILED`。以 ERRORS.md 为准。

### 后续约束

- **公钥硬编码在客户端**，私钥只在作者机器上，不随客户端分发
- 签名前必须做规范 JSON 序列化（键排序），否则不同实现签名不一致
- `manifest.json` 的 `signature` 字段本身不参与签名计算
- 旧版包必须保留，新版导入失败时回退（`pack_meta` 保留两条记录）

---

## 相关

- `ARCHITECTURE.md` §6：静态包格式详表
- ADR-0012：静态包的数据来源
- `ERRORS.md` §3.5：静态包错误码
