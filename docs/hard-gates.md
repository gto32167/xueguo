# hard-gates：AI 开发硬门禁说明

> 版本：1.11.0 ｜ 日期：2026-12-11 ｜ 关联任务：`TASK-1100` ｜ 规格与设计：`java-spring/docs/features/hard-gates/`

## 一、解决什么问题

框架原来的门禁靠 Agent 自觉调用、对文档做正则检查，AI 既开发又自己写验收证据——"AI 验证 AI"。实测给 `verify` 传一个 0 字节文件，任务可以从 IMPLEMENTING 一路走到 FINISHED。本特性把关键检查从"自觉"变成"脚本强制"，全部检查由编排器 `tools/xueguo.ps1` 判定，不依赖任何模型行为。

## 二、改动清单

| # | 改动 | 文件 | 说明 |
|---|---|---|---|
| 1 | 证据头校验 | `tools/xueguo.ps1` | 证据文件开头必须有工具写入的证据头，逐项校验任务号、类型、结论、取证时间、提交号 |
| 2 | 探针证据头 | `java-spring/.cursor/skills/scripts/api-probe.ps1` | 探针输出自带证据头，新增 `-TaskId` 参数 |
| 3 | Maven 证据自产出 | `tools/xueguo.ps1` | `verify` 的 Maven 模式由编排器自己执行并写证据文件，不收外部文件 |
| 4 | 执行轨迹 | `tools/xueguo.ps1` | 每次调用编排器追加一行 JSONL：时间、命令、状态变化、结论、失败原因、证据、提交号、耗时、操作者 |
| 5 | 改动范围比对 | `tools/xueguo.ps1` | 以任务卡登记的基线提交为起点，比对实际改动与声明范围；越界进入 BLOCKED |
| 6 | 级别自动升级拦截 | `tools/xueguo.ps1` | L0/L1 任务改到契约、SQL、ES、MQ 文件时阻塞，要求升级到 L2 补规格流程 |
| 7 | 责任人必填 | `tools/xueguo.ps1`、`templates/tasks/task.yaml` | 建任务时责任人为空直接报错 |
| 8 | 验收记录检查 | `tools/xueguo.ps1` | L2/L3 逐条验收标准必须"通过 + 引用通过证据"，实现上下文与验证上下文必须登记且不同 |
| 9 | 布隆用例强制 | `tools/xueguo.ps1`、`templates/tasks/bloom-testcases.md` | L2/L3 收尾前必须有布隆用例执行结果 |
| 10 | 链路查看器 | `java-spring/.cursor/skills/trace-viewer/`（新增） | 只读汇总轨迹、证据、范围，自动给出异常发现；含独立 `install.ps1`，可装到任意项目 |
| 11 | 版本自检修正 | `tools/validate.ps1` | 版本号从 `VERSION` 文件读取，不再写死 |
| 12 | 文档与 Skill 同步 | `docs/workflow-runner.md`、`docs/api-probe.md`、8 个 SKILL.md、`manifest.json` | 调用方按新规则使用命令 |

## 三、实际流程（改动后）

### 开发任务（L2/L3）

```
new（必填责任人/级别/范围/基线提交）
→ route（判定执行主体与人工门禁）
→ 写规格 → spec-ready
→ check（规格门禁）→ start（记录基线，进入 IMPLEMENTING）
→ 实现期间任意时刻可执行 scope-check
→ verify（范围比对 → 证据校验 → 验收记录）
→ finish（布隆用例检查 → 交付报告）
```

### 修复 BUG（L0/L1）

```
new → route
→ api-probe 复现（留修复前证据）
→ 修复 → 同一探针重放（留修复后证据）
→ verify（范围比对 → 证据校验；改到 SQL/接口等自动拦截升级）
→ finish
```

### 验证时四道检查

| 检查 | 不通过的结果 |
|---|---|
| 改动范围比对 | 任务进入 BLOCKED |
| 证据有效性（头部五项校验） | 状态不变，拒绝推进 |
| 验收记录（L2/L3） | 状态不变，拒绝推进 |
| 布隆用例执行结果（L2/L3） | 不能 finish |

## 四、能达到的效果

1. **不再接受 AI 手写证据**：空文件、无证据头的文件、任务号不符、结论非通过、取证早于进入实现、取证后代码又有新提交——六种情况一律拒绝。上次实测的"0 字节证据直达 FINISHED"已不可能。
2. **每一步可回放**：轨迹记录被拒绝的调用与原因。排查返工时打开 `status/trace/<任务号>.jsonl` 找 `verdict: FAIL` 的行，`reason` 直接说明当时是范围、证据还是验收问题，不用靠 AI 回忆。
3. **边界突破被拦截**：声明只改 service 却动了 SQL，或 L1 任务改了契约文件，验证时任务进入 BLOCKED，并提示升级级别补规格——分支发散、随机事故的两个主要来源被卡在流程里。
4. **一查就见全貌**：`trace-viewer` 一条命令汇总轨迹时间线、证据有效性、范围比对和异常发现（含"同一命令连续失败 3 次，疑似反复试错"这类模式），并列出值得人工抽查的任务。
5. **责任可归属**：任务卡必须有责任人；调用编排器加 `-Actor <标识>` 可区分人工调用与 Agent 调用。

### 冒烟验证结果

`tools/hard-gates-smoke.ps1`：40 项检查全部通过，覆盖空证据拒绝、旧证据拒绝、跨提交证据拒绝、越界阻塞、SQL 自动升级拦截、责任人必填、验收记录检查、布隆用例强制、轨迹写入等场景。

## 五、使用入口

```powershell
# 查看链路（推荐装到项目后使用）
powershell -ExecutionPolicy Bypass -File .cursor\skills\trace-viewer\scripts\trace-view.ps1 `
  -Task TASK-<任务号> -ProjectRoot <项目根>

# 不带 -Task 则列出所有有轨迹的任务总览
# 交互式操作任务仍走编排器，命令清单见 docs/workflow-runner.md
```

链路查看器的完整说明（何时用、参数、发现解读、禁止事项）在 `java-spring/.cursor/skills/trace-viewer/SKILL.md`。

## 六、当前限制（诚实声明）

- 轨迹只记录**对编排器的调用**；AI 读代码、临时跑命令、临时跑 Maven 不进轨迹，Token 消耗与推理过程不记录。
- "实现上下文与验证上下文不同"是自报信息，编排器只能检查非空且不相同，不能证明验证真的独立——人工抽查不可省，轨迹的作用是告诉人该抽查哪一步。
- 轨迹从升级到业务仓之后才开始记录；宿主层（WorkBuddy/Cursor）写入拦截未实现，绕过编排器直接改代码暂无技术拦截，属于下一期特性。
- 新门禁只在临时目录冒烟测试中验证过，尚未在真实业务仓的完整任务上跑过一轮。
