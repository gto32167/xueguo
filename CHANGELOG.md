# Changelog

## 1.7.0 - 2026-11-14

- 借鉴 fe-agent-workflow 的细粒度规格实践，升级规格拆解体系，目标是机械可查地防止漏需求、漏实现。
- 新增 `requirements-inventory.md` 模板：PRD 逐条抽取为 FR 总表，记录来源章节、接口、状态场景、归属（本特性/子特性/Out）和缺料；覆盖率"未归属"必须为 0；澄清与口径变更留痕。
- 新增 `child-features.md` 模板：大需求拆子特性，登记子列表、批次、依赖边、共享资产和实现顺序；每个子特性独立目录，禁止空壳子规格。
- 新增 `source-inventory.md` 模板：需求到实现落点的端到端追溯（spec 落点、task、实现落点），`pending` 未清零不得标记 `ready`。
- 新增 `e2e.md` 模板：写码前定义 P0 验收冒烟场景，`feature-verify` 实现后执行回填。
- `spec.md` 模板升级：功能需求表增加来源列，新增接口行为表（异常/空值/防重落行）、状态与流转、调用与依赖、待确认 `OQ-xxx` 和决策记录章节。
- `backend-feature-spec` 升级 0.4.0：材料清点 → PRD 归档 → 规模判定 → epic 拆子 → 需求清单 → 深度规格 → 追溯清单 → 冒烟场景的完整流水线。
- `feature-analyze` 升级 0.2.0：检查矩阵新增需求清单、追溯清单、子特性完整性、接口行为深度和高严重度 OQ 门禁。
- `feature-check.ps1` 升级：`requirements-inventory.md` 未归属大于 0、`status.yaml` 为 `ready/done` 但 `source-inventory.md` 的 `pending` 未清零时判 CRITICAL（脚本改用 UTF-8 BOM 以兼容 Windows PowerShell 5.1 中文正则）。
- `feature-verify` 接入 `e2e.md` P0 场景执行；后端黄金路径文档补充规格工件清单和裁剪规则。

## 1.6.0 - 2026-11-06

- 新增 PRD 拆解链路：`discovery.md`、`baseline-spec.md` 和 Feature `proposal.md` 增加 `prd_ref` 字段登记 PRD 来源；`backend-feature-spec` 升级为 0.3.0，要求先读 PRD 原文、逐条对照拆解，本期不做的条目显式写入 Non-Goals。
- 新增【PRD拆解】入口话术，`backend-feature-spec` 触发词补充 PRD 拆解、需求拆解。
- BUG 修复接入规格对照：`change-route` 升级为 0.2.0，修复类任务先检索 `docs/features/` 规格并以 `AC-xxx` 作为预期行为基准；`bug-probe` 升级为 0.2.0，规格、源码与接口返回三方冲突时先判定规格过时再修复。
- BUG 验证计划模板增加 `spec_alignment` 字段，记录修复与规格一致、规格已更新后修复或无相关规格。
- BUG 验证文档增加"规格对照"章节，无相关规格时以接口探针和回归测试作为预期行为依据。

## 1.5.0 - 2026-10-16

- BUG 修复阶段引入接口探针：token 可用时优先用真实接口复现 BUG、核对字段和验证修复，不再只做静态源码和日志分析。
- 新增 `bug-probe` Skill 和 `api-probe.ps1` 探针脚本：确定性执行探针请求、必填字段检查（支持点路径和数组下标）、token 脱敏和证据输出。
- 新增 [接口探针](docs/api-probe.md) 规范：token 获取途径、凭据不落盘、只读优先、非只读探针人工门禁和证据标记 `API_REPRODUCED`/`API_VERIFIED`。
- BUG 验证计划模板增加 `api_probe` 段；环境模板增加 `api_base_url`、`token_source` 和 `probe_policy` 字段；新增探针定义模板 `templates/bugs/api-probe.json`。
- 字段链路核对规范增加接口探针核对项：前端消费的必填字段返回 `null` 或缺失时，以接口真实响应为准。

## 1.4.0 - 2026-09-18

- 增加 `tools/xueguo.ps1` 工作流编排器，提供任务创建、风险路由、状态查询、门禁检查、验证和收尾命令。
- 为任务引入可执行状态流转，阻止未通过门禁或缺少验证证据的任务提前完成。
- L2/L3 任务自动复用 `feature-check.ps1`；验证阶段支持显式 Maven 参数和证据文件。
- 安装和升级时将工作流编排器同步到业务仓 `.agent-workflow/xueguo.ps1`。
- 增加工作流编排器使用说明和 1.4.0 自举验证。

## 1.3.0 - 2026-09-07

- 增加 L0-L3 变更风险分级，按风险选择最小充分研发流程。
- 增加 L0/L1 轻量变更记录，减少小 BUG 的无效 Spec、文档和上下文开销。
- 任务和 BUG 模板增加变更级别、范围、Spec 引用和验证字段。
- 增加 `change-route` Skill，以及实施、验证、收尾阶段的分级路由和升级条件。
- 补充 Spec 六要素、AC/SM 映射、Constitution 检查、Spec 漂移门禁和框架自举验证。

## 1.2.0 - 2026-09-04

- 增加框架级会话上下文预算配置，默认在 `260000` token 触发会话轮转。
- 增加结构化会话检查点模板和始终生效的上下文预算规则。
- 新安装自动写入上下文管理配置；旧项目升级时只提示缺失配置，不覆盖项目配置。

## 1.1.0 - 2026-08-13

- 增加 SYSTEM/AI/HUMAN 执行路由、不确定性字段和人工责任门禁。
- 增加项目记忆、验证配方、任务复盘和团队状态模板。
- 新增 `workflow-learn` Skill，支持候选知识验证、过时淘汰和重复推理工具化。
- 将项目记忆读取、验证配方和复盘沉淀接入 Java Spring 黄金路径。
- 安装新项目时自动创建 `memory`、`retrospectives` 和 `status` 目录；升级仍不覆盖项目空间。

## 1.0.0 - 2026-08-12

- 建立独立的 Xueguo Agent Framework 仓库结构。
- 增加需求发现、需求基线、变更单、任务、BUG 验证、发布和并行协调模板。
- 增加项目安装、升级预检、升级和框架校验工具。
- 明确框架文件、项目配置、项目记忆和运行时凭据的所有权边界。

## 0.1.0 - 2026-07-22

- 建立 `java-spring` 后端工作流首版设计。
- 覆盖后端契约字段变更黄金路径。
- 规划首批 Rules、Skills、SDD 模板和安装脚本。
