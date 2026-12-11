---
name: domain-feature-dev
version: 1.1.0
description: 按规格对照同模块实现后端领域功能的最小必要改动，是 backend-feature-dev 第 ④ 步的深度参考。用户说对照规格写码、实现领域逻辑时触发。建议经主工作流进入。
---

# Domain Feature Dev

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

按规格实现的最小必要改动：对照同模块复制再填肉，禁止全库漫游，禁止借实现重构无关代码。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 完整新功能一条龙（登记→规格→实现→验收） | [backend-feature-dev](../backend-feature-dev/SKILL.md) |
| 已有接口加字段、参数 | [incremental-feature](../incremental-feature/SKILL.md) |
| 修复线上报错 | [bug-probe](../bug-probe/SKILL.md) |
| 影响面与契约设计 | [impact-analyze](../impact-analyze/SKILL.md) / [contract-change](../contract-change/SKILL.md) |

## 流程深度

读取 `change_level`。L0/L1 允许跳过完整 Spec、Impact 和契约文档，但必须遵守轻量变更记录、回归测试和最小验证要求；L2/L3 按完整流程执行。

## 编号流程

1. **实现前检查**：
   - L2/L3：`impact.md` 已说明目标仓库和模块；`contracts.md` 已说明契约变化；`field-map.md` 已说明字段链路。
   - L0/L1：轻量变更记录或 BUG 卡已说明范围、根因和验证方式。
2. **对照入口**：读取 design 或 `impact.md` 中的 3~5 个同模块参考类（Controller → Service → DAO 完整链路）；无对照入口时停手回到 impact/design，禁止全库搜索着写。
3. **预加载规范**：按 [rules-activation](../shared/rules-activation.md) 读取基线与按改动追加项。
4. **实现顺序（强制）**：契约 DTO → 读取（Mapper/DO/RPC）→ 实现（Service）→ 网关（gw）。禁止先写 Service 再补 DTO，禁止只改 DTO。
5. **实现原则**：
   - 最小必要改动。
   - 不把领域规则写进网关层 gw；网关只做鉴权、聚合、适配和端侧契约。
   - 新增或修改类、字段、方法时补中文注释。
   - 修改 Spring 托管类依赖时保持单一生产构造器。
   - 新增字段默认补针对性测试。
6. **实现后**：
   - 执行 [quality-gate](../shared/quality-gate.md)：`feature-check.ps1 -FeatureRoot docs/features/<slug> -BaseRef <实现前提交>`（L2/L3），CRITICAL 只修重跑、最多 2 轮。
   - 更新 `tasks.md` 勾选状态和 `verify.md` 证据。
   - 用 `xueguo.ps1 advance` 完成验证与收口：`-Evidence` 只接受工具产出的带证据头证据，或用 `-RepositoryPath -MavenArgs`、`-ScriptPath <验证脚本>` 让编排器自己执行并取证（见 [toolbox](../shared/toolbox.md)）。

## 交付检查

- [ ] 对照入口已读取，实现位置与落仓一致
- [ ] 写码顺序：契约 DTO → 读取 → 实现 → 网关
- [ ] quality-gate 已执行且 CRITICAL = 0
- [ ] `tasks.md` / `verify.md` 已回填
