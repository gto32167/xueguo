# Impact: hard-gates

## 影响仓库

本特性是框架仓自举，不涉及业务仓库。影响的是框架仓内的文件和安装后的业务项目。

| 位置 | 是否影响 | 原因 |
|---|---|---|
| `tools/xueguo.ps1`（安装后为业务仓 `.agent-workflow/xueguo.ps1`） | 是 | 证据校验、执行轨迹、范围比对、责任人检查都在这里 |
| `tools/hard-gates-smoke.ps1`（新增） | 是 | 验收冒烟脚本，在临时 Git 仓里驱动真实编排器逐条验证 |
| `tools/validate.ps1` | 是 | 版本号改为从 VERSION 文件读取 |
| `java-spring/.cursor/skills/scripts/api-probe.ps1` | 是 | 输出开头写入证据头，新增任务号参数 `-TaskId` |
| `java-spring/.cursor/skills/scripts/feature-check.ps1` | 否 | 输出格式不变，编排器直接捕获其输出留存为证据 |
| `java-spring/.cursor/skills/shared/toolbox.md`、`feature-verify`、`backend-feature-dev`、`bug-probe`、`feature-finish` | 是 | 这些 Skill 的验证与收口步骤引用了 `verify`、`advance -Evidence` 和 `finish` |
| `docs/workflow-runner.md`、`docs/api-probe.md`、`README.md` | 是 | 命令说明需要同步 |
| `templates/tasks/task.yaml`、`templates/tasks/bloom-testcases.md`、`java-spring/docs/features/_template/verify.md` | 是 | 任务卡新增范围声明，布隆用例和验收记录模板新增栏目 |
| `tools/install.ps1`、`tools/upgrade.ps1` | 是 | 升级时需要同步改动后的脚本 |

## 消费者影响

| 消费者 | 影响 | 联调要求 |
|---|---|---|
| 已安装项目的在途任务 | 旧证据没有证据头，升级后会被拒绝 | 取决于 OQ-001 的裁决 |
| 已安装项目的任务卡 | 缺少范围声明和进入实现时间 | 升级后首次校验时会被拒绝并提示补齐 |
| 各 Skill 的验收与收口步骤 | 需要先生成工具证据再推进状态 | 同步 Skill 说明 |
| 版本号 | `verify` 的接受条件收紧，属于不兼容变更 | 发布时需确定版本号跨度 |
