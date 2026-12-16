# 命令工具箱

全部命令速查。SKILL.md 正文只写命令短语，完整用法以本表为准。

## 工作流编排器 `.agent-workflow/xueguo.ps1`（业务仓）

| 命令 | 用途 |
|---|---|
| `new -TaskId <id> -Title "<标题>" -ChangeLevel <L0-L3> -Owner <责任人> [-ScopePaths <路径模式>]` | 创建任务，初始 DRAFT；责任人必填（也可在 `.agent-workflow/config.yaml` 配置 `default_owner`），改动范围和基线提交必须登记，否则验证被拒绝 |
| `route -TaskFile tasks/TASK-<id>.yaml` | 风险路由；L0/L1 直通 READY_TO_IMPLEMENT |
| `advance -TaskFile tasks/TASK-<id>.yaml [-FeatureRoot <slug目录>] [-Evidence <文件>] [-RepositoryPath <仓> -MavenArgs @(...)] [-ScriptPath <验证脚本>]` | 批处理推进：自动完成 route→spec-ready→check→start，停在需要人或 Agent 工作的边界；带验证输入时连续推进到 FINISHED |
| `next` / `status -TaskFile …` | 只读查看任务状态和下一步 |
| `spec-ready -TaskFile … -FeatureRoot <slug目录>` | 确认 spec.md/tasks.md/verify.md 齐全 |
| `check -TaskFile … -FeatureRoot <slug目录> [-BaseRef <提交>]` | 运行 Feature 规格门禁，结果自动留存为 `status/evidence/` 下的证据 |
| `start -TaskFile … -ContextId <实现上下文>` | 责任人已登记才进入 IMPLEMENTING，同时记录进入实现的时间和 `implementer_context`；L2/L3 必填 `-ContextId`（或 `-Actor` 兼作上下文） |
| `review -TaskFile … -ReviewerContext <评审上下文> -ReviewFile <评审报告>` | 校验独立评审报告信封并写 `status/reviews/<任务号>-review.md`，任务卡锚定 `review_ref` / `reviewer_context` / `review_commit`；不改状态。L2/L3 `verify` 前必做，详见 [独立评审](../independent-review/SKILL.md) |
| `verify -TaskFile … -Evidence <文件>` | 校验工具产出的证据；证据必须带证据头、结论为通过、任务号和提交号一致、取证时间晚于进入实现的时间。L2/L3 还检查验收记录与独立评审记录（上下文锚定、提交新鲜度、改动文件覆盖） |
| `verify -TaskFile … -RepositoryPath <仓> -MavenArgs @(...)` | 由编排器执行 Maven 并取证，退出码为 0 才通过 |
| `verify -TaskFile … -ScriptPath <验证脚本>` | 由编排器执行验证脚本并取证，退出码为 0 才通过 |
| `scope-check -TaskFile …` | 只读比对实际改动与任务卡声明的范围，不改变状态 |
| `trace -TaskFile …` | 按时间回放该任务的全部调用记录，包含被拒绝的调用 |
| `trace-view.ps1 [-Task <任务号>] [-ProjectRoot <根目录>] [-OutFile <文件>] [-Json]` | 只读汇总某个任务的链路：异常发现、轨迹时间线、证据有效性和改动范围；不带 `-Task` 时列出所有有轨迹的任务。脚本在 `.cursor/skills/trace-viewer/scripts/` |
| `finish -TaskFile …` | 生成 `status/TASK-<id>-finish.md`；L2/L3 任务需要布隆用例的执行结果；带 origin 字段的跟进任务会在报告里回指来源任务与 ops 信号 |
| `ops -TaskFile … -Summary "<现象与影响>" [-Severity P1/P2/P3] [-Source <来源>] [-FollowupTaskId <新任务号>] [-Owner <责任人>]` | 上线后反馈回环：只接受 FINISHED 任务，追加 `status/ops/TASK-<id>-ops.md`（信号号 `OPS-<id>-NN`）并更新任务卡 `last_ops_signal`；给 `-FollowupTaskId` 时创建带 `origin_task` / `origin_ops_signal` 的 DRAFT 跟进任务。详见 [ops-feedback](../ops-feedback/SKILL.md) |

## 门禁与探针脚本（业务仓 `.cursor/skills/scripts/`；按 `framework.skill_root` 解析，Claude Code 适配时位于 `.claude/skills/scripts/`）

| 命令 | 用途 |
|---|---|
| `feature-check.ps1 -FeatureRoot docs/features/<slug> [-BaseRef <提交>]` | SDD 规格门禁；CRITICAL>0 exit 1 |
| `api-probe.ps1 -ProbeFile <探针.json> -BaseUrl <测试环境> [-TokenEnvName XUEGUO_API_TOKEN] [-OutFile <证据.md>] [-TaskId <任务号>]` | 接口探针执行与脱敏取证；传入任务号后证据带证据头，才能用于 `verify` |

## 口径

- Runner 只做确定性动作；`advance` 在需要人或 Agent 判断的边界停。
- CLI verify = gate-pass；spec-pass 由 `feature-verify` 对照规格举证，两者都过才算验收 PASS。
- 证据只认工具产出：探针、Maven、规格门禁、验证脚本。手工写的文件没有证据头，`verify` 会拒绝。
- 每次调用编排器都会在 `status/trace/<任务号>.jsonl` 追加一行记录；排查返工先看 `trace`，需要汇总视图时用 `trace-view.ps1`（见 [看链路](../trace-viewer/SKILL.md)）。
- 实际改动超出任务卡声明的范围，或 L0/L1 任务改到契约、SQL、ES、MQ 文件时，任务进入 BLOCKED；处理后在任务卡中更新声明，再执行 `route` 重新路由。
