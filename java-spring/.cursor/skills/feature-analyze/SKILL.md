---
name: feature-analyze
version: 1.1.0
description: 在实现前检查 Spec、需求清单、切片覆盖、追溯清单、Plan、Tasks、Verify 和 Constitution 的一致性，发现 Spec 漂移、FR 无归属、漏实现和未覆盖验收标准。用户说 analyze、Spec 评审或 ready 前触发。
---

# Feature Analyze

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

## 适用范围

适用于 L2/L3 Feature。L0/L1 小修复走 `change-route`，不要求创建完整 Feature 工件。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 尚未产出规格 | [backend-feature-spec](../backend-feature-spec/SKILL.md) |
| 分析影响的仓库和模块落点 | [impact-analyze](../impact-analyze/SKILL.md) |
| 实现后的验收 | [feature-verify](../feature-verify/SKILL.md) |

## 必读工件

读取 `docs/features/<slug>/proposal.md`、`spec.md`、`requirements-inventory.md`、`source-inventory.md`、`design.md`、`tasks.md`、`verify.md`、`field-map.md` 和 `docs/constitution.md`。存在 `e2e.md`、`child-features.md`、`capability-map.md`、`slice-inventory.md` 时一并读取。

## 检查矩阵

1. `spec.md` 必须包含 Problem Statement、Success Metrics、User Stories、Acceptance Criteria、Non-Goals 和 Constraints。
2. Success Metrics 使用唯一 `SM-xxx` 编号；Acceptance Criteria 使用唯一 `AC-xxx` 编号，不能重复或为空。
3. `spec.md` 接口行为表必须覆盖每个入口的异常、空值和防重口径；只写主流程为 WARNING。
4. `requirements-inventory.md`：L2/L3 新建特性必须创建；覆盖率"未归属"必须为 0，Out 必须有理由，量化口径不得在 spec 中丢失。
5. `slice-inventory.md`（元信息切片索引启用时必查）：文件必须存在且"未覆盖段"为 0；FR 总表中 PRD 来源行的"来源"列必须回指切片编号（补充材料来源豁免）；任一缺失为 CRITICAL。FR 陈述中的量化数字在对应切片原文中找不到时为 WARNING（自动抽查命中，需人工复核）。切片索引登记为"无"时跳过本项。
6. `source-inventory.md`：每条 FR 有 spec 落点和 task；`pending` 未为 0 时 `status.yaml` 不得为 `ready`。
7. 存在 `child-features.md` 时：每个子列表 slug 必须有对应特性目录，且子 spec 不得为空壳（至少含 FR 表、接口行为、验收场景和 AC）。
8. `tasks.md` 每个任务必须有 `spec_refs`、独立 `deliverable` 和 `verification`，且引用真实的 `AC-xxx` 或 `SM-xxx`。
9. `verify.md` 必须逐条覆盖 Spec 中的 `AC-xxx` / `SM-xxx`，每条都有结果和证据；未验证项必须登记风险。
10. 每条 AC 至少关联一个任务和一个验证项；没有映射时为 CRITICAL。
11. 存在 `e2e.md` 时：P0 场景必须映射到 AC；缺失时为 WARNING。
12. Plan/design 中新增的接口、数据表、依赖、权限、状态行为和部署步骤必须出现在 Spec 的 Constraints、Acceptance Criteria 或明确的范围内；否则为 CRITICAL。
13. 对照 `docs/constitution.md` 检查领域落点、DTO 字段链路、测试、依赖、安全、日志和 Apifox 约束；违反原则为 CRITICAL，明确 N/A 原因为 WARNING。
14. spec.md 存在未解决的高严重度 `OQ` 时，必须已登记人工门禁；否则为 WARNING。
15. Plan 暴露 Spec 遗漏时，状态为 `NEEDS_SPEC_REVISION`，禁止进入实现；修改 Spec 后必须重新执行本 Skill。

## 输出

```markdown
## Feature Analyze: <slug>

| 检查项 | 结果 | 说明 |
|---|---|---|
| 六要素 | pass/fail | |
| AC/SM 编号 | pass/fail | |
| 接口行为深度 | pass/warn | |
| inventory 未归属 | pass/fail/warn | |
| 切片覆盖 | pass/warn/na | |
| source-inventory pending | pass/warn | |
| 子特性完整性 | pass/warn/na | |
| spec -> tasks | pass/fail | |
| tasks -> verify | pass/fail | |
| AC -> 测试/证据 | pass/fail | |
| Constitution | pass/warn/fail | |
| WHAT/HOW | pass/fail | |
| Spec 漂移风险 | pass/warn/fail | |

**CRITICAL:** 0 | **WARNING:** n
**Verdict:** PASS / FAIL / NEEDS_SPEC_REVISION
```

CRITICAL 大于 0 时禁止将 `status.yaml` 标记为 `ready`，也禁止开始实现。

## 自动检查（人工矩阵之外的确定性门）

在业务仓执行：

```powershell
powershell -ExecutionPolicy Bypass -File .cursor/skills/scripts/feature-check.ps1 -FeatureRoot docs/features/<slug> -BaseRef <实现前基线提交>
```

未提供 `-BaseRef` 时，脚本只检查文档映射和必填结构；提供基线提交后，还会检查 Java、POM、SQL 和应用配置发生变化时是否同步更新对应 Feature Spec。切片启用时，脚本同时校验切片覆盖（未覆盖段、FR 回指切片编号）并自动抽查 FR 陈述中的量化数字是否能在切片原文中找到（未命中为 WARNING）。**CLI PASS ≠ 人工矩阵 PASS**，两者都过才算 analyze 通过。脚本不替代代码 Review、测试或人工决策。
