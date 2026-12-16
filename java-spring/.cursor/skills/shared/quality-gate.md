# 质量门（写码后，内部规范）

本文件不是 Skill，没有触发话术。由实现类 Skill（backend-feature-dev、incremental-feature）在写码后立即执行，不等用户要求。

## 何时跑

| 场景 | 接入点 |
|---|---|
| L2/L3 按规格实现完成 | `feature-check.ps1`（带 `-BaseRef`）+ 业务仓编译 |
| L0/L1 增量或修复完成 | 受影响模块最小编译；有相关 slug 时补 `feature-check.ps1` |
| 重跑 | 每次修改代码后重跑，不得沿用上一轮结果 |

## 命令

在业务仓执行：

```powershell
powershell -ExecutionPolicy Bypass -File .cursor/skills/scripts/feature-check.ps1 -FeatureRoot docs/features/<slug> -BaseRef <实现前提交>
```

未提供 `-BaseRef` 时只检查文档映射和必填结构；提供基线提交后，还会检查代码变了而 Spec 没变的情况。

## 失败循环（最多 2 轮）

1. FAIL 时只修 CRITICAL 项，禁止顺手重构无关代码。
2. 修改后重跑本命令。
3. 仍 FAIL 则停手，把 CRITICAL 清单交给用户，禁止自填 PASS 或降级为 WARNING。

## 红线

- **CLI PASS ≠ 规格举证。** gate-pass 只证明文档映射和结构完整；`AC-xxx`/`SM-xxx` 的行为证据由 `feature-verify` 对照规格逐条举证，两者都过才算验收 PASS。
- **证据只认工具产出。** 编排器 `verify` 不再接受任意文件：探针证据要带任务号执行，Maven 和验证脚本由编排器自己执行并取证；每条验收标准的证据栏引用的文件必须是工具产出的通过证据。`feature-check` 的结果由编排器自动留存到 `status/evidence/`，可直接引用。
- **独立评审不是可选项（L2/L3）。** `verify` 会复核 `review` 产出的评审记录与 `verify.md` 登记的上下文：实现上下文锚定 `start -ContextId`，验证上下文锚定 `review` 的 `reviewer_context`，评审后改代码或新提交都会使评审失效。评审必须由独立只读子代理完成。
- 本门禁不替代代码 Review、测试执行和人工决策。
