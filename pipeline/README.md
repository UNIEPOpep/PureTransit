# 离线数据管道

离线数据管道因数据提供方相关要求不予公开。此目录仅保留本说明。构建、运行客户端和校验内置包都不需要管道源码。

## 更新内置包

1. 从最新 `main` 建立独立分支。先核对分发许可、包版本、观测覆盖日期及变更范围。仅更新在线数据时，不需要提交新版本的 App。
2. 将审核通过的清单和它列出的文件按原相对路径、原始字节放入 `app/assets/staticpack/v1/`，核对新增和移除的文件。不要复制上传索引、压缩包或额外文件，不要对 JSON 做格式化或换行转换。
3. 执行下方实包测试，在 PR 中说明包版本和验证结果。失败时保留上一份可用包，不跳过验签。应用发版另见[发布检查单](../docs/RELEASE.md)。

## 校验内置包

按[从源码运行](../README.md#从源码运行)准备好 Flutter 环境，在仓库根目录执行：

```sh
cd app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test test/data/staticpack/builtin_pack_real_stats_test.dart
```

[该测试](../app/test/data/staticpack/builtin_pack_real_stats_test.dart)读取[随应用分发的文件](../app/assets/staticpack/v1/)，用客户端内置公钥验证清单的 Ed25519 签名，校验文件摘要，再导入内存数据库，核对版本和统计数据。无需配置地图密钥或访问公交服务。

签名只用于确认文件来源和完整性，不授予数据再分发权。详见[静态包格式](../docs/adr/0010-static-pack-format.md)、[内置包与在线更新](../docs/adr/0013-builtin-static-pack.md)和[数据来源与归属](../ATTRIBUTION.md)。
