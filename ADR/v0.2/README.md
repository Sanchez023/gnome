# ADR 决策基线 v0.2

| 项 | 值 |
|---|---|
| 版本 | `v0.2` |
| 上一基线 | [`v0.1`](../v0.1/README.md) |
| 冻结日期 | 2026-12-18 |
| 变更级别 | `minor` |
| 本版触发源（可选） | `FEAT-2026-12-18-009`、`FEAT-2026-12-18-011` |

## 1. 生效决策

| ADR | 主题 | 状态 | 触发源 | 记录位置 |
|---|---|---|---|---|
| ADR-0001 | 全局菜单栏采用 Shell 扩展读取 org.gtk.Menus，不合成假菜单 | `accepted` | FEAT-2026-12-18-007 | [`v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md`](../v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md) |
| ADR-0002 | 魔术灯最小化以 Shell 扩展 monkeypatch 实现，不打 Shell 包补丁 | `accepted` | FEAT-2026-12-18-008 | [`v0.1/ADR-0002-magic-lamp-minimize-extension-monkeypatch.md`](../v0.1/ADR-0002-magic-lamp-minimize-extension-monkeypatch.md) |
| ADR-0003 | 触控板手势采用 Shell 扩展拦截原始 Clutter 触控板事件并区分 3 指/4 指 | `accepted` | FEAT-2026-12-18-009 | [`v0.2/ADR-0003-trackpad-gestures-extension-capture.md`](./ADR-0003-trackpad-gestures-extension-capture.md) |
| ADR-0004 | L2 下游补丁通道独立版本源、无 epoch、SRU 自动让位与重建 | `accepted` | FEAT-2026-12-18-011 | [`v0.2/ADR-0004-patch-channel-versioning-sru-policy.md`](./ADR-0004-patch-channel-versioning-sru-policy.md) |

## 2. 本版变更

- **新增**：ADR-0003 — 触控板手势扩展的原始事件拦截边界、私有 SwipeTracker 耦合与退出条件；ADR-0004 — L2 补丁通道的无 epoch 版本策略、SRU 自动让位与重建审计
- **替代 / 废弃**：无
- **修改边界（major 必填，minor 写“无”）**：无（v0.1 的 ADR-0001/0002 边界不变）
- **升版原因**：新增 2 条不推翻旧边界的决策，按规则 minor +1

## 3. 已退出基线

| ADR | 主题 | 原状态 | 退出原因 | 后续 / 替代者 |
|---|---|---|---|---|
| 无 | — | — | — | — |

## 4. 复审提醒

- `2027-06-18`：复审 ADR-0003 — GNOME 51/52 手势事件/SwipeTracker 结构变化与真实触控板验证结果
- `2027-06-18`：复审 ADR-0004 — 补丁通道是否已有具体补丁、版本策略与 SRU 重建流程是否仍成立
- 条件触发：升级 GNOME 51/52；GNOME Shell 重构的手势/WindowManager 内部（适用于 ADR-0002/0003）；合入第一条具体 L2 补丁前（ADR-0004）；出现必须用 epoch 解决的问题前（先重审 ADR-0004）；上游原生提供全局菜单、genie 或手势映射 API

## 5. 本版说明

- 与上一版相比的口径变化（若没有就写“无”）：无
- 已知风险或待观察项：
  - ADR-0003：无头环境无法合成真实触控板手势；私有 `SwipeTracker` 字段在 GNOME 51/52 可能重构；需真机手工验证双触发、跟手、取消回弹
  - ADR-0004：无 epoch 策略下 Ubuntu SRU 会暂时顶掉补丁（安全更新优先），依赖监测告警与重建；具体补丁需各自 Feature+ADR
