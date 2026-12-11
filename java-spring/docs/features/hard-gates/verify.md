# Verify: hard-gates

## Acceptance Criteria 映射

逐条回填验收标准和成功指标。未执行项必须说明原因和风险。

| spec_refs | 验证方式 | 结果 | 证据 | 未验证风险 |
|---|---|---|---|---|
| AC-001 | 临时目录内以 0 字节文件执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-002 | 临时目录内以无证据头的非空文件执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-003 | 以结论为不通过的样本文件执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-004 | 以其他任务号的样本文件执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-005 | 以取证时间在前的样本文件执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-006 | 取证后追加空提交再执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-007 | 探针脚本加任务号参数后执行并校验 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-008 | 对最小 Maven 工程执行验证并查看证据文件 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-009 | 执行 `check` 并查看证据目录 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-010 | 执行含被拒绝调用的命令组后回放 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-011 | 临时 Git 仓内制造越界改动后执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-012 | 临时 Git 仓内对 L1 任务添加 SQL 文件后执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-013 | 构造未通过和证据栏为空的验收记录后执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-014 | 构造上下文为空和上下文相同的验收记录后执行 `verify` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-015 | 删除布隆用例文件后执行 `finish` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-016 | 清空责任人后执行 `start` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-017 | 不提供责任人执行 `new` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-018 | 临时修改 VERSION 后执行框架自检并还原 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| AC-019 | 对一个退出码为 0 的最小脚本执行 `verify -ScriptPath` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| SM-001 | 重放 2026-12-11 的 0 字节证据用例 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| SM-002 | 对经历过多次调用的任务执行回放 | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无 |
| SM-003 | 执行 `tools/validate.ps1` | 通过 | status/evidence/TASK-1100-feature-check-20261211035146490.md | 无；自检已输出 PASS: Xueguo Framework 1.11.0 |

## Constitution 检查

对照 `docs/constitution.md`。本特性修改的是框架脚本，不涉及业务代码，多数原则不适用。

| 原则 | 结果 | 证据或原因 |
|---|---|---|
| 领域真相落在领域仓 | 不适用 | 不涉及业务代码 |
| 字段和接口契约先看对应模块 | 不适用 | 不涉及业务契约 |
| 新增 DTO 字段核对赋值链路 | 不适用 | 没有业务 DTO；脚本字段的链路见 `field-map.md` |
| 新增字段补针对性测试 | 不适用 | 每条验收标准都对应一次脚本执行 |
| Spring 托管类只保留一个生产构造器 | 不适用 | 不涉及 Spring 代码 |
| JDK 8 | 不适用 | 不涉及 Java 代码 |
| Maven 构建进入具体子仓 | 不适用 | Maven 在本特性中是被调用的验证工具 |
| 涉及权限等改动说明影响范围 | 通过 | 影响范围见 `impact.md` |
| 网关契约同步 Apifox | 不适用 | 没有网关接口 |
| 中文使用 UTF-8 正常显示 | 通过 | 实现后执行框架自检中的乱码检查 |

## 验证路由

- 使用的项目验证配方：无
- 配方状态：无
- 本次新增的验证配方候选：实现后判断
- 人工验收责任人：用户
- 实现上下文：session-hard-gates-implementer
- 验证上下文：session-hard-gates-verifier

## L1 静态与编译门禁

| 项 | 结果 | 证据 |
|---|---|---|
| 字段链路核对 | 通过 | 见 `field-map.md`，实现后核对 |
| 模块编译 | 不适用 | 本特性没有 Java 代码 |
| 针对性测试 | 不适用 | 每条验收标准对应一次脚本执行 |
| Apifox 文档 | 不适用 | 本特性没有业务接口 |

## L2 接口探针

不适用。本特性没有测试环境接口；探针脚本本身是本特性的改动对象，其证据头改动由 AC-007 验证。

## L3 跨仓联调

未联调。本特性不涉及跨仓调用；影响的是安装后的业务项目，升级预检在 TASK-009 中执行。
