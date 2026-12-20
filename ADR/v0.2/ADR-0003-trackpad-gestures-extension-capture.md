---
id: ADR-0003
type: adr
title: "触控板手势采用 Shell 扩展拦截原始 Clutter 触控板事件并区分 3 指/4 指"
status: accepted
version: v0.2
date: 2026-12-18
updated: 2026-12-18
triggers: [FEAT-2026-12-18-009]
supersedes: []
superseded_by: null
revisit_after: 2027-06-18
review_when:
  - "升级到 GNOME 51 / 52 时"
  - "GNOME Shell 重构 SwipeTracker / Clutter 手势处理时"
  - "上游提供可配置的触控板手势映射设置时"
---

# ADR-0003: 触控板手势采用 Shell 扩展拦截原始 Clutter 触控板事件并区分 3 指/4 指

> **一句话结论**：为了让 FEAT-2026-12-18-009（区分 3 指/4 指并映射到 macOS 惯用手势）成立，我们选择在 Shell 扩展内拦截原始 Clutter 触控板事件、跳过/接管 GNOME 私有 SwipeTracker 状态机并用 Clutter 手势/动作驱动 Overview/工作区/应用网格；边界是只改扩展、仅处理触控板、2 指事件透传、不改 Mutter/Shell 包；代价是依赖私有状态机与事件语义、需每个 GNOME 版本重测；当上游提供手势配置 API 或事件模型重构导致失效时重审/移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-18-009](../../Features/FEAT-2026-12-18-009-trackpad-gestures.md)：要求区分 3 指与 4 指手势且不双触发，4 指捏合打开应用网格、3 指保持 Overview/工作区，键盘替代入口保持可用。

## 2. 背景与约束（Context）

- 目标基线：Ubuntu 26.04 LTS / GNOME Shell 50.1（Wayland-only）。
- 上游限制：GNOME 48–51 的触控板手势状态机写死在 `js/ui/swipeTracker.js`：`GESTURE_FINGER_COUNT = 3` 且 `<3` 指才透传，因此 3 指与 4 指滑动都会命中同一 SwipeTracker；`gsettings-desktop-schemas` 与 Shell/Mutter 没有任何手势动作映射键；Mutter 50 已把 touchpad swipe/pinch/hold 事件传给 Shell，但 Shell 核心没有 pinch/hold 消费者。
- 为什么配置/扩展原生路径不足：没有 GSettings 键或公开扩展点来按手指数分流手势，扩展只能从捕获阶段读取 `Clutter.EventType.TOUCHPAD_*` 事件或触碰私有 `SwipeTracker` 字段来避免双触发。
- 约束：不修改 gnome-shell/mutter 源码或包；2 指滚动/缩放必须透传给应用；手势不是任何功能的唯一入口（键盘快捷键保留）；异常事件序列必须安全忽略；无触控板设备时不得报错或产生日志噪音。

## 3. 决策（Decision）

- **决定做什么**：新增系统扩展 `macos-gestures@macos-ui.local`（由 `macos-ui-shell` 包安装），在捕获阶段监听 `global.stage` 的 `captured-event`/`event::touchpad` 原始事件，利用 `get_touchpad_gesture_finger_count()` 区分 3 指与 4 指：
  - 3 指上下：Overview 显隐（保持 GNOME 原生语义）；3 指左右：工作区切换（保持原生）；
  - 4 指捏合（pinch in）：打开 Overview 并进入应用网格（App Grid，作为 Launchpad 近似）；4 指张开（pinch out）：退出应用网格回到 Overview/窗口；
  - 4 指事件在捕获阶段被消费，避免同时命中 Shell 的 `SwipeTracker`；必要时通过已记录的私有字段（`Main.overview._swipeTracker`、`Main.wm._workspaceAnimation._swipeTracker`、`Main.overview._overview.controls._workspacesDisplay._swipeTracker`）暂时禁用原生 tracker，手势结束/取消时恢复；
  - 仅处理触控板设备；2 指及以下事件 `EVENT_PROPAGATE` 透传；无触控板时扩展不注册有效监听/不输出日志；
  - 检测 Shell 版本/接口存在性失败时跳过手势接管并记录 `console.debug`，不破坏原生手势。
- **落点层级**：`GNOME Shell`（扩展；不改上游源码，不打补丁）
- **对外可观察行为**：触控板 3 指上下/左右与 GNOME 默认一致；4 指捏合进应用网格、张开退出；4 指手势不与 3 指动作双触发；禁止扩展后所有原生手势完全恢复。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-shell/src/extensions/macos-gestures@macos-ui.local/`（新增扩展源码/metadata）；`packaging/macos-ui-shell` 打包清单与默认启用 override；`tests/` 验证脚本 |
| 明确不修改、不承诺的部分 | 不修改 gnome-shell / mutter 源码或包；不改变 `org.gnome.desktop.peripherals.touchpad` 既有键语义；不处理触屏手势、鼠标拖拽手势、2 指应用内手势；不映射手势为鼠标按键 |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | 事件：Clutter 触控板原始事件（`captured-event`/`event::touchpad`、`TOUCHPAD_SWIPE`/`TOUCHPAD_PINCH`、`get_touchpad_gesture_finger_count`/`get_gesture_phase`）；私有字段：`Main.overview._swipeTracker`、`Main.wm._workspaceAnimation._swipeTracker`、`Main.overview._overview.controls._workspacesDisplay._swipeTracker`（Shall 50.1 基线）；公开：`Main.overview.show/hide`、`Main.overview.showApps()`/ControlsState、`Shell.ActionMode` |
| 补丁规模与侵入性 | 中（扩展内事件拦截 + 私有字段协调；无上游补丁） |
| 与上游最可能冲突的位置 | GNOME Shell 51+ 手势 API（ClutterGesture 迁移、事件阶段/字段重命名）、`swipeTracker.js`/`workspaceAnimation.js` 内部结构、`overviewControls` 状态机 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：无（GNOME 上游未提供手势动作映射设置）。
- **可删除本改动的前提（满足任一）**：
  - 上游提供可配置的触控板手势映射 API 并进入目标 Ubuntu 版本；
  - GNOME Shell 事件/SwipeTracker 结构变化使拦截方案不可稳定实现（改评 L2 补丁或移除）；
  - 触发源 FEAT-2026-12-18-009 被废弃。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-18）
- **提前触发复审的条件**：升级到 GNOME 51/52；`swipeTracker.js`/`overviewControls.js`/`workspaceAnimation.js` 重构；出现双触发、手势卡死或输入被吞问题
- **移除时要同步回滚的测试 / 配置 / 文档**：移除扩展目录与 override 中的 uuid、删除 `tests/` 手势用例、在 FEAT-009 记录结论

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：无补丁包重建成本；每个 GNOME 大版本需复测原始事件字段与私有 tracker 路径（Ubuntu 26.10 / GNOME 51 需相应构建）。
- **行为漂移 / 兼容风险**：依赖私有字段与事件语义；GNOME 49 已替换旧 Clutter 手势动作类、52-dev 持续迁移到 ClutterGesture，拦截代码可能静默失效或误吞事件，必须做防御性检查与失败回退。
- **性能 / 安全 / 无障碍影响**：捕获阶段事件处理需轻量避免输入延迟；异常序列清理状态；键盘替代入口必须保留；安全模式下扩展不加载更安全。
- **测试与维护成本**：需要真实触控板设备验证跟手、阈值、取消回弹、双触发；无头环境难以合成真实触控板手势，需真机手工证据。
- **不做的代价**：Gnome 原生无法区分 3/4 指，无法提供 4 指捏合打开应用网格等 macOS 风格手势。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 仅 GSettings/配置 | 48–51 无手势动作键，无法实现 | 上游新增手势配置 schema 后 |
| 扩展拦截原始事件（本决策） | 依赖私有结构、无头难测 | 若扩展方案在目标版本无法稳定区分 4 指或导致双触发，考虑 L2 补丁（需 FEAT-011 通道与新 ADR） |
| L2 补丁 gnome-shell/mutter | 重建与 SRU 重基成本高；当前无必须证据 | 需要在 Mutter C 层改变手势识别时 |
| 只做 4 指捏合，不改 3 指 | 会与 Shell `GESTURE_FINGER_COUNT=3` 的 ≥3 指匹配冲突，仍可能双触发 | 上游允许扩展注册独立手势消费者时 |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：不修改 Shell 包即可区分 3/4 指并提供 4 指捏合应用网格；可禁用/卸载回退原生。
- **负面结果 / 已接受的取舍**：私有 API 依赖带来的版本维护成本；真实触控板质量依赖硬件与 libinput 事件。
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归测试：`tests/system-shell-package/verify-install.sh`（包/启用）+ `tests/` 下真机手势用例
  - 功能验收：见 FEAT-2026-12-18-009 的 AC-1..AC-6

## 9. 版本与来源

- 首次进入基线：[v0.2 基线清单](./README.md)
- 替代旧 ADR：`无`
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
