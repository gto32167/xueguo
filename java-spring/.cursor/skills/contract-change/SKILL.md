---
name: contract-change
version: 1.1.0
description: 设计 DTO、Feign、Thrift、网关 gw、Apifox 的字段链路。用户说 contract、字段、DTO、接口变更时触发。
---

# Contract Change

> **管控力度：** 中 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 分析影响哪些仓和模块 | [impact-analyze](../impact-analyze/SKILL.md) |
| 按规格写代码 | [backend-feature-dev](../backend-feature-dev/SKILL.md) |
| 同步网关 Apifox 文档与 mock 示例 | [gw-contract-docgen](../gw-contract-docgen/SKILL.md) |

## 流程

1. 读取 `impact.md` 和 `spec.md`。
2. 搜索字段、接口、DTO、Feign、Thrift 和网关响应对象。
3. 更新 `contracts.md`。
4. 更新 `field-map.md`。
5. 涉及网关仓 gw 外部契约时，衔接 [gw-contract-docgen](../gw-contract-docgen/SKILL.md)。

## 字段链路

必须覆盖数据源、领域对象、服务响应、网关响应和 Apifox 文档；逐层核对以 `.cursor/rules/字段链路核对规范.mdc` 为准，没有的层写 N/A。

## 并发提示

步骤 2 的字段、DTO、Feign、Thrift、网关对象检索相互独立，合并为一次批量调用；`contracts.md` 与 `field-map.md` 的写入串行。剧本见 [parallel-playbook](../shared/parallel-playbook.md)。

## 门禁

- `field-map.md` 未更新时，实现阶段不得声明字段变更完成。
- 对外新字段未核对完整链路时，禁止只改 DTO 就交付。
