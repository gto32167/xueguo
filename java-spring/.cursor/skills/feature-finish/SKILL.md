---
name: feature-finish
version: 1.1.0
description: 整理后端交付说明、验证结果和未联调风险，衔接复盘沉淀。用户说 finish、交付、收尾时触发。
---

# Feature Finish

> **管控力度：** 中 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 验收执行本身 | [feature-verify](../feature-verify/SKILL.md) |
| 复盘沉淀项目记忆 | [workflow-learn](../workflow-learn/SKILL.md) |

## 按变更级别收尾

读取 `change_level`。L0/L1 只汇总改动范围、责任人、最小验证结果和未验证风险；不要求为缺少实际信息的项目补写完整字段链路或 Apifox 说明。L2/L3 按以下完整清单交付。

## 收尾清单

1. 汇总改动仓库和模块。
2. 汇总字段链路核对层级。
3. 汇总 Apifox 文档变化或无需变化原因。
4. 汇总 Maven 验证命令和结果。
5. 说明消费者影响和未联调风险。
6. 输出复盘沉淀建议：可复用结论、Agent 纠正点、验证配方候选、过时记忆和重复推理次数。
7. 确认编排器状态：任务应已 `finish`（`status/TASK-<id>-finish.md` 已生成）；未生成时先用 `xueguo.ps1 finish` 补齐（见 [toolbox](../shared/toolbox.md)）。L2/L3 任务需要 `<FeatureRoot>\test-cases.md` 中有布隆用例的执行结果，否则 `finish` 会被拒绝。
8. 默认下一步为 `【learn】<slug>`；没有可沉淀内容时也要说明原因。

## 交付格式

```markdown
## 改动范围

## 字段链路

## 验证结果

## 影响范围

## 未联调风险

## 复盘沉淀建议

## 下一步
```

## 交付检查

- [ ] 交付报告文件已生成或注明跳过原因
- [ ] 未验证风险逐条列出，未混入已验证结论
- [ ] 已给出 learn 建议或跳过原因
