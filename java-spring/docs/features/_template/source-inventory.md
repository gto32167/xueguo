# Source Inventory: <功能标识>

> 需求到实现落点的端到端追溯清单：每条 FR 必须落到 spec 章节、task 和代码落点。`pending` 不为 0 时 `status.yaml` 不得标记 `ready`；`feature-analyze` 校验本表。

## 清单

| ID | 陈述 | 来源 | spec 落点 | task | 实现落点 | 结果 |
|---|---|---|---|---|---|---|
| INV-001 | {{FR 简述，保留量化口径}} | FR-001 | {{FR-1 / AC-001}} | TASK-001 | {{仓库/类/方法，实现前可写"待分析"}} | pending |

## 覆盖率

| 指标 | 数量 |
|---|---|
| 总行数 | {{N}} |
| covered | {{N}} |
| pending（ready 前必须为 0） | {{N}} |
