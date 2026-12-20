---
id: FEAT-2026-12-20-003
type: feature
title: "应用名菜单：聚焦应用的真实窗口/应用动作"
status: verified
priority: P1
area: "gnome-shell"
created: 2026-12-20
updated: 2026-12-20
adr_decision: linked
adr_refs: [ADR-0007]
commits: []
verified_at: 2026-12-20
---

# FEAT-2026-12-20-003: 应用名菜单：聚焦应用的真实窗口/应用动作

## 1. 目标与非目标

- **目标**：顶栏最左侧的应用名按钮（FEAT-2026-12-18-005）点击后不再只是不可交互的占位，而是打开一个**真实可用的应用菜单**：用 Shell/Mutter 公开 API（`Shell.WindowTracker`、`Shell.App`、`Meta.Window`、`Main.activateWindow`、`global.display`）对当前聚焦应用/窗口提供真实动作——新建窗口、窗口列表切换、最小化、最大化/还原、关闭窗口、退出应用——对不导出 `org.gtk.Menus` 的现代应用（libadwaita / headerbar / Qt / Electron 等）同样可用。
- **非目标（明确不做）**：
  - 不伪造 `文件 / 编辑 / 视图` 等应用菜单项；这些仍只来自 [FEAT-2026-12-18-007](FEAT-2026-12-18-007-global-menu-bar.md) 的真实 `org.gtk.Menus` 导出。
  - 不提供通用的“关于 / 偏好设置 / 服务”等应用级自省项（没有跨工具包通用 API）。
  - 不修改应用、不修改 `gnome-shell`/`mutter`，不引入伴侣守护进程，不 monkeypatch Shell 私有方法；只使用公开扩展 API 与 actor 属性。
  - 不改动全局菜单（`macos-global-menu`）的菜单读取与显示逻辑；不改动顶栏其它区域（时钟、状态区）。
- **用户价值 / 成功指标**：对任意聚焦应用，点击顶栏应用名都能完成至少“退出应用”与“关闭窗口 / 最大化·还原 / 最小化”等真实操作；菜单项与实际能力一致（不可用的能力不出现）；窗口列表随窗口变化；操作真实生效（窗口状态/焦点变化可验证）；不导出菜单的应用也不再是“点了没反应”。

## 2. 入口与交互规范

> 菜单文案由 gettext 跟随系统语言（[FEAT-2026-12-20-005](FEAT-2026-12-20-005-system-language-localization.md)）：英文 msgid 为 `New Window` / `Windows` / `Minimize` / `Maximize` / `Restore` / `Close Window` / `Quit <app>` / `No active window`，zh_CN 显示“新建窗口 / 窗口 / 最小化 / 最大化 / 还原 / 关闭窗口 / 退出 <应用名> / 没有活动窗口”；下文用中文语义描述。

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 聚焦任意应用窗口后点击顶栏最左应用名 | 打开应用菜单，内容按能力动态生成：`新建窗口`（仅 `app.can_open_new_window()`）、`窗口` 子菜单（任务窗口 >1 时，列出各窗口标题并对当前窗口标圆点）、分隔线、`最小化`（`window.can_minimize()` 且未最小化）、`最大化`/`还原`（`window.can_maximize()`，按 `is_maximized()` 切换文字）、`关闭窗口`（`window.can_close()`）、分隔线、`退出 <应用名>`（`app.request_quit`） | 每项只在能力可用时出现；不显示 `文件 / 编辑` 等伪造菜单项；菜单每次打开时重建（列表/状态最新） |
| 无聚焦窗口 | 桌面（无聚焦窗口）时点击应用名 | 应用名仍显示“桌面”；菜单只显示一个不可交互的 `没有活动窗口` 项 | 不崩溃、不显示空菜单 |
| 悬停 / 按下 / 禁用 | 悬停/按下菜单项 | 沿用原生 `PopupMenu` 悬停/激活反馈与主题 token；不可交互项（仅空态文案）灰显 | 不新增自定义 hover 动画；不出现可点击但无动作的项 |
| 键盘操作 | GNOME 50 原生键盘入口：Ctrl+Alt+Tab 呼出焦点组切换器（默认高亮 `Top Bar`）→ Enter 聚焦顶栏首个按钮（应用名）；焦点在应用名按钮时按 Enter/Space 打开菜单；菜单内 ↑/↓ 移动、→ 打开子菜单、← 返回、Enter 激活、Esc 关闭 | 键盘焦点项以 accent 高亮显示（`app-menu-keyboard-focus.png`）；Ctrl+Alt+Tab→Top Bar 取消窗口输入焦点后，应用名与菜单沿用最后仍然存在的聚焦应用/窗口；Esc 关闭菜单并把焦点还给应用名按钮，再按一次 Esc 回到原窗口（GNOME 原生面板 Escape 行为）；激活窗口动作后焦点在应用名按钮，Esc 回到窗口；子菜单键盘可达 | 不新增/占用全局快捷键；不引入 Tab 焦点陷阱；不 monkeypatch 原生面板键盘行为 |
| 触控 / 指针 | 点击应用名打开，点击菜单项激活；点击外部关闭 | 单击打开/激活/关闭；子菜单可展开 | 菜单项行高 ≥ 28px，命中区不重叠 |
| 空态 / 加载 / 错误 / 边界 | 单窗口应用；多窗口（含最小化/其它工作区）；全屏或不可最大化/不可关闭窗口；应用退出或窗口在菜单打开期间消失；`can_open_new_window()` 为 false | 单窗口不显示 `窗口` 子菜单；多窗口列出全部任务窗口（过滤 `skip_taskbar`），点击经 `Main.activateWindow` 激活/取消最小化/切换工作区；能力不足的项隐藏；菜单打开期间焦点/窗口变化时即时重建或关闭；异常被捕获并写入 debug 日志，不冒泡到 Shell | 不出现空白菜单；任何 API 抛错都降级为隐藏该项或保留占位，不阻断 Shell |
| 辅助功能 | 读屏、高对比度、减少动画 | 菜单项具备原生 `menuitem` 角色与文本可访问名（`退出 <应用名>` 含应用名；当前窗口圆点仅作视觉辅助）；应用名按钮可访问名保持应用名 | 不依赖颜色单独传达当前窗口/可用状态；高对比度与缩放沿用 Shell 原生 popup 行为 |

- 状态定义与转移：应用菜单状态 = 关闭 ↔ 打开（`open-state-changed`）；每次打开（`true`）时同步执行重建（`removeAll` + 按当前 `focus_app`/`focus_window` 生成）；聚焦应用/窗口变化（`notify::focus-app`、`notify::focus-window`）或键盘焦点进出面板（`stage notify::key-focus`）时更新应用名，若菜单正打开则重建；焦点变化后约 100ms 再重建一次，以移除刚关闭窗口残留的动作项（应用窗口列表略晚于 focus 信号更新）；菜单项获得键盘焦点本身不触发重建（避免销毁当前焦点项）。
- 输入校验与失败提示：所有 Shell/Mutter API 调用经内部 `_safe()` 包裹，异常仅写 `console.debug('macos-top-bar: …')`；无聚焦应用/窗口显示“桌面”与禁用项 `没有活动窗口`；菜单项集合为空时回退为禁用的应用名项，保证菜单非空。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 与全局菜单弹层同一几何语言（`DESIGN.md` §5 / v1.3）：外框圆角 16px、内边距 10px、项间距 2px；菜单项高 28px、左右内边距 10px、圆角 6px；分隔线 1px、左右内缩 10px、上下 6px（块高 13px）；外框与项同心（10 + 6 = 16） |
| 字体 / 字重 / 层级 | 菜单项文字沿用 popup 菜单字体（13px 常规）；`退出 <应用名>` 同字号；标题不另加粗 |
| 颜色 / 主题 token | 表面/边框/阴影/文字/分隔线全部沿用 Shell popup 主题与 `macos-top-bar-appmenu` 规则（`st-mix` 派生的深 accent 悬停/选中底 + 白字）；不为应用菜单新增写死色值 |
| 图标 / 图片 / 资源 | 不新增图片资源；当前窗口圆点使用原生 `PopupMenu.Ornament.DOT`；子菜单箭头为原生 `PopupSubMenuMenuItem` 图标 |
| 明暗主题 / 高对比度 | 亮/暗主题自动跟随 Shell 主题；高对比度下沿用 Shell 高对比度 popup 样式，项文字与选中态可辨 |
| HiDPI / 缩放 | 100% / 200% 缩放下文字不截断（长窗口标题按 popup 原生省略/最大宽度处理），菜单不超出屏幕（原生 `BoxPointer` 定位/上翻） |
| 动画 / 时长 / 缓动 | 沿用原生 `PopupMenu` 展开/关闭动画；`enable-animations=false` / reduced-motion 时无强制动画 |
| 参考图 | `Features/assets/FEAT-2026-12-20-003/app-menu-open-light.png`、`app-menu-open-dark.png`、`app-menu-open-high-contrast.png`、`app-menu-open-2x.png`、`app-menu-light-submenu.png`、`app-menu-dark-submenu.png`、`app-menu-light-empty.png`、`app-menu-dark-empty.png`、`app-menu-keyboard-focus.png` |

- 与 GNOME HIG / libadwaita 的一致性说明：完全复用 GNOME Shell 原生 `PanelMenu.Button` + `PopupMenu`/`PopupSubMenuMenuItem` 的交互、键盘、无障碍与主题渲染，仅通过 `.macos-top-bar-appmenu` 套用与全局菜单一致的几何/配色规则（与 `macos-global-menu` 的 `.macos-global-menu-content` 对等）。

## 4. 验收标准

> 每条必须能独立判 pass/fail；完成后勾选并在第 7 节写证据位置。

- [x] **AC-1** Given 聚焦任意应用（含不导出 `org.gtk.Menus` 的 libadwaita/headerbar 应用） when 点击顶栏最左应用名 then 打开应用菜单，显示当前可用的真实动作（`新建窗口` 仅在 `can_open_new_window()` 时；`窗口` 子菜单仅在任务窗口 >1 时；`最小化` / `最大化` 或 `还原` / `关闭窗口` 按窗口能力出现；`退出 <应用名>`）；不出现 `文件/编辑` 等伪造应用菜单项。
- [x] **AC-2** Given 应用菜单已打开 when 点击 `最大化`/`还原`、`关闭窗口`、`最小化`、`退出 <应用名>` 或窗口列表项 then 真实状态变化：窗口最大化/还原（可观察到窗口状态）、窗口关闭、窗口最小化（失焦）、应用退出、窗口列表项激活并切换到对应窗口（含取消最小化/切换工作区）。
- [x] **AC-3** Given 键盘用户 when 用 Ctrl+Alt+Tab（Top Bar）→ Enter 聚焦应用名并按 Enter 打开菜单 then 可仅用键盘 ↓/↑/→/←/Enter/Esc 完成 打开→切换→子菜单→激活→关闭，键盘焦点项 accent 高亮可见；Esc 关闭菜单回到应用名按钮，再按一次 Esc 回到原窗口（GNOME 原生面板行为；激活动作后同样 Esc 回窗口）；未新增全局快捷键。
- [x] **AC-4** Given 无聚焦窗口、单窗口、多窗口、菜单打开期间窗口关闭/应用退出等边界 when 打开或操作菜单 then 分别显示禁用的 `没有活动窗口`、隐藏 `窗口` 子菜单、列表完整且当前窗口有圆点标记、菜单打开期间窗口关闭后不残留失效项（重建为 `没有活动窗口`）；无头会话 Shell 日志与 `journalctl` 无 `JS ERROR` 或扩展崩溃。
- [x] **AC-5** Given 读屏/高对比度/200% 缩放/长窗口标题 when 使用应用菜单 then AT-SPI 暴露具名 `menu item`（`New Window`/`Minimize`/`Maximize`/`Close Window`/`Quit <应用名>`，含应用名）与应用名按钮 `menu`；高对比度与 2x 文本缩放下无截断/溢出屏幕；明暗主题的默认菜单、子菜单、禁用空态截图齐全。
- [x] **AC-6** Given 禁用 `macos-top-bar` 扩展或卸载 `macos-ui-shell` when 重新登录 then 应用名与应用菜单消失、顶栏恢复 GNOME 默认布局（Activities 按钮恢复）；对导出 `org.gtk.Menus` 的应用，全局菜单标题与动作仍按 FEAT-2026-12-18-007 工作，无回归。

## 5. 涉及面

- 组件 / 文件：
  - `packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/extension.js`（`AppNameIndicator._rebuildMenu`、focus/window 监听、`open-state-changed` 重建）
  - `packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/stylesheet.css`（`.macos-top-bar-appmenu` 几何/状态规则）
  - `packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/metadata.json`（version 1 → 2 → 4，描述）
  - `packaging/macos-ui-shell/debian/changelog`（0.11.0、0.13.0）
- 依赖 / 前置 Feature：[FEAT-2026-12-18-005](FEAT-2026-12-18-005-macos-top-bar-layout.md)（顶栏应用名按钮）、[FEAT-2026-12-18-007](FEAT-2026-12-18-007-global-menu-bar.md)（全局菜单真实导出边界不变）。
- 需要新增或更新的测试：`tests/window-controls/verify-app-menu.sh`（无头会话 + 测试 harness + `gnome-text-editor` + `menubar-test-app.py`：鼠标与键盘全流程、断言菜单项与无伪造项、最大化/还原、新建窗口、`窗口` 子菜单与窗口切换、最小化、退出应用、无聚焦窗口空态、全局菜单回归、菜单截图）；`tests/window-controls/verify-app-menu-states.sh` + `app-menu-states.py`（AT-SPI 角色/名称、菜单打开期间关窗重建、禁用/启用扩展回滚、暗色/高对比度/2x 文本缩放/子菜单/空态截图与几何）；`tests/window-controls/harness-extension/extension.js`（`DumpUi` 输出 `St.Label` 文本；`WindowState` 新增 `maximized`；`KeyDown`/`KeyUp`/`CloseFocus`/`FocusActor`/`PanelInfo`）。

## 6. ADR 判定

- 判定：`linked`
- 关联 ADR：[ADR-0007](../ADR/v2.0/ADR-0007-app-name-menu-real-window-app-actions.md)
- 需要 ADR 的原因：改变 [ADR-0001](../ADR/v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md) 的边界——原边界要求“不导出菜单的应用只保留应用名占位、不显示菜单”；本 Feature 为所有聚焦应用提供由 Shell/Mutter 公开 API 派生的真实应用/窗口动作菜单，需要长期记录“真实动作、不伪造 File/Edit 菜单、仅用公开 API、无守护进程/无补丁”的边界、代价与退出条件；按规则以 new major 基线 `v2.0` 替代 ADR-0001。

## 7. 验证证据

- 截图 / 录屏（`Features/assets/FEAT-2026-12-20-003/`）：
  - `app-menu-open-light.png` / `app-menu-open-dark.png`：1280×800 亮/暗主题默认菜单（`New Window` / 分隔线 / `Minimize` / `Maximize` / `Close Window` / 分隔线 / `Quit Text Editor`）
  - `app-menu-open-high-contrast.png`：高对比度（`high-contrast=true`）默认菜单
  - `app-menu-open-2x.png`：2560×1600 + `text-scaling-factor=2.0`（200% 文本缩放替代）默认菜单，弹层 (48,28,440,246) 位于屏内
  - `app-menu-light-submenu.png` / `app-menu-dark-submenu.png`：双窗口时展开 `Windows` 子菜单，列出两个窗口标题，当前窗口带圆点
  - `app-menu-light-empty.png` / `app-menu-dark-empty.png`：无聚焦窗口时禁用项 `No active window`
  - `app-menu-keyboard-focus.png`：键盘 ↓ 导航到 `Windows` 项时的 accent 焦点高亮
- 测试命令与结果（目标机 Ubuntu 26.04.1 / GNOME Shell 50.1，无头 1280×800 / 2560×1600，经 SSH 在 `/home/lyobin/macos-ui-work` 执行，`LANG=en_US.UTF-8`；zh_CN 文案由 `verify-app-menu.sh` 的系统语言感知覆盖）：

```text
bash tests/window-controls/verify-app-menu.sh
# SUMMARY: 45 passed, 0 failed；日志 Features/assets/FEAT-2026-12-20-003/verify-app-menu.log
# 鼠标：菜单项与无伪造 File/Edit、最大化↔还原、新建窗口、窗口列表切换、最小化转移焦点、退出应用、无聚焦空态、全局菜单回归（File/Edit/View 共存）
# 键盘：Ctrl+Alt+Tab→Top Bar→Enter 聚焦应用名并保持应用上下文；Return 打开菜单；↓/↑ 导航（New Window / Windows / Minimize / Maximize）；→ 展开 Windows 子菜单并聚焦窗口项；← 返回；Esc 关闭回应用名按钮；再 Esc 回窗口；↓×4 到 Maximize 后 Enter 真实最大化；焦点项截图

bash tests/window-controls/verify-app-menu-states.sh
# 6 个阶段全部 rc=0；SUMMARY 合计 62 passed, 0 failed（lifecycle 15 / dark 5 / high-contrast 5 / 2x 5 / submenu-light 13 / submenu-dark 13；含 6 条 gs-*.log 无 JS ERROR）
# 日志 Features/assets/FEAT-2026-12-20-003/verify-app-menu-states.log
# lifecycle：AT-SPI（gnome-shell）暴露 menu item：New Window / Minimize / Maximize / Close Window / Quit Text Editor，按钮为 menu “Text Editor”；菜单打开时外部关闭窗口后可见项重建为 No active window；DisableExtension → 应用名按钮消失且 Activities 恢复可见；EnableExtension → 应用名按钮恢复且 Activities 再次隐藏
# theme：亮/暗/高对比度/2x 菜单项可见，弹层几何 (48,28,220,206) 均在 1280×800 屏内，2x 为 (48,28,440,246) 位于 2560×1600 屏内
# submenu/empty：双窗口子菜单列出两个窗口标题；退出应用后空态禁用项 No active window 可见
# 语法检查：node --check extension.js / harness extension.js 通过
```

- 实现说明：`macos-top-bar` 的 `AppNameIndicator` 在 `open-state-changed` 打开时调用 `_rebuildMenu()`，按 `_context()` 解析当前应用/窗口（正常取 `Shell.WindowTracker.focus_app` / `global.display.focus_window`；当键盘焦点在顶栏/菜单中、窗口输入焦点被取消时回退到仍有窗口的最后聚焦应用/窗口）动态生成菜单：`app.can_open_new_window()` → `app.open_new_window(-1)`；`app.get_windows()` 过滤 `skip_taskbar`，>1 时生成 `Windows` `PopupSubMenuMenuItem`（当前窗口 `PopupMenu.Ornament.DOT`，激活经 `Main.activateWindow(win)`）；`window.can_minimize()` → `window.minimize()`；`window.can_maximize()` → `is_maximized()` 决定 `Maximize`/`Restore` 与 `maximize()`/`unmaximize()`；`window.can_close()` → `window.delete(global.get_current_time())`；`app.request_quit()` → `Quit <app>`；每项设置 `accessible_name`，无聚焦时显示禁用的 `No active window`。`notify::focus-app` / `notify::focus-window` 与 `stage notify::key-focus` 更新名称；菜单打开时焦点变化立即重建并在 100ms 后再次重建（清除已关闭窗口的残留项）；菜单项自身获得焦点不触发重建。已移除原不可交互占位项。
- 辅助功能验证：AT-SPI 树中应用名按钮为 `menu`（名称=应用名），菜单项为具名 `menu item`（含 `Quit <应用名>`）。
- 验证人 / 日期：2026-12-20，目标机 Ubuntu 26.04.1 / GNOME Shell 50.1（SSH 无头会话）；`gnome-text-editor`（不导出菜单）+ `menubar-test-app.py`（导出 `org.gtk.Menus`）。

> **2026-12-20 本地化/响应式更新**：应用名菜单动作标签已由 [FEAT-2026-12-20-005](FEAT-2026-12-20-005-system-language-localization.md) 改为跟随系统语言（en_US English / zh_CN 中文），不再写死中文；顶栏应用名在窄逻辑视口按 [FEAT-2026-12-20-004](FEAT-2026-12-20-004-common-display-compatibility.md) 的 `min(240px,max(96px,16vw))` 响应式上限截断。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → proposed | 创建：用户反馈“顶栏最左应用名点击只有占位，没有实际用途”，要求其真实可用；起草目标、交互/视觉规范与验收标准；ADR 判定待做 |
| 2026-12-20 | proposed → accepted | ADR 判定：改变 ADR-0001 边界（不导出菜单应用不再只有应用名占位），需要新 ADR 并升 major 基线；写入 `ADR/v2.0/ADR-0007-app-name-menu-real-window-app-actions.md`，`adr_decision: linked`、`adr_refs: [ADR-0007]` |
| 2026-12-20 | accepted → implemented | 实现 `macos-top-bar` 应用名菜单（新建窗口/窗口列表/最小化/最大化·还原/关闭窗口/退出应用，按能力动态生成，`open-state-changed` 重建）；样式 `.macos-top-bar-appmenu` 对齐全局菜单几何；metadata version 2、changelog 0.11.0；新增 `tests/window-controls/verify-app-menu.sh` 与 harness `DumpUi` 文本/`WindowState.maximized`；`node --check` 通过；目标机未运行测试，状态 `implemented`，AC 待验证；证据位置：`tests/window-controls/verify-app-menu.sh`（待目标机运行，预期输出 `out-host/app-menu-verify.log`）、本文件 §7 |
| 2026-12-20 | implemented（目标机无头验证：AC-1/AC-2 通过） | 经 SSH 在 Ubuntu 26.04.1 / GNOME Shell 50.1 执行 `tests/window-controls/verify-app-menu.sh`：33 passed / 0 failed（菜单项与无伪造 File/Edit、最大化↔还原、新建窗口、窗口列表切换、最小化转移焦点、退出应用、无聚焦窗口空态、全局菜单回归）；截图 `Features/assets/FEAT-2026-12-20-003/app-menu-open-light.png`、日志 `Features/assets/FEAT-2026-12-20-003/verify-app-menu.log`；AC-3/4/5/6 剩余项待补，状态保持 `implemented` |
| 2026-12-20 | implemented（应用名菜单文案跟随系统语言） | 应用名菜单全部动作/空态文案改为 `Extension.initTranslations()/gettext()`（英文源 msgid + zh_CN catalog，FEAT-2026-12-20-005）；`verify-app-menu.sh` 改为系统语言感知（en_US 33/33 PASS、zh_CN 33/33 PASS，`Features/assets/FEAT-2026-12-20-005/app-menu-verify-{en,zh}.log`）；顶栏应用名响应式宽度见 FEAT-2026-12-20-004 |
| 2026-12-20 | implemented（补齐 AC-3/4/5/6 的键盘、无障碍、边界与回滚验证） | 目标机发现并修复：① GNOME 50 键盘聚焦顶栏（Ctrl+Alt+Tab→Top Bar→Enter）会取消窗口输入焦点使 `focus_app` 为空——面板/菜单持有键盘焦点时回退到最后仍有窗口的聚焦应用/窗口（`stage notify::key-focus`），并仅在焦点进出面板时更新标签、不为菜单项获得焦点而重建；② 菜单打开时窗口关闭，应用窗口列表略晚更新会残留旧项——焦点变化后 100ms 再重建一次（清除失效项，重建为 `No active window`）；③ 所有菜单项/子菜单/空态项设置 `accessible_name`，AT-SPI 暴露具名 `menu item`；④ 规范落定：键盘入口为 GNOME 原生 Ctrl+Alt+Tab→Top Bar，Esc 先回应用名按钮、再 Esc 回窗口（原生面板行为，不 monkeypatch）。测试：`verify-app-menu.sh` 45 PASS/0 FAIL（含键盘全流程与焦点高亮截图）；新增 `verify-app-menu-states.sh` + `app-menu-states.py` 62 PASS/0 FAIL（AT-SPI、关窗重建、禁用/启用回滚、暗色/高对比度/2x/子菜单/空态截图与几何）；证据 `Features/assets/FEAT-2026-12-20-003/`；metadata version 4、changelog 0.13.0 |
| 2026-12-20 | implemented → verified | AC-1..AC-6 全部通过：`verify-app-menu.sh` 45/45、`verify-app-menu-states.sh` 62/0，目标机无头会话日志无 JS ERROR；截图/日志见 §7 与 `Features/assets/FEAT-2026-12-20-003/`；`verified_at: 2026-12-20`。残留说明：AC-6 以禁用/启用扩展验证回滚（未执行 apt 卸载），AC-5 以 2560×1600 + `text-scaling-factor=2.0` 作为 200% 文本缩放替代方案（与既有 `capture-states.sh` 口径一致） |
