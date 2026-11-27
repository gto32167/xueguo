# 并发执行剧本（分阶段）

本文件不是 Skill。各 Skill 的"并发提示"引用本剧本；总体原则与红线见内核规则 `.cursor/rules/并发执行规范.mdc`。宿主不支持批量调用或子代理时，按本剧本退回串行，不视为违规。

## 阶段对照表

| 阶段 | 可并发 | 必须先行或串行 |
|---|---|---|
| project-bootstrap | pom、启动类、application.yml、模块目录清单批量读；多模块并行清点 | `project-conventions.md` 的写入串行 |
| backend-feature-spec（材料清点） | PRD、原型、接口文档批量读 | PRD 归档或 `prd_ref` 登记后再拆解 |
| backend-feature-spec（epic 拆子） | 父工件落盘后，无依赖边、无共享文件的子特性交子代理并行起草，每个子代理只写自己的子目录 | `child-features.md`（依赖边、共享资产、实现顺序）先行落盘；共享资产由主会话先写；有依赖边的子特性按顺序串行 |
| feature-analyze | 全部规格工件批量读 | 人工检查矩阵逐项判定；`feature-check.ps1` 串行且最后执行 |
| impact-analyze | 多仓时一仓一个子代理并行扫描（只读）；单仓内 Controller/Feign/Service/Mapper 检索批量合并 | 主会话汇总写入 `impact.md` |
| contract-change | 字段、DTO、Feign、Thrift、网关对象检索批量合并 | `contracts.md`、`field-map.md` 写入串行 |
| domain-feature-dev / backend-feature-dev ④ | 同一特性内独立链路（无共享文件）才允许并行写 | 单条链路强制契约 DTO → 读取 → 实现 → 网关；实现顺序与落盘由主会话编排 |
| feature-verify | 只读证据收集扇出：字段链路核对、Apifox 同步检查、代码落点搜索；多个独立只读探针场景可并行 | Maven 编译测试串行；`verify.md` 回填串行；门禁与编排器推进每任务串行 |
| bug-probe | BUG 卡、环境租约、规格目录检索、前端必填字段提取批量读 | 探针 before 与 after 重放串行；修复提交串行 |

## 子代理纪律

- 默认只读扇出；写扇出必须满足受控并行写条件（GREEN 登记、无共享文件）。
- 子代理回填各自目录或返回结论，不执行门禁判定、不推进任务状态、不修改共享工件。
- 扇出前父工件必须已落盘，子代理以落盘工件为唯一输入，不依赖聊天记忆。
- 并行结束后主会话统一复核、跑质量门并收口。
