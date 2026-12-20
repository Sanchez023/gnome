---
id: ADR-0007
type: adr
title: "应用名菜单提供基于 Shell/Mutter 公开 API 的真实应用/窗口动作，全局菜单仍只读 org.gtk.Menus"
status: accepted
version: v2.0
date: 2026-12-20
updated: 2026-12-20
triggers: [FEAT-2026-12-20-003, FEAT-2026-12-18-007]
supersedes: [ADR-0001]
superseded_by: null
revisit_after: 2027-06-20
review_when:
  - "升级到 GNOME 51 / 52 时"
  - "GNOME Shell 重构面板按钮 / PopupMenu / 菜单项 API 时"
  - "GNOME Shell 或 GTK 改变 org.gtk.Menus / org.gtk.Actions 导出或消费方式时"
  - "上游原生提供全局菜单栏或应用菜单时"
---

# ADR-0007: 应用名菜单提供基于 Shell/Mutter 公开 API 的真实应用/窗口动作，全局菜单仍只读 org.gtk.Menus

> **一句话结论**：为了让 FEAT-2026-12-20-003 在 Ubuntu 26.04（GNOME 50.1）成立，我们在 `macos-top-bar` 的应用名按钮上提供由 Shell/Mutter 公开 API 生成的真实应用/窗口动作菜单（新建窗口、窗口列表、最小化、最大化/还原、关闭窗口、退出应用），同时保留 `macos-global-menu` 只读 `org.gtk.Menus` 的全局菜单；边界是只用公开 API 与真实动作、不合成 `文件/编辑` 等假菜单、无伴侣进程、不改 gnome-shell/mutter；代价是通用应用级能力有限（无通用关于/偏好设置）且菜单项随窗口状态动态变化；当上游原生提供应用菜单或相关 API 变化时重审/移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-20-003](../../Features/FEAT-2026-12-20-003-app-name-menu-real-actions.md)：要求顶栏应用名按钮打开真实可用的应用/窗口动作菜单，对不导出菜单的应用也同样有效。
- [FEAT-2026-12-18-007](../../Features/FEAT-2026-12-18-007-global-menu-bar.md)：保留“全局菜单只读真实 `org.gtk.Menus` 导出、不合成假菜单”的约束。

## 2. 背景与约束（Context）

- 目标 GNOME / Shell / Mutter 版本（含基线）：Ubuntu 26.04 LTS / GNOME Shell 50.1 / Mutter 18 / libshell-18（Wayland-only）。
- 上游现有行为或限制：GNOME Shell 48–51 不消费 `org.gtk.Menus`；多数现代应用（libadwaita/headerbar、Qt、Electron、Firefox/Chromium）不导出可用菜单栏。原 [ADR-0001](../v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md) 规定这些应用“只保留应用名占位、不显示菜单”，导致应用名按钮点击后只有不可交互的占位项，实际无用（用户反馈）。
- 为什么配置、扩展或上游原生路径不能满足：GSettings/主题无法提供应用动作；Shell 公开的 `Shell.WindowTracker`、`Shell.App`、`Meta.Window`、`Main.activateWindow` 足以生成真实的窗口/应用动作，但上游没有把这类动作挂到顶栏应用名的入口。
- 必须保持的约束（兼容、性能、安全、无障碍、用户体验）：
  - 只使用公开扩展 API 与 actor 属性；不 monkeypatch Shell 私有方法，不改 gnome-shell/mutter 包；
  - 只呈现真实动作，不伪造 `文件/编辑/视图` 等待映射的菜单项；
  - 不引入常驻进程；所有 Shell/Mutter 调用同步且廉价，异常不冒泡到 Shell；
  - 保持原生 `PopupMenu` 的键盘、焦点、读屏与主题行为；菜单几何与 `DESIGN.md` §5 一致。

## 3. 决策（Decision）

- **决定做什么**：在 `macos-top-bar@macos-ui.local` 的 `AppNameIndicator` 中移除不可交互占位，改为在菜单每次打开（`open-state-changed`）时根据 `Shell.WindowTracker.focus_app` 与 `global.display.focus_window` 重建应用菜单：
  - `新建窗口`：仅 `app.can_open_new_window()` 为真 → `app.open_new_window(-1)`；
  - `窗口` 子菜单：`app.get_windows()` 过滤 `!skip_taskbar` 后任务窗口 >1 时出现，列出窗口标题（空标题回退应用名），当前窗口用 `PopupMenu.Ornament.DOT`，点击经 `Main.activateWindow(win)` 激活/取消最小化/切换工作区；
  - `最小化`：`window.can_minimize()` 且未最小化 → `window.minimize()`；
  - `最大化`/`还原`：`window.can_maximize()`，按 `window.is_maximized()` 切换文字与 `maximize()`/`unmaximize()`；
  - `关闭窗口`：`window.can_close()` → `window.delete(global.get_current_time())`；
  - `退出 <应用名>`：`app.request_quit()`；
  - 无聚焦应用/窗口时仅显示禁用项 `没有活动窗口`；菜单项为空时回退为禁用的应用名项。
  同时保留 `macos-global-menu@macos-ui.local` 原封不动：继续只读真实 `org.gtk.Menus` / `org.gtk.Actions` 并在应用名右侧显示顶级菜单，不合成假菜单。
- **落点层级**：`GNOME Shell`（扩展 `macos-top-bar` 的既有按钮；不改上游源码，不打补丁）
- **对外可观察行为**：聚焦任意应用后点击顶栏最左应用名，展开真实应用/窗口动作菜单；菜单项随聚焦应用/窗口能力动态出现；操作真实改变窗口/应用状态；不导出菜单的应用不再只有占位；导出菜单的 GTK 应用仍在应用名右侧显示真实顶级菜单。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/`（`extension.js`、`stylesheet.css`、`metadata.json`）；`packaging/macos-ui-shell/debian/changelog`；`tests/window-controls/verify-app-menu.sh` 与测试 harness `tests/window-controls/harness-extension/extension.js`（仅测试用）；`macos-global-menu@macos-ui.local/` 仅在复审确有必要时触碰（本次不改） |
| 明确不修改、不承诺的部分 | 不修改 gnome-shell / mutter / GTK / 应用；不伪造 `文件/编辑/列表` 等应用菜单项，不伪造应用动作；不提供通用“关于/偏好设置/服务”；不承诺 Qt/Electron/沙盒应用的私有菜单导出；不保证覆盖 Shell 自身/特殊窗口的全部能力（能力位为假时该项不出现） |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | 公开扩展 API（`Extension`）、`PanelMenu.Button`、`PopupMenu`（`PopupMenuItem`、`PopupSubMenuMenuItem`、`PopupSeparatorMenuItem`、`Ornament.DOT`）、`Shell.WindowTracker`（`focus_app`、`notify::focus-app`）、`Shell.App`（`get_name`、`get_windows`、`can_open_new_window`、`open_new_window`、`request_quit`）、`Meta.Window`（`get_title`、`skip_taskbar`、`can_minimize`、`is_minimized`、`minimize`、`can_maximize`、`is_maximized`、`maximize`、`unmaximize`、`can_close`、`delete`）、`global.display.focus_window` / `notify::focus-window`、`Main.activateWindow`、`popup-menu` 的 `open-state-changed`；以及 `macos-global-menu` 原有的 `org.gtk.Menus` / `org.gtk.Actions` 公开 D-Bus 协议 |
| 补丁规模与侵入性 | 小（纯扩展，无上游补丁） |
| 与上游最可能冲突的位置 | GNOME Shell 51+ 的 `PanelMenu`/`PopupMenu` 结构或 `Shell.App`/`Meta.Window` 方法签名变化；`open-state-changed` 行为变化 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：无（GNOME 上游未计划全局菜单栏或顶栏应用菜单）。
- **可删除本改动的前提（满足任一）**：
  - 上游 GNOME Shell 原生提供全局菜单/应用菜单或顶栏应用动作入口，并进入目标 Ubuntu 版本；
  - `Shell.App`/`Meta.Window`/`PopupMenu` 相关公开 API 在目标版本失效或被移除且无等价替代；
  - 触发源 FEAT-2026-12-20-003（或 FEAT-2026-12-18-007）被废弃。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-20）
- **提前触发复审的条件**：升级到 GNOME 51/52；GNOME Shell 面板按钮/菜单内部或 `Shell.App`/`Meta.Window` API 变更；GTK 菜单导出接口变更；出现安全或无障碍问题
- **移除时要同步回滚的测试 / 配置 / 文档**：删除 `macos-top-bar` 中 `_rebuildMenu` 及 `.macos-top-bar-appmenu` 样式、恢复不可交互占位或按新决策处理；删除 `tests/window-controls/verify-app-menu.sh` 与 harness 新增字段（如不再需要）；在 FEAT-2026-12-20-003 记录结论；同步 `macos-global-menu` 时按其原边界回退

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：无上游补丁 rebase；但每个 GNOME 大版本需重测 `Shell.App`/`Meta.Window`/`PopupMenu` 公开 API 与 `open-state-changed` 行为（Ubuntu 26.10 / GNOME 51 需 `"51"` 构建）。
- **行为漂移 / 兼容风险**：不同应用的 `can_open_new_window`/`can_maximize`/`can_close` 结果与窗口列表内容不同，菜单项集合随应用变化（这是设计目标，但用户可能预期固定项）；`skip_taskbar` 过滤可能漏掉特殊窗口；菜单打开期间窗口关闭/退出若未及时重建可能短暂失效（下次打开重建）。
- **性能 / 安全 / 无障碍影响**：所有调用为本地同步 Shell/Mutter API，无 D-Bus 超时风险；菜单在打开的同一帧重建会增加少量布局；无障碍依赖原生 `PopupMenuItem` 角色/名称与 `accessible_name`；阅读器/高对比度/缩放需目标机验证。
- **测试与维护成本**：需要无头会话 + harness 模拟点击并按窗口状态断言；每项动作（新建窗口/窗口列表激活/退出）需要专门测试应用与人工复核。
- **不做的代价**：应用名按钮对大多数不导出菜单的应用继续是“点了没反应”的占位，违背 FEAT-2026-12-20-003 与用户预期，顶栏左侧只剩装饰价值。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 上游原生 / 上游补丁 | 上游无此计划；打进 gnome-shell 包成本高、SRU 需持续重基 | 上游合入应用菜单/应用动作入口或明确接收下游补丁 |
| 应用名只保留占位（原 ADR-0001 边界） | 对不导出菜单的应用完全无用，用户明确要求真实可用 | 若公开 API 在目标版本失效且无替代，回退为占位并登记 |
| 为不导出应用合成 `文件/编辑` 等假菜单 | 误导用户，无法真实映射应用动作；FEAT-007 非目标 | 不做 |
| 应用名菜单放独立扩展/伴侣进程 | 多一个进程/包，与顶栏按钮强耦合；当前能力足够在 `macos-top-bar` 内实现 | 若需跨进程同步或复杂菜单逻辑，再拆分 |
| 应用名点击触发窗口切换/最小化等单一动作 | 不符合 macOS 应用名语义，发现性差 | 不做 |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：应用名按钮对任何聚焦应用都真实可用，不依赖应用是否导出 `org.gtk.Menus`；保留全局菜单只读真实导出的边界；无守护进程、无上游补丁、可随扩展卸载。
- **负面结果 / 已接受的取舍**：没有通用的“关于/偏好设置/服务”等应用级自省项；菜单项随窗口状态动态变化；菜单打开时依赖焦点应用/窗口仍存在；需要随 GNOME 版本复测公开 API。
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归测试：`tests/window-controls/verify-app-menu.sh`（应用名菜单项、无假菜单、最大化/还原、关闭窗口）；`tests/system-shell-package/verify-install.sh`（包/扩展文件与启用检查）
  - 功能验收：见 FEAT-2026-12-20-003 的 AC-1..AC-6；FEAT-2026-12-18-007 既有验收保持不变

## 9. 版本与来源

- 首次进入基线：[v2.0 基线清单](./README.md)
- 替代旧 ADR：[ADR-0001](../v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md)（旧 ADR frontmatter 已改 `status: superseded`、`superseded_by: ADR-0007`，正文冻结）
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
