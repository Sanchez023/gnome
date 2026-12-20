# ADR 决策基线 v1.1

| 项 | 值 |
|---|---|
| 版本 | `v1.1` |
| 上一基线 | [`v1.0`](../v1.0/README.md) |
| 冻结日期 | 2026-12-20 |
| 变更级别 | `minor` |
| 本版触发源（可选） | `FEAT-2026-12-20-002` |

## 1. 生效决策

| ADR | 主题 | 状态 | 触发源 | 记录位置 |
|---|---|---|---|---|
| ADR-0001 | 全局菜单栏采用 Shell 扩展读取 org.gtk.Menus，不合成假菜单 | `accepted` | FEAT-2026-12-18-007 | [`v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md`](../v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md) |
| ADR-0003 | 触控板手势采用 Shell 扩展拦截原始 Clutter 触控板事件并区分 3 指/4 指 | `accepted` | FEAT-2026-12-18-009 | [`v0.2/ADR-0003-trackpad-gestures-extension-capture.md`](../v0.2/ADR-0003-trackpad-gestures-extension-capture.md) |
| ADR-0004 | L2 下游补丁通道独立版本源、无 epoch、SRU 自动让位与重建 | `accepted` | FEAT-2026-12-18-011 | [`v0.2/ADR-0004-patch-channel-versioning-sru-policy.md`](../v0.2/ADR-0004-patch-channel-versioning-sru-policy.md) |
| ADR-0005 | 最小化动效改用 Clutter.ShaderEffect 片段着色器并扩展 Genie/Scale/Suck 模式 | `accepted` | FEAT-2026-12-18-008 | [`v1.0/ADR-0005-minimize-effects-shader-effect.md`](../v1.0/ADR-0005-minimize-effects-shader-effect.md) |
| ADR-0006 | 远程/软件渲染会话中以 global.force_animations + easing 包装恢复 Shell 过渡 | `accepted` | FEAT-2026-12-20-002 | [`ADR-0006-restore-animations-past-shell-inhibit.md`](./ADR-0006-restore-animations-past-shell-inhibit.md) |

## 2. 本版变更

- **新增**：ADR-0006 — 新增 `macos-motion@macos-ui.local` 扩展：用户允许动画时置位 `Shell.Global.force-animations` 并包装六个 Clutter/St JS easing 原型（注入 `animationRequired: true`），以绕过 GNOME Remote Desktop / 软件渲染的动画抑制；用户关闭动画或减少动画时释放并透传。
- **替代 / 废弃**：无
- **修改边界（major 必填，minor 写“无”）**：无（不修改 ADR-0001/0003/0004/0005 的边界；新增独立扩展与 schema）
- **升版原因**：仅新增一条决策、不替代/废弃旧 ADR、不改变既有补丁边界 → minor +1（`v1.0 → v1.1`）。

## 3. 已退出基线

| ADR | 主题 | 原状态 | 退出原因 | 后续 / 替代者 |
|---|---|---|---|---|
| ADR-0002 | 魔术灯最小化以 Shell 扩展 monkeypatch 实现，不打 Shell 包补丁 | `superseded` | GNOME Shell 50.1 / Clutter 18 中 `Clutter.DeformEffect` 不绘制；同时扩展为 Genie/Scale/Suck 三模式 | [ADR-0005](../v1.0/ADR-0005-minimize-effects-shader-effect.md) |

## 4. 复审提醒

- `2027-06-18`：复审 ADR-0001 — 全局菜单边界与对上游变化的适配
- `2027-06-18`：复审 ADR-0003 — GNOME 51/52 手势事件/SwipeTracker 结构变化与真实触控板验证结果
- `2027-06-18`：复审 ADR-0004 — 补丁通道是否已有具体补丁、版本策略与 SRU 重建流程是否仍成立
- `2027-06-19`：复审 ADR-0005 — ShaderEffect/Cogl shader 兼容性、私有完成回调稳定性与 Genie/Scale/Suck 性能/真机验证结果
- `2027-06-20`：复审 ADR-0006 — `global.force_animations` 与 JS easing 原型在 GNOME 51/52 的存续、RDP/llvmpipe 动画性能、原生 reduced-motion 交互与直接 `inhibit_animations()` 边界
- 条件触发：升级 GNOME 51/52；GNOME Shell 重构面板/菜单/WindowManager/Clutter Effect/AnimationsSettings 内部（适用于 ADR-0001/0003/0005/0006）；合入第一条具体 L2 补丁前（ADR-0004）；出现必须用 epoch 解决的问题前（先重审 ADR-0004）；上游原生提供全局菜单、最小化效果、手势映射或按会话/用户控制远程动画的 API

## 5. 本版说明

- 与上一版相比的口径变化：新增 ADR-0006，允许 `macos-motion` 在用户 `enable-animations=true` 且 `reduced-motion != 'reduce'` 时临时置位 `global.force_animations` 并包装 `environment.js` 的 easing 原型；不直接修改 `St.Settings` 抑制计数，不改 gnome-shell/mutter 包。
- 已知风险或待观察项：
  - ADR-0006：RDP/软件渲染下恢复 CSS/JS 动画的帧时间/带宽未测；`force_animations` 进程级所有权与其它写者竞争已让出但不保证；第三方直接 `inhibit_animations()` 时 St CSS 过渡仍关闭（仅 JS easing 包装生效）；GNOME 51+ 原生 reduced-motion/AnimationsSettings 重构需复审；目标机安装包后真实 RDP 视觉验证与打包 verify 待补。
  - ADR-0005：全屏 quad 片段着色器在软件渲染/NVIDIA 上的帧时间未测；真实桌面录屏、并发快速最小化/中断、200%/高对比度仍待补；Clutter/Cogl shader 语法在 GNOME 升级时可能变化（Suck 优化后新增 tight quad/Clutter.Timeline 待目标机复测）
  - ADR-0001/0003/0004：其余已知风险沿用 v1.0 清单
