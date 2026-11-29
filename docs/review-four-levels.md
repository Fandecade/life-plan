# 及时复盘四层重构（日 / 周 / 月 / 年）

状态：方案定稿，P0 实施中。

## 定位

复盘页保留上半部「事实快照」（学习摘要 / 能力 / 待校准 / 热力等不动），把下半部提问区换成四层理论模板：

- 日：AAR 四问（单环，修做法）
- 周：先检查上次行动 → Kolb 四步（经验 → 反思 → 概念化 → 实验）
- 月：双环四问（目标校验 / 假设审视 / 时间账 / 停止清单）
- 年：叙事四段（事实 / 模式 / 身份 / 方向）+ 主题词

产出统一为：**2–3 条行动项（落成 ActionItem）+ 规律卡（Insight 实体）**。

## 数据模型

| 对象 | 作用 | 说明 |
|---|---|---|
| `ReviewLog.templateJson` | 存四层模板的结构化答案 | 键值 JSON，按 periodType 使用不同键 |
| `ReviewLog.actionItemsJson` | 本期行动项与对应任务 id | `[{text, dueDate, taskId, status}]` |
| `Insight`（新实体，box `learning_insights`） | 可检索的规律卡 | `situation / approach / boundary / verifiedCount / refutedCount / source` |
| `ActionItem` | 行动项落点 | 创建时 `note` 前缀「复盘行动」并带截止日 |

旧字段 `wins/blockers/adjustments/focus/ifThen/plan/expected/actual` 保留可读，但新模板不再写它们。

## 四层模板键

### 日（AAR）
- `planned`：今天原定 1–3 件事
- `actual`：实际发生（只写可验证事实）
- `cause`：一个最关键原因（先内后外）
- `tomorrow`：明天改哪一个动作

### 周（Kolb + 检查）
- `lastCheck`：上次行动完成情况（自动带入，可选继续/改小/放弃）
- `events`：本周 3–5 个关键事件（事实）
- `pattern`：重复出现的模式 / 出乎意料的结果（亮点也要）
- `rules`：1–2 条规律「当…情境下，用…有效」
- `boundary`：规律的适用边界
- `experiment`：下周低风险实验

### 月（双环）
- `goalCheck`：目标当初怎么定、现在还成立吗
- `assumption`：哪个默认前提被这个月的数据推翻
- `timeAudit`：时间账与嘴上优先级是否一致（自动生成占比）
- `stopList`：停止清单（≤3）
- `priorities`：下月三条优先级

### 年（叙事）
- `facts`：全年关键事件与硬数据
- `patterns`：反复出现的主题 / 连续三次=结构
- `identity`：哪些价值观被验证，哪些只是嘴上说
- `theme`：年度主题词
- `directions`：三个方向
- `notDoing`：一条不做清单

## 行动闭环

1. 每层底部「本期行动（2–3 条）」：动作 + 截止日 → 保存时创建 `ActionItem`（`executionMode=standard`，`note` 前缀「复盘行动」）。
2. 下一期开场：读取上期 `actionItemsJson`，显示完成/未完成；未完成必须选「继续 / 改小 / 放弃」。
3. 规律卡：周模板「规律 + 边界」→「存为规律卡」→ `Insight`；复盘页提供「规律卡」入口列表，可检索。

## 实施顺序

- P0（已完成 `6a786ce`）：`Insight` 实体 + `ReviewLog` 扩展 + 四层模板 UI + 行动项落任务
- P1（已完成）：下期开场检查（完成打勾 / 继续 / 改小 / 放弃）、规律卡独立页（搜索 / 验证 / 推翻 / 删除）、月复盘时间账自动生成
- P2：5Why 展开、反事实提问、成功复盘显式标记

## 明确不做

- 团队/多人复盘
- AI 自动生成复盘结论（只做句式提示）
- 打分制
- 强制每日必填（日复盘可只写三行）