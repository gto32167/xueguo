---
name: ops-feedback
version: 1.0.0
description: 上线后把告警、监控或用户反馈登记到已 FINISHED 的任务，并创建带 origin 来源字段的跟进任务回到下一轮流程。用户说【上线反馈】、线上问题回接、ops、发布后监控复盘时触发。
---

# Ops Feedback

> **管控力度：** 中 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

最小运营回环：已交付任务的线上信号不丢在聊天里，落成 `status/ops/` 记录；需要处理时生成带 `origin_task` / `origin_ops_signal` 的 DRAFT 任务，走正常路由与规格门禁回到下一轮。说明见 `docs/operations-loop.md`（框架仓）。

## 何时使用

- 来源任务已 `FINISHED`，收到线上告警、监控异常或用户反馈。
- 发布后复盘发现需要跟进修复或补充需求。
- 用户说【上线反馈】、ops、回接线上问题。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 任务还没收尾/未验收 | [feature-verify](../feature-verify/SKILL.md) / [feature-finish](../feature-finish/SKILL.md) |
| 复盘沉淀项目记忆 | [workflow-learn](../workflow-learn/SKILL.md) |
| 新需求直接创建任务 | [change-route](../change-route/SKILL.md) → [backend-feature-dev](../backend-feature-dev/SKILL.md) |
| 已有任务的规格/实现 | [backend-feature-spec](../backend-feature-spec/SKILL.md) |

## 流程

1. **确认来源任务**：读取任务卡，状态必须为 `FINISHED`；否则先用 `finish` 收口（见 [toolbox](../shared/toolbox.md)），`ops` 不会接受未完成任务。
2. **判定信号**：写一句现象与影响（`-Summary`），按影响定 `-Severity`（P1/P2/P3），记录 `-Source`（如 monitoring、alert、customer）。
3. **登记信号**：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command ops -TaskFile tasks\TASK-<id>.yaml `
     -Summary "<现象与影响>" -Severity P2 -Source monitoring
   ```

   记录追加到 `status/ops/TASK-<id>-ops.md`（信号号 `OPS-<id>-01` 递增），任务卡写 `last_ops_signal`；任务本身保持 `FINISHED`，不回滚状态。
4. **需要跟进时创建下一轮任务**：同一条命令加 `-FollowupTaskId <新任务号>`（可加 `-Owner <责任人>`、`-Title`、`-ScopePaths`、`-ChangeLevel`；缺省继承来源任务的责任人配置、级别和范围）：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command ops -TaskFile tasks\TASK-<id>.yaml `
     -Summary "<现象与影响>" -Severity P1 -Source alert `
     -FollowupTaskId 2002 -Owner <责任人>
   ```

   新任务为 `DRAFT`，带 `origin_task: TASK-<id>` 和 `origin_ops_signal: OPS-<id>-NN`；随后按 [change-route](../change-route/SKILL.md) 定级并用 `advance` / [backend-feature-dev](../backend-feature-dev/SKILL.md) 走正常流程。跟进任务 `finish` 报告的 Origin 段会回指来源任务与信号，闭环可查。
5. **需要改规格时**：在本步骤只登记信号（`disposition: recorded` 或跟进任务），并把"规格过时"作为跟进任务的一句话输入；规格修改仍在下一轮任务里先回写 `spec.md` 再实现，不在 `status/ops` 里改规格。

## 操作边界

基线见 [boundaries-baseline.md](../shared/boundaries-baseline.md)，本场景特有：

- ✅ 只追加 `status/ops/` 与新建 DRAFT 任务；不改来源任务状态、不覆盖已有任务卡。
- ⚠️ P1 先通知用户再决定是否立即建跟进任务；跟进任务责任人必须为人。
- 🚫 对非 `FINISHED` 任务执行 `ops`；一个信号拆成多个重复跟进任务；把 `ops` 当需求文档入口。

## 交付检查

**汇报内容**：信号号与严重度、写入文件、是否创建跟进任务（任务号）、下一步路由建议。

**门禁**：

- [ ] 来源任务为 `FINISHED` 且已登记 `-Summary`
- [ ] `status/ops/TASK-<id>-ops.md` 已追加信号，任务卡 `last_ops_signal` 已更新
- [ ] 有跟进时新任务为 `DRAFT` 且带 `origin_task` / `origin_ops_signal`
- [ ] 跟进任务已按 [change-route](../change-route/SKILL.md) 路由，不被静默跳过
