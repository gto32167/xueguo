---
name: feature-verify
version: 1.3.0
description: 按变更级别执行后端最小充分验收；gate-pass 与 AC/SM 规格举证双过才算 PASS。用户说 verify、验收、编译测试时触发。
---

# Feature Verify

> **管控力度：** 严 | **规范：** [conventions](../shared/conventions.md) | **边界：** [boundaries](../shared/boundaries-baseline.md)

验收口径：**gate-pass ≠ 需求做对**。门禁过只证明结构与映射完整，每条 AC/SM 还要有行为证据，两层都过才算 PASS。

## 何时不用

| 用户意图 | 改用 |
|---|---|
| 写码前的一致性检查 | [feature-analyze](../feature-analyze/SKILL.md) |
| 写码后的确定性门禁执行 | [quality-gate](../shared/quality-gate.md)（内部规范） |
| 交付说明与 PR | [feature-finish](../feature-finish/SKILL.md) |
| 独立子代理评审并登记评审记录 | [independent-review](../independent-review/SKILL.md) |

## 先选验证深度

1. 读取任务或 BUG 卡的 `change_level`。
2. L0 只执行能证明局部修改正确的最小检查，并记录结果。
3. L1 执行复现对应的回归测试和受影响模块编译或测试。
4. L2/L3 执行下列完整验证清单，并按需求补充契约、环境和发布验证。

## 完整路径必做（L2/L3）

1. 对照 `field-map.md` 核对字段链路（`.cursor/rules/字段链路核对规范.mdc`，没有的层 N/A）。
2. 检查 Apifox 文档是否同步或说明无需同步原因。
3. 查找适用的项目验证配方；若为 `CANDIDATE`，先核对其适用范围和证据。
4. 进入具体子仓执行 Maven 编译或测试（命令见下）。
5. 搜索乱码、替代符和连续问号。
6. 记录本次验证是否形成新的验证配方候选，但不得因一次通过自动标记为 `VERIFIED`。
7. 逐条回填 `spec.md` 中的 `AC-xxx` / `SM-xxx`，每条记录验证结果、证据和未验证风险。结果取值为「通过」「不通过」「未执行」；L2/L3 任务执行 `verify` 时，编排器要求每条验收标准为「通过」且证据栏不为空，证据栏引用的证据文件必须存在且为工具产出的通过证据。
8. 执行 `e2e.md` 的 P0 验收场景并回填证据；接口探针证据（`API_VERIFIED`）可直接引用到对应场景。
9. 对照 `docs/constitution.md` 检查领域落点、契约、字段链路、测试、依赖、安全和日志约束。
10. 登记验收上下文：在 `verify.md` 的验证路由中填写实现上下文和验证上下文。编排器要求「实现上下文」等于任务卡 `implementer_context`（`start -ContextId` 写入），「验证上下文」等于 `reviewer_context`（`review` 写入），两者不能为空且不能相同；不再只信自报值。
11. 独立评审（L2/L3 必做）：`verify` 前先按 [independent-review](../independent-review/SKILL.md) 派只读子代理评审并执行 `xueguo.ps1 -Command review` 登记。编排器复核评审记录的任务号、结论、未关闭发现为 0、提交号等于当前 HEAD、覆盖全部改动文件；评审后又产生提交或改动则评审失效，需要重评。

## 验证命令选择

- 单模块编译：`mvn -pl <module-name> -am -DskipTests compile`
- 单模块测试：`mvn -pl <module-name> -am test`
- 仓级编译：`mvn -DskipTests compile`
- 编排器收口：`xueguo.ps1 advance -TaskFile tasks/TASK-<id>.yaml -Evidence <文件>`、`-RepositoryPath <仓> -MavenArgs @(...)` 或 `-ScriptPath <验证脚本>`（见 [toolbox](../shared/toolbox.md)）
- 证据来源：`-Evidence` 只接受工具产出的证据。接口探针执行时加 `-TaskId <任务号>`，证据才会带证据头；Maven 和验证脚本由编排器自己执行并取证。手写文件、空文件、结论不是通过、任务号或提交号不符、取证早于进入实现的证据都会被拒绝，任务状态不变。

## 并发提示

只读证据收集可扇出：字段链路核对、Apifox 同步检查、代码落点搜索相互独立，可并行取证；多个独立只读探针场景可并行执行。Maven 编译测试、`verify.md` 回填、门禁与编排器推进串行。剧本见 [parallel-playbook](../shared/parallel-playbook.md)。

## 双层结果判定

| 层 | 含义 |
|---|---|
| gate-pass | `feature-check.ps1` 通过；tasks 勾完；无未修复 CRITICAL |
| spec-pass | 每条 AC/SM 有测试命令输出或代码落点证据 |

| 组合 | Verdict |
|---|---|
| 双过 | PASS |
| 仅 gate-pass | GATE-PASS（禁止标记 done，补举证） |
| 任一层失败 | FAIL |

## 交付要求

更新 `verify.md`，说明已验证仓库、模块、命令、结果和未验证风险。

- [ ] gate-pass 有 feature-check 输出佐证
- [ ] spec-pass 每条 AC/SM 有证据，未验证项登记风险
- [ ] 验证证据已通过编排器 `verify`/`advance` 落进任务卡
- [ ] `verify.md` 已登记实现上下文和验证上下文，且分别等于任务卡登记的 `implementer_context` 与 `reviewer_context`
- [ ] L2/L3 已由独立只读子代理评审并执行 `review` 登记，`verify` 时评审记录有效（提交与覆盖范围未过期）
- [ ] 排查验证问题时先查看 `xueguo.ps1 -Command trace -TaskFile …` 回放的调用记录
