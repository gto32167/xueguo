---
name: gw-contract-docgen
version: 1.0.0
description: 同步网关仓 gw 的 Apifox OpenAPI 和 mock 示例。用户说 Apifox、网关文档、mock 示例时触发。
---

# GW Contract Docgen

> **管控力度：** 中 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

网关仓与文档目录的具体路径以业务仓 `.cursor/project-conventions.md` 登记为准，本 Skill 不写死项目仓库名。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 设计字段链路本身 | [contract-change](../contract-change/SKILL.md) |
| 不涉及网关外部契约的文档工作 | 在交付说明中注明 N/A |

## 流程

1. 确认本次变化是否影响网关仓 gw 的外部接口契约。
2. 更新网关仓 `docs/apifox/*.zh.openapi.json`。
3. 更新网关仓 `docs/apifox/*.mock-examples.json`。
4. 为子级字段补中文解释。
5. 为关键字段补 example。
6. 为稳定字段补 required。
7. 为状态或类型字段补枚举说明。

## 不更新文档的情况

如果不影响外部接口契约，交付说明必须写明原因。

## 门禁

- 涉及网关外部契约变化，未同步 Apifox 或未说明原因，不交付。
- 字段含义、示例、required、枚举说明四项齐全才算同步完成。
