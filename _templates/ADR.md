---
id: ADR-0001
type: adr
title: "<决策标题>"
status: proposed
version: v0.1
date: YYYY-MM-DD
updated: YYYY-MM-DD
triggers: []
supersedes: []
superseded_by: null
revisit_after: YYYY-MM-DD
review_when: []
---

<!--
模板用法：确认触发源（Bug/Feature）已存在后，复制到 ADR/vX.Y/ 新版本目录，重命名为 ADR-NNNN-<slug>.md。
替换所有占位符；triggers 至少 1 个；revisit_after 默认 = 接受日 + 6 个月；收工前删除本注释。
状态图例：proposed 草案（仅任务中）→ accepted 已接受（正文冻结）→ superseded 被替代 / deprecated 已废弃。
字段图例：triggers 触发源 ID 列表（必填≥1）；supersedes 被本 ADR 替代的旧 ADR；superseded_by 替代本 ADR 的新 ADR；
          revisit_after 最晚复审日期；review_when 可提前触发复审的条件。
版本图例：新增 ADR 不改旧边界 → minor +1；替代/废弃/改边界 → major +1；首批 → v0.1。
-->

# ADR-0001: <决策标题>

> **一句话结论**：为了让 <触发源> 成立，我们选择 <决策>；边界是 <边界>；代价是 <主要代价>；当 <退出条件> 时移除或重审。

## 1. 触发源（Trigger）

> 至少 1 个；复现步骤、交互与验收标准留在触发源，本文不复述。

- [BUG-YYYY-MM-DD-NNN](../../Bugs/BUG-YYYY-MM-DD-NNN-<slug>.md)：<它暴露了什么限制>
- [FEAT-YYYY-MM-DD-NNN](../../Features/FEAT-YYYY-MM-DD-NNN-<slug>.md)：<它要求什么新能力>

## 2. 背景与约束（Context）

- 目标 GNOME / Shell / Mutter 版本（含基线）：
- 上游现有行为或限制：
- 为什么配置、扩展或上游原生路径不能满足：
- 必须保持的约束（兼容、性能、安全、无障碍、用户体验）：

## 3. 决策（Decision）

- **决定做什么**（一段话，可判定）：
- **落点层级**：`Mutter / GNOME Shell / 其它（写明）`
- **对外可观察行为**：

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | |
| 明确不修改、不承诺的部分 | |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | |
| 补丁规模与侵入性 | `小 / 中 / 大` |
| 与上游最可能冲突的位置 | |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：<链接与状态；没有就写“无”>
- **可删除本改动的前提（满足任一）**：
  - 上游合入 <…> 并进入目标版本；
  - 触发源不再存在 <…>。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（首次接受时 = 接受日 + 6 个月）
- **提前触发复审的条件**：<例如升级到 GNOME 50 / 上游 MR !123 合入 / 补丁冲突无法 rebase / 出现安全或无障碍问题>
- **移除时要同步回滚的测试 / 配置 / 文档**：

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：
- **行为漂移 / 兼容风险**：
- **性能 / 安全 / 无障碍影响**：
- **测试与维护成本**：
- **不做的代价**（为什么宁可承担以上成本）：

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 上游原生 / 上游补丁 | | |
| GNOME 扩展 / 配置 | | |
| 独立进程 / 其它实现 | | |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：
- **负面结果 / 已接受的取舍**：
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归测试：
  - 功能验收：

## 9. 版本与来源

- 首次进入基线：[vX.Y 基线清单](./README.md)
- 替代旧 ADR：`无` / [ADR-NNNN](../vA.B/ADR-NNNN-<slug>.md)（同时把旧 ADR frontmatter 的 `status` 改为 `superseded`、`superseded_by` 填本 ADR）
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
