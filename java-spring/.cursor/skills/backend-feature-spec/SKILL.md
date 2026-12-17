---
name: backend-feature-spec
version: 1.3.0
description: 读取 PRD 并拆解为 docs/features/<slug> 规格工件：在线 PRD（语雀等）先逐字归档成 md，再机械切片、按段逐条抽取，需求清单逐条对照、大需求拆子特性、强制接口行为深度和实现落点追溯。用户说 PRD 拆解、PRD 切片、需求拆解、epic、spec、propose、先写规格时触发。
---

# Backend Feature Spec

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

写码前落盘规格：需求抽全、归属建好、落点可追溯。禁止 FR 无归属，禁止空壳子规格，禁止需求只留在聊天里。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 按已有规格实现代码 | [backend-feature-dev](../backend-feature-dev/SKILL.md) |
| 已有接口加字段、参数 | [incremental-feature](../incremental-feature/SKILL.md) |
| 不确定变更级别 | [change-route](../change-route/SKILL.md) |

## 流程

1. 材料清点与 PRD 归档：确认 PRD、原型、接口文档、会议纪要等输入；PRD 必须落盘归档到特性目录（按版本命名如 `prd-v1.3.md`），或在只有链接且拿不到正文时登记 `prd_ref`。在线文档（语雀、飞书、腾讯文档等）Agent 无法直读时，由用户复制正文或「导出 Markdown」发来，Agent 先把收到的原文**逐字**写入 `prd-v<版本>.md`（不改写、不概括、不补标题），再走后续步骤；复制丢失的图片/附件在需求清单"缺料"列登记。`prd_ref` 写"在线链接 + 归档副本文件名 + 归档日期"。
2. PRD 切片：PRD 已归档后运行 `scripts/prd-slice.ps1 -FeatureRoot docs/features/<slug>` 生成 `slice-inventory.md` 与 `slices/SL-xxx.md`（token 预算读项目 config.yaml 的 `prd_slice_max_tokens`，缺省 6000）。特性目录存在多份 `prd*.md`（历史版本并存）时必须加 `-PrdPath docs/features/<slug>/prd-v<版本>.md` 指定当前版本，脚本也会拒绝自动挑选。切分是机械操作，禁止模型手工切分或改写切片原文；小 PRD 也生成单段切片，流程无分支。PRD 仅有链接且未拿到正文时，才在 `requirements-inventory.md` 元信息把切片索引登记为"无"，并在交付说明中提示补归档。
3. 判定特性规模：可拆成多个可独立交付的子特性（多接口组、多模块、多消费端）时走 epic 拆子；单一交付物走单特性。
4. epic 拆子：在父特性目录创建 `child-features.md`（子列表、依赖边、共享资产、建议实现顺序），为每个子特性建立独立目录并对其执行步骤 2、5-9（子特性先独立归档 PRD 并切片，再抽取 FR）；禁止空壳子 spec。
5. 顺序逐段抽取 `requirements-inventory.md`：按 SL 编号顺序逐段读取 `slices/SL-xxx.md`，每段只加载本段切片原文（接上文区块仅用于理解，不作抽取来源）；FR 总表（陈述、来源、接口、状态场景、归属、缺料）的来源列写切片编号，补充材料来源写 `补充材料§来源`；抽完一段即在 `slice-inventory.md` 回写该段状态（extracted/empty）与 FR 引用，并同步"未覆盖段"计数；跨段重复条目归属首段记"重复，见首段编号"；未归属必须为 0，Out 必须有理由，量化口径原样保留。
6. 复制 `docs/features/_template/` 到特性目录，填写 `proposal.md`、`spec.md`、`status.yaml`，`proposal.md` 背景写明 `prd_ref` 与切片索引。
7. spec 强制深度：接口行为表（触发、行为、结果与限制，异常/空值/防重必须落行）、状态与流转、调用与依赖、验收场景、`AC-xxx`/`SM-xxx` 编号、待确认 `OQ-xxx`、决策记录。
8. 生成 `source-inventory.md`：每条 FR 落到 spec 落点、task 和实现落点；实现落点未分析时可先写"待分析"，结果标 `pending`。
9. 编写 `e2e.md`：P0 验收冒烟场景与不在范围声明。
10. 明确需求是否影响外部接口契约；涉及业务语义、资金、权限、状态、删除或不可逆契约时，登记人工门禁和决策人。
11. 运行 [feature-analyze](../feature-analyze/SKILL.md)，CRITICAL 为 0 才允许进入实现；随后用 `xueguo.ps1 advance` 推进任务状态（见 [toolbox](../shared/toolbox.md)）。

## 并发提示

- 步骤 1 材料清点：PRD、原型、接口文档相互独立，合并为一次批量读取。
- 步骤 2 切片由脚本机械完成，先于一切抽取动作；切片完成前不得开始抽 FR。
- 步骤 4 epic 拆子：父目录 `child-features.md`（依赖边、共享资产、实现顺序）必须先行落盘；无依赖边且无共享文件的子特性可交子代理并行起草，每个子代理只写自己的子目录；有依赖边或共享资产的子特性按建议顺序串行。剧本见 [parallel-playbook](../shared/parallel-playbook.md)。

## 规格深度门禁

- inventory 覆盖率"未归属"大于 0 时禁止标记 `ready`。
- 启用切片时，`slice-inventory.md` 的"未覆盖段"大于 0、或 PRD 来源的 FR 来源列未回指切片编号，禁止标记 `ready`。
- `source-inventory.md` 的 `pending` 未清零前，`status.yaml` 不得标记 `ready`。
- 待确认高严重度 `OQ` 未解决时，登记人工门禁，不允许用临时假设代替真实口径。
- Plan 发现 Spec 未声明的边界、接口、数据表、依赖或权限行为时，先回写 Spec，再重新检查 Plan。
- `tasks.md` 每项任务必须填写 `spec_refs`、`deliverable` 和 `verification`；`verify.md` 必须逐条回填 `AC-xxx` / `SM-xxx` 的验证结果和证据。
- `feature-analyze` 通过后才允许进入实现；实现中修改 FR、验收标准或约束时必须重新分析。
- L0/L1 轻量变更不触发本 Skill，按 `change-route` 处理。

## 交付检查

回复特性目录、子特性拆分结论（如有）、inventory 覆盖率（总数、归属、Out、未归属）、待确认 OQ 数量、待分析仓库和下一步 `【analyze】<slug>`。

- [ ] PRD 原文或 `prd_ref` 已登记（在线 PRD 已逐字归档为 `prd-v<版本>.md`，来源链接已写进 `prd_ref`）
- [ ] `slice-inventory.md` 已生成且未覆盖段 = 0（段表无残留 pending 行；未启用切片时元信息登记为"无"）
- [ ] inventory 未归属 = 0，Out 均有理由
- [ ] `source-inventory.md` 已生成（`pending` 允许，`ready` 前必须清零）
- [ ] feature-analyze 已执行且 CRITICAL = 0
