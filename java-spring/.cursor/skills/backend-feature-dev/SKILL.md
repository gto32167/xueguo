---
name: backend-feature-dev
version: 1.2.0
description: 后端新功能主工作流，把任务登记、规格门禁、影响面与字段链路、对照同模块实现和验收收口编排成一条链。用户说【新建】、按规格实现、实现后端功能、开发这个需求时触发。一次一个特性目录，只服务 L2/L3。
---

# Backend Feature Dev

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

本 Skill 是 L2/L3 新功能的主入口：spec → analyze → impact → contract → implement → verify → finish 编排为一页流程。原阶段 Skill 保留为各步的深度参考，按需 Read，不再逐个切换。

## 何时使用

- 用户说【新建】、按规格实现、实现后端功能。
- 一个可独立交付的后端能力：一个接口，或一组紧密配套的变更。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 只写规格 / 先出方案 / PRD 拆解 | [backend-feature-spec](../backend-feature-spec/SKILL.md) |
| 不确定变更级别 / 小 BUG 轻量流程 | [change-route](../change-route/SKILL.md) |
| 已有接口加字段、参数、分支 | [incremental-feature](../incremental-feature/SKILL.md) |
| 报错 / NPE / 字段返回 null | [bug-probe](../bug-probe/SKILL.md) |
| 只做验收 | [feature-verify](../feature-verify/SKILL.md) |
| 独立子代理评审并登记 | [independent-review](../independent-review/SKILL.md) |
| 上线后反馈/告警回接 | [ops-feedback](../ops-feedback/SKILL.md) |
| 写交付说明 / PR | [feature-finish](../feature-finish/SKILL.md) |
| 同步网关 Apifox 文档 | [gw-contract-docgen](../gw-contract-docgen/SKILL.md) |
| 扫描项目约定 | [project-bootstrap](../project-bootstrap/SKILL.md) |

## 流程

按以下顺序执行，不要跳步。

```text
⓪ 项目约定 → ① 任务登记与路由 → ② 规格与门禁
→ ③ 影响面与字段链路 → ④ 对照同模块实现 + 质量门 → ⑤ 验收收口
```

| 场景 | 从哪步 |
|---|---|
| 全新特性 | ⓪ → ① → ② → ③④⑤ |
| 规格已 ready | ① → ③④⑤（analyze 未过则先补 ②） |
| 用户只要规格 | 不走本 Skill，改用 backend-feature-spec |

1. **⓪ 项目约定**：业务仓缺 `.cursor/project-conventions.md` 时，先问是否执行 [project-bootstrap](../project-bootstrap/SKILL.md)；拒绝扫描且不手补则对照同模块现有代码。禁止用空模板充数。
2. **① 任务登记与路由**：`xueguo.ps1 -Command new -TaskId <id> -Title "<标题>" -ChangeLevel L2/L3 -Owner <责任人> -ScopePaths <改动范围>`，然后 `advance`（见步骤 ② 末尾；级别未定先走 [change-route](../change-route/SKILL.md)）。责任人必须为人，未登记时 `start` 拒绝；改动范围写相对仓库根目录的路径模式，验证时实际改动超出声明范围会进入 BLOCKED。L0/L1 变更由 [incremental-feature](../incremental-feature/SKILL.md) 承接，本 Skill 只服务 L2/L3。
3. **② 规格与门禁**：执行 [backend-feature-spec](../backend-feature-spec/SKILL.md) 产出 `docs/features/<slug>/`，再执行 [feature-analyze](../feature-analyze/SKILL.md)；CRITICAL 大于 0 禁止进入写码。随后执行：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command advance -TaskFile tasks/TASK-<id>.yaml -FeatureRoot docs/features/<slug> `
     -ContextId impl-<id>
   ```

   `advance` 会连续完成 spec-ready → check（Feature 门禁）→ start，停在 IMPLEMENTING。`-ContextId` 登记实现上下文，L2/L3 必填，后续评审与验证上下文必须与之不同。
4. **③ 影响面与字段链路**：按 [impact-analyze](../impact-analyze/SKILL.md) 更新 `impact.md`（落仓、入口接口、调用链、消费者）；涉及契约字段时按 [contract-change](../contract-change/SKILL.md) 更新 `contracts.md` 与 `field-map.md`。design 必须写明 3~5 个同模块对照入口，或 `N/A - 新建` 加同类接口路径；无对照入口禁止全库漫游。按 [rules-activation](../shared/rules-activation.md) 预加载规范。结构变更（SQL/ES/MQ/RPC）在此停手出脚本。
5. **④ 实现**：按 [domain-feature-dev](../domain-feature-dev/SKILL.md) 对照同模块填肉，顺序强制：**契约 DTO → 读取（Mapper/DO/RPC）→ 实现（Service）→ 网关（gw）**，禁止先写 Service 再补 DTO。写码后立即执行 [quality-gate](../shared/quality-gate.md)（`feature-check.ps1 -BaseRef <实现前提交>`），CRITICAL 只修重跑、最多 2 轮。
6. **⑤ 验收收口**：先执行 [independent-review](../independent-review/SKILL.md)——派只读子代理评审并用 `review` 登记（L2/L3 必做），再执行 [feature-verify](../feature-verify/SKILL.md)——gate-pass 与 AC/SM 证据双过才算 PASS；L2/L3 还需要先用 `bloom-testcase-gen` 生成 `<FeatureRoot>\test-cases.md`、执行用例并回填执行结果，否则 `finish` 拒绝。然后带工具产出的证据连续收口（三种方式任选其一）：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .agent-workflow/xueguo.ps1 `
     -Command advance -TaskFile tasks/TASK-<id>.yaml -Evidence status/TASK-<id>-probe-after.md
   ```

   `-Evidence` 只接受工具产出的证据（探针执行时加 `-TaskId`，证据才带证据头）；也可以用 `-RepositoryPath <仓> -MavenArgs @(...)` 或 `-ScriptPath <验证脚本>` 让编排器自己执行并取证。验收记录须登记实现上下文（等于 `start` 登记）和验证上下文（等于 `review` 登记的评审上下文）且两者不同。`advance` 完成 verify → finish 并生成交付报告。最后按 [feature-finish](../feature-finish/SKILL.md) 汇总；有可沉淀结论再走 `【learn】`（workflow-learn）；上线后收到反馈走 `【上线反馈】`（ops-feedback）。

## 操作边界

基线见 [boundaries-baseline](../shared/boundaries-baseline.md)，本场景特有：

- ✅ 一次一个特性目录；规格未 ready 不写码；每阶段完成后用 `advance` 推进状态。
- ⚠️ 结构变更停手等用户执行；网关外部契约变化衔接 [gw-contract-docgen](../gw-contract-docgen/SKILL.md)。
- 🚫 跳过 analyze 直接写码；一次会话写多个互不相关特性；借实现重写无关接口。

## 交付检查

**汇报内容**：改动仓与模块；特性 slug 与 inventory 覆盖率；各门结果（analyze / feature-check / verify）；是否停在人工边界；编译命令与结果。

**门禁**：

- [ ] `check` 已通过（feature-check CRITICAL = 0）才进入写码
- [ ] 写码顺序：契约 DTO → 读取 → 实现 → 网关
- [ ] 对外新字段按 `field-map.md` 全链路核对（没有的层 N/A）
- [ ] `verify` 有工具产出的证据（探针证据、Maven 结果或验证脚本结果）
- [ ] L2/L3 已由独立只读子代理评审并通过 `review` 登记（`status/reviews/TASK-<id>-review.md`）
- [ ] `<FeatureRoot>\test-cases.md` 已生成并回填执行结果
- [ ] `finish` 交付报告已生成
