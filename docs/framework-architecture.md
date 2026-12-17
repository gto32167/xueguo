# Xueguo Agent Framework 架构

## 定位

Xueguo 是跨项目复用的 Agent 研发协作框架。框架仓只维护通用规则、模板、工具和版本说明；业务项目的任务记忆、需求基线、发布记录和环境状态由项目空间单独维护。

## 分层

```text
通用内核（规则、Skills、模板、编排器状态机）
  -> Harness 适配层（harness/<name>/harness.json：宿主落点与技能目录）
  -> 平台适配包（java-spring，核心内容源）
  -> 项目配置（业务仓 .agent-workflow/config.yaml：harness / skill_root / 项目标识）
  -> 项目空间（xueguo-projects/<project-id>/）
  -> 业务代码仓
```

核心内容不感知宿主目录：`install.ps1` / `upgrade.ps1` 按 harness 清单复制，编排器按 `config.yaml` 的 `skill_root` 定位技能脚本（见 [Harness 适配层](harness-adapters.md)）。

## 核心能力

| 能力 | 作用 | 1.4 形态 |
|---|---|---|
| 需求发现 | 识别问题、价值、替代方案和风险 | Markdown 模板 |
| 需求基线 | 保留有效版本，避免静默覆盖 | `CURRENT.yaml` + baselines |
| 变更控制 | 记录不可逆或方向性变化 | Change Request 模板 |
| 不确定性管理 | 区分协议未知和业务语义未知 | 依赖成熟度与风险字段 |
| TDD | 先写可观察行为测试 | Java Spring 规则 |
| BUG 验证 | 分层验证和证据回填 | 验证计划模板 |
| 接口探针 | BUG 修复用真实接口复现和回归，避免纯静态分析漏判字段问题 | `api-probe.ps1` + `bug-probe` Skill |
| 图谱协作 | 加速调用链和影响分析 | codebase-memory-mcp 集成 |
| 并行开发 | 任务隔离、冲突登记和选择性发布 | 协调模板 |
| 框架升级 | 保留项目配置和任务数据 | `upgrade.ps1` |
| 执行路由 | 按确定性、不确定性和风险分配 SYSTEM/AI/HUMAN | 任务与需求字段 |
| 项目记忆 | 从真实任务沉淀候选知识和验证配方 | 项目空间 `memory/` |
| 复盘自演进 | 识别重复推理并推动工具化 | `workflow-learn` Skill |
| 团队上下文 | 汇总任务、风险、待决策和冻结发布 | 项目空间 `status/` |
| 会话预算 | 达到 token 阈值后以结构化检查点轮转会话 | 项目配置 + `status/sessions/` |
| 变更风险路由 | 按风险选择 L0-L3 最小充分流程，避免小修复流程官僚化 | `change-risk-routing.md` + `change-route` Skill |
| Spec 锚定 | 以 AC/SM 编号连接 Spec、任务、验证和测试，检查 Constitution 与 Spec 漂移 | `feature-analyze` + `feature-check.ps1` |
| PRD 切片 | 长 PRD 先机械切片再按段抽取，防长上下文遗漏；未覆盖段与 FR 回指纳入门禁 | `prd-slice.ps1` + `slice-inventory.md` 门禁 |
| 工作流编排 | 推进任务状态、执行门禁和生成收尾报告 | `.agent-workflow/xueguo.ps1` |
| 独立评审门禁 | L2/L3 实现上下文与评审上下文锚定、评审记录校验、提交与覆盖范围过期检查 | `review` 命令 + `independent-review` Skill |
| 运营回环 | 已 FINISHED 任务登记上线信号，按需生成带来源字段的跟进任务 | `ops` 命令 + `ops-feedback` Skill |
| Harness 适配 | 宿主目录布局与技能目录解耦，默认 cursor，内置 claude-code | `harness/*/harness.json` + `tools/harness.ps1` |

## 权威边界

- TAPD：外部需求、BUG 和业务讨论来源。
- Xueguo 项目空间：当前有效基线、任务、决策、验证和发布证据。
- 业务 Git 仓：Java 源码、测试代码和项目专属配置。
- codebase-memory-mcp：代码结构和调用关系索引，不承担业务决策记忆。

## 非目标（延续 1.4 边界）

- 不自动修改业务代码。
- 不自动合并分支或自动发布。
- 不要求 Docker 或专用测试环境。
- 不保存完整聊天记录、完整日志和敏感凭据。
- 不将某一个项目的业务规则写死到通用内核。
- 不绕过宿主直接创建会话；框架负责检测约定和交接状态，创建新会话由宿主能力完成。
- 不承诺技术手段证明子代理隔离；评审独立性由上下文锚定、提交新鲜度与改动覆盖范围共同约束，执行方仍需真实派发独立子代理。
- 不做自动发布后的监控集成或自动回滚；`ops` 只记录信号与建立任务来源关联。
