# 规范预加载（写码前，强制）

本文件不是 Skill。实现类 Skill 在写码前按本表加载规范，禁止全库漫游式检索。

## Step 0：项目约定

约定文件是业务仓 `.cursor/project-conventions.md`（由 `project-bootstrap` 生成）。缺失时先询问是否扫描，拒绝扫描且不手补则对照同模块现有代码，禁止用空模板充数。

## Step 1：基线（每次写码按序读取）

| 顺序 | 文件 | 用途 |
|---|---|---|
| 1 | `.cursor/rules/Java后端通用代码规范.mdc` | 命名、注释、异常、日志基线 |
| 2 | `.cursor/rules/字段链路核对规范.mdc` | 对外新字段逐层核对（1→8，没有的层 N/A） |
| 3 | `.cursor/rules/change-risk-routing.mdc` | 确认当前变更级别未被实现过程放大 |

## Step 2：按改动追加

| 改动对象 | 追加读取 |
|---|---|
| Mapper、DO、SQL | `.cursor/rules/MyBatis持久化规范.mdc` |
| Service、Controller、构造器注入 | `.cursor/rules/Spring服务与依赖注入规范.mdc` |
| DTO、Feign、Thrift、契约对象 | `.cursor/rules/接口契约与DTO规范.mdc` |
| 网关 gw、Apifox 文档 | `.cursor/rules/网关聚合与Apifox规范.mdc` |
| 跨仓落点判断 | `.cursor/rules/多仓领域落点规范.mdc` |
| 编译与测试 | `.cursor/rules/Maven验证规范.mdc` |

## Step 3：写码后

执行 [quality-gate](quality-gate.md)，不要等用户要求。
