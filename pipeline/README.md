# 离线数据管道

离线数据管道因数据提供方相关要求不予公开。此目录仅保留本说明。构建、运行客户端和校验内置包都不需要管道源码。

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
