# Tasks: hard-gates

## 验收映射

每个实现任务必须引用至少一条验收编号或成功指标。

| Task ID | 任务 | spec_refs | deliverable | verification |
|---|---|---|---|---|
| TASK-001 | `verify` 改为校验证据头：字段、任务号、提交号、时间六项校验，任一不过即拒绝 | AC-001, AC-002, AC-003, AC-004, AC-005, AC-006, AC-007, SM-001 | `tools/xueguo.ps1` 的证据校验函数 | 在临时目录重放 2026-12-11 的 0 字节实测用例，确认被拒绝 |
| TASK-002 | Maven 模式、验证脚本模式和 `check` 由编排器产出带证据头的证据文件 | AC-008, AC-009, AC-019 | `tools/xueguo.ps1` 的 `Invoke-ExternalVerification`、`Invoke-MavenVerification`、`Invoke-ScriptVerification` 与 `Invoke-FeatureCheck` | 对最小 Maven 工程和最小脚本分别执行验证并查看证据文件；执行 `check` 并查看证据目录 |
| TASK-003 | 范围比对与升级提示，新增 `scope-check` 命令 | AC-011, AC-012 | `tools/xueguo.ps1` 的范围比对函数与 `scope-check` 命令 | 在临时 Git 仓内分别制造越界改动和 L1 任务改 SQL 文件两种情况 |
| TASK-004 | 执行轨迹写入与 `trace` 回放命令 | AC-010, SM-002 | `tools/xueguo.ps1` 的轨迹写入函数、统一出口与 `Show-Trace` | 执行一组含被拒绝调用的命令后回放，核对记录条数和原因 |
| TASK-005 | L2/L3 验收记录检查：逐条通过、证据栏、上下文登记 | AC-013, AC-014 | `tools/xueguo.ps1` 的验收记录检查函数；`_template/verify.md` 与 `feature-verify`、`quality-gate.md` 的说明同步 | 构造未通过、证据栏为空、上下文为空、上下文相同四种验收记录分别执行 |
| TASK-006 | L2/L3 的 `finish` 检查布隆用例执行结果 | AC-015 | `tools/xueguo.ps1` 的 `Finish-Task` 改动；`templates/tasks/bloom-testcases.md` 增加执行结果栏 | 删除用例文件和清空执行结果各执行一次 `finish` |
| TASK-007 | 责任人登记：`new` 接受责任人参数，`start` 校验 | AC-016, AC-017 | `tools/xueguo.ps1` 的 `New-Task` 与 `Start-Task` 改动；`templates/tasks/task.yaml` 说明 | 清空责任人后执行 `start`；不提供责任人执行 `new` |
| TASK-008 | 框架自检版本号从 VERSION 文件读取 | AC-018, SM-003 | `tools/validate.ps1` 第 62 行和第 66 行改动 | 临时修改 VERSION 后执行自检并还原 |
| TASK-009 | 同步文档、Skill 与升级脚本，并把验收冒烟脚本纳入框架 | 无直接验收编号；对应 FR-003 到 FR-011 的使用方说明 | `docs/workflow-runner.md`、`docs/api-probe.md`、`README.md`、`CHANGELOG.md`、`toolbox.md` 和相关 Skill 的更新；`tools/hard-gates-smoke.ps1` | 框架自检通过；验收冒烟脚本通过；在示例项目上执行安装预检和升级预检 |

TASK-009 不对应单独的验收编号：它不改行为，只保证调用方按新规则使用命令；其正确性由前八个任务的验收和框架自检共同覆盖。`tools/hard-gates-smoke.ps1` 把各条验收标准固化为可重复执行的脚本，并用验证脚本模式取证。

- [x] 完成影响分析（见 `impact.md`）
- [x] 完成设计（见 `design.md`）
- [x] 完成字段链路设计（见 `field-map.md`）
- [x] 完成最小必要代码改动（TASK-001 到 TASK-008）
- [x] Apifox 文档同步：不适用，本特性没有业务接口
- [ ] 完成框架自检、安装预检和升级预检
- [ ] 完成交付风险说明
- [ ] 完成任务复盘和记忆沉淀建议
- [ ] 判断重复推理是否达到工具候选阈值
