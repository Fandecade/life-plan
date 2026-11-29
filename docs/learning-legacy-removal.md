# 旧四步学习流程移除与迁移方案

状态：P1–P4 已实施（模型层字段与枚举已删除）。

## 1. 终态

学习模块只保留四块：

| 区域 | 数据来源 |
| --- | --- |
| 学习计划（进行中/已完成） | `LearningPlan` + `LearningSession`（绑定 planId/phaseId/stepId） |
| 新建学习（黑色主按钮） | 先选「简短 / 完整」，再进入计划编辑器 |
| 复习 | `LearningReview`（统一 1/3/7/15/30 天节点） |
| 成果 | 计划步骤 + `stepOutputsJson`（不再解 `LearningDraft`） |

用户不再看到 `LearningType` / `LearningMode` 的方法选择；场景由 `LearningScenario` 承担，闭环强度由 `LearningClosureMode` 承担。

## 2. 现存双轨

| 轨道 | 模型 | UI |
| --- | --- | --- |
| 旧四步 | `LearningDraft` / `LearningStepDraft` / `LearningStepSeed` / `learningMethods` | `LearningSessionFlow`、`_TypePickerDialog`、`_ArchiveDialog`、`_NewLearningRequest` |
| 新计划 | `LearningPlan` / `LearningPhase` / `LearningStep` | `LearningPlanPage`、`LearningPlanExecutionPage` |

旧会话特征：`planId` 为空，内容存 `stepsDataJson`（`LearningDraft` JSON），进度存 `currentStepIndex`。

## 3. 迁移规则（幂等）

迁移器：`lib/core/services/learning_legacy_migration.dart`，bootstrap 启动时在 seed 之后执行一次。

版本标记：settings `learning.legacyMigrationVersion = 1`。

对每个 `planId` 为空且未删除的 `LearningSession`：

| 目标字段 | 取值 |
| --- | --- |
| `plan.title` | `session.title` → `task.title` → `学习记录 · MM-dd` |
| `plan.taskId` | `session.actionItemId`（空则不设） |
| `plan.status` | `session.isFinished` → `completed`，否则 `inProgress` |
| `plan.scenario` | `declarative`→`course`；`procedural`→`project`；`project`→`project`；`language`→`language`；`custom`→`course` |
| `plan.closureMode` | `mode == quick` → `quick`，否则 `full` |
| `plan.createdBy` | `migration` |
| 阶段 | 单阶段，标题同 plan.title |
| 步骤标题 | `draft.customTitles` 非空用自定义；否则 quick 用「5 分钟微输出」；否则该类型模板步骤标题 |
| 步骤状态 | 该步文本非空 → `done`，否则 `notStarted` |
| 步骤类型 | quick 单步 `output + blankRecall`；完整第 1 步 `preview`，第 2 步 `output + feynman`，其余 `output` |
| `session.planId/phaseId/stepId` | 绑定新 plan/phase；`stepId` 取第一个未完成步骤，全部完成取最后一步 |
| `session.stepOutputsJson` | 由非空步骤文本生成 `{stepId, output, blockers, link, completedAt}` |
| `session.stepsDataJson` | 原样保留，P4 再删 |

已绑定 `planId` 的会话跳过；重复执行直接返回 0。

## 4. 分批实施

### P1 迁移器（不改 UI）
- 新增迁移器 + 版本标记 + 单测
- bootstrap 接入
- 风险：低；旧 UI 仍可用

### P2 成果库 / 复习 / 详情槽改读 Plan
- `_ArchiveDialog` 改为读 `plan.phases` + `session.stepOutputsJson`
- `LearningDetailSlot` 用 plan 统计进度，不再解 `LearningDraft`
- `LearningReviewFlow` 去掉 `LearningDraft` 依赖，改为 `stepOutputsJson` + 步骤标题
- 风险：中；需覆盖旧数据（迁移后都有 plan）

### P3 入口合并 + 删除旧 UI
- 「新建学习」改为选择「简短 / 完整」→ 打开新建计划编辑器
- 删除 `LearningSessionFlow`、`_TypePickerDialog`、`_NewLearningRequest`、`_pickType`、`_restartLearning`
- `LearningSessionRepository.startFor/startStandalone` 去掉 `draft` 参数
- AI `create_learning` 改为创建 plan（保留工具名，参数映射到 plan）
- 风险：中高；一次性删除多个入口

### P4 删除模型与测试（已完成）
- `LearningSession` 移除 `learningType / mode / stepsDataJson / currentStepIndex`
- 删除 `LearningDraft` / `LearningStepDraft` / `LearningStepSeed` / `learningMethods` / `LearningType` / `LearningMode` 与 `learning_methods.dart`
- 迁移器改为直接读取 Hive 原始 JSON（`stepsDataJson / learningType / mode`），未迁移数据仍可还原
- `LearningVisuals` / `LearningMastery` / `StrategyEffect` 全部改按 `LearningScenario` + `LearningClosureMode`
- 删除 `startFor` / `startStandalone` / `finish` / `scheduleFor`，统一走计划与 `scheduleIntervals`
- 更新测试：删除 `learning_methods_test`，其余改用 `stepOutputsJson` + plan
- 风险：中高；已通过全量测试

## 5. 风险与回滚

| 风险 | 处理 |
| --- | --- |
| 迁移重复生成计划 | 版本标记 + `planId` 判空，幂等 |
| 旧会话内容丢失 | 原 `stepsDataJson` 不删，迁移后仍可读 |
| 同步冲突 | legacy plan `createdBy = migration`，便于识别与清理 |
| AI 写入旧 draft | P3 改为写 plan，工具名不变 |
| 回滚 | 删除 plan 后清空 settings 版本标记即可重跑 |

### P5 补回学习计时（已完成）
- 计划执行页顶部新增计时胶囊：开始 / 暂停 / 继续，按秒累计
- 暂停、完成步骤、离开页面时写入 `LearningSession.elapsedSeconds`，恢复复盘「学习投入」统计

## 6. 验收清单

1. 启动后旧会话在计划列表出现，标题正确、阶段 1 个、步骤数与旧草稿一致。
2. 迁移后「进行中」旧会话可点进执行页继续完成。
3. 已完成的旧会话在成果区可读，步骤文本与卡点/链接完整。
4. 重启应用不重复生成计划。
5. 全量测试通过，`flutter analyze` 无 error/warning。