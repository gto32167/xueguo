# 运营回环（ops 信号 → 跟进任务）

> 自 1.12.0 起，交付之后的最小运营回环：已 `FINISHED` 任务收到线上告警、监控异常或用户反馈时，用 `ops` 命令把信号落盘，并可创建带来源字段的 DRAFT 跟进任务回到下一轮流程。操作 Skill 为 `ops-feedback`，模板见 `templates/operations/ops-signal.yaml`。

## 为什么是"最小"

1.11 之前流程止于 `finish`，上线后的反馈留在聊天或工单里，下一轮任务与上一轮之间没有任何结构化关联。本能力只做两件事，不引入监控系统集成、不做自动发布、不回滚已收口任务：

1. **信号落盘**：`status/ops/TASK-<id>-ops.md` 追加一条带严重度、来源、时间的记录（信号号 `OPS-<id>-01` 递增），任务卡写 `last_ops_signal`。
2. **跟进任务携带来源**：可选创建一张 `DRAFT` 任务，任务卡带 `origin_task` 与 `origin_ops_signal`；该任务随后走 `route` → 规格/实现/验收/评审 → `finish` 的既有流程，`finish` 报告回指来源任务与信号，形成闭环。

## 命令

```powershell
# 只登记信号
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command ops -TaskFile tasks\TASK-1002.yaml `
  -Summary "发布后列表页偶发超时，日志见网关 504" -Severity P2 -Source monitoring

# 登记信号并创建跟进任务（缺省的级别、责任人配置、范围继承来源任务）
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command ops -TaskFile tasks\TASK-1002.yaml `
  -Summary "同上" -Severity P1 -Source alert -FollowupTaskId 2003 -Owner "张三"
```

| 参数 | 说明 |
|---|---|
| `-TaskFile` | 来源任务卡，状态必须为 `FINISHED` |
| `-Summary` | 必填，现象与影响一句话 |
| `-Severity` | `P1` / `P2` / `P3`，默认 `P2` |
| `-Source` | 信号来源，默认 `operations`（如 `monitoring`、`alert`、`customer`） |
| `-FollowupTaskId` | 可选，新建跟进任务的编号（不能与来源相同或已存在） |
| `-Owner` / `-Title` / `-ScopePaths` / `-ChangeLevel` / `-BaseCommit` | 可选，覆盖跟进任务的默认值 |

## 产物

`status/ops/TASK-<id>-ops.md`（脚本追加，UTF-8）：

```markdown
# Ops Signals: TASK-1002

## OPS-1002-01

- severity: P1
- source: alert
- recorded_at: 2026-12-15T08:00:00.0000000Z
- head_commit: <当前 HEAD>
- origin_task: TASK-1002
- disposition: followup_task
- followup_task: TASK-2003
- summary: 上线后支付回调偶发重复入账
```

跟进任务卡追加：

```yaml
origin_task: TASK-1002
origin_ops_signal: OPS-1002-01
```

跟进任务 `finish` 报告增加：

```markdown
## Origin (operations loop)

- Origin task: TASK-1002
- Origin ops signal: OPS-1002-01
```

## 处置约定

| disposition | 含义 | 下一步 |
|---|---|---|
| `recorded` | 仅留痕，无需本轮动作 | 观察；再次 `ops` 追加信号 |
| `followup_task` | 已创建跟进任务 | 对跟进任务执行 `route`（L0/L1）或 `spec-ready` / `advance`（L2/L3） |
| `spec_update` | 规格过时 | 在跟进任务里先回写 `spec.md` 再实现，不在 `status/ops` 改规格 |

## 校验与边界

- 非 `FINISHED` 任务执行 `ops` 被拒绝，状态不变；缺少 `-Summary` 被拒绝。
- 跟进任务必须能解析责任人（`-Owner` 或 `config.yaml` 的 `default_owner`），否则拒绝且不写信号。
- 不覆盖已存在任务卡；不改变来源任务状态；不执行发布/回滚；不自动把信号升级为任务，是否建跟进任务由人决定。
- 每次 `ops` 调用同样写入 `status/trace/<任务号>.jsonl` 执行轨迹。
