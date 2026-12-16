# 版本与升级策略

## 版本号

框架使用语义化版本：

- `MAJOR`：目录结构、状态模型或升级方式不兼容。
- `MINOR`：向后兼容地增加规则、模板或工具能力。
- `PATCH`：修正文档、校验或脚本缺陷。

项目安装状态保存在业务仓的 `.agent-workflow/config.yaml`：

```yaml
framework:
  name: xueguo
  version: 1.12.0
  harness: cursor
  skill_root: .cursor/skills
project:
  id: example-project
  name: 示例项目
workspace:
  path: ../xueguo-projects
  memory_mode: central
context_management:
  enabled: true
  rollover_threshold_tokens: 260000
  strategy: checkpoint_then_new_session
  checkpoint_directory: status/sessions
```

`rollover_threshold_tokens` 使用十进制 token 数。项目可以覆盖默认值；升级工具只提示旧项目缺失该配置，不自动改写项目拥有的 `config.yaml`。

`harness` / `skill_root` 由 `install.ps1 -Harness <name>` 写入，决定规则与技能的落点和编排器解析技能脚本的位置（见 [Harness 适配层](harness-adapters.md)）。旧项目缺少这两项时，升级只告警，编排器按 `.cursor/skills` → `.claude/skills` 顺序探测。

## 文件所有权

| 文件区域 | 所有者 | 升级行为 |
|---|---|---|
| `<rules_path>/`（默认 `.cursor/rules/`，适配清单决定） | 框架 | 可以覆盖同名框架文件 |
| `<skills_path>/`（默认 `.cursor/skills/`，适配清单决定） | 框架 | 可以覆盖同名框架文件 |
| `.agent-workflow/xueguo.ps1` | 框架 | 可以更新工作流编排器 |
| `.agent-workflow/managed-files.txt` | 框架 | 升级时重写，记录实际落点路径 |
| `.agent-workflow/config.yaml` | 项目 | 永不覆盖，冲突时提示 |
| `docs/features/` | 项目 | 永不删除或覆盖进行中任务 |
| `status/reviews/`、`status/ops/` | 项目 | 升级工具不触碰，不删除评审与运营记录 |
| 项目空间 `projects/<id>/` | 项目 | 升级工具不触碰 |

## 升级原则

1. 升级前先执行 `upgrade.ps1 -Check`。
2. 检查输出必须列出新增、更新、冲突和保留文件。
3. 默认只同步框架拥有的文件。
4. 项目配置、项目规则和进行中的任务不自动覆盖。
5. 发现同名文件被项目修改时，生成 `.upgrade-report.md`，由人处理。
6. 升级后重新执行框架校验和项目接入校验。

## 回退

升级只允许在业务仓 Git 分支上执行。工具不执行 reset、force push 或自动提交。回退使用业务仓自身的 Git 历史恢复框架文件；任务数据和项目配置不由工具删除。
