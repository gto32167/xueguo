---
name: incremental-feature
version: 1.1.0
description: 已有后端接口加字段、参数或分支的最小 diff 旁路，映射 L0/L1 轻量任务。改可观察行为必须先回写 spec。用户说【增量】、加字段、补参数、小改动时触发。
---

# Incremental Feature

> **管控力度：** 中 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

不是新建能力流水线。新增能力、多文件特性走 [backend-feature-dev](../backend-feature-dev/SKILL.md)；补充需求要先改/补规格走 [backend-feature-spec](../backend-feature-spec/SKILL.md)。

## 三档分流

| 场景 | 处理 |
|---|---|
| 纯文案、日志、注释，不改对外行为 | 迷你清单即可，不开规格 |
| 无相关规格的小改 | 迷你清单 + 轻量变更记录，交付注明"无规格，未回写 SDD" |
| 有规格且改可观察行为 | **先回写 `spec.md` / `field-map.md` 与受影响的 AC，再改码**；未回写不得声称完成 |

"可观察行为"判定：新字段对外可见、新错误码、新分支、状态流转变化——任一命中即先改 spec。

## 流程

1. **搜规格源**：检索业务仓 `docs/features/`（含 `archive/`）中相关 slug，读取 `spec.md`（`AC-xxx` 是预期基准）与 `field-map.md`；按三档分流。
2. **登记轻量任务**：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command new -TaskId <id> -Title "<标题>" -ChangeLevel L1 `
     -Owner <责任人> -ScopePaths <改动范围的路径模式>
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command advance -TaskFile tasks/TASK-<id>.yaml
   ```

   `advance` 一次完成 route → check（L0/L1 直通 READY_TO_IMPLEMENT）→ start，停在 IMPLEMENTING。变更记录使用 `templates/changes/lightweight-change.yaml` 结构。
3. **预加载**：按 [rules-activation](../shared/rules-activation.md) 读取规范基线与按改动追加项；Read 现有 Controller、DTO、Service。
4. **迷你清单**：展示给用户后才许改码：

   ```markdown
   | ID | 用户原话 | 改哪 | 是否改 spec | 结果 |
   |---|---|---|---|---|
   | INC-1 | | | 是/否 | pending |
   ```

5. **最小 diff**：只改清单内文件。对外新字段按 `.cursor/rules/字段链路核对规范.mdc` 逐层核对（没有的层 N/A）；写码顺序仍是契约 DTO → 读取 → 实现 → 网关，禁止只改 DTO。禁止整接口重写、无关格式化、借机迁移旧系统代码。
6. **质量门与验证**：进入具体子仓编译受影响模块（命令速查见 [toolbox](../shared/toolbox.md)）；有相关 slug 时补跑 `feature-check.ps1 -FeatureRoot docs/features/<slug>`；然后带证据收口：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command advance -TaskFile tasks/TASK-<id>.yaml -RepositoryPath <子仓> -MavenArgs @(...)
   ```

   验证证据只认工具产出：Maven 模式或 `-ScriptPath <验证脚本>` 由编排器自己执行并取证；`-Evidence` 只接受带证据头的通过证据。实际改动超出任务卡声明的范围，或 L0/L1 任务改到契约、SQL、ES、MQ 文件时，任务进入 BLOCKED。责任人必须为人；改动范围必须登记。
   `advance` 完成 verify → finish，生成交付报告。

## 何时升级

发现跨模块、共享契约、数据结构、权限/资金或不可逆影响时，停止增量，转 [change-route](../change-route/SKILL.md) 重新定级；已有改动在交付说明中逐条列明。

## 操作边界

基线见 [boundaries-baseline](../shared/boundaries-baseline.md)，本场景特有：

- ✅ 迷你清单留痕后再改码；证据落 `status/`。
- ⚠️ 改了可观察行为必须先回写 spec，再改码。
- 🚫 借增量重写整个接口、静默跳过规格回写、把未验证推断写成已验证结论。

## 交付检查

**汇报内容**：改动文件清单（对照迷你清单）；是否回写了规格；编译/验证命令与结果；轻量任务编号与最终状态。

**门禁**：

- [ ] 迷你清单每行"结果"为 done 或明确 N/A
- [ ] 改可观察行为的条目 spec 已回写
- [ ] 受影响模块编译通过（或失败原因已记录）
- [ ] 轻量任务已 FINISHED 且有证据
