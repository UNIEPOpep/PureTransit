# 问津净途 · PureTransit 文档

[项目首页](../README.md) / 文档索引

## 乘客与反馈者

- [0.2.2 发行说明](RELEASE-0.2.2.md)：出行公告改版、线路方向展开与安装包校验信息。
- [0.2.1 发行说明](RELEASE-0.2.1.md)：应用更新修复、旧版手动覆盖与安装包校验信息。
- [0.2.0 发行说明](RELEASE-0.2.0.md)：出行公告使用方法、覆盖升级与安装包校验信息。
- [从找站到等车](RIDER-GUIDE.md)：辨别同名站、选择方向、比较候选线路、读懂预测。
- [平台支持与排错](../SUPPORT.md)：分清定位、底图和实时服务的问题，选择反馈模板。
- [数据与隐私](../PRIVACY.md) · [安全报告](../SECURITY.md)：哪些信息不适合公开，如何处理误发。
- [最新正式版](https://github.com/UNIEPOpep/PureTransit/releases/latest) · [变更日志](../CHANGELOG.md) · [产品定义](PRODUCT.md) · [路线图](ROADMAP.md)：区分已发行版本、开发中改动与后续计划。

## 工程与数据

| 要改什么 | 先读 | 然后看 |
| --- | --- | --- |
| 首次构建 | [首页快速开始](../README.md#从源码运行) | [贡献指南 §5–7](../CONTRIBUTING.md#5-本地环境) |
| 模块边界、依赖 | [系统架构](ARCHITECTURE.md) | [架构决策记录](adr/) |
| 线路、站点、车辆 | [术语](GLOSSARY.md) · [数据契约](DATA-CONTRACT.md) | [数据来源与归属](../ATTRIBUTION.md) |
| 到站与统计 | [到站预测](ETA.md) | [离线管道](../pipeline/README.md) · [静态包格式](adr/0010-static-pack-format.md) |
| 界面与导航 | [用户界面设计](UI-DESIGN.md) | [地图与坐标](MAP.md) · [错误模型](ERRORS.md) |
| 发布构建与上线检查单 | [Android 发布检查单](RELEASE.md) | [Release 签名建库教程](RELEASE_SIGNING.md) · [地图与坐标](MAP.md) §5.3 · [数据与隐私](../PRIVACY.md) |

## 贡献与维护

- [出行公告编辑器](../tools/announcements/README.md) · [分发和签名方案](decisions-announcements.md)

- [贡献流程](../CONTRIBUTING.md) · [行为准则](../CODE_OF_CONDUCT.md) · [工作流评审稿](WORKFLOWS.md)
- [代理入口](../AGENTS.md) · [代码约定](ai/CONVENTIONS.md) · [协作说明](ai/README.md) · [决策笔记](ai/notes/README.md)
- [Android 发布检查单](RELEASE.md)：正式签名、包体验核与真机覆盖升级验收清单。
- [Android Release 正式签名超详细教程](RELEASE_SIGNING.md)：终端 keytool 与 Android Studio 图形界面两种建库方式、key.properties、apksigner 验签与覆盖升级。
- [离线管道 README](../pipeline/README.md)：离线管道因数据提供方相关要求不予公开；可直接在客户端校验内置包。
- [BY-NC-SA-NCA 1.0 双语许可](../LICENSE) · [第三方声明](../NOTICE) · [数据来源](../ATTRIBUTION.md)：许可含排除主体与受限系统条款（见 `AGENTS.md` 与 `LICENSE`）。

历史 ADR 记录当时的决策，不替代当前数据契约或某次发行的验收证据。
