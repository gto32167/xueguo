# Field Map: hard-gates

本特性没有业务接口字段，字段链路针对证据头和任务卡新增字段：谁写入、谁读取、谁校验。

## 证据头字段

| 字段 | 写入方 | 读取方 | 缺失时的结果 |
|---|---|---|---|
| `task_id` | `api-probe.ps1`（命令行参数 `-TaskId`）；`xueguo.ps1`（Maven 模式、验证脚本模式与 `check`） | `xueguo.ps1` 的 `verify` | 拒绝 |
| `kind` | 同上 | 同上 | 拒绝 |
| `verdict` | 同上 | 同上；L2/L3 验收记录引用的证据也读此字段 | 拒绝 |
| `produced_at` | 同上 | 同上 | 拒绝 |
| `commit` | 同上 | 同上 | 拒绝 |
| `producer` | 同上 | 只记录 | 不影响结论 |

## 任务卡新增字段

| 字段 | 写入方 | 读取方 | 缺失时的结果 |
|---|---|---|---|
| `owner` | `new`（参数或项目配置） | `start` | `start` 拒绝 |
| `implementing_at` | `start` | `verify` | `verify` 拒绝，提示重新执行 `start` |
| `scope_paths` | 创建任务时由人或 Agent 填写 | `scope-check`、`verify` | 拒绝且状态不变 |
| `repositories[].base_commit` | 创建任务时由人或 Agent 填写 | `scope-check`、`verify` | 拒绝且状态不变 |

## 验收记录新增项

| 字段 | 写入方 | 读取方 | 缺失时的结果 |
|---|---|---|---|
| 实现上下文 | 完成实现的一方 | `verify`（仅 L2/L3） | 拒绝 |
| 验证上下文 | 执行验证的一方 | `verify`（仅 L2/L3） | 拒绝；与实现上下文相同也拒绝 |
