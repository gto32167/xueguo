# 命令工具箱

全部命令速查。SKILL.md 正文只写命令短语，完整用法以本表为准。

## 工作流编排器 `.agent-workflow/xueguo.ps1`（业务仓）

| 命令 | 用途 |
|---|---|
| `new -TaskId <id> -Title "<标题>" -ChangeLevel <L0-L3>` | 创建任务，初始 DRAFT |
| `route -TaskFile tasks/TASK-<id>.yaml` | 风险路由；L0/L1 直通 READY_TO_IMPLEMENT |
| `advance -TaskFile tasks/TASK-<id>.yaml [-FeatureRoot <slug目录>] [-Evidence <文件>] [-RepositoryPath <仓> -MavenArgs @(...)]` | 批处理推进：自动完成 route→spec-ready→check→start，停在需要人或 Agent 工作的边界；带验证输入时连续推进到 FINISHED |
| `next` / `status -TaskFile …` | 只读查看任务状态和下一步 |
| `spec-ready -TaskFile … -FeatureRoot <slug目录>` | 确认 spec.md/tasks.md/verify.md 齐全 |
| `check -TaskFile … -FeatureRoot <slug目录> [-BaseRef <提交>]` | 运行 Feature 规格门禁 |
| `start -TaskFile …` | 进入 IMPLEMENTING |
| `verify -TaskFile … -Evidence <文件>` 或 `-RepositoryPath <仓> -MavenArgs @(...)` | 验证并记录证据 |
| `finish -TaskFile …` | 生成 `status/TASK-<id>-finish.md` |

## 门禁与探针脚本（业务仓 `.cursor/skills/scripts/`）

| 命令 | 用途 |
|---|---|
| `feature-check.ps1 -FeatureRoot docs/features/<slug> [-BaseRef <提交>]` | SDD 规格门禁；CRITICAL>0 exit 1 |
| `api-probe.ps1 -ProbeFile <探针.json> -BaseUrl <测试环境> [-TokenEnvName XUEGUO_API_TOKEN] [-OutFile <证据.md>]` | 接口探针执行与脱敏取证 |

## 口径

- Runner 只做确定性动作；`advance` 在需要人或 Agent 判断的边界停。
- CLI verify = gate-pass；spec-pass 由 `feature-verify` 对照规格举证，两者都过才算验收 PASS。
