---
id: BUG-YYYY-MM-DD-001
type: bug
title: "<一句话症状>"
status: open
severity: S2
area: "<mutter | gnome-shell | 其它>"
created: YYYY-MM-DD
updated: YYYY-MM-DD
adr_decision: pending
adr_refs: []
environment: "<GNOME/Mutter 版本；会话类型；发行版/硬件>"
related_tests: []
commits: []
regression_of: null
duplicate_of: null
---

<!--
模板用法：复制到 Bugs/ 根目录，重命名为 BUG-YYYY-MM-DD-NNN-<slug>.md（单层，不建子目录）。
替换所有占位符与日期；收工前删除本注释。
状态图例：open 新登记 → in_progress 处理中 → fixed 已修复待验证 → verified 已验证；
          任意未验证状态 → wontfix 不修（正文写理由）/ duplicate 重复（填 duplicate_of）。
ADR 图例：pending 未判定（仅中途）→ no_adr 不需要（正文写理由）/ linked 已关联。
严重度图例：S1 会话不可用/数据丢失/安全；S2 主要功能不可用无绕过；S3 局部影响或有绕过；S4 外观或轻微。
-->

# BUG-YYYY-MM-DD-001: <一句话症状>

## 1. 失败场景

- **前置条件**：
- **触发步骤**：
  1.
  2.
- **预期结果**：
- **实际结果**：
- **复现频率 / 影响范围**：`总是 / 偶发（x/y）`；影响哪些用户与功能。
- **严重度理由**：为什么是 `S1 / S2 / S3 / S4`。

## 2. 环境

| 项 | 值 |
|---|---|
| GNOME / Shell / Mutter 版本 | |
| 发行版 / 内核 | |
| 会话类型 | `Wayland / X11` |
| 显示 / 缩放 / GPU | |
| 扩展或本地补丁 | |

## 3. 最小复现

> 只保留能触发失败的最少步骤；能脚本化就写命令，不能就写“无”。

1.
2.

```sh
# 可选：可执行的准备或验证命令
```

- 失败日志关键行：

```text
<粘贴关键行，不要贴整份日志>
```

## 4. 定位与范围

- 失败位置（组件 / 文件 / 符号）：
- 相关上游 issue / MR（如有）：
- 根因摘要（一句话；**长期取舍写到 ADR，不在这里展开**）：

## 5. 关联测试

| 测试 | 位置 | 覆盖的失败点 | 结果 |
|---|---|---|---|
| 回归测试 | `tests/...`（或写“暂无自动化测试”） | | `pass / fail / 待运行` |

- 若无法自动化：说明原因与替代验证方式：

## 6. ADR 判定

- 判定：`pending` / `no_adr` / `linked`
- 关联 ADR（仅 `linked` 时保留）：[ADR-0001](../ADR/v0.1/ADR-0001-<slug>.md)
- 若 `no_adr`，一句话理由（为什么不需要长期决策记录）：

## 7. 修复与验证

- 修复摘要：
- 验证命令与结果：

```text
<命令与关键输出；Bug 写清修复前失败、修复后通过>
```

- 修复前 / 修复后对比（日志、行为或截图路径）：
- 验证人 / 日期：

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| YYYY-MM-DD | → open | 创建；失败场景与最小复现已填 |
