<!-- xueguo-review
task_id: TASK-{{ID}}
reviewer_context: {{独立评审子代理或会话的标识，必须不同于实现上下文}}
reviewed_commit: {{被评审的 Git 提交号，必须等于评审时的 HEAD}}
verdict: {{PASS | FAIL}}
findings_open: {{未关闭的评审发现数量，PASS 时必须为 0}}
produced_at: {{ISO-8601 时间，必须晚于进入实现的时间}}
reviewed_files: {{逐个列出 base_commit 之后的全部改动文件，逗号分隔，如 src/main/Order.java, docs/note.md}}
-->

# 独立评审报告：TASK-{{ID}}

> 本报告由独立上下文的只读评审子代理填写，随后由主会话执行
> `xueguo.ps1 -Command review -TaskFile tasks\TASK-{{ID}}.yaml -ReviewerContext <标识> -ReviewFile <本文件>`
> 登记。编排器校验信封字段、提交新鲜度、改动文件覆盖和上下文独立性；报告正文写评审发现。

## 评审范围

- 被评审提交：
- 改动文件（与信封 `reviewed_files` 一致）：
- 对照的规格与验收标准：`docs/features/<slug>/spec.md`、`verify.md`

## 发现

| 编号 | 严重度 | 位置（文件:行） | 说明 | 状态 |
|---|---|---|---|---|
| F-1 | 高/中/低 | | | 关闭/未关闭 |

## 结论

- 结论：PASS / FAIL
- 未关闭发现数量：
- 未验证风险：
