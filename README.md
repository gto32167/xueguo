# Xueguo Agent Framework

Xueguo 是一套面向 Java 8、Spring 和 Maven 多模块项目的 Agent 研发协作框架，也是 Rules、Skills、研发模板和工作流工具的权威源。

它通过需求基线、变更控制、风险分级、项目记忆和验证门禁，让 Agent 在不同账号、模型、会话和项目之间恢复工作节点，并让需求、实现、测试、复盘和发布保持可追溯。

框架仓只维护跨项目复用的能力，不承载业务代码、客户凭据或某一个项目的业务规则。

## 当前版本

| 平台 | `kernelVersion` | `bundleVersion` | 发布日期 | 变更明细 |
|---|---:|---:|---|---|
| Java Spring | **1.9.0** | **1.13.1** | 2026-12-17 | [CHANGELOG.md](CHANGELOG.md) |

1.13.1 修复 1.13.0 切片门禁与脚本缺陷，并补充在线 PRD（语雀等）归档规则：

- 门禁修复：段表 pending 行逐行校验（不再只信覆盖率计数）、SL 编号重复只认段表 SL-ID 列（合规的「重复，见 SL-001」不再误报）、数字抽查只读 `## 原文（逐字保留）` 正文并按数字边界匹配、切片目录跟随切片清单所在目录。
- 脚本修复：`prd-slice.ps1` 忽略代码围栏内的 `#` 标题、无 Markdown 标题的纯文本用首行作为文档标题兜底、多份 `prd*.md` 并存时拒绝自动挑选并要求 `-PrdPath`。
- 在线 PRD：语雀等无法直读的文档，先把收到的正文逐字归档为 `prd-v<版本>.md` 再切片，导出方式、来源登记、图片缺料与多版本处理见 [docs/prd-slicing.md](docs/prd-slicing.md)；`backend-feature-spec` 1.3.0 同步流程与模板。

1.13 新增 PRD 切片机制，把"人工预拆 PRD 再走规格链路"固化为框架动作：

- **PRD 机械切片**：PRD 归档后由 `prd-slice.ps1` 按语义边界 + token 预算（缺省 6000 token/段，config 可调）机械切片，产出 `slice-inventory.md` 段索引与逐字原文段文件；切分是确定性机械操作，禁止模型手切。详见 [docs/prd-slicing.md](docs/prd-slicing.md)。
- **逐段抽取**：FR 按 SL 顺序逐段抽取，每段只加载本段原文，来源列回指切片编号，抽完一段回写状态与未覆盖段计数。
- **切片覆盖门禁**：`feature-check.ps1` 校验未覆盖段必须为 0、PRD 来源 FR 必须回指切片编号（CRITICAL），并自动抽查 FR 陈述中的量化数字能否在切片原文中找到（WARNING 提示人工复核）；`backend-feature-spec` 1.2.0、`feature-analyze` 1.1.0。

1.12 补齐团队化闭环与宿主解耦：

- **独立评审门禁**：L2/L3 `start` / `advance` 必须传 `-ContextId` 登记实现上下文；新增 `review` 命令校验独立只读子代理的评审报告（信封字段、结论、`findings_open=0`、提交号等于 HEAD、覆盖全部改动文件、评审上下文不同于实现上下文）并写 `status/reviews/`；`verify` 锚定实现/验证上下文并复核评审记录，评审后再提交或出现未覆盖改动即失效。详见 [docs/independent-review.md](docs/independent-review.md)。
- **Harness 适配层**：核心内容与宿主目录解耦，`harness/<name>/harness.json` 描述落点，`install.ps1` / `upgrade.ps1` 支持 `-Harness`（内置 `cursor`、`claude-code`），编排器按 `framework.skill_root` 解析技能脚本。详见 [docs/harness-adapters.md](docs/harness-adapters.md)。
- **最小运营回环**：新增 `ops` 命令，对 `FINISHED` 任务登记上线反馈/告警到 `status/ops/`，可按 `-FollowupTaskId` 创建带 `origin_task` / `origin_ops_signal` 的 DRAFT 跟进任务，`finish` 报告回指来源。详见 [docs/operations-loop.md](docs/operations-loop.md)。
- **版本一致性**：`validate.ps1` 校验 `VERSION`、manifest、README 版本表、架构文档标题、Skill frontmatter 与 docs 版本标注一致；新增 `independent-review`、`ops-feedback` Skill，`feature-verify` 1.3.0、`backend-feature-dev` 1.2.0。

1.11 编排器硬门禁：证据头校验、Maven/验证脚本由编排器取证、改动范围比对与 L0/L1 自动升级拦截、验收记录检查、布隆用例强制、执行轨迹 `trace` 与 `trace-viewer`（详见 [docs/hard-gates.md](docs/hard-gates.md)）。

1.10 新增「布隆用例生成」能力（红队视角对抗性用例，docs/bloom-testcase-generation.md）与生命周期 test-cases 步骤（TEST_EXECUTING 状态，verify/finish 后发起执行用例，只报不通过项）。

1.9 引入会话内并发执行体系，在流程提速之上进一步压缩单步等待：

- 新增 `并发执行规范.mdc` 内核规则与 `shared/parallel-playbook.md` 阶段剧本：独立读操作合并批量调用、只读分析扇出子代理（epic 子规格起草、跨仓影响面、验证取证）、独立子特性受控并行写（冲突 GREEN 登记）。
- 五条串行红线写死：状态机推进、字段链路实现顺序、门禁时点、同文件写、人工停手点；门禁判定与收口始终由主会话负责。
- 六个 Skill 补充阶段并发提示并升级 1.1.0；宿主不支持并发时自动退回串行，不视为违规。

1.8 借鉴 java-agent-workflow 的效率机制，把"流程正确"升级为"执行提速"：

- 新增 `backend-feature-dev` 主工作流 Skill：L2/L3 新功能从任务登记、规格门禁、影响面与字段链路到对照同模块实现、验收收口一条链；原 `impact-analyze`、`contract-change`、`domain-feature-dev` 保留为各阶段深度参考，主链 Skill 切换从约 7 次降到 1 个入口。
- 新增 `incremental-feature` 增量直通车：已有接口加字段走最小 diff 旁路，映射 L0/L1 直通状态线；改可观察行为必须先回写 spec。
- `xueguo.ps1` 新增 `advance` 批处理命令：自动推进 route → spec-ready → check → start，停在需要人或 Agent 工作的边界；带证据时连续完成 verify → finish，L2/L3 全程编排器调用从约 7 次降到约 3 次。
- 新增 `shared/` 公共引用层（编写元规范、边界基线、规范预加载、质量门、命令速查），14 个 Skill 全量升 stable/1.0.0，统一补齐路由表和门禁命令。
- 框架内核去业务化：清理 HiStore 等业务仓写死引用，仓库职责改为 project-conventions 登记制。

1.7 借鉴细粒度规格实践，把"写码前把需求抽全、落点可追溯"变成机械可查的门禁：

- 新增需求清单 `requirements-inventory.md`：PRD 逐条抽取为 FR 总表（来源、归属、缺料、口径变更），覆盖率"未归属"必须为 0；Out 条目必须给理由。
- 大需求拆子特性：`child-features.md` 登记子列表、依赖边、共享资产和实现顺序，每个子特性独立目录，禁止空壳子规格。
- 新增追溯清单 `source-inventory.md`：每条 FR 落到 spec 落点、task 和实现落点，`pending` 未清零不得标记 `ready`。
- spec.md 增加接口行为表（异常/空值/防重落行）、状态流转、调用与依赖、待确认 `OQ-xxx` 和决策记录；`e2e.md` 写码前定义 P0 验收场景。
- `feature-check.ps1` 门禁升级：未归属大于 0、`ready` 但 `pending` 未清零直接 CRITICAL。

1.6 把需求和 BUG 两侧接入规格链路：

- 新增 PRD 拆解入口：PRD 原文登记为 `prd_ref`，拆解结果逐条对照 PRD，本期不做的条目显式进入 Non-Goals，不允许静默丢弃。
- BUG 修复前强制检索本地规格文档，以 `AC-xxx` 作为预期行为基准；修复与规格冲突时先判定规格过时并更新 Spec，再修复。

1.5 在 1.4 的任务状态机和工作流编排器基础上，把 BUG 修复从"静态分析"升级为"接口探针优先"：

- BUG 修复阶段拿到测试环境 token 后，先用真实接口复现 BUG、核对前端必填字段，修复后重放同一探针回归；源码推断与接口返回冲突时以接口为准。
- 探针 token 只在会话内存和脚本环境变量中流转，证据自动脱敏；只读探针优先，非只读探针必须通过人工门禁。

完整研发流程保持不变：

```text
需求发现 -> 执行路由 -> 需求基线 -> 变更控制 -> 状态机门禁
        -> TDD/BUG 验证 -> 独立评审 -> 复盘沉淀 -> 并行协调 -> 选择性发布
        -> 上线反馈（ops）-> 跟进任务回到下一轮
```

- 任务按确定性、不确定性和风险路由到 SYSTEM、AI 或 HUMAN，最终责任始终由人承担。
- 变更按 L0-L3 分级，小范围修复采用轻量记录和最小验证，跨模块、契约、数据或高风险变化进入完整 Spec 流程。
- L2/L3 功能通过 `AC-xxx` 验收标准和 `SM-xxx` 成功指标连接 Spec、任务、验证和测试，并由独立只读子代理评审。
- 项目记忆从候选态开始，经过代码、测试或人工确认后才能晋级为已验证知识。
- 上线后信号按 `OPS-<id>-NN` 留痕，需要处理时生成带 `origin_task` / `origin_ops_signal` 的跟进任务，避免反馈停留在聊天里。
- 会话上下文达到配置阈值后先生成结构化检查点，再由宿主创建新会话继续任务；默认阈值为 `260000` token。

## 文档

| 文档 | 说明 |
|---|---|
| [框架架构](docs/framework-architecture.md) | 分层、核心能力、权威边界和非目标 |
| [后端黄金路径](docs/backend-golden-path.md) | Java Spring 契约字段变更的标准研发路径 |
| [风险分级](docs/change-risk-routing.md) | L0-L3 变更级别与最小充分流程 |
| [需求与变更](docs/requirements-and-changes.md) | 需求发现、基线和变更控制 |
| [BUG 验证](docs/bug-verification.md) | BUG 复现、验证分层和证据要求 |
| [接口探针](docs/api-probe.md) | BUG 修复的接口复现、token 管理和探针证据 |
| [工作流编排器](docs/workflow-runner.md) | 任务创建、状态推进、门禁、验证和收尾命令 |
| [硬门禁说明](docs/hard-gates.md) | AI 开发硬门禁：证据校验、执行轨迹、范围比对、验收分离 |
| [PRD 切片机制](docs/prd-slicing.md) | PRD 机械切片、逐段抽取与切片覆盖门禁 |
| [链路查看器](docs/trace-viewer.md) | 任务执行链路的只读回放、证据核对与异常发现 |
| [布隆用例生成](docs/bloom-testcase-generation.md) | 红队视角对抗性用例生成与 test-cases 执行步骤 |
| [并行开发与发布](docs/parallel-development-and-release.md) | 冲突登记、任务隔离和选择性发布 |
| [会话上下文](docs/context-management.md) | Token 预算、检查点和会话轮转 |
| [版本与升级](docs/versioning-and-upgrades.md) | 语义化版本、文件所有权、升级与回退策略 |
| [自举验证](docs/dogfooding.md) | 使用 Xueguo 验证和演进 Xueguo |
| [Harness 适配层](docs/harness-adapters.md) | 核心与宿主目录解耦，cursor / claude-code 适配与落点 |
| [独立评审门禁](docs/independent-review.md) | L2/L3 实现/评审上下文锚定、review 校验与 verify 复核 |
| [运营回环](docs/operations-loop.md) | 上线信号登记、跟进任务来源关联与处置约定 |
| [平台文档索引](java-spring/docs/README.md) | Constitution、Feature Spec 和测试文档入口 |

## 目录

```text
xueguo/
├── java-spring/          # Java Spring 平台包：Rules、Skills、SDD 与测试规范（核心内容源）
│   ├── .cursor/
│   │   ├── rules/
│   │   └── skills/
│   └── docs/
├── harness/              # 宿主适配清单：cursor/、claude-code/ 的落点与技能目录
├── templates/            # 需求、变更、任务、BUG、评审、运营信号、发布、记忆和状态模板
├── projects/             # 中央项目空间说明，不存放业务代码
├── docs/                 # 架构、流程、升级和使用文档
├── tools/                # 安装、升级、编排和框架校验脚本
├── AGENTS.md             # 本仓库的 Agent 协作规则
├── CHANGELOG.md          # 版本变更记录
└── VERSION               # 当前框架版本
```

## 安装到业务项目

### 1. 获取框架仓库

```powershell
git clone https://github.com/gto32167/xueguo.git
Set-Location .\xueguo
```

### 2. 预览安装位置

```powershell
powershell -ExecutionPolicy Bypass -File tools\install.ps1 `
  -Target E:\path\to\business-repo `
  -ProjectId example-project `
  -Harness cursor `
  -WhatIf
```

### 3. 执行安装

```powershell
powershell -ExecutionPolicy Bypass -File tools\install.ps1 `
  -Target E:\path\to\business-repo `
  -ProjectId example-project
```

`-Harness` 默认 `cursor`，可选 `claude-code`（落点为 `.claude/rules` 与 `.claude/skills`）；适配清单见 [docs/harness-adapters.md](docs/harness-adapters.md)。

默认在目标业务仓的同级目录创建 `xueguo-projects/<project-id>/`。如需指定中央项目空间，可增加：

```powershell
-ProjectSpace E:\path\to\xueguo-projects
```

安装完成后，业务仓会获得：

| 位置（cursor 适配） | 内容 | 所有权 |
|---|---|---|
| `.cursor/rules/` | Java Spring 通用规则（claude-code 适配为 `.claude/rules/`） | 框架维护 |
| `.cursor/skills/` | 需求、分析、评审、开发、验证、运营与复盘 Skills（claude-code 适配为 `.claude/skills/`） | 框架维护 |
| `.agent-workflow/xueguo.ps1` | 工作流编排器 | 框架维护 |
| `.agent-workflow/config.yaml` | 项目标识、harness、技能根目录、项目空间和上下文预算 | 业务项目维护 |
| `.agent-workflow/managed-files.txt` | 本次安装的实际落点清单 | 框架维护 |
| `xueguo-projects/<project-id>/` | 需求、任务、发布、记忆和状态索引 | 业务项目维护 |

安装工具不会覆盖已存在的 `.agent-workflow/config.yaml`，也不会把业务规则写入框架内核。

## 框架升级

先更新本地框架仓，再在框架仓根目录预检业务项目：

```powershell
git pull

powershell -ExecutionPolicy Bypass -File tools\upgrade.ps1 `
  -Target E:\path\to\business-repo `
  -Check
```

确认新增和更新列表后，去掉 `-Check` 执行升级：

```powershell
powershell -ExecutionPolicy Bypass -File tools\upgrade.ps1 `
  -Target E:\path\to\business-repo
```

升级只同步框架维护的规则、技能和 `.agent-workflow/xueguo.ps1`（按项目配置的 harness 映射到对应落点）。项目配置、需求基线、任务、发布记录、项目空间、评审与运营记录不会被删除或覆盖。

## 业务项目

业务代码始终保存在各自的 Git 仓库中。Xueguo 只向业务仓安装协作入口，并通过中央项目空间保存跨会话的轻量索引：

```text
Xueguo 框架仓
  -> 业务仓 .cursor/ + .agent-workflow/
  -> 中央项目空间 xueguo-projects/<project-id>/
  -> 业务仓源码、测试与项目配置
```

中央项目空间保存当前需求基线、变更单、任务状态、关键决策、验证证据索引、发布清单和经过筛选的项目记忆；不保存聊天全文、完整构建日志、临时文件、凭据或业务代码副本。

## 在业务仓中使用

安装后可在业务仓根目录通过编排器创建任务并推进状态：

```powershell
powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command new -TaskId 1001 -Title "修复订单查询" -ChangeLevel L1

powershell -ExecutionPolicy Bypass -File .agent-workflow\xueguo.ps1 `
  -Command next -TaskFile tasks\TASK-1001.yaml
```

Agent 也可以使用以下入口话术：

```text
【PRD拆解】读取 PRD 原文并拆解为 Feature Spec 规格工件：先机械切片再按段抽取，登记 PRD 来源与切片索引
【需求发现】整理客户问题和目标，不急着写代码
【需求基线】确认当前有效版本
【新建】L2/L3 新功能主工作流：任务登记、规格门禁、影响面与字段链路、对照同模块实现、验收收口一条链
【增量】已有接口加字段/参数的最小 diff 旁路；改可观察行为先回写 spec
【独立评审】L2/L3 实现完成后派只读子代理评审并用 review 登记评审记录
【BUG验证】读取 BUG 与本地规格文档，token 可用时先用接口探针复现，再制定验证层级 L1-L5 计划
【并行协调】登记冲突范围和发布边界
【verify】执行当前任务的最小可信验证（L2/L3 同时复核验收记录与独立评审）
【learn】复盘任务并沉淀可验证记忆
【上线反馈】把上线后的告警/反馈登记到 FINISHED 任务，按需创建带来源的跟进任务
```

L2/L3 任务的 `advance` 与 `start` 需要传 `-ContextId <实现上下文>`；`ops`、`review` 命令和配置字段见 [Workflow Runner](docs/workflow-runner.md)、[独立评审门禁](docs/independent-review.md)、[运营回环](docs/operations-loop.md)。

完整命令和门禁规则见 [Workflow Runner](docs/workflow-runner.md)。

## 开发与校验

修改框架后，在仓库根目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1
```

验证通过后应输出：

```text
PASS: Xueguo Framework 1.13.1
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源，可自由使用、修改和分发；请保留版权声明。
