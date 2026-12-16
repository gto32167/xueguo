# 独立评审门禁（子代理隔离）

> 自 1.12.0 起，L2/L3 任务的验收独立性从"登记字段自报不同"升级为：实现上下文在 `start` 时锚定、评审由另一个上下文完成并留评审记录、`verify` 复核评审记录与上下文锚定。命令入口见 [Workflow Runner](workflow-runner.md)，操作 Skill 为 `independent-review`。

## 解决什么问题

1.11 的验收记录只检查 `verify.md` 里「实现上下文」「验证上下文」两个字段非空且不相同——同一会话同时写两个不同字符串即可通过，"验收独立性"是自报的。本特性把两个上下文锚定到不同门禁的写入值，并要求有覆盖全部改动、未过期的评审记录：

| 值 | 写入时点 | 写入命令 | 校验 |
|---|---|---|---|
| `implementer_context` | 进入实现 | `start -ContextId <id>`（或 `-Actor`） | L2/L3 缺失时 `start` / `advance` 拒绝 |
| `reviewer_context` / `review_ref` / `review_commit` | 独立评审登记 | `review -ReviewerContext <id> -ReviewFile <报告>` | 评审上下文必须不同于实现上下文 |
| `verify.md` 的「实现上下文」 | 验收回填 | 人工/Agent 编辑 | 必须等于任务卡 `implementer_context` |
| `verify.md` 的「验证上下文」 | 验收回填 | 人工/Agent 编辑 | 必须等于任务卡 `reviewer_context` |

## 流程

```text
new → route → spec-ready → check → start -ContextId impl-1（写入 implementer_context）
→ 实现 → 派只读子代理评审（新上下文 review-1）→ 写评审报告信封
→ review -ReviewerContext review-1 -ReviewFile <报告>（写 status/reviews/<任务号>-review.md 并锚定）
→ 回填 verify.md 上下文 → verify（复核评审记录 + 验收记录）
```

评审报告的 `xueguo-review` 信封字段：

```text
<!-- xueguo-review
task_id: TASK-2001
reviewer_context: review-2001-a
reviewed_commit: <评审时 HEAD>
verdict: PASS
findings_open: 0
produced_at: <ISO-8601，晚于 implementing_at>
reviewed_files: docs/a.md, src/B.java
-->
```

`review` 命令校验后写出 `status/reviews/<任务号>-review.md`（同上信封，加上 `producer: xueguo.ps1 (review)`），并在任务卡写入 `review_ref`、`reviewer_context`、`review_commit`；不改变任务状态。模板见 `templates/reviews/review-report.md`。

## `review` 校验内容

- 任务处于 `IMPLEMENTING` 或 `VERIFYING`；评审报告存在且非空，带 `xueguo-review` 头与全部必填字段。
- 报告 `reviewer_context` 等于 `-ReviewerContext`，且不等于任务卡 `implementer_context`（后者缺失也拒绝）。
- `verdict` 为 `PASS` 且 `findings_open` 为 `0`；`produced_at` 晚于 `implementing_at`。
- `reviewed_commit` 等于当前 `HEAD`（评审后又有提交则失效）。
- `reviewed_files` 覆盖 `base_commit` 之后全部改动文件（规格文档、任务卡、`status/`、`.workbuddy/` 除外，与范围比对口径一致）。

## `verify` 复核

L2/L3 `verify` 同时检查验收记录与独立评审：

- 任务卡必须有 `review_ref`，记录文件存在且 `producer` 为 `xueguo.ps1 (review)`；重新执行上述信封校验（因此评审后新增提交、出现未覆盖的新改动文件都会导致 verify 拒绝）。
- `verify.md` 的实现上下文必须等于 `implementer_context`，验证上下文必须等于 `reviewer_context`，且两者不同。
- 任一项不通过时任务状态不变，错误信息逐条列出原因；修复后重新评审并 `verify`。

## 失效重评

评审记录绑定提交号和改动文件集合。以下任一情况都会让旧评审失效：评审后又提交、出现未在 `reviewed_files` 中列出的改动文件。处理方式是重新派发只读子代理评审并再次执行 `review`，不要手改 `status/reviews/` 下的记录。

## 局限（诚实声明）

- 脚本能锚定上下文标识、提交新鲜度、改动覆盖与记录产出者，**技术上无法证明报告确实来自独立子代理**——`reviewer_context` 仍由执行方填写。真实隔离依赖宿主子代理能力与 `independent-review` Skill 的流程约束；人工抽查仍有必要。
- 报告正文（发现、结论依据）不做语义校验，只校验信封和覆盖范围；浅层评审仍可能写出"覆盖但没看"的 `PASS`。
- L0/L1 任务不受本门禁约束（`verify` 不要求评审记录）。

## 升级注意

- L2/L3 任务 `start` / `advance` 需要传 `-ContextId`（`-Actor` 可兼作上下文）；已处于 `IMPLEMENTING` 的在途 L2/L3 任务没有 `implementer_context`，需要补齐（按 `start` 重新登记或人工评估后重开）并在 `verify` 前完成 `review`。
- 旧任务的验收记录只有自报上下文，`verify` 会因缺少评审记录和锚定值被拒绝，属于预期行为。
