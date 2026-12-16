---
name: independent-review
version: 1.0.0
description: 由实现上下文之外的只读子代理评审改动，按信封模板写报告并用 review 命令登记，供 L2/L3 verify 前通过独立评审门禁。用户说【独立评审】、review、评审这次实现、交叉验证改动时触发。
---

# Independent Review

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

把"验收独立性"从登记字段变成结构门禁：实现上下文在 `start` 时锚定，评审必须由另一个上下文的只读子代理完成，评审记录由编排器产出并在 `verify` 时复核。说明见 `docs/independent-review.md`（框架仓）。

## 何时使用

- L2/L3 任务处于 `IMPLEMENTING`，准备 `verify` 之前。
- 用户要求交叉评审、代码评审改动或复核验收结论。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 规格一致性静态检查 | [feature-analyze](../feature-analyze/SKILL.md) |
| 执行验收与证据回填 | [feature-verify](../feature-verify/SKILL.md) |
| 查看执行轨迹与异常发现 | [trace-viewer](../trace-viewer/SKILL.md) |
| 只查改动范围 | `xueguo.ps1 -Command scope-check`（见 [toolbox](../shared/toolbox.md)） |

## 流程

1. **确认前提**：任务为 L2/L3 且状态 `IMPLEMENTING`；任务卡已有 `implementer_context`（由 `start -ContextId` 写入）。缺失时先执行 `start -ContextId <实现会话标识>`，不要手改任务卡。
2. **派发只读子代理**：主会话用宿主子代理能力启动**只读**评审子代理，给它一个新的 `reviewer_context` 标识（建议 `review-<任务号>-<短标识>`）。禁止在当前会话自评，禁止同一上下文既实现又写评审报告。
3. **子代理评审**：子代理读取 `spec.md`、`verify.md`、任务卡 `scope_paths`、`git diff <base_commit>` 和全部改动文件，逐条核对 AC/SM 与实现落点，只读检查（可执行构建/只读查询，不修改业务代码）。发现按严重度记录 `文件:行`。
4. **写评审报告**：按模板 `templates/reviews/review-report.md` 的 `xueguo-review` 信封写到业务仓内文件（如 `status/TASK-<id>-review-input.md`）：
   - `task_id` 为当前任务号，`reviewer_context` 为步骤 2 的标识；
   - `reviewed_commit` 等于当前 `HEAD`；`produced_at` 晚于进入实现时间；
   - `verdict` 为 `PASS` 或 `FAIL`，`findings_open` 为未关闭发现数；有未关闭发现时不得填 `PASS`；
   - `reviewed_files` 逐个列出 `base_commit` 之后的全部改动文件（逗号分隔）。
5. **主会话登记**：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command review -TaskFile tasks\TASK-<id>.yaml `
     -ReviewerContext review-<id>-a -ReviewFile status\TASK-<id>-review-input.md
   ```

   编排器校验信封、任务号、结论、`findings_open=0`、上下文不同于实现上下文、提交号等于 HEAD、报告覆盖全部改动文件；通过后写 `status/reviews/TASK-<id>-review.md`，并在任务卡锚定 `review_ref`、`reviewer_context`、`review_commit`。不改变任务状态。
6. **失效重评**：评审后又有新提交或出现未覆盖的改动（含新文件），评审记录失效——重新派发子代理评审并再次执行 `review`，不要复用旧报告。
7. **进入验收**：再执行 [feature-verify](../feature-verify/SKILL.md)。`verify` 会复核评审记录，并要求 `verify.md` 的「实现上下文」等于 `start` 登记值、「验证上下文」等于本步登记的评审上下文；不一致直接拒绝。

## 操作边界

基线见 [boundaries-baseline.md](../shared/boundaries-baseline.md)，本场景特有：

- ✅ 只读子代理只读评审；报告与记录写入 `status/` 或 `status/reviews/`。
- ⚠️ 评审发现未关闭时先修代码，修完重新评审；不要手改 `status/reviews/` 下的记录。
- 🚫 同会话自评自判；手写或伪造 `producer: xueguo.ps1 (review)`；评审后改代码不重评；把 `FAIL` 报告改成 `PASS` 再登记。

## 交付检查

**汇报内容**：评审上下文标识、被评审提交、覆盖文件数、发现与处理结果、是否已登记 `review_ref`。

**门禁**：

- [ ] 评审由实现上下文之外的只读子代理执行（`reviewer_context` ≠ `implementer_context`）
- [ ] `findings_open` 为 0 且结论为 `PASS`，或已按发现修复并重新评审
- [ ] `reviewed_commit` 等于当前 `HEAD`，无评审后新增改动
- [ ] `xueguo.ps1 -Command review` 已通过并生成 `status/reviews/TASK-<id>-review.md`
- [ ] 编排器确认的局限：脚本锚定标识、提交与覆盖范围，技术上不能证明子代理隔离，真实隔离由执行方保证
