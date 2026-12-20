# ADR/ 使用说明

> 本目录只回答：**为什么这样改 GNOME / Mutter / Shell，边界在哪，代价是什么，什么时候该删。**
> 复现、交互/视觉规范和验收证据属于触发源（Bug / Feature），不要搬到这里。

## 1. 目录怎么用

```text
ADR/
├── README.md                       # 本文件
└── vX.Y/
    ├── README.md                   # 当前基线清单：列出全部生效 ADR + 本版变更 + 复审提醒
    └── ADR-NNNN-<slug>.md          # 本版新增/替代的决策记录
```

| 路径 | 作用 | 使用方式 |
|---|---|---|
| `ADR/README.md` | 规则与流程 | 新建、替代、复审 ADR 前先读 |
| `ADR/vX.Y/README.md` | 决策基线清单 | 从当前最高版本读取“现在有哪些生效决策”；出下一版时新建，不覆盖旧版 |
| `ADR/vX.Y/ADR-NNNN-<slug>.md` | 单条决策记录 | 一个决策一个文件；只记录取舍，不记录复现/验收细节；接受后正文冻结 |
| `../_templates/ADR.md` | ADR 模板 | 新决策时复制 |
| `../_templates/ADR-baseline-README.md` | 基线清单模板 | 出新版本时复制 |

- **不用日期目录**：ADR 用决策基线版本 `vX.Y` 管理；`vX.Y` 不是 GNOME 版本号。
- **新版本目录只放本版新增或替代的 ADR 文件**；未变化的旧 ADR 不复制，在清单里链接到原版本文件。
- **`ADR-NNNN` 全局递增**：`0001`、`0002`… 永不复用，与版本号无关。
- **当前基线** = 版本号最大的目录（按数字比较：`v0.10 > v0.9`）。

## 2. 版本图例

```text
第一个被接受的 ADR ─────────────▶ v0.1
新增 ADR，不推翻旧边界 ─────────▶ v0.(Y+1)
替代 / 废弃 ADR，或改变补丁边界 ─▶ v(X+1).0
同一批一起接受的多个 ADR ───────▶ 可共用同一个新版本目录
到期复审（保留） ───────────────▶ 下一个 minor 基线，在清单记复审结论
```

| 场景 | 版本变化 | 要做什么 |
|---|---|---|
| 第一次写 ADR | 创建 `v0.1` | 新 ADR + 基线清单 |
| 新增决策，旧边界不变 | minor +1 | 新 ADR + 新基线清单（含全部生效 ADR） |
| 替代旧 ADR / 废弃旧 ADR / 改变边界 | major +1 | 新 ADR 或废弃说明 + 新基线清单；旧 ADR 仅改元数据 |
| 到期复审，决定保留 | minor +1 | 新基线清单写复审结论和下次复审日期；旧 ADR 仅改 `revisit_after`、`updated` |
| 被否决的提案 | **不建版本** | 不保留草案；否决原因写入触发源的 “ADR 判定” 时间线 |
| 无替代地废除 | major +1 | 新基线清单 “本版变更” 写原因；旧 ADR 标 `deprecated` 并移出生效清单 |

## 3. 什么时候才写 ADR

三个问题任一为“是”才写；全为“否”就在触发源写 `adr_decision: no_adr` + 一句理由。

1. 是否改到 GNOME / Mutter / Shell 内部、绕开上游行为，或需要长期保留本地补丁？
2. 半年后别人问“这个补丁还敢不敢留、为什么留”，是否需要一份记录来回答？
3. 是否存在需要长期解释的代价、边界或退出条件？

**硬限制**：

- 每个 ADR 的 `triggers` **至少 1 个**已经存在的 `BUG-...` 或 `FEAT-...`；不先写触发源就不建 ADR。
- ADR 不替代 Bug 或 Feature；复现、验收标准、验证证据留在触发源。
- 不接受“为了记录改动内容”而写 ADR；改动内容看提交与触发源，ADR 只写取舍。

## 4. 新增 ADR：标准步骤

1. **确认触发源**：已有 Bug/Feature，且完成 “ADR 判定 = 需要”。拿到其相对路径。
2. **定版本**：没有版本目录 → `v0.1`；否则按第 2 节规则在新版本目录操作。
3. **写 ADR**：复制 [`../_templates/ADR.md`](../_templates/ADR.md) 为 `ADR/vX.Y/ADR-NNNN-<slug>.md`，填全 frontmatter 与正文，`triggers` 至少一个。
4. **写基线清单**：复制 [`../_templates/ADR-baseline-README.md`](../_templates/ADR-baseline-README.md) 为 `ADR/vX.Y/README.md`。以上一版清单为基础，列出**所有仍生效**的 ADR（新增的 + 未变化的旧 ADR），写清本版变更、冻结日期、复审提醒。
5. **回填触发源**：触发源改为 `adr_decision: linked`，`adr_refs` 填 ADR ID，正文 “ADR 判定” 加相对链接；新 ADR 的 “触发源” 也链接回触发源。
6. **处理替代关系**：若替代旧 ADR，新 ADR 填 `supersedes`；旧 ADR 只更新 frontmatter 的 `status: superseded`、`superseded_by`、`updated`，正文不动。
7. **自检**：所有相对链接可点开；当前最高版本清单列出生效 ADR；没有被替代的旧 ADR 仍留在生效清单里。

### 字段约定

- `version` 必须等于所在目录名 `vX.Y`；`date` 是**决策接受日**，也要等于该版基线清单的冻结日期。
- `revisit_after` 默认 = `date` + 6 个月；有更早的明确复审条件时填 `review_when`，但 `revisit_after` 仍必须有日期。
- `triggers` 至少 1 个；`supersedes` 与旧 ADR 的 `superseded_by` 必须互相对应。
- `status: proposed` 的草案只存在于尚未收工的任务中；收工前要么改为 `accepted` 并进入基线，要么删除草案且不建版本目录。

## 5. 复审与退出

每个已接受 ADR 的 `revisit_after` 默认 = 接受日 + 6 个月；可另填 `review_when` 条件（例如“升级到 GNOME 50 时”“上游 MR !123 合入后”）。

到期或条件命中时：

1. 读 ADR、触发源和上游状态，核对模板第 6 节（代价与风险）是否仍成立。
2. **保留**：出一个新的 minor 基线，在清单的 “本版变更” 写明“ADR-NNNN 复审通过”，在 “复审提醒” 写下次日期；更新该 ADR 的 `revisit_after` 和 `updated`（仅元数据，正文冻结）。
3. **替代**：按第 4 节写新 ADR，`supersedes` 旧 ADR，升 major。
4. **移除**：升 major；新基线清单 “本版变更” 写清移除原因与验证；旧 ADR 标 `deprecated` 并移出生效清单；同步触发源记录结论。

## 6. 正文要求

正文按 [`../_templates/ADR.md`](../_templates/ADR.md) 的 9 节填写，不删章节、不留空占位。

写作口径：一段话能说清就别写长文；每个结论都要能回答“半年后还敢不敢留”。

## 7. 示例路径

```text
ADR/v0.1/README.md
ADR/v0.1/ADR-0001-guard-shell-for-mutter-private-api.md
ADR/v0.2/README.md                               # 新增 ADR-0002，清单仍列出 ADR-0001
ADR/v0.2/ADR-0002-pin-shell-panel-allocation.md
ADR/v1.0/README.md                               # 替代 ADR-0001；ADR-0002 在清单中继续沿用
ADR/v1.0/ADR-0003-replace-shell-guard-with-extension.md
```
