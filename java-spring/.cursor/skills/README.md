# Java Spring 后端 Skills 索引

## 黄金路径

```text
【bootstrap】->【spec】->【analyze】->【新建 backend-feature-dev】->【verify】->【finish】->【learn】
```

该路径用于 L2/L3 变更。`backend-feature-dev` 是主入口，把 contract、implement 等阶段编排为内部步骤，原阶段 Skill 保留为深度参考。L0/L1 先使用 `change-route` 定级，由 `incremental-feature` 承接轻量实现；发现影响扩大后再升级到完整路径。

## 路由表

| 用户意图 | Skill |
|---|---|
| bootstrap、扫描项目约定 | `project-bootstrap` |
| 分级、小 BUG、轻量流程 | `change-route` |
| spec、先写规格、propose、PRD 拆解、PRD 切片 | `backend-feature-spec` |
| analyze、Spec 一致性、ready 前检查 | `feature-analyze` |
| analyze、影响分析、落仓分析 | `impact-analyze` |
| contract、字段、DTO、接口变更 | `contract-change` |
| 【新建】、实现后端功能（L2/L3 主入口） | `backend-feature-dev` |
| 【增量】、已有接口加字段（L0/L1 直通） | `incremental-feature` |
| 对照规格写码（主工作流第④步深参考） | `domain-feature-dev` |
| Apifox、网关文档、mock 示例 | `gw-contract-docgen` |
| BUG 修复、复现、接口探针 | `bug-probe` |
| 【独立评审】、review、评审这次实现 | `independent-review` |
| verify、验收、编译测试 | `feature-verify` |
| finish、交付、收尾 | `feature-finish` |
| 【看链路】、查轨迹、任务回放、审查某个任务做了什么 | `trace-viewer` |
| learn、复盘沉淀 | `workflow-learn` |
| 【上线反馈】、线上问题回接、ops | `ops-feedback` |

## 公共引用

`shared/` 目录存放各 Skill 共同引用的规范，由 SKILL.md 相对链接引用：

| 文件 | 用途 |
|---|---|
| `conventions.md` | Skill 编写元规范（六段骨架、触发词、版本递增、manifest 同步） |
| `boundaries-baseline.md` | 操作边界基线（✅⚠️🚫） |
| `rules-activation.md` | 写码前规范预加载表 |
| `quality-gate.md` | 写码后确定性门禁 |
| `parallel-playbook.md` | 会话内并发执行剧本（配合内核规则 `并发执行规范.mdc`） |
| `toolbox.md` | 编排器与脚本命令速查 |

## 质量红线

- 未分析仓库和模块落点，不进入实现。
- L2/L3 未通过 `feature-analyze`，不将 Feature 标记为 ready 或进入实现。
- 未核对字段链路，不声明字段透传完成。
- 涉及网关仓 gw 外部契约变化，未同步 Apifox 或未说明原因，不交付。
- 未进入具体子仓执行 Maven，不声明编译通过。
- 改可观察行为未回写规格，不声称完成。
- L2/L3 未经独立只读子代理评审并 `review` 登记，不进入 `verify`。
- 立项与交付后收到线上反馈，不跳过 `ops` 登记直接口头挂起。
