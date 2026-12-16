# Workflow Runner

`tools/xueguo.ps1` 是工作流编排器。安装到业务仓后，入口位于 `.agent-workflow/xueguo.ps1`。

## 目标

Runner 只自动执行确定性动作：创建任务、推进合法状态、运行规格门禁、执行显式验证命令、校验证据和生成收尾报告。需求理解、业务影响判断、权限、资金和删除类决策仍由 Agent 和人工负责人完成。

1.11 起，门禁由脚本判定并留下记录：验证时检查证据、改动范围和验收记录，每次调用都写入执行轨迹。规则说明见 [硬门禁](hard-gates.md)。

## 状态

```text
DRAFT -> ROUTED -> SPEC_READY -> ANALYZED -> IMPLEMENTING -> VERIFYING -> VERIFIED -> FINISHED
```

L0/L1 跳过完整 Feature Spec：

```text
DRAFT -> READY_TO_IMPLEMENT -> IMPLEMENTING -> VERIFYING -> VERIFIED -> FINISHED
```

异常状态为 `NEEDS_HUMAN`、`BLOCKED` 和 `NEEDS_SPEC_REVISION`。Runner 不会自动批准人工门禁，也不会把候选项目记忆升级为事实。

## 命令

在业务仓根目录执行。

### 创建任务

```powershell
# 责任人必填；改动范围在创建时声明，验证时逐个比对实际改动
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command new -TaskId 1001 -Title "修复订单查询" -ChangeLevel L1 `
  -Owner "<责任人>" -ScopePaths @("order-core/src/main/java/**/order/**", "order-dao/src/main/resources/**")
```

| 参数 | 说明 |
|---|---|
| `-Owner` | 最终责任人，必须是人。也可在 `.agent-workflow/config.yaml` 中配置 `default_owner:`，之后可以省略 |
| `-ScopePaths` | 改动范围，支持 `*`（单级）和 `**`（多级）。不声明时验证会报错，可先在任务卡中补 `scope_paths` |
| `-BaseCommit` | 基线提交，默认取当前提交。验证时以它为起点列出全部改动 |

### 路由与推进

```powershell
# 风险路由和查看下一步
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 -Command route -TaskFile tasks\TASK-1001.yaml
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 -Command next -TaskFile tasks\TASK-1001.yaml

# 批处理推进：自动完成 route -> spec-ready -> check -> start，停在需要人或 Agent 工作的边界
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command advance -TaskFile tasks\TASK-2001.yaml -FeatureRoot docs\features\order-refund

# 通过门禁后开始实现；L2/L3 必须登记实现上下文（-ContextId 或 -Actor），后续评审上下文必须与之不同
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command start -TaskFile tasks\TASK-1001.yaml -ContextId impl-1001
```

### 独立评审（L2/L3，verify 前）

由实现上下文之外的只读子代理按 `templates/reviews/review-report.md` 写报告，再登记：

```powershell
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command review -TaskFile tasks\TASK-2001.yaml `
  -ReviewerContext review-2001-a -ReviewFile status\TASK-2001-review-input.md
```

`review` 校验信封与覆盖范围后写 `status/reviews/<任务号>-review.md` 并在任务卡锚定 `review_ref` / `reviewer_context` / `review_commit`，不改变状态。详见 [独立评审门禁](independent-review.md)。

### 实现过程中

```powershell
# 查看基线提交之后的改动文件和越界文件；不改变任务状态，可以反复执行
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command scope-check -TaskFile tasks\TASK-1001.yaml
```

### 验证

验证有三种取证方式，任选一种。

```powershell
# 1. 执行 Maven：编排器运行 Maven 并写出证据，退出码非零时验证失败
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command verify -TaskFile tasks\TASK-2001.yaml `
  -RepositoryPath E:\path\to\business-repo `
  -MavenArgs @("-pl", "order-core", "-am", "test")

# 2. 执行验证脚本：脚本位于项目内，退出码为 0 才算通过
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command verify -TaskFile tasks\TASK-1001.yaml -ScriptPath tests\acceptance.ps1

# 3. 引用工具产出的证据：探针证据必须带任务号
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command verify -TaskFile tasks\TASK-1001.yaml -Evidence status\TAPD-1001-probe-after.md

# 带验证输入时连续推进 verify -> finish
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command advance -TaskFile tasks\TASK-1001.yaml -RepositoryPath E:\path\to\repo -MavenArgs @("test")
```

### 收尾与查看

```powershell
# 生成收尾报告
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 -Command finish -TaskFile tasks\TASK-1001.yaml

# 回放执行轨迹
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 -Command trace -TaskFile tasks\TASK-1001.yaml

# 当前状态和下一步
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 -Command status -TaskFile tasks\TASK-1001.yaml

# 上线后反馈回环：仅 FINISHED 任务可登记信号；可选创建带来源字段的跟进任务
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command ops -TaskFile tasks\TASK-1001.yaml `
  -Summary "上线后列表页偶发超时" -Severity P2 -Source monitoring
```

`ops` 的产物与处置约定见 [运营回环](operations-loop.md)。

任何命令都可以加 `-Actor <标识>`，标明这次调用来自人还是哪个 Agent，标识会写入执行轨迹。

## 门禁规则

- `new`：必须提供任务号、标题、变更级别和责任人；已存在的任务文件不会被覆盖。
- `start`：只接受 `READY_TO_IMPLEMENT` 或 `ANALYZED`；责任人为空时拒绝；L3 任务在人工门禁未解除时拒绝。`start` 会记录进入实现的时间和 `implementer_context`（`-ContextId`，省略时取 `-Actor`）；L2/L3 未登记实现上下文时拒绝。
- L2/L3 必须先通过 `spec-ready`，确认 `spec.md`、`tasks.md` 和 `verify.md` 存在；`check` 必须通过 `.cursor/skills/scripts/feature-check.ps1`（按配置 `skill_root` 解析），结果保存为证据。
- `review`：接受 `IMPLEMENTING` 或 `VERIFYING`；要求 `-ReviewerContext` 与 `-ReviewFile`，评审头任务号、结论、`findings_open`、提交号、覆盖改动文件、上下文独立逐项校验，通过后写 `status/reviews/<任务号>-review.md` 并锚定任务卡，不改变状态。
- `verify` 按顺序执行三项检查，任何一项不通过都不能进入 `VERIFIED`：
  1. 范围比对。任务卡未声明改动范围或未登记基线提交时报错；改动越出声明范围时任务进入 `BLOCKED`；L0/L1 任务改到契约、SQL、ES、MQ 文件时任务进入 `BLOCKED` 并提示升级变更级别。
  2. 证据校验。详见 [硬门禁](hard-gates.md) 的“证据校验”一节。
  3. 验收记录与独立评审检查（仅 L2/L3）。验收记录要求每条验收标准标为通过、引用工具产出的通过证据，且 `verify.md` 的实现/验证上下文分别等于任务卡 `implementer_context` 与 `reviewer_context`；同时复核 `review` 产出的评审记录（提交新鲜度、改动覆盖）。详见 [独立评审门禁](independent-review.md)。
- `finish`：只接受 `VERIFIED`；L2/L3 任务还要求规格目录中的 `test-cases.md` 有“执行结果”章节。带 `origin_task` / `origin_ops_signal` 的跟进任务会在报告中输出 Origin 段。
- `ops`：只接受 `FINISHED`；必填 `-Summary`；追加 `status/ops/<任务号>-ops.md` 并写任务卡 `last_ops_signal`；提供 `-FollowupTaskId` 时新建带来源字段的 `DRAFT` 任务。详见 [运营回环](operations-loop.md)。
- `advance`：复用上述全部规则，只是连续推进。每次状态合法才继续，遇到非法状态或门禁失败即停止；在 `IMPLEMENTING` 等待实现完成，缺验证输入时停下列出所需参数。
- 执行轨迹：每次调用在 `status/trace/<任务号>.jsonl` 追加一行，被拒绝的调用也会记录。轨迹写入失败时，本次调用以失败结束。

## 执行轨迹

每行轨迹是一条 JSON 记录，包含以下字段：

| 字段 | 含义 |
|---|---|
| `ts` | 调用时间（UTC） |
| `command` | 执行的命令 |
| `task_id` | 任务号 |
| `status_before`、`status_after` | 调用前后的任务状态 |
| `verdict` | `PASS` 或 `FAIL` |
| `reason` | 被拒绝时的原因 |
| `evidence` | 本次产出或引用的证据文件 |
| `head` | 调用时的当前提交 |
| `duration_ms` | 耗时 |
| `actor` | 调用来源，仅在传入 `-Actor` 时存在 |

用 `trace` 命令按行回放，或用 [链路查看 Skill](trace-viewer.md) 查看带异常发现的汇总视图。

## 设计边界

Runner 是一个小接口、深实现的模块。它管理任务状态和确定性门禁，但不替代 Skill 中的需求分析、代码推理和人工决策。所有命令设计为可重复执行；业务配置和项目空间仍由业务仓所有。
