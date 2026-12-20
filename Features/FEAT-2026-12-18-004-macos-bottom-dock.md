---
id: FEAT-2026-12-18-004
type: feature
title: "底部浮动 Dock（基于 Ubuntu Dock 的配置层定制）"
status: implemented
priority: P1
area: "其它"
created: 2026-12-18
updated: 2026-12-18
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-004: 底部浮动 Dock（基于 Ubuntu Dock 的配置层定制）

## 1. 目标与非目标

- **目标**：利用 Ubuntu 26.04 已自带的 `ubuntu-dock@ubuntu.com`（Dash to Dock 分支，schema `org.gnome.shell.extensions.dash-to-dock`）通过 GSettings 默认值把 Dock 调整为 macOS 风格：**屏幕底部居中、圆角浮动收缩外观、自动隐藏/智能隐藏、运行指示点为 dots、图标尺寸固定**，所有用户开箱即用。
- **非目标（明确不做）**：
  - 不做图标悬停放大（magnification）与 3D 视差效果（需自研/额外 Shell 扩展，属 L1 后续 Feature）。
  - 不替换/移除 `ubuntu-dock` 包，不启用 Dash to Dock 上游版本，不修改扩展源码。
  - 不调整 Overview 内部 dash、顶栏与 Dock 的联动布局（属 FEAT-2026-12-18-005）。
  - 不改 GNOME 默认的 Super/Overview 交互逻辑。
- **用户价值 / 成功指标**：新用户登录即见底部浮动 Dock；活动窗口与 Dock 重叠时自动让位；明暗主题与 200% 缩放下布局正确；卸载后恢复 Ubuntu 26.04 默认 Dock（左侧、固定、占满高度）。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 登录进入桌面 | Dock 位于主显示器底部居中，圆角浮动外观（`custom-theme-shrink=true`），图标固定尺寸（`icon-size-fixed=true`），默认高度不占满屏幕（`extend-height=false`） | 只通过 `[org.gnome.shell.extensions.dash-to-dock:ubuntu]` gschema override 设置；若 26.04 的 schema 不接受 `dock-position='BOTTOM'`，停止实现并回到 ADR 闸门评估扩展路线，不得写入非法值 |
| 悬停 / 按下 / 禁用 | 指针悬停/按下 Dock 图标；窗口最大化时 | 悬停显示应用名称（原生 tooltip）与运行指示点（`running-indicator-style='DOTS'`）；按下有原生反馈；活动窗口与 Dock 重叠时按 `intellihide=true`、`intellihide-mode='ALL_WINDOWS'` 自动隐藏 | 不新增自定义 hover 放大；触控点击命中区为图标原生尺寸 |
| 键盘操作 | Super 打开 Overview、Super+数字启动收藏应用等 Ubuntu 默认快捷键；应用菜单/右键 | 行为与基线一致；Dock 不截获键盘事件；Dock 图标可用辅助技术聚焦与激活 | 不新增冲突快捷键；不改 `org.gnome.shell.keybindings` |
| 触控 / 指针 | 单击聚焦/启动（`click-action='focus-or-appspread'`）；Shift+单击启动新窗口；中键启动；滚轮切换工作区（`scroll-action='switch-workspace'`） | 执行对应动作，行为沿用 ubuntu-dock 默认语义 | 触屏设备上底部边缘滑出 Dock 不误拦截系统手势（验证 Gnome 手势仍工作） |
| 空态 / 加载 / 错误 / 边界 | 无收藏应用、仅运行中应用、Flatpak/Snap 应用、多显示器、200% 缩放、窗口贴底 | 收藏为空时仅显示运行中应用（或按 ubuntu-dock 原生规则）；运行应用显示指示点；沙盒应用图标正常显示与启动；多显示器仅在主屏显示 | 自动隐藏状态下鼠标触底可唤出（不出现“死区”）；贴底窗口不被永久遮挡 |
| 辅助功能 | 读屏、高对比度、减少动画、键盘 | 读屏可读出应用名称与运行状态；高对比度下运行指示点与图标轮廓可辨；减少动画/关闭动画时显隐无动画仍可用 | 不靠颜色单独区分运行状态（指示点形状/位置 + 可访问名称） |

- **状态定义与转移**：Dock 显隐状态：显示 ↔ 隐藏（由 ubuntu-dock 的 intellihide/autohide 控制）；图标状态：未运行 → 运行（指示点）→ 聚焦。本 Feature 不新增状态机，只给出默认值。
- **输入校验与失败提示**：构建期用 `gsettings range/get` 或 schema 枚举校验 `dock-position` 等合法值；非法值不写入，安装期报错并保持 Ubuntu 默认。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 底部居中；图标尺寸固定 48 px（`icon-size-fixed=true`）；Dock 不占满屏幕高度（`extend-height=false`）；Dock 与屏幕底边保留系统主题的 shrunken 间距；具体边距由 `custom-theme-shrink=true` 的主题样式给出 |
| 字体 / 字重 / 层级 | tooltip 使用系统主题字体与层级，不自定义字体 |
| 颜色 / 主题 token | 背景、边框、指示点全部使用系统主题（Yaru/Adwaita）token；不写死颜色；`running-indicator-style='DOTS'` |
| 图标 / 图片 / 资源 | 使用系统应用图标主题（Yaru）与 Flatpak/Snap 自带图标；不新增图片资源 |
| 明暗主题 / 高对比度 | 亮色、暗色、高对比度三种模式下 Dock 背景/图标/指示点可辨；高对比度下指示点可见 |
| HiDPI / 缩放 | 100%、200% 缩放下 Dock 居中、不截断、不与顶栏重叠；图标不模糊 |
| 动画 / 时长 / 缓动 | 沿用 ubuntu-dock 显隐动画；系统关闭动画/减少动画时不依赖动画可用 |
| 参考图 | 无（实现后在 `Features/assets/FEAT-2026-12-18-004/` 补亮/暗、悬停、隐藏态、200%、多屏截图） |

- **与 GNOME HIG / libadwaita 的一致性说明**：完全复用 Ubuntu 官方扩展与主题 token；无自定义 CSS 覆盖，保证升级与明暗主题一致性。

## 4. 验收标准

- [x] **AC-1** Given 已安装 `macos-ui-defaults` 的 26.04 新用户首次登录 when 观察主屏 then Dock 位于底部居中、圆角浮动收缩外观、图标固定 48 px；`gsettings get org.gnome.shell.extensions.dash-to-dock dock-position` 返回 `'BOTTOM'`，`custom-theme-shrink`/`icon-size-fixed`/`intellihide` 返回约定值。
- [ ] **AC-2** Given 活动窗口最大化或与 Dock 区域重叠 when 观察/移开指针 then Dock 按 `intellihide=true`、`intellihide-mode='ALL_WINDOWS'` 自动隐藏，鼠标触底可重新唤出，无死区、不永久遮挡贴底窗口。
- [ ] **AC-3** Given 运行中的应用 when 查看图标 then 显示点状运行指示（`running-indicator-style='DOTS'`）；单击聚焦/启动、Shift+单击新窗口、中键启动、滚轮切工作区均与 ubuntu-dock 语义一致。
- [ ] **AC-4** Given 读屏/高对比度/200% 缩放/多显示器 when 使用 Dock then 读屏可读出应用名与运行状态并可激活；亮/暗/高对比度下可辨；200% 下不截断不重叠；仅主屏显示 Dock；`journalctl -b` 无新增错误。
- [ ] **AC-5** Given 空收藏、仅运行应用、Flatpak/Snap 应用、触屏 by 边缘滑动 when 操作 then 符合第 2 节边界约定，GNOME 触摸板手势仍能正常触发 Overview/工作区切换。
- [x] **AC-6** Given 已安装本方案 when 卸载 `macos-ui-defaults` 并重新登录 then Dock 恢复 Ubuntu 26.04 默认（左侧、`dock-fixed=true`、`extend-height=true`、`intellihide-mode='ALL_WINDOWS'`）；`gsettings get` 对比基线一致，无残留 override。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/glib-2.0/schemas/99-macos-ui.gschema.override` 中 `[org.gnome.shell.extensions.dash-to-dock:ubuntu]` 分组（键名以 `gsettings list-recursively org.gnome.shell.extensions.dash-to-dock` 实测为准）
  - 复用 `ubuntu-dock@ubuntu.com`（由 `gnome-shell-ubuntu-extensions` 提供，不打包、不修改）
- 依赖 / 前置 Feature：依赖 FEAT-2026-12-18-002（默认值包）；后续图标放大若要做需新 Feature 并做 ADR 判定。
- 需要新增或更新的测试：`tests/dock/verify-dock.sh`（gsettings 对比 + schema 枚举合法性检查）、截图矩阵（底/隐藏/高对比度/200%/多屏）。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：仅修改 Ubuntu 自带扩展的 GSettings 默认值，不改 Shell/Mutter/扩展源码、不保留补丁；若 `dock-position='BOTTOM'` 不被 Ubuntu 版 schema 支持，本 Feature 转为 L1 扩展方案并重新做 ADR 判定。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-defaults/src/99-macos-ui.gschema.override` 的 `[org.gnome.shell.extensions.dash-to-dock:ubuntu]` 分组；`tests/system-defaults/verify-install.sh`
- 目标机（Ubuntu 26.04.1 / GNOME 50.1）：`host-verify-install-0.2.0.log` 中 9 项 dock 设置全部 PASS；`Features/assets/FEAT-2026-12-18-004/host-keybindings-and-dock.txt` 实录（dock-position `'BOTTOM'`、dock-fixed false、autohide false、intellihide true、intellihide-mode `'ALL_WINDOWS'`、custom-theme-shrink true、icon-size-fixed true、running-indicator-style `'DOTS'`、extend-height false）
- 视觉证据（无头 `gnome-shell --mode=ubuntu --headless --wayland --no-x11 --virtual-monitor 1280x800`，系统级安装的 `macos-ui-defaults 0.2.0`）：
  - `m2-03-ubuntu-desktop.png`：底边居中的圆角浮动 Dock（图标固定尺寸、暗色收缩外观）
  - `m2-04-ubuntu-editor.png`：打开 Text Editor 后 Dock 仍在底部居中，运行中图标带指示点样式
  - `m2-05-dock-intellihide.png`：最大化窗口覆盖底边时 Dock 自动隐藏（intellihide 生效）
- 卸载复验（AC-6）：`Features/assets/FEAT-2026-12-18-002/host-purge-reinstall-cycle.log` — purge 后 `dock-pos='LEFT'`、`dock-fixed=true` 恢复 Ubuntu 默认，重新安装成功
- 未验证项（因此状态为 implemented，不置 verified）：
  - AC-2 的“鼠标触底重新唤出、无死区”：虚拟指针注入 `(640,798)` 未触发唤出（截图仍隐藏；可能因无压力事件），需真实指针/触控板或手动复核
  - AC-3 点击/Shift+点击/中键/滚轮动作与 Ubuntu 默认值一致的实测（仅确认未覆盖 Ubuntu 的 click-action 等默认值）
  - AC-4 读屏朗读、高对比度、200% 缩放、多显示器只主屏显示
  - AC-5 空收藏/仅运行应用/Flatpak/Snap/触屏边缘滑动
- 验证人 / 日期：2026-12-18（无头 Ubuntu 模式截图 + gsettings 核对）；状态 implemented

> **2026-12-19 设计走查落地与 v1.3 几何矩阵**（`DESIGN.md` v1.3 §2.3–2.4 / §11.3）：Dock `dash-max-icon-size=48`（Ubuntu 模式实测 48）；几何矩阵固定容器 R20、视觉 inset 8、图标 48/槽 56/槽间距 4、悬停板 R12、运行点 3px 正圆；容器圆角/阴影与悬停放大仍为偏差/后续 P2。本记录 §3 早期数值为历史规划，后续以 `DESIGN.md` 为准。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；Dock 配置规范与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级（11 条 Feature 规划）；待所属里程碑开工 |
| 2026-12-18 | implemented（默认值与基础视觉验证通过） | 0.2.0 安装后 gsettings 9 项全部 PASS；`--mode=ubuntu` 无头截图证实底部居中浮动 Dock 与最大化时 intellihide 隐藏；指针触底唤出/边界/卸载复验待补，保持 implemented |
| 2026-12-18 | implemented（AC-1/AC-6 通过） | purge 复验：dock-position 恢复 'LEFT'、dock-fixed=true（`host-purge-reinstall-cycle.log`）；重装后 dock 9 项检查 PASS |
| 2026-12-19 | implemented（v1.1 Dock 图标尺寸落地） | `macos-ui-defaults 0.4.0` 新增 `dash-max-icon-size=48`；真实用户清理测试 dconf 后 Ubuntu 模式实测 `48`、`Yaru` 默认底座保留；`Features/assets/DESIGN-v1.1/final-verify-defaults.log`（`PASS: dock dash-max-icon-size = 48`）；容器圆角/阴影/放大仍为 §10/DESIGN 偏差边界 |
| 2026-12-19 | implemented（v1.3 几何矩阵口径） | Dock 纳入统一几何矩阵（`DESIGN.md` v1.3 §2.3–2.4）：容器 R20（`--radius-3xl`/别名 `--radius-dock`）、视觉 inset 8（左右 10）、图标 48/槽 56/槽间距 4、悬停板 R12、运行点 3px 正圆（`--radius-full`）；配置 `dash-max-icon-size=48` 无回归；容器圆角/边距仍由 Yaru Dock 主题决定（§10 偏差） |
