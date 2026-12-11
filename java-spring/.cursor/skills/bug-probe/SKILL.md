---
name: bug-probe
version: 1.2.0
description: BUG 修复阶段读取本地规格并用真实接口复现和验证：对照 AC 确认预期行为、拿 token 打接口、比对前端必填字段、修复后重放回归。用户说 BUG 修复、复现、接口验证、字段返回 null 时触发。
---

# Bug Probe

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

BUG 修复不能只靠静态源码和日志分析。先读本地规格确认预期行为，token 可用时再打真实接口复现，修复后重放同一探针回归。源码推断、规格预期、接口返回三者冲突时，先判定规格是否过时：规格过时先更新 Spec 再修复；规格未过时以接口真实返回为准重新定位。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 变更级别判定 / 轻量流程选择 | [change-route](../change-route/SKILL.md) |
| 新功能实现 | [backend-feature-dev](../backend-feature-dev/SKILL.md) |
| 已有接口加字段 | [incremental-feature](../incremental-feature/SKILL.md) |

## 执行步骤

1. 读取 BUG 卡和环境租约，确认测试环境可用、VPN 已连接（如需），并确认 token 获取途径：登录接口换取、项目空间凭据文件引用或会话内提供。
2. 规格对照：检索业务仓 `docs/features/` 下与受影响模块或接口相关的规格目录，读取 `spec.md`（`AC-xxx` 和 Constraints 是预期行为基准）、`field-map.md` 和 `contracts.md`；把对照结论（修复与规格一致、规格过时或无相关规格）写入 BUG 卡 `spec_alignment`，并回填 `spec_refs`。
3. 从 BUG 描述、前端代码和日志构造最小探针请求，写成探针定义文件（JSON，模板见 `templates/bugs/api-probe.json`），不要手工拼一次性参数。
4. 执行探针脚本获取修复前的真实响应：

```powershell
$env:XUEGUO_API_TOKEN = "<会话内获取，不写入任何文件>"
powershell -ExecutionPolicy Bypass -File .cursor\skills\scripts\api-probe.ps1 `
  -ProbeFile <探针文件> -BaseUrl <测试环境地址> `
  -TaskId TASK-<任务号> `
  -OutFile <证据目录>\<BUG标识>-probe-before.md
```

`-TaskId` 让证据文件带上证据头（任务号、类型、结论、取证时间、提交号）。修复后的回归证据要用于编排器 `verify` 时必须带任务号，且取证时间晚于任务进入实现的时间。

5. 把真实响应与规格预期和 BUG 期望比对：状态码、业务码、关键字段。有前端代码时，提取该页面消费的必填字段清单，逐字段检查是否存在、是否 `null`、类型和枚举是否符合预期；`null` 或缺失字段直接记入 BUG 卡 `api_probe.required_field_checks` 作为根因证据。
6. 用探针结论和规格对照收敛根因，再做源码修复；修复不得违反现行 `AC-xxx`，源码推断与接口返回冲突时，以接口返回为准重新定位。
7. 修复后重放同一探针文件，输出 `-probe-after.md` 证据，对比前后响应确认修复生效；规格判定为过时的，先更新 Spec 再收尾。
8. 回填 BUG 卡 `api_probe` 段：`reproduced: API_REPRODUCED`、`verified_after_fix: API_VERIFIED`，探针证据文件作为编排器 `verify`/`advance -Evidence` 的证据（命令见 [toolbox](../shared/toolbox.md)）。编排器会校验证据头：空文件、没有证据头、结论不是通过、任务号不符、取证早于进入实现或取证后又有提交的证据都会被拒绝。

## 并发提示

步骤 1~2 的 BUG 卡、环境租约、规格目录检索、前端必填字段提取相互独立，合并为一次批量读取；多个独立只读探针场景可并行执行。探针 before 与 after 重放、修复提交串行。剧本见 [parallel-playbook](../shared/parallel-playbook.md)。

## 降级路径（静态分析）

探针不可执行（无 token、环境不可用、无权限）时，退回静态分析路线：按"复现假设 → 源码定位 → 最小修复"执行，并在 `unverified_risks` 写明"未做接口验证"及原因，不允许把静态推断写成接口结论。

## 安全边界

- 只读探针优先；写入、删除、状态流转、资金类请求必须先设 `human_gate.required: true` 并获得人工批准。
- 探针只打测试环境，禁止指向生产。
- token 只在会话内存和脚本环境变量中流转；证据输出前脚本会脱敏，但仍不得把 token、密码、完整连接串写入探针文件、BUG 卡、证据、记忆或总结。

## 证据要求

- 规格对照结论（`spec_alignment`）和引用的规格目录；无相关规格时注明。
- 修复前与修复后的探针证据文件各一份，包含请求摘要、状态码、耗时、脱敏响应和必填字段检查表。
- 字段比对表：前端期望字段、接口实际值、结论。
- 沉淀项目记忆时，把可复用的探针请求和字段检查写成验证配方候选，不写入真实凭据。
