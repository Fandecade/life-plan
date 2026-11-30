# 能力树重构方案（Capability Tree Redesign）

> 决策：采用方案 A —— 扩展现有 `Capability` 为可嵌套能力树，`ActionItem` 收敛为纯行动。
> 数据策略：不做历史数据迁移，升级时清空业务数据并按新种子重建。
> 状态：方案待确认，确认后进入 P0 编码。

---

## 一、结论摘要

当前系统的根本问题不是「层级太深」，而是**「知识结构」和「可执行行动」共用同一个实体 `ActionItem`**：

- 你在图谱里建的「前端 / 后端 / PCB / MCU」是**知识结构节点**，不是任务；
- 但这些节点同样以 `status = inbox` 存进 `ActionItem`，于是全部进入任务池；
- 能力只有两级（愿景 → 能力），第三层以下只能靠任务的 `parentId` 树表达，语义被迫下放；
- 目录节点被勾选完成，还会污染能力进度与 AI 上下文。

重构后的核心规则只有一条：

> **能在一个时间盒（≤ 2 小时）内完成、并留下证据的，是行动（ActionItem）；否则是能力节点（Capability）。**

---

## 二、问题诊断（代码证据）

| # | 现象 | 代码位置 | 后果 |
|---|---|---|---|
| 1 | `ActionItem` 同时是图谱节点、时间盒对象、学习步骤、习惯任务 | `lib/core/models/action_item.dart:60` | 目录与行动无法区分 |
| 2 | 任务池直接取全部 inbox | `lib/core/database/repositories.dart:231` | 所有知识节点进入任务池 |
| 3 | 能力只有「愿景之下的二级节点」 | `lib/core/models/capability.dart:63` | 领域/科目/主题无法分层 |
| 4 | 任务树硬限制 3 级、画布深度 ≥ 3 截断 | `lib/modules/vision_map/vision_map_page.dart:803`、`vision_board.dart:658` | 「前端」之下第 4 层被切断 |
| 5 | 进度按 item 数量平均 | `lib/core/utils/progress_weight.dart:26` | 目录节点勾选后虚增 70%/100% |
| 6 | AI 快照把所有未完成项当待办 | `lib/core/ai/ai_context_builder.dart:67` | AI 收到大量目录节点，拆解质量下降 |
| 7 | 已存在第三套层级：计划 → 阶段 → 步骤 | `lib/core/models/learning_plan.dart:335` | 知识结构被重复表达 |
| 8 | 删除能力只删直接任务 | `lib/core/services/deletion_service.dart:56` | 嵌套后会产生孤儿节点 |
| 9 | 能力选择器是平铺菜单 | `lib/app/shell/detail_drawer.dart:425` | 树变深后无法选择 |

既有规划文档 `docs/improvement-plan-2026-11-24.md` 把「目标—能力—任务三级结构」列为必须保留的设计。本方案**不推翻它**，而是把它推进为「目标—能力树—行动」：能力从单层变成可嵌套结构，任务从容器语义中解放。

### 2.1 一个容易被忽略的结构问题

「底层地基」不是某个科目的子节点，而是**横切软件与硬件的公共基础**：

- 挂在软件下，硬件找不到它；
- 软件和硬件各挂一份，统计重复；
- 允许多父（DAG），UI 与统计复杂度陡增。

因此**不能用纯树表达横向关系**，必须引入标签。这是本方案与「直接做成无限树」的关键区别。

---

## 三、设计目标与非目标

### 3.1 目标

1. 支持「愿景 → 领域 → 科目 → 主题」四层结构，且允许按需跳级。
2. 任务池只包含可执行行动，数量由「真实行动数」决定，而不是「知识节点数」。
3. 能力进度由**掌握度 + 证据**表达，不再用「任务完成数」代替能力水平。
4. 地基等横向基础用标签表达，不引入多父结构。
5. 现有 Flutter + Hive + FastAPI 同步架构不推翻，改动可控。

### 3.2 非目标

- 不做知识图谱（节点间任意关系），本期只做树 + 自由标签。
- 不做多父 DAG。
- 不做自动课程推荐。
- 不做历史数据迁移（已确认可丢弃）。
- 不改服务端表结构（payload 透传，字段随客户端演进）。

---

## 四、目标模型

### 4.1 概念边界

| 实体 | 角色 | 是否进入任务池 | 是否可排期 | 进度语义 |
|---|---|---|---|---|
| `Vision` | 长期方向 | 否 | 否 | 无 |
| `Capability` | 能力/知识树节点（容器） | 否 | 否 | 掌握度 0–4 |
| `ActionItem` | 可执行行动（叶子） | 是 | 是 | 完成 / 待巩固 |
| `Project` | 横向综合实践载体 | 否 | 否 | 阶段完成度 |
| `Artifact` | 能力证据 | 否 | 否 | 不计分，作为掌握度证据 |
| `LearningPlan` | 某个主题的学习闭环 | 否 | 否 | 步骤完成度 |

### 4.2 层级约定

```
Vision「软硬全栈工程师」
└─ Capability depth=0（领域 Domain）
   ├─ 软件工程
   │   ├─ 前端 depth=1（科目 Subject）
   │   │   ├─ Web 基础 depth=2（主题 Topic）
   │   │   └─ React depth=2
   │   └─ 后端 depth=1
   ├─ 硬件工程
   │   ├─ PCB depth=1
   │   └─ MCU depth=1
   └─ 工程地基 depth=0（独立领域，标签：横向基础）
```

约定：

- `depth` 从 0 开始，**软限制 4 层（0–3）**，超过时 UI 提示「建议转为笔记/标签」。
- `kind` 是语义标签（domain / subject / topic / point），用于图标与文案，不参与逻辑判断；允许跨级，例如「硬件工程」下直接建 `topic`。
- 同级排序用 `sortOrder`，新建追加到末尾。
- 每个节点只有一个 `parentId`，**禁止环**（A→B→A）与「移动到自身后代」。

### 4.3 容器与行动的判定标准

新增任何内容时，用三个问题判定：

1. 它能否在一次 1–2 小时的时间盒内做完？—— 不能 → 能力节点。
2. 它是否有可验收的产出（代码、板子、文档、讲解）？—— 没有 → 能力节点。
3. 它是否会持续数月甚至数年？—— 是 → 能力节点。

反例（应建为能力节点）：

- 前端、后端、PCB、MCU、数学、电子学、计算机系统、React、STM32。

正例（应建为行动）：

- 「读完 React Hooks 文档并写一个 Todo Demo」
- 「画 STM32F103 最小系统板并打样」
- 「推导一遍 PID 离散化并写笔记」

### 4.4 横向关系：标签而非多父

`Capability.tagsJson` 保存自由标签，例如：

```json
["横向基础", "硬件依赖", "软件依赖"]
```

- 「工程地基」作为独立 `domain` 存在，同时在相关科目上打 `软件依赖` / `硬件依赖` 标签。
- 本期标签只做**筛选与展示**，不做依赖图、不做自动推荐。
- 不引入标签实体表，避免过度设计；需要统一管理时再升级。

---

## 五、数据 Schema

### 5.1 `Capability` 变更

在 `lib/core/models/capability.dart` 新增字段：

| 字段 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `parentId` | `String?` | `null` | 父能力 id；null 表示愿景直属 |
| `kind` | `enum CapabilityKind` | `subject` | `domain / subject / topic / point` |
| `depth` | `int` | `0` | 冗余层级，便于查询与限制；写入时由服务端/仓库校正 |
| `sortOrder` | `int` | `0` | 同级排序，越小越靠前 |
| `mastery` | `int` | `0` | 当前掌握度 0–4 |
| `targetMastery` | `int` | `3` | 目标掌握度 0–4 |
| `masteryUpdatedAt` | `DateTime?` | `null` | 最近一次掌握度变更 |
| `masterySource` | `String` | `manual` | `manual / derived`，区分手动与推导 |
| `tagsJson` | `String` | `'[]'` | 自由标签数组 |

保留字段：`visionId / title / description / targetLevel / posX / posY / isCollapsed / milestonesJson`。

新增枚举（沿用项目现有 `enum + label + fromName` 风格）：

```dart
enum CapabilityKind {
  domain('领域'),
  subject('科目'),
  topic('主题'),
  point('知识点');

  const CapabilityKind(this.label);
  final String label;

  static CapabilityKind fromName(Object? value) =>
      CapabilityKind.values.firstWhere(
        (item) => item.name == value,
        orElse: () => CapabilityKind.subject,
      );
}
```

掌握度枚举建议直接存 `int`，UI 用文案映射，避免 5 个枚举在同步中互相转换：

| 值 | 文案 | 判定 |
|---|---|---|
| 0 | 未接触 | 无行动、无证据 |
| 1 | 知道 | 有过输入，不能复述 |
| 2 | 能复述 | 能解释核心概念 |
| 3 | 能独立产出 | 有行动完成 + 至少 1 个 Artifact |
| 4 | 能迁移教学 | 完成核心复习节点且最近一次顺畅，或能解决新场景问题 |

### 5.2 `ActionItem` 变更

| 变更 | 说明 |
|---|---|
| `parentId` 冻结 | P1 起 UI 不再提供「添加子任务」；P2 移除字段与相关布局代码 |
| `capabilityId` 语义收紧 | 只能指向 `Capability`（通常是 `topic`，允许 `subject`），不能指向 `ActionItem` |
| 新增 `isAdHoc` | 可选，标记「未挂载的临时行动」；默认 `false` |
| 其余不变 | `status / executionMode / estimatedMinutes / scheduledDate / ifThenText` 保持 |

为什么冻结 `parentId` 而不是保留行动树：**行动一旦允许嵌套，就会再次长出「伪知识节点」**，回到当前问题。复杂行动的正确表达是：

- 拆成多个独立行动；或
- 用 `LearningPlan → Phase → Step` 表达过程。

### 5.3 其他实体

| 实体 | 变更 | 理由 |
|---|---|---|
| `LearningPlan` | 新增 `capabilityId`（可空），`taskId` 保持可空 | 允许「先有学习计划，后配行动」；计划直接挂主题 |
| `Artifact` | 本期保留单 `capabilityId`；P3 评估改多值 | 一个成果支撑多个主题是真实需求，但本期不做 |
| `Project` | 不变，继续用 `capabilityIdsJson` 多选 | 项目本来就是横向载体，天然多能力 |
| `FoggHabit` | `linkedCapabilityId` 语义改为可挂任意层级 | 习惯可服务一个领域，不必绑定叶子 |
| `TimeBlock` | 不变 | 时间块只认行动 |

### 5.4 JSON 示例

能力节点：

```json
{
  "id": "cap_frontend",
  "visionId": "vision_fullstack",
  "parentId": "cap_software",
  "kind": "subject",
  "depth": 1,
  "sortOrder": 0,
  "title": "前端",
  "targetLevel": "能独立交付可维护的 Web 应用",
  "mastery": 2,
  "targetMastery": 3,
  "masterySource": "derived",
  "tagsJson": "[\"软件依赖\"]",
  "milestonesJson": "[]",
  "posX": 0,
  "posY": 0,
  "isCollapsed": false
}
```

行动：

```json
{
  "id": "act_react_hooks",
  "title": "读完 React Hooks 文档并写一个 Todo Demo",
  "capabilityId": "cap_react",
  "parentId": null,
  "executionMode": "outputLearning",
  "estimatedMinutes": 90,
  "status": "inbox"
}
```

### 5.5 仓库查询约定

`CapabilityRepository` 新增：

```dart
List<Capability> rootsOf(String visionId);
List<Capability> childrenOf(String? parentId);
List<Capability> subtreeOf(String rootId);   // 含根，带环防护
List<Capability> ancestorsOf(String id);     // 从根到父
String pathLabel(String id);                 // "软件工程 / 前端 / React"
bool canMove(String id, String? newParentId); // 禁止移到自身或后代
Future<void> move(String id, String? newParentId, int sortOrder);
double masteryScore(String capabilityId);    // 子节点掌握度聚合，见 7.1
```

`ActionItemRepository` 新增：

```dart
List<ActionItem> forCapabilitySubtree(String capabilityId);
int openCountForSubtree(String capabilityId);
int completedCountForSubtree(String capabilityId);
```

`subtreeOf` 必须用迭代 BFS + `visited` 集合，避免脏数据造成死循环。

---

## 六、数据策略：清库与重建

### 6.1 已确认的决策

现有数据不做迁移，直接清空后按新结构重建。好处是零兼容负担；代价是不可逆。因此升级流程必须显式、可备份、可解释。

### 6.2 版本化升级钩子

在 `settings` 增加 `app.schemaVersion`（当前视为 1，新版本为 2）。

启动顺序（`lib/app/bootstrap.dart`）：

1. `db.open()` 打开 Hive。
2. 读取 `app.schemaVersion`。
3. 若 `< 2`：
   - 弹一次不可跳过的一次性提示（或在设置页提供「重建数据」按钮）；
   - 建议提供「先导出备份」（复用 `LocalDatabase.exportData()`）；
   - 执行 `db.wipeData()`；
   - 清空 `sync_outbox` 与 `sync_conflicts`；
   - 写入 `app.schemaVersion = 2`；
   - 写入新种子数据。
4. 正常装配仓库与服务。

不在 `fromJson` 里做字段兼容——旧结构和新结构语义不同，兼容只会留下半树半任务的脏数据。

### 6.3 同步回灌处理

风险：本地清空后，服务端仍保存旧 `capability` / `action_items` 记录，重新登录拉取会回灌。

同步游标存在 `settings._kLastPulled`（`lib/core/sync/sync_controller.dart:89`）。策略：

- **不要**把游标重置为 0，否则会全量拉回旧数据。
- 推荐流程（个人部署，服务端可控）：
  1. 客户端断开同步（登出）；
  2. 服务端删除该用户 `sync_records`（或整库重建）；
  3. 客户端清本地并写入 v2 种子；
  4. 重新登录，游标从 0 开始，只同步新数据。
- 若暂时不想动服务端：升级后保持离线使用，等下次服务端清理后再开同步。

服务端 `entity` 是字符串、`payload` 是 JSON（`server/app/models.py:37`），新增字段不需要改表；但**旧客户端**拉到新 payload 会丢弃未知字段，可能覆盖写回。建议在同步接口加版本闸门：客户端上报 `schema_version`，服务端拒绝低于当前版本的写入（P3 处理）。

### 6.4 新种子数据

`lib/core/database/seed_data.dart` 重建为「软硬全栈」示例，控制规模，避免又制造任务池爆炸：

```
愿景：成为软硬全栈工程师
├─ 软件工程
│  ├─ 前端（React、Web 基础）
│  └─ 后端（Python/FastAPI、数据库）
├─ 硬件工程
│  ├─ PCB
│  └─ MCU
└─ 工程地基（标签：横向基础）
   ├─ 数学
   ├─ 电子学
   └─ 计算机系统
```

行动只放 3–5 条示例，演示「行动挂到主题」：

- 「读完 React Hooks 文档并写一个 Todo Demo」（前端 / React）
- 「画 STM32F103 最小系统板并打样」（硬件 / MCU）
- 「推导一遍 PID 离散化」（工程地基 / 数学）

---

## 七、统计口径

### 7.1 掌握度聚合

能力节点的展示掌握度按以下规则推导，手动值只作修正：

```
derivedMastery(node):
  if 有 Artifact 挂载 → 至少 3
  if 有已达成 Milestone → 至少 3
  if 子树内有行动完成 且 最近完成在 30 天内 → 至少 2
  if 完成核心复习节点且最近一次顺畅 → 4
  取所有命中规则的最大值
最终 mastery = max(derived, 手动值)，但允许手动下调（用户自主权）
```

展示区分两种来源：

- `masterySource = derived`：显示「推导」；
- `masterySource = manual`：显示「手动」，并提供「采用推导值」按钮。

### 7.2 进度口径

| 指标 | 口径 | 数据来源 | 替换旧口径 |
|---|---|---|---|
| 能力进度 | `Σ(child.mastery × weight) / Σ(child.targetMastery × weight)` | Capability 子树 | 替换 `ProgressWeight.ratio` |
| 执行度 | 已完成行动 / 已到期行动 | ActionItem | 保留，但只用于行动 |
| 投入分布 | 时间块分钟按 `capabilityId` 聚合 | TimeBlock | 保持不变 |
| 掌握分布 | 各 mastery 等级的节点数 | Capability | 新增 |

`weight` 第一版用等权；后续可改为「子树内行动预计时长之和」，避免权重主观。

### 7.3 不要做的事

- 不用「完成任务数」表示能力水平；
- 不给能力节点做「完成 / 未完成」二元状态；
- 不做跨用户排行或打分。

---

## 八、UI 与交互分区

### 8.1 模块职责

| 模块 | 负责 | 不负责 |
|---|---|---|
| 人生规划 | 能力树、掌握度、阶段成果、证据入口 | 排期、勾完成 |
| 任务池 | 接收行动、挂载主题、排期 | 创建知识结构 |
| 时间盒 | 执行与排期 | 建树 |
| 输出式学习 | 行动的执行过程与复习 | 建树 |
| 项目 | 横向综合实践 | 替代能力树 |
| 复盘 | 调整目标与节奏 | 建树 |

### 8.2 人生规划页

- 新增「树视图」，与现有画布视图共存，顶部切换。
- 画布视图**只渲染 `depth ≤ 1`**（领域 + 科目），主题与知识点在右侧列表下钻；否则节点会挤爆。
- 树视图默认展开到 `depth = 1`，`topic` 折叠。
- 顶部提供面包屑与搜索；点击节点进入「聚焦模式」，只显示该子树。
- 节点菜单：编辑、阶段成果、添加行动、添加子科目、移动、删除。
- 移动操作必须校验 `canMove`，并禁止把父节点拖进自己的后代。

### 8.3 任务池

- 数据来源不变（`inboxItems`），但因为容器已不在 `ActionItem`，池子自然只剩行动。
- 顶部增加「按科目筛选」chips（最近使用的 5 个主题），不做层级展开。
- 未挂载行动单独分组置顶，避免临时任务被淹没。
- 空状态文案改为「还没有行动。知识点请到人生规划里建。」

### 8.4 详情抽屉

能力选择器从平铺 `PopupMenuButton` 改为**可搜索的树选择器**，显示完整路径：

```
软件工程 / 前端 / React
硬件工程 / MCU / STM32
```

- 支持按关键词搜索节点；
- 只允许选择 `Capability`，不显示行动；
- 「不挂载（临时行动）」保留。

### 8.5 添加入口分流

| 入口 | 创建对象 | 默认归属 |
|---|---|---|
| 人生规划「添加科目」 | Capability | 当前节点为父 |
| 人生规划「添加行动」 | ActionItem | 当前节点为 `capabilityId` |
| 任务池输入框 | ActionItem | 未挂载 |
| AI 助手 | 草稿，确认后落库 | 按路径挂载 |

禁止在任务池里创建能力节点，也禁止在树节点上创建「子任务」。

### 8.6 响应式

- 手机端树视图自下而上堆叠，展开层以纵向缩进表达；
- 桌面/平板端左侧树 + 右侧详情，横向布局；
- 沿用现有 `ui_style` 与主题，不引入毛玻璃。

---

## 九、AI 改造

### 9.1 上下文

`AiContextBuilder.buildSnapshot()` 拆分：

```json
{
  "capabilityTree": [
    {"id": "...", "path": "软件工程/前端/React", "kind": "topic",
     "mastery": 2, "targetMastery": 3, "openActions": 1}
  ],
  "pendingActions": [
    {"id": "...", "title": "...", "capabilityPath": "软件工程/前端/React"}
  ]
}
```

- `capabilityTree` 最多 80 个节点，按 `depth` 截断；
- `pendingActions` 最多 50 条，只含 `ActionItem`；
- 不再把能力节点计入 `pendingTasks` 数量。

### 9.2 工具

| 工具 | 变更 |
|---|---|
| `create_capability` | 增加 `parentPath`（如 `软件工程/前端`）与 `kind` |
| `list_capabilities` | 返回 `path / parentId / kind / mastery` |
| `create_task` | `capabilityTitle` 改为 `capabilityPath`，保留标题模糊匹配兼容 |
| `update_capability` | 支持 `parentPath`、`targetMastery` |
| 新增 `set_capability_mastery` | 生成掌握度调整草稿，需用户确认 |
| `create_artifact` | `capabilityPath` 代替 `capabilityTitle` |

工具数量不再增加，优先复用已有工具的参数。

---

## 十、影响面清单

### 10.1 模型与数据层

- `lib/core/models/capability.dart`：新增字段、枚举、copyWith/toJson/fromJson。
- `lib/core/models/action_item.dart`：`parentId` 冻结说明，新增 `isAdHoc`（可选）。
- `lib/core/models/learning_plan.dart`：新增 `capabilityId`。
- `lib/core/database/repositories.dart`：树查询、移动、子树统计、环防护。
- `lib/core/database/local_db.dart`：`schemaVersion` 常量与清理辅助。
- `lib/core/database/seed_data.dart`：v2 种子。
- `lib/app/bootstrap.dart`：升级钩子与一次性提示。

### 10.2 服务层

- `lib/core/services/deletion_service.dart`：删除能力改为「级联子树」或「提升子节点」，两种模式。
- `lib/core/services/dashboard_service.dart`：能力进度、掌握分布、投入分布口径。
- `lib/core/utils/progress_weight.dart`：保留给行动，不再用于能力。
- `lib/core/ai/ai_context_builder.dart`、`ai_tool_registry.dart`、`ai_draft_applier.dart`：路径化参数。
- `lib/core/sync/sync_controller.dart`：升级时的同步重置策略。

### 10.3 界面层

- `lib/modules/vision_map/`：`vision_board`、`vision_canvas`、`vision_layout`、`vision_nodes`、`vision_map_page`、`vision_editor_dialogs`、`capability_milestones_dialog`。
- `lib/app/shell/inbox_panel.dart`：筛选 chips、空状态文案。
- `lib/app/shell/detail_drawer.dart`：树选择器。
- `lib/modules/project/project_page.dart`：能力多选改为树选择。
- `lib/modules/output_learning/`：学习计划挂 `capabilityId`。
- `lib/modules/fogg_habit/`：能力绑定允许任意层级。
- `lib/modules/settings/settings_page.dart`：重建数据、导出备份。

### 10.4 文档

- `README.md`：模型章节从「三级图谱」更新为「能力树 + 行动」。
- `docs/improvement-plan-2026-11-24.md`：追加本方案的引用，不改历史结论。

---

## 十一、分阶段实施

### P0：模型 + 清库 + 种子（本轮）

范围：

- `Capability` 支持 `parentId/kind/depth/sortOrder/mastery/targetMastery/tagsJson`；
- 仓库提供 `rootsOf/childrenOf/subtreeOf/pathLabel/canMove/move`；
- `ActionItem.parentId` 冻结，UI 移除「添加子任务」；
- 清库升级钩子 + v2 种子；
- 任务池不改查询逻辑，验证「容器不再进池」。

验收：

- 能创建「软件工程 → 前端 → React」三级结构；
- 任务池只出现行动，不出现 React；
- 移动节点不能形成环；
- 删除科目可级联删除子树；
- 重启后结构、掌握度、标签一致。

### P1：视图与入口

- 树视图 + 画布限层 + 面包屑 + 搜索 + 聚焦模式；
- 详情抽屉树选择器；
- 添加入口分流。

验收：

- 在一个页面完成「建树 → 挂行动 → 看掌握度」；
- 画布在 50 个科目、200 个主题下仍可操作；
- 手机端纵向、桌面端横向布局正确。

### P2：统计与掌握度

- 掌握度推导算法与「采用推导值」；
- 仪表盘/复盘口径切换；
- 删除级联的两种模式确认弹窗。

验收：

- 能力进度不再随目录节点勾选虚增；
- 复盘能用「掌握度变化」而不是「任务数」描述成长；
- 空子树、无证据、手动下调等边界有单测。

### P3：学习计划直连与 AI（已完成）

- `LearningPlan.capabilityId` 落地：绑定任务时自动继承任务的主题，独立计划也可直接挂主题。
- AI 快照中的能力节点增加 `path / kind / mastery / targetMastery / tags`，行动增加 `capabilityPath`。
- `create_capability` 支持 `parentPath` 与 `kind`；能力定位支持「软件工程/前端/React」路径，同时兼容唯一标题。
- 同步版本闸门：客户端 push 携带 `schema_version=2`，服务端低于该版本的写入返回 409。
- `Artifact` 多值评估结论：暂不改为多值。成果已通过 `actionItemId` 与 `projectId` 形成横向关联，改成多值会放大同步与统计复杂度；需要跨主题聚合时用项目承载。

### P4：模块互通与 AI 全模块覆盖（已完成）

- 删除统一走 `DeletionService`：详情抽屉、复盘放弃、学习页会话/复习/重置不再绕过级联；补充 `LearningPlan.capabilityId`、`Artifact.sessionId` 清理，新增 `deleteSession / resetLearningForTask`。
- 项目成为横向载体：`Artifact.projectId` 落地，成果对话框可选项目；项目页可展开关联任务与成果，能力标签跳图谱；首页与复盘新增项目进展。
- 习惯链路：配方增加「服务能力」选择器，习惯卡展示能力路径并可跳转。
- AI 新增 9 个工具：`list_time_blocks / list_artifacts / list_learning_plans / list_learning_reviews` 只读；`habit_checkin / update_task_status / start_learning_session / complete_review / delete_entity` 走草稿确认；删除复用统一级联。
- AI 快照补齐真实时间盒、学习计划、成果、待复习、复盘日志、项目阶段与习惯能力；执行成功后自动跳到最相关模块。

---

## 十二、测试计划

现有测试约 105 项，新增重点：

1. 能力树 CRUD 与 `fromJson` 兼容缺省字段。
2. 环防护：A→B→A 拒绝；移动到自身后代拒绝。
3. `depth` 超限提示（不硬崩）。
4. `subtreeOf` 在 1000 节点、脏数据下的性能与终止性。
5. 掌握度聚合：空子树 / 仅行动 / 仅 Artifact / 手动下调。
6. 任务池不包含 Capability（数据层断言）。
7. 删除能力：级联模式删子树，提升模式保留子节点并改挂。
8. 升级钩子：v1 → v2 清库、种子写入、`schemaVersion` 只升一次。
9. AI 路径解析：同名节点歧义时要求完整路径。
10. 画布只渲染 `depth ≤ 1`。
11. 任务池按子树筛选正确。

---

## 十三、风险与缓解

| 风险 | 影响 | 缓解 |
|---|---|---|
| 无限层级退化为文件管理器 | 用户迷失、维护负担 | 默认展开深度、面包屑、搜索、聚焦模式、软限 4 层 |
| 掌握度自嗨 | 数据失真 | 证据驱动、手动仅修正、允许下调、不做排行 |
| 行动树复活 | 回到当前问题 | 冻结 `parentId`、禁止「添加子任务」、复杂行动用 LearningPlan |
| 画布节点爆炸 | 卡顿、不可读 | 画布只画领域与科目，主题列表下钻 |
| 清库不可逆 | 数据丢失 | 升级前导出备份、二次确认、先登出同步 |
| 同步回灌旧数据 | 新旧结构混杂 | 服务端清用户记录、保留游标不重置、版本闸门 |
| 旧客户端写新数据 | 字段被覆盖 | 服务端校验 `schema_version`，低版本拒绝写 |

---

## 十四、待确认决策

1. **层级深度**：默认 4 层（领域/科目/主题/知识点）是否够用，还是只保留 3 层、知识点写进主题笔记？
2. **掌握度**：是否允许用户手动下调推导值（默认允许，体现自主性）？
3. **任务池**：是否保留「未挂载的临时行动」（默认保留并置顶）？
4. **删除能力**：默认是「级联删除子树」还是「提升子节点到父级」？
5. **清库时机**：P0 就清，还是先双模型并存一版再清？

确认以上 5 点后，进入 P0 编码。