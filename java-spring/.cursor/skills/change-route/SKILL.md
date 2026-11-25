---
name: change-route
version: 1.0.0
description: 按风险为需求或 BUG 选择 L0-L3 最小充分流程。用户说分级、定级、小 BUG、轻量流程、是否需要完整 Spec 时触发。
---

# Change Route

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

按风险选择最小充分流程：小修复不背完整 Spec 的流程成本，高风险不借轻量名义绕过门禁。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 定级为 L2/L3 的新功能实现 | [backend-feature-dev](../backend-feature-dev/SKILL.md) |
| 定级为 L0/L1 的接口加字段 | [incremental-feature](../incremental-feature/SKILL.md) |
| BUG 复现与验证执行 | [bug-probe](../bug-probe/SKILL.md) |

## 流程

1. 读取任务、BUG 或需求描述，以及已知的代码入口和项目约定。
2. BUG 和修复类任务先做规格对照：检索业务仓 `docs/features/` 下与受影响模块或接口相关的规格目录，读取 `spec.md`（`AC-xxx` 是预期行为基准）、`field-map.md` 和 `contracts.md`；结论记录为修复与规格一致、规格过时或无相关规格。
3. 按以下内置规则检查接口、数据、跨模块、权限/资金/状态、新依赖和不可逆操作；框架仓的完整说明见 `docs/change-risk-routing.md`。
   - 全部为否：L0（局部文案、日志、样式或机械修复）或 L1（单模块内部 BUG）。
   - 接口、数据、跨模块、消费者、状态逻辑或新依赖任一为是：至少 L2。
   - 删除、迁移、资金、权限边界、历史数据重新解释或其他不可逆操作：L3。
4. 写入轻量变更记录（`templates/changes/lightweight-change.yaml` 结构），或在任务/BUG 卡中填写 `change_level`、`scope_summary`、`spec_refs` 和 `verification`；随后用 `xueguo.ps1 new`（或 `route`）把级别落进任务状态（见 [toolbox](../shared/toolbox.md)）。
5. 说明选择该级别的证据、最小必需产出和升级条件。

## 输出要求

- 不因为"可能有影响"直接升级；指出具体影响对象或待确认问题。
- L0/L1 不生成空的 `proposal.md`、`design.md` 或 `impact.md`。
- BUG 修复不得违反现行 `AC-xxx`；修复方案与规格冲突时，先判定规格是否过时——过时则先更新 Spec 再修复（必要时升级变更级别），未过时则重新定位根因。
- 找不到相关规格时，在任务或 BUG 卡注明"无相关规格"，后续以接口探针和回归测试作为预期行为依据。
- 任何实际跨模块、契约、数据、权限、状态、新依赖或不可逆影响都必须升级到 L2/L3。
- 最终责任人必须是人，验证结果必须区分已验证结论和未验证风险。

## 交付检查

- [ ] `change_level` 与证据已写入任务/BUG 卡或轻量变更记录
- [ ] BUG 类已给出 `spec_alignment` 结论
- [ ] 已说明升级条件（何种发现触发重新定级）
