# GNOME VIBE Coding 文档规范

> 本文件是**文档工作流的唯一入口**（原根目录 `README.md`，项目总览见 [`README.md`](README.md)（English）/ [`README.zh-CN.md`](README.zh-CN.md)（简体中文））。Agent 开工前先读完本文件；收工前用[第 7 节自检清单](#7-完成定义definition-of-done)确认闭环。
>
> 一句话：**Bug 和新功能是“触发源”，ADR 是“决策记录”。** 只有需要回答“半年后这个补丁还敢不敢留、为什么留”时，才写 ADR。

## 1. 三类文档只做一件事

| 目录 | 回答的问题 | 必须写 | 不要写 | 组织方式 |
|---|---|---|---|---|
| `Bugs/` | 哪里坏了？怎么稳定复现？怎么证明修好了？ | 失败场景、环境、最小复现、关联回归测试、验证证据 | 新交互/视觉设计、架构取舍论证 | 单层扁平文件，文件名以 `BUG-YYYY-MM-DD` 开头 |
| `Features/` | 要做成什么样？如何验收？ | 目标/非目标、交互规范、视觉规范、可判定的验收标准、验证证据 | 失败复现、为什么保留某个补丁 | 单层扁平文件，文件名以 `FEAT-YYYY-MM-DD` 开头 |
| `ADR/` | 为什么这样改 GNOME/Mutter/Shell？边界在哪？代价和退出条件是什么？ | 背景、决策、修改边界、上游关系、代价、备选方案、何时复审/删除 | 完整复现步骤、完整交互/视觉规范 | 按决策基线版本 `vX.Y` 冻结 |

### 分流规则（先选类型，再动笔）

- **实际行为不符合预期** → 写 `Bug`。
- **要改变或新增预期行为** → 写 `Feature`。
- **需要越出上游原生能力，改到 Mutter / GNOME Shell 内部，保留本地补丁，或有非显然的长期取舍** → 加写 `ADR`。
- **只改配置、主题 token、纯样式，且不越过上游边界** → 通常只写 `Bug` 或 `Feature`，不写 ADR。
- 一个任务可以同时有 `Bug/Feature + ADR`，但**必须先有触发源**。**没有 Bug/Feature 作为触发源的 ADR 不允许创建。**
- ADR **不替代** Bug 或 Feature：复现、验收标准、验证证据留在触发源里；ADR 只记录“为什么这样改、边界和代价”。

## 2. 目录结构、命名与使用方式

```text
.
├── README.md                              # 本文件：Agent 唯一入口与总规范
├── Bugs/
│   ├── README.md                          # Bug 局部规则
│   └── BUG-YYYY-MM-DD-NNN-<slug>.md       # 一条 Bug 一个文件（单层，不建日期子目录）
├── Features/
│   ├── README.md                          # Feature 局部规则
│   └── FEAT-YYYY-MM-DD-NNN-<slug>.md      # 一条 Feature 一个文件（单层）
├── ADR/
│   ├── README.md                          # ADR 与版本基线规则
│   └── vX.Y/                              # 第一个被接受的 ADR 才创建 v0.1
│       ├── README.md                      # 当前基线清单（生效 ADR 的权威索引）
│       └── ADR-NNNN-<slug>.md             # 本版新增/替代的 ADR
└── _templates/
    ├── Bug.md                             # Bug 模板
    ├── Feature.md                         # Feature 模板
    ├── ADR.md                             # ADR 模板
    └── ADR-baseline-README.md             # ADR 基线清单模板
```

> 上图中的记录文件在首次需要时才创建；初始状态只有各 `README.md` 和 `_templates/`。

### 每个目录 / 文件怎么用

| 路径 | 放什么 | 何时创建 / 维护 | 谁来看 | 不要放什么 |
|---|---|---|---|---|
| `README.md` | 三类文档分工、命名、版本、闭环规则 | 规范变更时修改，日常不改 | 所有 Agent、维护者 | 具体 Bug、Feature、ADR 记录 |
| `Bugs/README.md` | Bug 的命名、状态、严重度、关闭口径 | Bug 规则变化时修改 | 处理 Bug 的 Agent | 某一条 Bug 的内容 |
| `Bugs/BUG-*-<slug>.md` | 一条 Bug 的失败场景、复现、测试、证据 | 首次登记时从模板复制；之后原地更新 | 修 Bug、写回归测试、复审的人 | 新功能设计、完整 ADR 论证 |
| `Features/README.md` | Feature 的命名、状态、交互/视觉/验收要求 | Feature 规则变化时修改 | 做功能/验收的 Agent | 某一条 Feature 的内容 |
| `Features/FEAT-*-<slug>.md` | 一条 Feature 的交互、视觉、验收标准、证据 | 首次登记时从模板复制；之后原地更新 | 产品/设计/实现/验收的人 | 故障复现、补丁取舍长文 |
| `ADR/README.md` | 版本基线规则、ADR 模板说明、复审流程 | ADR 规则变化时修改 | 判断“补丁敢不敢留”的人 | 具体决策正文 |
| `ADR/vX.Y/README.md` | 该版本全部**生效** ADR 的清单、变更摘要、复审提醒 | 每出一个新基线时从旧清单复制并更新；冻结后不改 | 想快速了解“当前所有本地决策”的人 | 不能把未接受的 ADR 列为生效 |
| `ADR/vX.Y/ADR-NNNN-<slug>.md` | 一条已接受决策：为什么、边界、代价、退出条件 | 新决策/替代决策时创建；接受后正文冻结 | 半年后复审、升级 GNOME 的人 | 复现步骤、完整 UI 规格 |
| `_templates/` | 空白模板和填写说明 | 只由维护者改模板 | 创建新记录的人 | 真实记录、已填好的案例 |

### 命名硬规则

- **ID 与文件名**
  - Bug：ID `BUG-YYYY-MM-DD-NNN`，文件 `Bugs/BUG-YYYY-MM-DD-NNN-<slug>.md`
  - Feature：ID `FEAT-YYYY-MM-DD-NNN`，文件 `Features/FEAT-YYYY-MM-DD-NNN-<slug>.md`
  - ADR：ID `ADR-NNNN`，文件 `ADR/vX.Y/ADR-NNNN-<slug>.md`
- **日期 = 首次登记日期**（本地日历日）。当天第 1 项用 `001`，依次递增；ID 中的日期必须与 `created` 一致。按文件名排序即按日期排序。
- **扁平规则**：`Bugs/` 和 `Features/` 下**不建日期子目录、不建按状态/严重度分的子目录**。日期已经在 ID 和文件名里。
  - 看某天新增：`ls Bugs/BUG-2026-12-18-*`、`ls Features/FEAT-2026-12-18-*`
  - 看全部：直接按文件名排序列出 `Bugs/`、`Features/`
- **后续更新不搬家、不复制**：同一 Bug/Feature 的修改、补充证据、重开，都留在原文件并追加时间线。不要按“今天”再建一份。
- **回归**
  - 同一根因复发 → 重开原 Bug（状态回到 `open`，追加时间线）。
  - 新根因或新失败场景 → 用当天日期新建 Bug，填 `regression_of` 指向原 Bug。
- **slug**：ASCII 小写 kebab-case，2–6 个词，描述问题/功能而非编号，例如 `top-bar-workspace-indicator-disappears`。标题可用中文。
- **编号不复用**：即使工单作废，ID 也保留（状态设 `wontfix` / `dropped`）。
- **模板**：从 `_templates/` 复制后修改；不要把实际记录写进模板。

## 3. 图例与关系图

```text
Bugs/BUG-YYYY-MM-DD-NNN-*.md ───┐
                                ├── triggers ──▶ ADR/vX.Y/ADR-NNNN-*.md
Features/FEAT-YYYY-MM-DD-NNN-*.md ┘                     │
        ▲                                               │
        └──────────────── adr_refs ─────────────────────┘
```

```text
Agent 闭环
  1 检索
    ▼
  2 先写触发源（Bug / Feature）
    ▼
  3 ADR 闸门
    ├─ 需要：新版本目录 + 新 ADR + 基线清单
    └─ 不需要：adr_decision: no_adr + 一句理由
    ▼
  4 实现 / 测试 ──▶ 5 验证 ──▶ 6 闭环
```

### 图例（Legend）

| 标记 / 字段 | 含义 |
|---|---|
| `→` / `─▶` | 状态流转或指向 |
| `YYYY-MM-DD`、`NNN`、`NNNN`、`<slug>`、`vX.Y` | 待替换占位符；`NNN` 为当日序号，`NNNN` 为全局 ADR 号 |
| `[ ]` / `[x]` | 验收项或自检项：未完成 / 已完成 |
| `pending` | ADR 判定尚未做；只允许短暂出现在未完成记录中 |
| `no_adr` | 已判定不需要 ADR；必须在 “ADR 判定” 写明一句理由 |
| `linked` | 已关联 ADR；触发源与 ADR 双向链接必须有效 |
| `triggers` | ADR 的触发源 ID 列表，**至少 1 个** |
| `adr_refs` | Bug/Feature 关联的 ADR ID 列表 |
| `vX.Y` | 决策基线版本，**不是** GNOME 或发行版版本 |
| `ADR-NNNN` | 单条决策的全局编号，永不复用，与版本号无关 |

## 4. ADR 版本管理

ADR 不用日期目录，用**决策基线版本**管理。

```text
第一个被接受的 ADR ─────────────▶ v0.1
新增 ADR，且不推翻旧边界 ───────▶ v0.(Y+1)
替代/废弃 ADR，或改变补丁边界 ───▶ v(X+1).0
```

- 当前基线 = 版本号最大的 `ADR/vX.Y/`（按数字比较，`v0.10 > v0.9`）。
- 当前基线的 `README.md` 是**当前生效决策的唯一权威清单**：列出所有仍生效的 ADR，并链接到各自原始文件。
- 第一个被接受的 ADR 创建 `ADR/v0.1/`。
- **新版本目录只放本版新增或替代的 ADR 文件**；未变化的旧 ADR 不复制，清单里链接到旧版本目录中的原文件。
- 同一批一起接受的 ADR 可以共用一个新版本目录。
- **已接受的 ADR 正文冻结**。要改变决定：写新 ADR 并填 `supersedes`；旧 ADR 只允许更新 frontmatter 的 `status`、`superseded_by`、`revisit_after`、`updated`，正文不能改。旧版本目录及其基线 `README.md` 不修改。
- **废除且无替代**：在下一次 major 基线清单的 “本版变更” 写明原因，把旧 ADR 标为 `deprecated` 并移出生效清单，不新建 ADR。
- **复审**：每个已接受 ADR 必须设置 `revisit_after`（默认 = 接受日 + 6 个月）和可选的 `review_when` 条件。到期或条件命中时，在下一次基线变更中明确“保留 / 替代 / 移除”；保留要写明下次复审日期。

完整格式、基线清单模板和操作步骤见 [`ADR/README.md`](ADR/README.md)。

## 5. 触发源与 ADR 的强绑定

关系是双向的，缺一边都算没闭环。

| 位置 | 要求 |
|---|---|
| ADR frontmatter | `triggers:` 至少 1 个 `BUG-...` 或 `FEAT-...`，非空 |
| ADR 正文第 1 节 | “触发源”列出相对链接；不抄复现/验收内容 |
| Bug / Feature frontmatter | `linked` 必须有非空 `adr_refs` 并回链 ADR；`no_adr` / `pending` 的 `adr_refs` 必须为空 |
| Bug / Feature 的 “ADR 判定” 节 | `no_adr` 时写一句可审计的理由；`pending` 只允许出现在未完成任务中 |

**ADR 判定**：

- 需要写 ADR → 先确保触发源已存在，再在**新版本**目录建 ADR，更新基线清单，回填触发源的 `adr_decision: linked` 和 `adr_refs`。
- 不需要写 ADR → 触发源写 `adr_decision: no_adr`，并在 “ADR 判定” 写清为什么（例如“仅修正上游样式回归，不改变补丁边界”）。
- 决定被否决 → 不留下草案文件，不创建版本目录；把否决原因写进触发源的 “ADR 判定” 时间线。
- 上游已原生支持、补丁要删除 → 在下一次 major 基线中把旧 ADR 标为 `deprecated` 并移出生效清单；触发源同步记录结论和验证。

## 6. 状态机与字段约定

```text
Bug:     open → in_progress → fixed → verified          任意未验证状态 → wontfix / duplicate
Feature: proposed → accepted → in_progress → implemented → verified    任意未验证状态 → dropped
ADR:     proposed → accepted → superseded / deprecated
```

| 类型 | 允许状态 | 闭环 / 终态条件 |
|---|---|---|
| Bug | `open` `in_progress` `fixed` `verified` `wontfix` `duplicate` | `verified`：回归测试通过，或已记录无法自动化的原因与替代验证结果，并有验证证据；`wontfix` 写理由；`duplicate` 填 `duplicate_of` |
| Feature | `proposed` `accepted` `in_progress` `implemented` `verified` `dropped` | `verified`：全部验收标准通过 + 证据；`dropped` 写理由 |
| ADR | `proposed` `accepted` `superseded` `deprecated` | `accepted`：≥1 个触发源、进入当前基线、`revisit_after` 已填，正文冻结；`proposed` 只能存在于未完成任务 |

约定：

- `created` 必须等于 ID 和文件名中的日期；`updated` 在每次实质修改时更新为当天。
- Bug 的 `fixed` 表示修复已实现、回归测试已添加（或已记录无法自动化原因与替代验证），但尚待验证；Feature 的 `implemented` 同理，都**不能**当作完成。
- `adr_decision` 取值见第 5 节；任何终态文档都不得保留 `pending`。
- `severity`（Bug）：`S1` 会话不可用/数据丢失/安全问题；`S2` 主要功能不可用且无绕过；`S3` 局部影响或有绕过；`S4` 外观或轻微问题。
- `priority`（Feature）：`P0` 必须立即做；`P1` 当前迭代；`P2` 排期；`P3` 可延后。
- 所有测试路径、提交号、日志、截图必须真实可查；**没跑过的测试不能写 pass，没验证的不能标 `verified`**。

## 7. 完成定义（Definition of Done）

Agent 在宣布任务完成前逐项自检：

- [ ] 触发源位于正确位置（Bugs/Features 单层扁平），ID、文件名、`created` 一致。
- [ ] Bug 有失败场景、最小复现、回归测试或已记录无法自动化的替代验证。
- [ ] Feature 有交互规范、视觉规范、可独立判定的验收标准，且全部有结论。
- [ ] ADR 判定已落定（`linked` 或 `no_adr` 带理由），终态无 `pending`。
- [ ] 每个 ADR 至少有 1 个触发源、双向链接可点开、已列入当前基线清单；新增/替代符合第 4 节。
- [ ] 终态文档没有 `TODO` / `TBD` / 空占位，状态与证据一致（视觉类含明暗/焦点/缩放证据；Bug 含失败→通过对比）。
- [ ] 时间线最后一行写清本次闭环的状态和证据位置。

## 8. Agent 闭环工作流程

### 第 1 步：检索（Recon）

1. 读本文件、对应类型目录的 `README.md`。
2. 若 `ADR/` 下已有版本目录，读当前最高版本的 `README.md` 清单，再按需打开相关 ADR。
3. 搜索是否已有同类 Bug/Feature/ADR（关键词与组件名），避免重复登记；重复则更新原记录或标 `duplicate`。

### 第 2 步：先落触发源（Trigger First）

1. 判断是 `Bug` 还是 `Feature`，复制对应模板到 `Bugs/` 或 `Features/`，文件名用当天日期和当天下一个顺序号。
2. 填写可判定的触发内容：
   - Bug：失败场景、环境、最小复现、预期/实际。
   - Feature：目标/非目标、交互、视觉、验收标准。
3. 此时 `adr_decision: pending`，状态为 `open`（Bug）或 `proposed`（Feature）。

### 第 3 步：ADR 闸门（Decision Gate）

回答三个问题：

1. 是否改到 GNOME/Mutter/Shell 内部、绕开上游行为，或需要长期保留本地补丁？
2. 半年后别人问“这个补丁还敢不敢留、为什么留”，是否需要一份记录来回答？
3. 是否存在需要长期解释的代价、边界或退出条件？

- **任一为“是”** → 必须写 ADR：新建下一个版本的 `ADR/vX.Y/`，复制 [`_templates/ADR.md`](_templates/ADR.md)，同时写基线 `README.md`（模板：[`_templates/ADR-baseline-README.md`](_templates/ADR-baseline-README.md)）。填 `triggers`，回填触发源为 `linked`。
- **全为“否”** → 不写 ADR；触发源设 `adr_decision: no_adr`，在 “ADR 判定” 写一句话理由。
- 不得先把 ADR 写完再补一个形式上的 Bug/Feature。

### 第 4 步：实现与记录

1. 实现代码，添加回归测试（Bug）或验收测试/检查（Feature）。
2. 在触发源填写涉及的测试路径、命令、提交号；ADR 只链接触发源和验证位置，不复制结果明细。
3. 状态推进：Feature 规范完整且 ADR 判定落定后先置 `accepted`，开始实现置 `in_progress`；Bug 开始处理置 `in_progress`；完成后置 `fixed` / `implemented`。

### 第 5 步：验证（Verify）

1. 实际运行测试，记录命令、日期、结果；Bug 记录失败→通过的对比，Feature 逐条勾选验收标准。
2. 视觉/交互类：附截图或录屏（明暗主题、焦点、缩放、空态/错误态等）；辅助功能附验证说明。
3. 未通过则回到实现，不得升级状态。无法验证时保持 `fixed` / `implemented` 并在时间线写明阻塞原因。

### 第 6 步：闭环（Close）

1. 按第 6 节规则收尾：验证通过置 `verified`；不修、重复或放弃置 `wontfix` / `duplicate` / `dropped` 并写理由；填 `updated`。
2. 按第 7 节自检清单回查。
3. 在时间线追加：日期、状态、证据位置、遗留事项（没有写“无”）。

## 9. 禁止事项

- 不得没有触发源写 ADR，或用 ADR 代替复现、交互与验收。
- 不得修改已接受 ADR 正文或历史基线 `README.md`；改变决定只能新写 ADR + 新基线。
- 不得在 `Bugs/`、`Features/` 下建子目录；不得复用 ID、倒填日期、移动或复制记录。
- 不得把未验证写成 `verified`，终态不得留 `pending` / `TODO` / 空占位。
- 不得在文档或截图中写入 token、密码、私有主机名等敏感信息。

## 10. 快速入口

- [Bugs/README.md](Bugs/README.md) · [Bug 模板](_templates/Bug.md)
- [Features/README.md](Features/README.md) · [Feature 模板](_templates/Feature.md)
- [ADR/README.md](ADR/README.md) · [ADR 模板](_templates/ADR.md) · [ADR 基线清单模板](_templates/ADR-baseline-README.md)
- [DESIGN.md](DESIGN.md) — 全局设计语言与样式规范（Mac 风格 GNOME 交互体系：设计 token、组件度量、动效曲线、无障碍、现状差距审计）
