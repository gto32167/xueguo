# 后端契约字段变更黄金路径

## 适用场景

适用于新增或修改后端接口返回字段、请求字段、共享 DTO 字段、网关聚合字段和 Apifox 文档的任务。

## 标准流程

```text
bootstrap -> spec（切片/清单/拆子/深度） -> analyze -> dev（backend-feature-dev 主工作流：contract/implement 内联） -> verify -> finish
```

该路径适用于 L2/L3 契约变更。1.8 起 `backend-feature-dev` 是主入口，把 contract、implement 编排为内部阶段（原 Skill 保留为深度参考）；进入实现前仍先运行 `feature-analyze` 检查 Spec、需求清单、追溯清单、任务、验证和 Constitution 映射。L0/L1 局部修复由 `incremental-feature` 走 `docs/change-risk-routing.md` 的轻量路径；一旦发现共享字段、消费者或接口影响，立即升级到本路径。

## 规格工件

`spec` 阶段由 `backend-feature-spec` 产出，按规模裁剪：

- PRD 切片：PRD 归档后先由 `prd-slice.ps1` 机械切片（`slice-inventory.md` + `slices/`），FR 按段顺序抽取且来源列回指切片编号，未覆盖段必须为 0（见 [PRD 切片机制](prd-slicing.md)）。
- 必建：`proposal.md`、`spec.md`（六要素 + 接口行为 + 待确认 + 决策记录）、`requirements-inventory.md`（FR 总表，未归属必须为 0）、`source-inventory.md`（需求到实现落点追溯）、`tasks.md`、`verify.md`。
- 大需求拆子：`child-features.md`（子列表、依赖边、共享资产），每个子特性独立目录，禁止空壳子规格。
- 验收先行：`e2e.md` 定义 P0 冒烟场景，实现后由 `feature-verify` 执行回填。

## 必查链路

| 层级 | 检查内容 |
|---|---|
| 数据源 | Mapper、DO、外部服务返回、领域对象 |
| 领域服务 | Service、BO、转换器、默认空对象 |
| 契约层 | Request、Response、DTO、Feign、Thrift、Enum |
| 网关层 | 聚合对象、字段复制、fallback、权限和登录态 |
| 文档层 | Apifox OpenAPI、mock 示例、required、example、枚举说明 |

## 验收口径

验证层级 L1 必做：字段链路检查、受影响模块编译、针对性测试或测试风险说明。

L2 按环境执行：curl 或接口工具验证测试环境 JSON 结构。

L3 按需求执行：前端、网关、领域服务和外部依赖联合验证。
