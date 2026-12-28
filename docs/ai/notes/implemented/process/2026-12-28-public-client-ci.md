# Agent Note: 公开版用客户端实测内置包

Status: implemented

## Problem

离线数据管道因数据提供方相关要求不予公开。只保留说明文件后，原工作流仍要求安装管道依赖，生成依赖清单时也会读取未分发的项目声明。即使客户端完整可用，新检出的仓库也跑不到测试。

## Decision

`pipeline/` 只放行 [README](../../../../../pipeline/README.md)。在公开检出目录中检查该目录的实际内容，工作流用 [客户端实包测试](../../../../../app/test/data/staticpack/builtin_pack_real_stats_test.dart) 验签、校验摘要、导入并读取统计。SBOM 只列客户端构建依赖。文档检查以公开文档、首页图片及连续编号的 ADR 为准。

## Alternatives considered

只分发原校验脚本仍会缺少内部依赖；复制一份独立验证逻辑则可能和客户端实际导入规则不一致。删除整项检查无法发现损坏的随包资产。

## Consequences

实包测试需要 Flutter 环境，但不需要公交服务或签名私钥。忽略规则不会撤销已有跟踪记录，CI 也不能阻止文件在检查前被上传。维护者仍需在首次发布前核对最终文件清单与数据分发权。
