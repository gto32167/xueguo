# Harness 适配层

> 自 1.12.0 起，核心内容与宿主目录布局解耦：核心（规则、技能、Playbook、模板、编排器状态机）不关心宿主，`harness/<name>/harness.json` 描述业务仓里的落点，`install.ps1` / `upgrade.ps1` 按适配清单复制，编排器按项目配置 `framework.skill_root` 定位技能脚本。

## 目录与职责

| 层 | 位置 | 职责 |
|---|---|---|
| 核心内容（平台包） | `java-spring/.cursor/rules/`、`java-spring/.cursor/skills/` | Java Spring 规则、Skills、脚本与模板，路径保持不变以保证框架仓内自举与文档链接稳定 |
| 适配层 | `harness/<name>/harness.json` | 宿主落点：规则目录、技能目录、`skill_root`、入口路径 |
| 安装/升级工具 | `tools/harness.ps1`、`tools/install.ps1`、`tools/upgrade.ps1` | 读取适配清单，把核心内容复制到业务仓对应落点，写项目配置 |
| 编排器 | `tools/xueguo.ps1` | 不硬编码 `.cursor`：按 `.agent-workflow/config.yaml` 的 `skill_root` 解析，缺失时探测 `.cursor/skills`、`.claude/skills`，最后回退框架仓平台包（自举运行） |

## 内置适配

| name | rules_path | skills_path / skill_root | 说明 |
|---|---|---|---|
| `cursor`（默认） | `.cursor/rules` | `.cursor/skills` | Cursor 原生发现项目级 skills |
| `claude-code` | `.claude/rules` | `.claude/skills` | Claude Code 原生读取 `.claude/skills/<name>/SKILL.md`；`.claude/rules` 为工作区约定参考落点，由技能引用 |

## 使用

```powershell
# 默认 cursor 适配，与 1.11 及之前行为一致
powershell -ExecutionPolicy Bypass -File tools\install.ps1 -Target E:\path\to\repo -ProjectId example

# 指定 claude-code 适配
powershell -ExecutionPolicy Bypass -File tools\install.ps1 -Target E:\path\to\repo -ProjectId example -Harness claude-code

# 预检升级：默认读取项目配置里的 harness，也可显式传 -Harness
powershell -ExecutionPolicy Bypass -File tools\upgrade.ps1 -Target E:\path\to\repo -Check
```

安装时在 `.agent-workflow/config.yaml` 写入（仅当配置文件不存在时创建）：

```yaml
framework:
  name: xueguo
  version: 1.12.0
  harness: claude-code
  skill_root: .claude/skills
```

`config.yaml` 归项目所有，升级不覆盖；旧项目缺少 `harness` / `skill_root` 时升级只给出告警，编排器仍会按 `.cursor/skills` → `.claude/skills` 探测。`.agent-workflow/managed-files.txt` 记录实际落点路径。

## 新增一个适配

1. 新建 `harness/<name>/harness.json`，字段：`name`（与目录名一致）、`description`、`rules_path`、`skills_path`、`skill_root`、`runner_entry`。
2. 确保 `tools/validate.ps1` 通过（会校验 `harness/*/harness.json` 必填字段与目录名一致）。
3. 用临时目录执行 `install.ps1 -Harness <name>` 验证落点与 `managed-files.txt`，再执行 `upgrade.ps1 -Check` 确认已装文件被识别为无变化。
4. 规则与技能内容不需要为宿主改写；宿主差异只放在适配清单，不要把宿主路径写回规则、Skill 或编排器。

## 边界

- 适配层只决定文件落点与技能目录解析，不改变状态机、门禁和证据格式。
- 不同宿主的规则自动加载机制不同（例如 Cursor 的 `.mdc` 自动附加、Claude Code 依赖 `CLAUDE.md` 引用），适配非 Cursor 宿主时需在宿主侧接入规则入口，本层不做自动改写。
- 业务仓源码、测试与项目配置仍归业务仓所有，harness 不触碰。
