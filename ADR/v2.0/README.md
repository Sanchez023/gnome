# ADR 决策基线 v2.0

| 项 | 值 |
|---|---|
| 版本 | `v2.0` |
| 上一基线 | [`v1.1`](../v1.1/README.md) |
| 冻结日期 | 2026-12-20 |
| 变更级别 | `major` |
| 本版触发源（可选） | `FEAT-2026-12-20-003`、`FEAT-2026-12-18-007` |

## 1. 生效决策

| ADR | 主题 | 状态 | 触发源 | 记录位置 |
|---|---|---|---|---|
| ADR-0003 | 触控板手势采用 Shell 扩展拦截原始 Clutter 触控板事件并区分 3 指/4 指 | `accepted` | FEAT-2026-12-18-009 | [`v0.2/ADR-0003-trackpad-gestures-extension-capture.md`](../v0.2/ADR-0003-trackpad-gestures-extension-capture.md) |
| ADR-0004 | L2 下游补丁通道独立版本源、无 epoch、SRU 自动让位与重建 | `accepted` | FEAT-2026-12-18-011 | [`v0.2/ADR-0004-patch-channel-versioning-sru-policy.md`](../v0.2/ADR-0004-patch-channel-versioning-sru-policy.md) |
| ADR-0005 | 最小化动效改用 Clutter.ShaderEffect 片段着色器并扩展 Genie/Scale/Suck 模式 | `accepted` | FEAT-2026-12-18-008 | [`v1.0/ADR-0005-minimize-effects-shader-effect.md`](../v1.0/ADR-0005-minimize-effects-shader-effect.md) |
| ADR-0006 | 远程/软件渲染会话中以 global.force_animations + easing 包装恢复 Shell 过渡 | `accepted` | FEAT-2026-12-20-002 | [`v1.1/ADR-0006-restore-animations-past-shell-inhibit.md`](../v1.1/ADR-0006-restore-animations-past-shell-inhibit.md) |
| ADR-0007 | 应用名菜单提供基于 Shell/Mutter 公开 API 的真实应用/窗口动作，全局菜单仍只读 org.gtk.Menus | `accepted` | FEAT-2026-12-20-003、FEAT-2026-12-18-007 | [`ADR-0007-app-name-menu-real-window-app-actions.md`](./ADR-0007-app-name-menu-real-window-app-actions.md) |

## 2. 本版变更

- **新增**：ADR-0007 — `macos-top-bar` 的应用名按钮改为真实应用/窗口动作菜单（新建窗口、窗口列表、最小化、最大化/还原、关闭窗口、退出应用，全部来自 `Shell.App`/`Meta.Window`/`Main.activateWindow` 公开 API，按能力动态生成）；`macos-global-menu` 继续只读 `org.gtk.Menus`，不合成假菜单。
- **替代 / 废弃**：ADR-0001 → [ADR-0007](./ADR-0007-app-name-menu-real-window-app-actions.md)（全局菜单读取 `org.gtk.Menus` 的核心决定被 ADR-0007 完整延续；被替代的是“不导出菜单的应用只保留不可点击的应用名占位”这一边界）。
- **修改边界（major 必填，minor 写“无”）**：改变原 ADR-0001 的边界——对不导出 `org.gtk.Menus` 的应用不再只有不可交互占位，应用名按钮打开由 Shell/Mutter 公开 API 派生的真实应用/窗口动作菜单；仍不伪造 `文件/编辑` 等应用菜单项、不引入伴侣进程、不修改 gnome-shell/mutter、不 monkeypatch 私有方法。`macos-global-menu@macos-ui.local` 本身不改。
- **升版原因**：替代 ADR-0001 且改变其“不导出应用仅保留应用名占位”的对外行为边界 → major（`v1.1 → v2.0`）。

## 3. 已退出基线

| ADR | 主题 | 原状态 | 退出原因 | 后续 / 替代者 |
|---|---|---|---|---|
| ADR-0002 | 魔术灯最小化以 Shell 扩展 monkeypatch 实现，不打 Shell 包补丁 | `superseded` | GNOME Shell 50.1 / Clutter 18 中 `Clutter.DeformEffect` 不绘制；同时扩展为 Genie/Scale/Suck 三模式 | [ADR-0005](../v1.0/ADR-0005-minimize-effects-shader-effect.md) |
| ADR-0001 | 全局菜单栏采用 Shell 扩展读取 org.gtk.Menus，不合成假菜单 | `superseded` | 用户反馈“应用名只有占位、点击无用”；边界改为应用名菜单提供真实应用/窗口动作（仍不合成假菜单、仍只读真实导出） | [ADR-0007](./ADR-0007-app-name-menu-real-window-app-actions.md) |

## 4. 复审提醒

- `2027-06-18`：复审 ADR-0003 — GNOME 51/52 手势事件/SwipeTracker 结构变化与真实触控板验证结果
- `2027-06-18`：复审 ADR-0004 — 补丁通道是否已有具体补丁、版本策略与 SRU 重建流程是否仍成立
- `2027-06-19`：复审 ADR-0005 — ShaderEffect/Cogl shader 兼容性、私有完成回调稳定性与 Genie/Scale/Suck 性能/真机验证结果
- `2027-06-20`：复审 ADR-0006 — `global.force_animations` 与 JS easing 原型在 GNOME 51/52 的存续、RDP/llvmpipe 动画性能、原生 reduced-motion 交互与直接 `inhibit_animations()` 边界
- `2027-06-20`：复审 ADR-0007 — `Shell.App`/`Meta.Window`/`PopupMenu` 公开 API 与 `org.gtk.Menus` 读取在 GNOME 51/52 的存续、应用名菜单动作验证结果与无假菜单边界
- 条件触发：升级 GNOME 51/52；GNOME Shell 重构面板按钮/PopupMenu/WindowManager/Clutter Effect/AnimationsSettings 内部（适用于 ADR-0003/0005/0006/0007）；GNOME Shell 或 GTK 改变 `org.gtk.Menus`/`org.gtk.Actions` 导出或消费方式（ADR-0007）；合入第一条具体 L2 补丁前（ADR-0004）；出现必须用 epoch 解决的问题前（先重审 ADR-0004）；上游原生提供全局菜单、应用菜单、最小化效果、手势映射或按会话/用户控制远程动画的 API

## 5. 本版说明

- 与上一版相比的口径变化：原 ADR-0001 的“不导出菜单的应用只保留应用名占位、不显示菜单”改为“应用名菜单提供真实应用/窗口动作（不伪造应用菜单项）”；全局菜单只读真实 `org.gtk.Menus` 导出的承诺不变，由 ADR-0007 合并承载。
- 已知风险或待观察项：
  - ADR-0007：应用名菜单项随 `can_open_new_window`/`can_minimize`/`can_maximize`/`can_close` 与窗口列表动态变化，不同应用菜单项集合不同；目标机无头验证已通过 `verify-app-menu.sh` 45/45 与 `verify-app-menu-states.sh` 62/0（菜单项、最大化/还原、新建窗口、窗口列表切换、最小化、退出、键盘全流程、AT-SPI 无障碍、关窗重建、禁用/启用回滚、明暗/高对比度/2x/子菜单/空态截图与几何、全局菜单回归，见 FEAT-2026-12-20-003 §7）；未执行 apt 卸载回滚与真实 200% Wayland 缩放（以 `text-scaling-factor=2.0` + 2560×1600 替代验证），实时硬件会话与 RDP 下表现仍为观察项。
  - ADR-0005：全屏 quad 片段着色器在软件渲染/NVIDIA 上的帧时间未测；真实桌面录屏、并发快速最小化/中断、200%/高对比度仍待补；Clutter/Cogl shader 语法在 GNOME 升级时可能变化（Suck 优化后新增 tight quad/Clutter.Timeline 待目标机复测）
  - ADR-0006：RDP/软件渲染下恢复 CSS/JS 动画的帧时间/带宽未测；`force_animations` 进程级所有权与其它写者竞争已让出但不保证；第三方直接 `inhibit_animations()` 时 St CSS 过渡仍关闭（仅 JS easing 包装生效）；GNOME 51+ 原生 reduced-motion/AnimationsSettings 重构需复审；目标机安装包后真实 RDP 视觉验证与打包 verify 待补。
  - ADR-0003/0004：已知风险沿用 v1.0 清单
