# Source Inventory: hard-gates

> 需求到实现落点的端到端追溯清单。`pending` 不为 0 时 `status.yaml` 不得标记 `ready`。

## 清单

| ID | 陈述 | 来源 | spec 落点 | task | 实现落点 | 结果 |
|---|---|---|---|---|---|---|
| INV-001 | 实际改动文件超出任务卡声明范围时拦下 | FR-001 | FR-5 / AC-011 | TASK-003 | `tools/xueguo.ps1` 的 `Get-ChangedFiles`、`ConvertTo-GlobRegex`、`Invoke-ScopeCheck`、`Show-ScopeCheck` | covered |
| INV-002 | L0/L1 任务改到契约、SQL、ES、MQ 相关文件时阻塞并提示升级 | FR-002 | FR-6 / AC-012 | TASK-003 | `tools/xueguo.ps1` 的 `$script:UpgradePatterns` 与 `Invoke-ScopeCheck` | covered |
| INV-003 | `verify` 只接受带证据头且结论为通过的证据，六种情况拒绝 | FR-003 | FR-1 / AC-001 | TASK-001 | `tools/xueguo.ps1` 的 `Read-EvidenceHeader`、`Test-EvidenceFile`、`Verify-Task` | covered |
| INV-004 | Maven 模式和验证脚本模式产出带证据头的证据文件 | FR-004 | FR-2 / AC-008 | TASK-002 | `tools/xueguo.ps1` 的 `Invoke-ExternalVerification`、`Invoke-MavenVerification`、`Invoke-ScriptVerification` | covered |
| INV-005 | `check` 的规格门禁结果自动留存为证据 | FR-005 | FR-3 / AC-009 | TASK-002 | `tools/xueguo.ps1` 的 `Invoke-FeatureCheck`、`New-EvidenceFile` | covered |
| INV-006 | 每次调用追加一行执行轨迹，拒绝也记录 | FR-006 | FR-4 / AC-010 | TASK-004 | `tools/xueguo.ps1` 的 `Write-Trace` 与脚本末尾的统一出口 | covered |
| INV-007 | `trace` 命令按任务回放 | FR-007 | FR-4 / AC-010 | TASK-004 | `tools/xueguo.ps1` 的 `Show-Trace` | covered |
| INV-008 | 验收记录登记实现上下文和验证上下文，为空或相同则拒绝 | FR-008 | FR-8 / AC-014 | TASK-005 | `tools/xueguo.ps1` 的 `Get-ContextValue`、`Test-AcceptanceRecord`；`_template/verify.md` 的验证路由登记项 | covered |
| INV-009 | L2/L3 每条验收标准标为通过，证据栏不为空，引用的证据必须存在且结论为通过 | FR-009 | FR-7 / AC-013 | TASK-005 | `tools/xueguo.ps1` 的 `Test-AcceptanceRecord`；`feature-verify/SKILL.md` 与 `quality-gate.md` 的说明 | covered |
| INV-010 | L2/L3 无布隆用例执行结果时 `finish` 拒绝 | FR-010 | FR-9 / AC-015 | TASK-006 | `tools/xueguo.ps1` 的 `Finish-Task`；`templates/tasks/bloom-testcases.md` 的执行结果栏 | covered |
| INV-011 | 责任人未登记不得开始实现；创建任务接受责任人参数 | FR-011 | 接口行为 / AC-016 | TASK-007 | `tools/xueguo.ps1` 的 `New-Task`、`Start-Task`、`Test-Placeholder`；`templates/tasks/task.yaml` 说明 | covered |
| INV-012 | 自检版本号从 VERSION 文件读取 | FR-012 | SM-003 / AC-018 | TASK-008 | `tools/validate.ps1` 的版本检查与通过输出 | covered |

## 覆盖率

| 指标 | 数量 |
|---|---|
| 总行数 | 12 |
| covered | 12 |
| pending（ready 前必须为 0） | 0 |
