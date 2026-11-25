# Skill 编写规范（元规范）

所有 `java-spring/.cursor/skills/*/SKILL.md` 必须符合本规范。新增或修改 Skill 时由修改者自查，manifest 同步为强制项。

## SKILL.md 六段骨架（强制）

```markdown
---
name: <kebab-case 目录名>
version: <semver>
description: <一句话能力>。用户说【触发词】、<同义触发词> 时触发。<关键约束，如"一次一个 slug"。>
---

# <标题>

> **管控力度：** 严|中|松 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

<一段话定位>

## 何时使用
## 何时不用   ← 路由表：| 用户意图 | 改用 |
## 流程       ← 编号步骤 + 场景分叉表（可选），步骤内写明门禁命令
## 操作边界   ← 基线见 boundaries-baseline，只写本场景特有项（✅⚠️🚫）
## 交付检查   ← 汇报内容 + 门禁 checklist
## 禁止       ← 兜底清单（可选）
```

## description 规则

- 第三人称写能力与触发时机；触发词在本 Skill 独占，不与其他 Skill 重叠。
- 不在 description 里写完整流程；流程放正文。
- 禁止在 description 中写死业务项目名称——内核保持项目无关，项目差异进 `project-conventions`。

## 版本递增

| 变更 | 递增 |
|---|---|
| 文案、结构对齐本模板 | PATCH（1.0.0 → 1.0.1） |
| 新增流程或检查项 | MINOR（1.0.0 → 1.1.0） |
| 职责或触发范围变化 | MAJOR（1.0.0 → 2.0.0） |

## manifest 同步（强制）

- `SKILL.md` frontmatter `version` 必须与 `manifest.json` 对应条目一致；不一致即缺陷。
- 新增 Skill 时 `bundleVersion` 递增 MINOR，`updatedAt` 更新为当日。
- status 取值 `stable` 或 `draft`；进入 stable 的条件：有触发词、有路由表、有门禁指令、有过一次真实任务验证。

## 引用规则

- 公共内容放 `../shared/`，SKILL.md 用相对链接引用，引用仅一层深（SKILL.md → shared，shared 不再引用 SKILL.md）。
- 引用业务仓文件一律写安装后的业务仓相对路径（如 `.cursor/rules/字段链路核对规范.mdc`），不写框架仓路径。
