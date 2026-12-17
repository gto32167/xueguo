# Changelog

## 1.13.1 - 2026-12-17

修复 1.13.0 PRD 切片门禁与脚本的缺陷，并补充在线 PRD（语雀等）的归档与切片规则。

- **门禁修复（`feature-check.ps1`）**：SL 编号重复检测只比对段表 SL-ID 列（此前扫描全文，按规范在 FR 引用列写「重复，见 SL-001」会被误判为重复编号 CRITICAL）；未覆盖判定同时逐行读取段表状态列（除 `extracted`/`empty` 外均视为未覆盖，计数写 0 但仍有 pending 行也报 CRITICAL，两者不一致报 WARNING）；FR 回指只看来源列（不再因为陈述里出现 SL 编号或"补充材料"字样而豁免）；数字抽查只读取切片 `## 原文（逐字保留）` 之后的正文（排除元数据头与接上文引用行），数字按边界匹配；切片文件目录跟随切片清单所在目录；元信息切片索引写"无"时不再误启用，含说明文字的单元格能提取出路径。
- **脚本修复（`prd-slice.ps1`）**：标题识别跟踪代码围栏（```` ``` ```` / `~~~`），代码块内的 `#` 注释不再被当作章节标题；整篇无 Markdown 标题的纯文本用首行非空文本兜底文档标题；特性目录存在多份 `prd*.md` 时拒绝自动挑选并要求 `-PrdPath` 显式指定当前版本。冒烟测试补充段表 pending 拦截、引用编号不误报、接上文数字不参与抽查、代码围栏不误切、多 PRD 候选拒绝用例。
- **在线 PRD（语雀等）归档规则**：`backend-feature-spec` 1.3.0 与 `docs/prd-slicing.md` 明确——Agent 无法直读在线文档时，先把用户复制/导出的正文**逐字**落盘为 `docs/features/<slug>/prd-v<版本>.md` 再切片（禁止整理改写）；优先导出 Markdown，纯文本退化为按段落切片并用首行作为标题；多版本并存必须 `-PrdPath`；`prd_ref` 登记在线链接 + 归档副本 + 归档日期；复制丢失的图片/附件记入缺料；epic 子特性同样执行切片。同步 `requirements-inventory.md`、`proposal.md`、`slice-inventory.md` 模板与 `docs/hard-gates.md`、`README.md`。
- **仓库卫生**：`.gitignore` 忽略 `.zcode/`，会话计划文件不再入库。

## 1.13.0 - 2026-12-17

PRD 切片机制：把"人工预拆 PRD 再走规格链路"固化为框架动作——机械切分交给脚本、语义抽取交给模型、覆盖纳入硬门禁，解决整份 PRD 直喂 Agent 时的遗漏与做错。详细说明见 docs/prd-slicing.md。

- **PRD 机械切片**：新增 `prd-slice.ps1`（`java-spring/.cursor/skills/scripts/`），PRD 归档到特性目录后运行，按语义边界（标题 > 空行段落 > 行级硬切）贪心装箱切分，单段预算缺省 6000 token（约 9000 中文字），token 估算保守偏小。产出 `slice-inventory.md` 段索引（SL 编号、章节路径、起止行、状态、FR 引用）与 `slices/SL-xxx.md` 逐字原文段文件（含接上文区块，仅理解不抽取）。预算可按模型经项目 `config.yaml` 的 `prd_slice_max_tokens` 调整；小 PRD 也生成单段切片，流程无分支；已存在切片清单时需 `-Force` 才能重建。
- **逐段抽取**：`requirements-inventory.md` 元信息新增"切片索引"行；FR 总表来源列口径改为切片编号（`SL-001`），补充材料来源写 `补充材料§来源`；抽取按 SL 顺序逐段进行，每段只加载本段切片原文，抽完一段回写状态（extracted/empty）与 FR 引用并同步"未覆盖段"计数；跨段重复条目归属首段，不新开 FR。
- **切片覆盖门禁**：`feature-check.ps1` 在切片启用时校验——`slice-inventory.md` 存在且 SL 编号不重复、"未覆盖段"必须为 0（>0 即 CRITICAL）、PRD 来源的 FR 来源列必须回指切片编号（CRITICAL）；并自动抽查 FR 陈述中的量化数字能否在其切片原文中找到，未命中报 WARNING 提示人工复核（专治幻觉编造口径）。存量特性未登记切片索引只报 WARNING，不阻断。
- **Skill 与文档同步**：`backend-feature-spec` 1.2.0（流程 10 步扩为 11 步，新增切片步骤与逐段抽取规则）、`feature-analyze` 1.1.0（检查矩阵新增切片覆盖条目）；`manifest.json` bundleVersion 1.13.0；新增 `slice-inventory.md` 模板与 `docs/prd-slicing.md`，更新 `requirements-inventory.md`、`proposal.md` 模板、`docs/backend-golden-path.md`、`docs/framework-architecture.md`、`docs/hard-gates.md`；`install.ps1` 的 config 模板新增 `prd_slice_max_tokens: 6000`；冒烟测试补充切片生成、pending 拦截、FR 回指与数字抽查用例。

升级后需要留意的行为变化：

- 新建 L2/L3 特性的规格阶段默认执行切片；存量特性（元信息无切片索引行）`feature-check` 只报 WARNING，可按需补登记"无"或补切片。
- 已安装项目的 `config.yaml` 由项目所有，升级不会自动追加 `prd_slice_max_tokens`；脚本回退缺省 6000，需要调整请手工添加。
- PRD 版本升级需用 `-Force` 重新切片，会清空段状态与 FR 引用，必须重新逐段抽取并重挂 FR。

## 1.12.0 - 2026-12-15

团队化闭环与宿主解耦：独立评审门禁、Harness 适配层、最小运营回环，并统一版本一致性校验。详细说明见 docs/independent-review.md、docs/harness-adapters.md、docs/operations-loop.md。

- **独立评审门禁（子代理隔离）**：L2/L3 的 `start` / `advance` 必须传 `-ContextId`（或 `-Actor` 兼作上下文）并写入任务卡 `implementer_context`，缺失直接拒绝。新增 `review` 命令：要求 `-ReviewerContext` 与 `-ReviewFile`，校验评审报告 `xueguo-review` 信封（任务号、评审上下文、被评审提交、结论、未关闭发现为 0、取证时间、覆盖的改动文件），通过后写 `status/reviews/<任务号>-review.md`（带 `producer: xueguo.ps1 (review)`）并在任务卡锚定 `review_ref` / `reviewer_context` / `review_commit`，不改变任务状态。`verify` 对 L2/L3 复核评审记录（提交号等于当前 HEAD、覆盖 `base_commit` 之后全部改动文件、评审上下文不同于实现上下文），并要求 `verify.md` 的「实现上下文」等于 `implementer_context`、「验证上下文」等于 `reviewer_context`，把自报独立性改为门禁锚定；评审后新提交或出现未覆盖改动即失效，需要重评。新增 `independent-review` Skill（1.0.0）与评审报告模板 `templates/reviews/review-report.md`。
- **Harness 适配层**：新增 `harness/cursor/harness.json`、`harness/claude-code/harness.json` 与 `tools/harness.ps1`，把宿主规则/技能落点从安装逻辑中抽离。`install.ps1` 新增 `-Harness`（默认 `cursor`，行为与 1.11 一致），安装时在 `config.yaml` 写入 `framework.harness` 与 `framework.skill_root`；`upgrade.ps1` 默认读取项目配置的 harness，按适配清单映射目标路径并更新 `managed-files.txt`。编排器不再硬编码 `.cursor`：`Get-SkillRoot` 按 `framework.skill_root` 解析技能脚本，缺失时探测 `.cursor/skills`、`.claude/skills`，最后回退框架仓平台包。
- **最小运营回环**：新增 `ops` 命令，只接受 `FINISHED` 任务，必填 `-Summary`，可选 `-Severity P1|P2|P3`（默认 P2）、`-Source`、`-FollowupTaskId`、`-Owner`、`-Title`、`-ScopePaths`、`-ChangeLevel`。信号追加到 `status/ops/<任务号>-ops.md`（`OPS-<id>-NN` 递增）并写任务卡 `last_ops_signal`，不回滚任务状态；提供 `-FollowupTaskId` 时创建带 `origin_task` / `origin_ops_signal` 的 DRAFT 跟进任务（缺省继承来源级别、配置的默认责任人、来源范围）。带 origin 字段的任务 `finish` 报告输出 Origin 段。新增 `ops-feedback` Skill（1.0.0）与模板 `templates/operations/ops-signal.yaml`。
- **版本一致性修复**：`validate.ps1` 新增多源一致性校验——`VERSION` 与 `manifest.json` 的 `bundleVersion` 一致、README 版本表与 `PASS: Xueguo Framework <version>` 示例一致、架构文档标题不含写死版本、每个 Skill frontmatter 的 `version` 与 manifest 一致且不重不漏、`docs/*.md` 中的 `版本：x.y.z` 标注等于 `VERSION`、harness 清单字段完整。同步修正 README 版本表停留在 1.10.0、README 示例输出 1.9.0、`docs/framework-architecture.md` 标题停留在 1.4 架构、README 与 CHANGELOG 1.10 条目的 `test-cases`/`verify`/`advance` 文本损坏。
- **Skill 与文档同步**：`feature-verify` 1.3.0（独立评审步骤与上下文锚定）、`backend-feature-dev` 1.2.0（`advance -ContextId`、评审步骤、`ops-feedback` 衔接）；`skills/README.md`、`shared/toolbox.md`、`shared/quality-gate.md`；`manifest.json` bundleVersion 1.12.0；新增 `docs/independent-review.md`、`docs/harness-adapters.md`、`docs/operations-loop.md`，更新 `docs/workflow-runner.md`、`docs/hard-gates.md`、`docs/framework-architecture.md`、`docs/versioning-and-upgrades.md`、`docs/trace-viewer.md`；冒烟测试补充评审、运营、harness、版本一致性用例。

升级后需要留意的行为变化：

- L2/L3 任务 `start` / `advance` 必须带 `-ContextId`（或 `-Actor`），旧命令不带会报错。
- L2/L3 `verify` 前必须先由独立上下文（建议只读子代理）完成 `review` 登记，并回填 `verify.md` 的上下文使其与登记值一致；在途任务需要补评审。
- `ops` 只接受 `FINISHED` 任务；跟进任务号不得与来源相同或已存在。

## 1.11.0 - 2026-12-11

工作流编排器增加硬门禁：门禁由脚本判定并留下记录，不再依赖 Agent 自觉。详细说明见 docs/hard-gates.md。

- 证据校验：`verify` 只接受探针、Maven、规格门禁或验证脚本产出的证据。证据文件开头必须有证据头（任务号、类型、结论、取证时间、提交号）；空文件、没有证据头、任务号不符、结论不是通过、取证时间早于进入实现的时间、取证之后又有新提交的证据都会被拒绝。
- 编排器取证：`verify -RepositoryPath <仓> -MavenArgs @(...)` 由编排器执行 Maven 并写出带证据头的证据文件，保留退出码、结果摘要和日志尾部 200 行。新增 `-ScriptPath <验证脚本>`，用于执行验收脚本并取证。
- 范围比对：`new` 支持声明改动范围，验证时列出基线提交之后的全部改动文件（含未提交文件），越出声明范围的任务进入 `BLOCKED`。L0/L1 任务改到契约、SQL、ES、MQ 文件时同样进入 `BLOCKED` 并提示升级变更级别。新增 `scope-check` 命令，可随时查看而不改变任务状态。
- 责任人：`new` 必须提供责任人（`-Owner`，或在 `.agent-workflow/config.yaml` 配置 `default_owner`），`start` 检查责任人已登记。
- 验收记录检查：L2/L3 任务验证时逐条检查验收标准，每条必须标为通过并引用一份通过的证据；验收记录中的实现上下文和验证上下文必须都已登记且不相同。
- 布隆用例：L2/L3 任务收尾前，`test-cases.md` 必须有执行结果。
- 执行轨迹：编排器每次被调用都在 `status/trace/<任务号>.jsonl` 追加一行，记录时间、命令、状态变化、结论、失败原因、证据、提交号和耗时，被拒绝的调用也会记录。新增 `trace` 命令回放轨迹，`-Actor` 参数标记调用来源。
- 新增 `trace-viewer` Skill（1.0.0）：只读查看任务链路，汇总轨迹、证据、改动范围和异常发现；自带安装脚本，可安装到 WorkBuddy、Cursor、Claude Code 的技能目录。使用说明见 docs/trace-viewer.md。
- `api-probe.ps1` 新增 `-TaskId` 参数，证据文件带证据头。
- 框架自检：`validate.ps1` 的版本号改为从 VERSION 文件读取，修正 1.10.0 发布时自检失败的问题；新增 `tools/hard-gates-smoke.ps1` 验收冒烟脚本。
- 同步 Skill、模板和文档：`backend-feature-dev`、`incremental-feature`、`domain-feature-dev`、`feature-verify`、`bug-probe`、`feature-finish`，`shared/toolbox.md`、`shared/quality-gate.md`，任务卡和布隆用例模板。

升级后需要留意的三处行为变化：

- 已安装项目中处于实现中或之后状态的在途任务，原有证据没有证据头，需要重新取证后才能通过验证。
- 创建任务必须提供责任人，否则命令报错。
- 手写的证据文件不再被接受。

## 1.10.0 - 2026-12-08

- 新增「布隆用例生成」能力纳入框架生命周期（方法论 docs/bloom-testcase-generation.md、模板 templates/tasks/bloom-testcases.md、技能 java-spring/.cursor/skills/bloom-testcase-gen/SKILL.md）：红队视角对抗性用例生成，七维清单（边界爆破/状态机迁移/存量兼容/互斥矩阵/接口对抗/并发脏数据/口径疑点），每条标注疑似盲区，只生成不执行、疑似真缺陷立即上报。
- xueguo.ps1 状态机扩展：新增 TEST_EXECUTING 状态与 test-cases 命令——VERIFIED/FINISHED 任务可发起对抗性用例执行（交互确认或 -Auto 会话发起），执行完 verify 回 VERIFIED；advance 在 VERIFIED 收口时输出 test-cases 提示。
- xueguo.ps1 生命周期接入布隆建议：check（ANALYZED/READY_TO_IMPLEMENT）与 VERIFIED 收口输出 Bloom step 提示（推荐式不阻塞，向后兼容：存量任务流程不变）。
- 向后兼容：新状态仅经 test-cases 命令进入，既有状态流与存量任务零影响；upgrade.ps1 分发机制不变。
## 1.9.0 - 2026-11-27

- 引入会话内并发执行体系：在 1.8 流程提速之上进一步压缩单步内部等待。框架表达"哪里可并发、哪里必须串行"，实际并发度由宿主能力决定（同轮批量工具调用、子代理扇出），宿主不支持时退回串行不视为违规。
- 新增内核规则 `并发执行规范.mdc`（alwaysApply）：三层并发（批量读 / 只读扇出 / 受控并行写）与五条串行红线（状态机推进、字段链路实现顺序、门禁时点、同文件写、人工停手点）；并行写前必须按协调模板登记冲突范围并确认 GREEN，收口与门禁判定由主会话负责。
- 新增 `shared/parallel-playbook.md` 分阶段并发剧本：bootstrap 批量清点、epic 拆子"父工件先行 + 独立子特性扇出"、跨仓影响面按仓扇出、验证证据收集扇出而 Maven/探针重放/门禁串行，并明确子代理纪律（只读扇出默认、不做门禁判定、不改共享工件）。
- 六个 Skill 升级 1.1.0 并补充阶段并发提示：`project-bootstrap`（批量清点）、`backend-feature-spec`（epic 子规格并行起草）、`impact-analyze`（跨仓扇出）、`contract-change`（批量检索）、`feature-verify`（证据收集扇出）、`bug-probe`（批量读取与探针时序）。

## 1.8.0 - 2026-11-25

- 借鉴 java-agent-workflow 的效率机制，聚焦"执行提速"：主入口一条链、薄 Skill 增重为可执行清单、编排器批处理推进。
- 新增 `backend-feature-dev` 主工作流 Skill（1.0.0）：L2/L3 新功能从任务登记、规格门禁、影响面与字段链路到对照同模块实现、验收收口编排为一页编号流程；原 `impact-analyze`、`contract-change`、`domain-feature-dev` 保留为各阶段深度参考，主链 Skill 切换从约 7 次降到 1 个入口。
- 新增 `incremental-feature` 增量直通车 Skill（1.0.0）：已有接口加字段/参数走最小 diff 旁路，映射 L0/L1 直通线（DRAFT → READY_TO_IMPLEMENT）；三档分流判定"改可观察行为必须先回写 spec"，迷你清单 INC-N 留痕。
- `xueguo.ps1` 新增 `advance` 批处理命令：自动完成 route → spec-ready → check → start，停在需要人或 Agent 工作的边界；带 `-Evidence` 或 `-RepositoryPath -MavenArgs` 时连续推进 verify → finish。L2/L3 全程编排器调用从约 7 次降到约 3 次。
- 新增 `shared/` 公共引用层：`conventions.md`（Skill 编写元规范与 manifest 同步强制）、`boundaries-baseline.md`（操作边界基线 ✅⚠️🚫）、`rules-activation.md`（写码前规范预加载表）、`quality-gate.md`（写码后确定性门禁与"CLI PASS ≠ 规格举证"红线）、`toolbox.md`（命令速查）。
- 14 个 Skill 全部从 draft/0.x 升级为 stable/1.0.0：统一补齐管控力度标注、"何时不用"路由表和具体门禁命令；修正 manifest 与 frontmatter 的 4 处历史版本不一致（project-bootstrap、impact-analyze、feature-verify、feature-finish）。
- 框架内核去业务化：清理 `HiStore-gw` 等业务仓写死引用，涉及 `java-spring/docs/constitution.md`（仓库职责表改为 project-conventions 登记制）、`docs/features/_template/impact.md`（占位模板）、`多仓领域落点规范.mdc`、`网关聚合与Apifox规范.mdc`（globs 泛化为 `**/*-gw/**`）、`Maven验证规范.mdc` 及 `gw-contract-docgen`、`contract-change`、`domain-feature-dev` 相关表述。
- 文档同步：`docs/workflow-runner.md` 补 advance 命令与通用示例路径，`docs/backend-golden-path.md` 黄金路径改为主工作流一条链，`skills/README.md` 路由表加入两个新 Skill 与 shared 索引。

## 1.7.0 - 2026-11-14

- 借鉴 fe-agent-workflow 的细粒度规格实践，升级规格拆解体系，目标是机械可查地防止漏需求、漏实现。
- 新增 `requirements-inventory.md` 模板：PRD 逐条抽取为 FR 总表，记录来源章节、接口、状态场景、归属（本特性/子特性/Out）和缺料；覆盖率"未归属"必须为 0；澄清与口径变更留痕。
- 新增 `child-features.md` 模板：大需求拆子特性，登记子列表、批次、依赖边、共享资产和实现顺序；每个子特性独立目录，禁止空壳子规格。
- 新增 `source-inventory.md` 模板：需求到实现落点的端到端追溯（spec 落点、task、实现落点），`pending` 未清零不得标记 `ready`。
- 新增 `e2e.md` 模板：写码前定义 P0 验收冒烟场景，`feature-verify` 实现后执行回填。
- `spec.md` 模板升级：功能需求表增加来源列，新增接口行为表（异常/空值/防重落行）、状态与流转、调用与依赖、待确认 `OQ-xxx` 和决策记录章节。
- `backend-feature-spec` 升级 0.4.0：材料清点 → PRD 归档 → 规模判定 → epic 拆子 → 需求清单 → 深度规格 → 追溯清单 → 冒烟场景的完整流水线。
- `feature-analyze` 升级 0.2.0：检查矩阵新增需求清单、追溯清单、子特性完整性、接口行为深度和高严重度 OQ 门禁。
- `feature-check.ps1` 升级：`requirements-inventory.md` 未归属大于 0、`status.yaml` 为 `ready/done` 但 `source-inventory.md` 的 `pending` 未清零时判 CRITICAL（脚本改用 UTF-8 BOM 以兼容 Windows PowerShell 5.1 中文正则）。
- `feature-verify` 接入 `e2e.md` P0 场景执行；后端黄金路径文档补充规格工件清单和裁剪规则。

## 1.6.0 - 2026-11-06

- 新增 PRD 拆解链路：`discovery.md`、`baseline-spec.md` 和 Feature `proposal.md` 增加 `prd_ref` 字段登记 PRD 来源；`backend-feature-spec` 升级为 0.3.0，要求先读 PRD 原文、逐条对照拆解，本期不做的条目显式写入 Non-Goals。
- 新增【PRD拆解】入口话术，`backend-feature-spec` 触发词补充 PRD 拆解、需求拆解。
- BUG 修复接入规格对照：`change-route` 升级为 0.2.0，修复类任务先检索 `docs/features/` 规格并以 `AC-xxx` 作为预期行为基准；`bug-probe` 升级为 0.2.0，规格、源码与接口返回三方冲突时先判定规格过时再修复。
- BUG 验证计划模板增加 `spec_alignment` 字段，记录修复与规格一致、规格已更新后修复或无相关规格。
- BUG 验证文档增加"规格对照"章节，无相关规格时以接口探针和回归测试作为预期行为依据。

## 1.5.0 - 2026-10-16

- BUG 修复阶段引入接口探针：token 可用时优先用真实接口复现 BUG、核对字段和验证修复，不再只做静态源码和日志分析。
- 新增 `bug-probe` Skill 和 `api-probe.ps1` 探针脚本：确定性执行探针请求、必填字段检查（支持点路径和数组下标）、token 脱敏和证据输出。
- 新增 [接口探针](docs/api-probe.md) 规范：token 获取途径、凭据不落盘、只读优先、非只读探针人工门禁和证据标记 `API_REPRODUCED`/`API_VERIFIED`。
- BUG 验证计划模板增加 `api_probe` 段；环境模板增加 `api_base_url`、`token_source` 和 `probe_policy` 字段；新增探针定义模板 `templates/bugs/api-probe.json`。
- 字段链路核对规范增加接口探针核对项：前端消费的必填字段返回 `null` 或缺失时，以接口真实响应为准。

## 1.4.0 - 2026-09-18

- 增加 `tools/xueguo.ps1` 工作流编排器，提供任务创建、风险路由、状态查询、门禁检查、验证和收尾命令。
- 为任务引入可执行状态流转，阻止未通过门禁或缺少验证证据的任务提前完成。
- L2/L3 任务自动复用 `feature-check.ps1`；验证阶段支持显式 Maven 参数和证据文件。
- 安装和升级时将工作流编排器同步到业务仓 `.agent-workflow/xueguo.ps1`。
- 增加工作流编排器使用说明和 1.4.0 自举验证。

## 1.3.0 - 2026-09-07

- 增加 L0-L3 变更风险分级，按风险选择最小充分研发流程。
- 增加 L0/L1 轻量变更记录，减少小 BUG 的无效 Spec、文档和上下文开销。
- 任务和 BUG 模板增加变更级别、范围、Spec 引用和验证字段。
- 增加 `change-route` Skill，以及实施、验证、收尾阶段的分级路由和升级条件。
- 补充 Spec 六要素、AC/SM 映射、Constitution 检查、Spec 漂移门禁和框架自举验证。

## 1.2.0 - 2026-09-04

- 增加框架级会话上下文预算配置，默认在 `260000` token 触发会话轮转。
- 增加结构化会话检查点模板和始终生效的上下文预算规则。
- 新安装自动写入上下文管理配置；旧项目升级时只提示缺失配置，不覆盖项目配置。

## 1.1.0 - 2026-08-13

- 增加 SYSTEM/AI/HUMAN 执行路由、不确定性字段和人工责任门禁。
- 增加项目记忆、验证配方、任务复盘和团队状态模板。
- 新增 `workflow-learn` Skill，支持候选知识验证、过时淘汰和重复推理工具化。
- 将项目记忆读取、验证配方和复盘沉淀接入 Java Spring 黄金路径。
- 安装新项目时自动创建 `memory`、`retrospectives` 和 `status` 目录；升级仍不覆盖项目空间。

## 1.0.0 - 2026-08-12

- 建立独立的 Xueguo Agent Framework 仓库结构。
- 增加需求发现、需求基线、变更单、任务、BUG 验证、发布和并行协调模板。
- 增加项目安装、升级预检、升级和框架校验工具。
- 明确框架文件、项目配置、项目记忆和运行时凭据的所有权边界。

## 0.1.0 - 2026-07-22

- 建立 `java-spring` 后端工作流首版设计。
- 覆盖后端契约字段变更黄金路径。
- 规划首批 Rules、Skills、SDD 模板和安装脚本。
