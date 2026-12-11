# Design: hard-gates

## 调用链

```text
Skill 或用户
  -> xueguo.ps1 <command>
       -> 前置状态检查
       -> 范围比对（verify 时）
       -> 证据头校验（verify 时）
       -> 验收记录检查（L2/L3 的 verify 时）
       -> 写任务卡状态
       -> 追加执行轨迹（通过和拒绝都追加）
```

编排器的命令分发改为先执行命令函数，再在统一出口写轨迹。命令函数抛出的错误先写轨迹再原样抛出，保证被拒绝的调用一定有记录。

## 同模块对照入口

| 对照对象 | 位置 | 复用内容 |
|---|---|---|
| Maven 验证 | `tools/xueguo.ps1` 的 `Invoke-MavenVerification` | 退出码判定和仓库目录切换 |
| 规格门禁调用 | `tools/xueguo.ps1` 的 `Invoke-FeatureCheck` | 查找门禁脚本的回退逻辑 |
| 收尾报告 | `tools/xueguo.ps1` 的 `Finish-Task` | 在 `status/` 下写文件的方式 |
| 任务卡字段读写 | `tools/xueguo.ps1` 的 `Get-YamlScalar`、`Set-YamlScalar` | 标量字段的正则读写 |
| 探针脱敏 | `api-probe.ps1` 的 `Hide-Secret` | 证据输出前的脱敏 |

## 证据头

证据文件是 Markdown，开头写入一个注释块作为证据头，渲染文档时不显示。

```text
<!-- xueguo-evidence
task_id: TASK-1001
kind: api-probe
verdict: PASS
produced_at: 2026-12-11T01:23:45.6789012Z
commit: 3f2a1b9c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a
producer: .cursor/skills/scripts/api-probe.ps1
-->
```

| 字段 | 写入方 | 编排器校验 |
|---|---|---|
| `task_id` | 脚本，来自命令行参数 | 必须等于当前任务的任务号 |
| `kind` | 脚本 | 只能是 `api-probe`、`maven`、`feature-check`、`script` 之一 |
| `verdict` | 脚本 | 必须是 `PASS` |
| `produced_at` | 脚本，本机 UTC 时间 | 必须晚于任务卡记录的进入实现时间 |
| `commit` | 脚本，当前仓库的完整提交号 | 必须等于校验时的当前提交号 |
| `producer` | 脚本 | 只记录，不作为判断依据 |

证据头只允许由脚本写入。它不是签名，不能防止蓄意伪造；它的作用是让"忘记取证、取证失败后继续推进、取证后又改了代码"这三种情况无法通过，见 Non-Goals 的 NG-003。

## 证据校验顺序

1. 任务状态必须是 IMPLEMENTING、VERIFYING 或 TEST_EXECUTING。
2. 范围比对：声明缺失则拒绝且状态不变；发现越界或需要升级则进入 BLOCKED。
3. 证据头：文件不存在、为空、缺任一字段、`kind` 不在允许范围、`verdict` 不是 `PASS`，均拒绝。
4. 任务号、提交号、时间逐项比对，不一致则拒绝，并列出全部原因。
5. L2/L3 任务检查验收记录，见下文。
6. 全部通过才写入 VERIFIED。

Maven 模式和验证脚本模式不接收外部证据文件：编排器执行命令后自己写出带证据头的证据文件，结论按退出码写入，再做范围比对和验收记录检查。两种模式共用同一段取证逻辑。

| 模式 | 参数 | 执行位置 | 证据类型 |
|---|---|---|---|
| Maven 模式 | RepositoryPath、MavenArgs | 指定仓目录 | `maven` |
| 验证脚本模式 | ScriptPath | 项目根目录 | `script` |

验证脚本模式用于没有 Maven 和接口的改动，例如框架脚本自身的验收冒烟脚本。脚本的退出码为 0 才算通过。

## 执行轨迹

每次调用在项目根目录的 `status/trace/<任务号>.jsonl` 追加一行，只追加不修改。

```text
{"ts":"2026-12-11T01:23:46.0000000Z","command":"verify","task_id":"TASK-1001","status_before":"IMPLEMENTING","status_after":"IMPLEMENTING","verdict":"FAIL","reason":"证据文件为空","evidence":["status/TASK-1001-test.txt"],"head":"3f2a1b9","duration_ms":35}
```

| 字段 | 说明 |
|---|---|
| `ts` | 本机 UTC 时间 |
| `command`、`task_id` | 命令和任务号 |
| `status_before`、`status_after` | 调用前后的任务状态，被拒绝时两者相同 |
| `verdict` | `PASS` 或 `FAIL` |
| `reason` | 被拒绝时的原因，通过时为空 |
| `evidence` | 本次涉及的证据文件 |
| `head` | 当前提交的短号，仓库不可用时为空 |
| `duration_ms` | 耗时 |

轨迹不写入命令行中的其他参数值，避免把路径之外的内容带进记录；凭据本来就不允许出现在参数里。

## 范围比对

任务卡新增两项声明，缺任意一项都拒绝校验且状态不变：

| 声明 | 位置 | 说明 |
|---|---|---|
| 基线提交 | 任务卡 `repositories` 下的 `base_commit` | 比对的起点，模板中已有此字段 |
| 范围 | 任务卡新增 `scope_paths` 列表 | 相对仓库根目录的路径模式列表 |

实际改动文件由两部分合并：基线提交之后的全部差异文件，加上未跟踪文件。以下前缀不计入改动：

| 不计入的前缀 | 原因 |
|---|---|
| `docs/features/` | 规格文档在实现期间允许更新 |
| `tasks/` | 任务卡自身 |
| `status/` | 证据和轨迹 |
| `.workbuddy/` | 宿主的会话记忆，由宿主自动写入，不属于交付内容 |

每个改动文件必须匹配 `scope_paths` 中至少一项，否则进入 BLOCKED 并列出越界文件。

需要升级的文件规则（默认规则，待 OQ-004 确认）：

| 类别 | 默认识别规则 |
|---|---|
| 契约模块 | 路径中含 `-api` 或 `dto` 目录段 |
| SQL | 扩展名为 `.sql` |
| ES 映射 | 文件名以 `-mapping.json` 结尾 |
| MQ | 路径中含 `mq` 目录段 |

任务级别为 L0 或 L1 而改动命中任一类别时进入 BLOCKED，并提示升级到 L2 及以上后重新路由。

## 验收记录检查

只对 L2/L3 任务执行，读取特性目录下的 `verify.md`。

| 检查项 | 规则 |
|---|---|
| 逐条通过 | 规格中每个验收编号，在验收记录表里都有一行，结果为通过且证据栏不为空 |
| 引用的证据 | 证据栏中写出的证据文件必须存在且证据头结论为通过 |
| 上下文登记 | 验收路由部分必须填写实现上下文和验证上下文，两者不能为空且不能相同 |

上下文标识由执行验证的一方填写，属于自报信息，见 OQ-002。

## 异常处理

| 情况 | 处理 |
|---|---|
| Git 不可用或当前目录不是 Git 仓库 | 范围比对和提交号比对按失败处理，拒绝校验 |
| 任务卡缺少进入实现时间 | 拒绝，提示重新执行 `start` |
| 验收记录文件缺失（L2/L3） | 拒绝 |
| 轨迹文件写入失败 | 命令结果以非零退出码返回，并在输出中说明轨迹未写入 |

## 事务边界

不涉及数据库事务。编排器写任务卡与追加轨迹是两个文件操作，轨迹在任务卡写入之后追加。
