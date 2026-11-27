---
name: impact-analyze
version: 1.1.0
description: 分析后端需求影响的仓库、模块、接口和消费者，产出落仓与调用链结论。用户说影响分析、落仓分析、影响面时触发。
---

# Impact Analyze

> **管控力度：** 中 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 一致性评审（Spec/任务/验证映射） | [feature-analyze](../feature-analyze/SKILL.md) |
| 契约字段链路设计 | [contract-change](../contract-change/SKILL.md) |
| 变更级别判定 | [change-route](../change-route/SKILL.md) |

## 优先读取

1. `docs/analysis/*.md`
2. 当前业务仓 `AGENTS.md` 与 `.cursor/project-conventions.md`（各仓职责以项目约定登记为准）
3. `docs/features/<slug>/proposal.md`
4. 代码中的 Controller、Feign、Thrift、Service、Mapper

## 输出

更新 `impact.md`，至少说明：

- 需求落在哪个仓和模块。
- 入口接口在哪里。
- DTO、枚举、Mapper、Service 调用链。
- 其他仓消费者是否受影响。
- 是否已有相似实现可复用（3~5 个对照入口候选）。
- 哪些步骤可由确定性系统执行，哪些适合 AI 推理，哪些必须人工决策。
- 使用了哪些项目记忆；候选记忆如何通过代码、测试或人工决策核对。

## 并发提示

需求跨多个仓时，一仓一个子代理并行扫描（只读）；单仓内 Controller、Feign、Service、Mapper 的检索合并为批量调用。`impact.md` 的汇总写入由主会话串行完成。剧本见 [parallel-playbook](../shared/parallel-playbook.md)。

## 门禁

- 影响分析未完成时，不进入实现。
- `impact.md` 未写明落仓与入口时，[contract-change](../contract-change/SKILL.md) 与实现阶段不得开始。
