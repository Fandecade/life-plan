# AI 学习计划与执行（P0 设计）

> 输出式学习模块的轻量升级：不做独立学习平台、不做知识图谱、不做 AI 导师体系。
> 技术栈沿用 Flutter + Provider + Hive（Repository 抽象、UUID、ISO 8601）。

## 0. 定位

只解决一件事：**用户用自然语言说要学什么，AI 生成阶段化、可执行的学习步骤，用户逐步执行并确认，完成后归档。**

```
输入学习需求 → AI 生成计划（阶段+步骤）→ 执行当前步骤 → 记录输出/卡点 → 完成进入下一步 → 归档
```

## 1. 页面与流程

1. **创建学习任务**：自然语言输入（主题/目标/基础/时间），AI 解析后展示可修改的结构化字段。
2. **AI 生成计划（待确认）**：先给完整阶段路线（3–5 阶段），每个阶段 2–4 步；支持编辑、删除、重排、重新生成后续步骤。
3. **逐步执行**：只展示当前步骤的目标、操作、输出要求、完成标准；可记录输出/卡点/成果链接。
4. **完成与归档**：记录过程与结果，进度按阶段/步骤统计。

## 2. 领域模型（Hive）

新增 Box：`learning_plans`（Box<String>）。

### LearningPlan
| 字段 | 类型 | 说明 |
|---|---|---|
| id | String | UUID |
| taskId | String? | 关联任务（ActionItem） |
| title | String | 学习主题 |
| goal | String | 学习目标 |
| basics | String | 当前基础 |
| timeBudgetMinutes | int? | 时间预算 |
| status | LearningPlanStatus | draft/confirmed/inProgress/completed/paused |
| version | int | 重生成版本 |
| phasesJson | String | 阶段与步骤（JSON） |
| createdBy | String | ai/user |
| createdAt/updatedAt/deletedAt/syncStatus | | 与现有实体一致 |

### LearningPhase（内嵌 phasesJson）
`id, title, summary, estimatedMinutes, stepsJson`

### LearningStep（内嵌）
`id, title, purpose, actions[], outputPrompt, completionCriteria, methodTags[], knowledgeTags[], status`

`methodTags`：feynman / activeRecall / spaced / elaboration / deliberate / cognitiveLoad / scaffold / project / prototype。

### LearningSession 扩展
在原字段上新增：`planId, phaseId, stepId, stepOutputsJson, status`。

`stepOutputsJson` 项：`{stepId, output, blockers, link, completedAt}`。

## 3. 状态机

- Plan：`draft → confirmed → inProgress → completed`（可 `paused`）
- Step：`notStarted → inProgress → done`（可 `skipped`）
- 卡住：保留当前 Step，可由 AI 生成一个补学 Step 插入当前阶段（P1，草稿确认）

不引入知识掌握状态；用户自评仅记录在 stepOutputs。

## 4. AI 工具（均为草稿，确认后落库）

| 工具 | 输入 | 输出 |
|---|---|---|
| `create_learning_plan` | title, goal, basics, timeBudgetMinutes, taskTitle? | LearningPlan 草稿（阶段+当前阶段步骤） |
| `regenerate_followup_steps` | planTitle, fromPhaseId | 当前阶段之后的新步骤草稿 |
| `insert_remedial_step`（P1） | planTitle, phaseId, reason | 一个补学 Step 草稿 |

生成规则：
1. 先判断知识性质/学习方式/学习目的，再组合 2–4 种方法。
2. 阶段数 3–5，每阶段 2–4 步，总步骤 ≤ 12。
3. 每步必须给出 purpose / actions / outputPrompt / completionCriteria。
4. 首次只生成完整阶段路线 + 当前阶段步骤；后续按反馈重生成。
5. 不代学、不自动判定掌握、不删除用户已完成内容。

## 5. 执行与完成确认

- 「完成本步」= 记录输出/卡点/链接/耗时，`status=done`，进入下一步。
- 完成不代表掌握；不做自动评分。
- 卡住时记录 blockers；P1 由 AI 插入补学步骤。
- 计划可编辑；重生成只影响当前阶段之后。

## 6. 数据迁移

旧 `LearningSession` 首次打开时生成 **legacy plan**：
- 1 个 Phase；
- Steps 取现有 `fullSteps`/`customTitles`；
- purpose ← 模板 guide；outputPrompt ← 模板 placeholder；completionCriteria ←「完成本步输出」；
- 旧 `LearningReview` 原样保留。

## 7. 模块边界

- Learning 只负责：计划、执行、过程记录。
- 成果统一进 Artifact（Evidence Center），不重复存储。
- 时间安排由时间盒负责（排期、复习块）。
- Goal/Ability/Project 可产生学习任务，但不管理学习过程。

## 8. P0 任务清单

1. 模型层：LearningPlan/Phase/Step + LearningSession 扩展 + 迁移 + 单测
2. AI：create_learning_plan / regenerate_followup_steps（草稿）
3. 创建学习页（自然语言 → 解析确认）
4. 计划确认/编辑页（阶段/步骤增删改排序、重生成）
5. 执行页改造（阶段/步骤展示、输出记录、完成进下一步）
6. 归档与进度（复用成果库与计时）
7. 全量测试 + macOS/安卓验收

## 9. P0 明确不做

知识图谱、KnowledgeUnit、五维评价、Tutor 提示阶梯、AI 自动评分、能力画像、多智能体、语音费曼。

## 10. P1 / P2

- P1：AI 卡点插入补学步骤、按标签安排复习。
- P2：更细复习调度、跨任务关联、学习画像。