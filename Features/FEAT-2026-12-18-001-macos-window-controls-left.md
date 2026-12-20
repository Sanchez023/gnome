---
id: FEAT-2026-12-18-001
type: feature
title: "窗口控制按钮左置与交通灯配色（macOS 风格）"
status: implemented
priority: P0
area: "其它"
created: 2026-12-18
updated: 2026-12-18
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-001: 窗口控制按钮左置与交通灯配色（macOS 风格）

## 1. 目标与非目标

- **目标**：在 Ubuntu 26.04 LTS（GNOME 50.1，Wayland）上，让窗口控制按钮默认左置、顺序为 关闭→最小化→最大化；GTK4/libadwaita 窗口显示为红/黄/绿圆形交通灯，字形默认隐藏、悬停显示；对 GTK3、Qt6、Firefox、Chromium/Electron、XWayland/SSD 窗口至少位置与顺序左置。作为首个试点切片（pilot），验证 L0 配置层全链路（gschema override + 用户级 CSS + 证据采集）。
- **非目标（明确不做）**：
  - 不修改 gnome-shell / mutter / libadwaita / gtk / Qt / Firefox / Chromium 源码或二进制，不保留本地补丁（若需要统一自绘工具包外观，另立 Feature 并走 ADR）。
  - 不承诺 Qt6（Adwaita 装饰插件）、Firefox、Chromium/Electron 的按钮外观与 libadwaita 圆形交通灯一致；其按钮位置/顺序跟随系统设置即为达成。
  - 不引入第三方 macOS 图标、字体或光标包；不改变窗口布局、标题栏高度、窗口圆角。
  - 不处理无边框/全屏窗口，不涉及 Xorg 会话（26.04 无 Xorg 会话）。
- **用户价值 / 成功指标**：所有用户打开窗口即见左侧交通灯；遵循 `button-layout` 的主流工具包按钮位置一致率 100%；卸载后可完全恢复 Ubuntu 默认右置。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 打开任意应用窗口 | 按钮位于标题栏左端：关闭、最小化、最大化从左到右排列；GTK4/libadwaita 为红/黄/绿圆点，默认态不显示符号 | 仅当窗口含对应按钮时显示；标题栏双击最大化等既有行为不变 |
| 悬停 / 按下 / 禁用 | 指针悬停或按下窗口按钮 / 窗口为禁用态 | 圆形按钮悬停时出现 × / − / + 字形；按下时颜色加深；禁用窗口按钮保持不可点、颜色降低饱和度 | 命中区不小于 24×24 px；不改变按钮 tooltip 与读屏名称（Close / Minimize / Maximize） |
| 键盘操作 | 窗口管理器快捷键（Alt+F4 关闭、Alt+F10 最大化等）与窗口菜单 | 保持 Ubuntu 26.04 默认快捷键行为不变；Tab 焦点顺序不进入窗口控制按钮 | 维持 `GtkWindowControls` 按钮 `can-focus=false` 语义；不新增焦点陷阱 |
| 触控 / 指针 | 单击按钮；最大化后再次点击最大化按钮 | 单击执行对应动作；最大化状态下按钮显示“还原”字形并执行还原 | 命中区与 libadwaita 默认一致，不做悬停放大 |
| 空态 / 加载 / 错误 / 边界 | 对话框仅有 close；服务器端装饰（SSD/XWayland）窗口；Flatpak/Snap 严格沙盒应用；最大化/还原切换 | 仅有 close 时显示为最左单个按钮；Qt6/Firefox/Chromium 位置左置（外观按各自默认）；Flatpak/Snap 应用左侧顺序生效、自绘颜色不保证 | 沙盒/自绘应用不一致属于已接受边界，需在验证证据中逐工具包记录 |
| 辅助功能 | 读屏、键盘、高对比度、200% 缩放 | 读屏仍朗读 Close / Minimize / Maximize；按钮不靠颜色单独传递语义（悬停字形 + 读屏名）；高对比度模式按钮保持可见轮廓与对比度 | 明暗主题与高对比度下均不出现按钮重叠或截断 |

- **状态定义与转移**：窗口按钮为无状态控件；唯一状态变化是“最大化 ↔ 还原”图标切换，由 GTK/Mutter 原生逻辑维护，本 Feature 不改其逻辑。
- **输入校验与失败提示**：无用户输入；若 override 未生效或用户 CSS 未部署，表现为 Ubuntu 默认（按钮右置、默认按钮外观），不得导致 Shell 或应用崩溃。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 按钮组位于标题栏左端；圆点可见直径约 12 px、间距 8 px，命中区 ≥ 24×24 px，距窗口左边缘约 12 px、标题栏内垂直居中；顺序 关闭→最小化→最大化 |
| 字体 / 字重 / 层级 | 悬停/激活字形使用系统符号图标（window-close-symbolic / window-minimize-symbolic / window-maximize-symbolic）；不新增字体 |
| 颜色 / 主题 token | 在 `macos-ui-tokens.css` 中定义语义变量：`--macos-close-bg` 红系、`--macos-minimize-bg` 黄系、`--macos-maximize-bg` 绿系（取自 Adwaita/Yaru 调色板的红/黄/绿 token，亮/暗各一档）；默认态圆点为填充色，悬停/激活加深一档；不靠颜色单独传达功能 |
| 图标 / 图片 / 资源 | 复用系统 symbolic 图标，不打包第三方图像资源；`macos-ui-tokens.css` 为纯文本 CSS |
| 明暗主题 / 高对比度 | 亮/暗主题分别验证；高对比度模式下保留圆点边框，与标题栏背景对比度 ≥ 3:1（UI 组件） |
| HiDPI / 缩放 | 100% 与 200% 缩放下使用逻辑像素定义，不产生模糊/错位/截断 |
| 动画 / 时长 / 缓动 | 按钮状态色变化沿用 libadwaita 既有过渡，不新增自定义动画；系统关闭动画时不依赖动画传达状态 |
| 参考图 | 无（规划草案；实现后在 `Features/assets/FEAT-2026-12-18-001/` 补明暗/悬停/焦点/200% 截图） |

- **与 GNOME HIG / libadwaita 的一致性说明**：仅通过 `org.gnome.desktop.wm.preferences button-layout`、`org.gnome.desktop.interface` 的 color-scheme/accent-color 与 libadwaita 支持的用户 CSS（`~/.config/gtk-4.0/gtk.css`，优先级 800）达成；不使用 `GTK_THEME` 绕过 libadwaita；不依赖主题私有类名之外的未声明行为。

## 4. 验收标准

- [x] **AC-1** Given Ubuntu 26.04 + GNOME 50.1 新登录用户 when 打开任一 GTK4/libadwaita 应用 then 标题栏左侧依次显示 关闭/最小化/最大化 圆形按钮，颜色为红/黄/绿语义色，默认无字形。
- [ ] **AC-2** Given GTK3 应用与 XWayland/SSD 窗口 when 打开 then 按钮位于左侧且顺序为 关闭→最小化→最大化（外观跟随各自工具包）。
- [x] **AC-3** Given Qt6、Firefox、Chromium 或 Electron 应用 when 打开 then 窗口按钮位于左侧且顺序一致；外观差异被记录为工具包边界而非回归。
- [ ] **AC-4** Given 键盘用户或读屏用户 when 使用窗口控制 then 窗口按钮不进入 Tab 焦点顺序；读屏名为 Close/Minimize/Maximize；Alt+F4/Alt+F10 行为与基线一致；明暗主题、高对比度、200% 缩放下无截断、重叠或不可见按钮。
- [ ] **AC-5** Given 仅有关闭按钮的对话框、最大化/还原切换、或 Flatpak/Snap 严格沙盒应用 when 操作 then 行为符合第 2 节边界约定（单按钮最左；图标随状态切换；沙盒应用位置生效、自绘颜色不保证），且证据中逐工具包记录。
- [x] **AC-6** Given 已安装本方案 when 卸载 `macos-ui-defaults` 并移除用户 CSS、重新登录 then `gsettings get org.gnome.desktop.wm.preferences button-layout` 恢复 Ubuntu 默认 `':minimize,maximize,close'`，窗口按钮回到右侧；GNOME Shell 正常启动，日志无新增错误。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/glib-2.0/schemas/99-macos-ui.gschema.override`（`[org.gnome.desktop.wm.preferences:ubuntu]` 与全局段 `button-layout='close,minimize,maximize:'`）
  - `macos-ui-tokens.css` 与用户级 `~/.config/gtk-4.0/gtk.css`（由 FEAT-2026-12-18-002 部署到所有用户）
  - 事实修订：`gtk-decoration-layout` 是 GtkSettings 属性名，不是 GSettings key；真实键为 `org.gnome.desktop.wm.preferences button-layout`，Wayland 下经 Settings portal 传递
- 依赖 / 前置 Feature：依赖 FEAT-2026-12-18-002（系统级默认值包与用户 CSS 部署机制）。
- 需要新增或更新的测试：目标机采集脚本（`gsettings get` 输出、亮/暗/悬停/焦点/200% 截图矩阵、`journalctl -b` 日志对比、卸载回滚检查）。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：只使用 GSettings 默认值（gschema override）与 libadwaita 受支持的用户 CSS，不改 GNOME/Mutter/Shell/GTK/libadwaita 源码、不保留本地补丁；Qt/Firefox/Chromium 自绘按钮外观不一致已明确列入非目标与边界，无需长期补丁决策。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-defaults/`、测试 `tests/system-defaults/`、`tests/window-controls/`
- 验证环境（用户提供 `lyobin@cheapchik.top:7222`，2026-12-18）：Ubuntu 26.04.1 LTS / GNOME Shell 50.1 / 纯 Wayland（`ubuntu.desktop`）/ libadwaita 1.9.1 / GTK 4.22.x
- 系统级安装验证：`sudo apt install ./macos-ui-defaults_0.1.0_all.deb` 成功；`Features/assets/FEAT-2026-12-18-002/host-verify-install.log` → `INSTALL VERIFY: ALL PASS`；`gsettings get org.gnome.desktop.wm.preferences button-layout` 在默认与 `XDG_CURRENT_DESKTOP=ubuntu:GNOME` 下均为 `'close,minimize,maximize:'`
- 视觉证据（无头 GNOME 50.1 会话 `gnome-shell --headless --wayland [--no-x11] --virtual-monitor …`，使用系统级已安装 schema 与用户受管 CSS；截图脚本 `tests/window-controls/shell-screenshot.py`，指针注入仅测试用扩展 `tests/window-controls/harness-extension/`）：
  - 亮/暗主题与多应用：`headless-02-text-editor-light.png`、`headless-03-text-editor-dark.png`、`headless-04-nautilus-light.png`、`headless-05-calculator-light.png`、`host-01-editor-installed-pkg.png`（左侧红/黄/绿圆形按钮，默认态无字形）
  - 悬停：`hover-1-close.png`（悬停关闭显示 ×，底色加深）、`hover-2-minimize.png`（悬停最小化显示 −）、`hover-0-default.png`（无悬停对照）
  - 高对比度：`hc-01-editor-light-high-contrast.png`、`hc-02-editor-dark-high-contrast.png`
  - 缩放（替代验证）：`scale-01-editor-2x.png`（2560×1600 虚拟显示器 + `text-scaling-factor=2.0`；`GDK_SCALE=2` 对 Wayland GTK 不生效，真实 200% UI scale 待补测；文字放大后无截断/重叠）
  - 工具包：`toolkit-gtk3-csd.png`（GTK3 HeaderBar CSD：左侧灰圈 × − □，顺序 关闭→最小化→最大化）；`toolkit-qt6.png`（Qt6 Wayland Adwaita 装饰插件：左侧扁平圆角按钮）；`toolkit-chrome.png`（Chrome Wayland：左侧红/黄/绿圆点，自绘外观按边界接受）
  - 无障碍结构：`gtk4-a11y-check.log`（GTK 4.22 窗口树：`WindowControls` 三个 `Button` `can_focus: False`、`role: 'button'`，图标 `window-close/minimize/maximize-symbolic`；上游源码标注可访问名 Close/Minimize/Maximize）
- 卸载回滚：宿主 `apt purge macos-ui-defaults` 后 `Features/assets/FEAT-2026-12-18-002/host-verify-uninstall-script.log` → `UNINSTALL VERIFY: ALL PASS`（Ubuntu 模式恢复 `':minimize,maximize,close'`、用户受管区块清除）
- 未通过/未验证的 AC 项（因此本 Feature 保持 `implemented`，不置 `verified`）：
  - AC-2 的 **XWayland/SSD 窗口**：无头 XWayland 会话中截图 D-Bus 调用超时，未取得有效截图；GTK3 CSD 部分已通过
  - AC-4 的**真实 200% UI 缩放**、读屏/Orca 实际朗读与 Alt+F4/Alt+F10 实测（目前仅有 GTK 结构检查、schema 未改、2x 文字缩放替代证据）
  - AC-5 的“仅 close 按钮对话框”“最大化↔还原图标切换”“Flatpak/Snap 严格沙盒”实测（服务器无 Flatpak；Snap Firefox 在无图形 seat 的 SSH/无头环境无法加载测试 profile，Firefox 位置未取得有效证据）
- 验证人 / 日期：2026-12-18（服务器实测）；状态保持 implemented，等待补齐上述缺项后复验

> **2026-12-19 设计走查落地与 v1.3 复核**（`DESIGN.md` v1.3 §2.4 / §11.3）：交通灯 macOS 经典色 `#FF5F57/#FEBC2E/#28C840`、hover/active、1px 内描边、失焦 .55；组悬停三枚同时显符号（×/−/□）经 `v11-03` 复核确认生效，实际圆点 16px/圆心距 37px/左缘 15px 为 libadwaita 偏差（D2）；GTK3/Qt/Chromium 仅位置顺序（D5）；截图 `Features/assets/DESIGN-v1.1/v11-02-editor-light.png`、`v11-03-editor-hover.png`。本记录 §3 早期数值为历史规划，后续以 `DESIGN.md` 为准。

> **2026-12-20 范围拆分**：GTK3 CSD 标题栏的 macOS 红黄绿交通灯用户 CSS 由新 Feature [FEAT-2026-12-20-001](FEAT-2026-12-20-001-gtk3-csd-traffic-lights.md) 承接（`macos-ui-defaults 0.6.0`，`~/.config/gtk-3.0/gtk.css` 受管块）。本 Feature 对 GTK3 的验收职责为左置/顺序；GTK3 颜色/悬停/失焦与布局偏差见新 Feature 与 DESIGN.md §11.5/D7。AC-2 的 GTK3 颜色部分不再属于本 Feature 范围。


## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；目标、交互/视觉规范与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级（配合 FEAT-002 作为 M1 首批） |
| 2026-12-18 | accepted → in_progress | 开始实现：左置默认值、libadwaita 交通灯 CSS、全用户受管区块部署 |
| 2026-12-18 | in_progress → implemented | 实现与测试脚本已加入 `packaging/macos-ui-defaults/`、`tests/system-defaults/`；本地脚本单测通过；等待目标机验收（用户将在代码完成后提供 Ubuntu 26.04 服务器） |
| 2026-12-18 | implemented（验证进行中） | 目标机（Ubuntu 26.04.1 / GNOME 50.1）暂存 schema `--strict` 编译通过且 `button-layout` 返回左置默认；无头 GNOME 50.1 会话截图证实 Text Editor/Files/Calculator 亮/暗主题左侧红/黄/绿圆形交通灯（`Features/assets/FEAT-2026-12-18-001/headless-0*.png`）；待 sudo 安装后的全量验收 |
| 2026-12-18 | implemented（验证推进，AC-1/3/6 通过） | 宿主安装成功并截图：Text Editor/Files/Calculator 亮暗、悬停、高对比度、2x 文字缩放、GTK3/Qt6/Chrome 左置；a11y 结构检查通过；卸载回滚 ALL PASS。AC-2 XWayland、AC-4 真实 200%/读屏、AC-5 对话框/沙盒缺项，保持 implemented（证据见 `Features/assets/FEAT-2026-12-18-001/`） |
| 2026-12-19 | implemented（v1.1 设计细节落地） | `macos-ui-shell 0.6.0` 落地：交通灯改为 macOS 经典色 `#FF5F57/#FEBC2E/#28C840` + hover/active token、12px 圆点 + 1px 内描边、失焦 opacity .55（`DESIGN.md` v1.2 §11.1）；无头实测截图 `Features/assets/DESIGN-v1.1/v11-02-editor-light.png`、`v11-03-editor-hover.png`；组悬停仅悬停按钮显字形（偏差 D2）、GTK3/Qt/Chromium 仅位置顺序为既有边界（D5） |
| 2026-12-19 | implemented（v1.3 几何语言复核） | 逐像素复核 `v11-03` 确认交通灯组悬停时三枚同时显示符号（×/−/□，仅悬停按钮取 hover 色），更正 v1.2 的 D2 误记；实际圆点 16px/圆心距 37px/左缘 15px 为 libadwaita 平台偏差（目标 12/24/12 已登记）；窗口圆角 12px 与 `--radius-full` 正圆规则纳入 `DESIGN.md` v1.3 §2.4 |
| 2026-12-20 | implemented（范围拆分/交叉引用） | GTK3 CSD 交通灯外观拆分至 [FEAT-2026-12-20-001](FEAT-2026-12-20-001-gtk3-csd-traffic-lights.md)（`macos-ui-defaults 0.6.0` 双目标受管 CSS）；本 Feature 保留 GTK4/left-order/Kit 边界验收；证据 `Features/assets/FEAT-2026-12-20-001/` |
