---
id: FEAT-2026-12-18-005
type: feature
title: "macOS 风格顶栏布局（左应用区 / 中时钟 / 右状态区）"
status: implemented
priority: P1
area: "gnome-shell"
created: 2026-12-18
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-005: macOS 风格顶栏布局（左应用区 / 中时钟 / 右状态区）

## 1. 目标与非目标

- **目标**：通过 L1 系统 Shell 扩展（`macos-top-bar@macos-ui.local`）将 GNOME 50 顶栏调整为 macOS 菜单栏式布局：**左侧=活动应用名称/菜单区占位，中间=时钟（相对整屏水平居中），右侧=系统状态区（Quick Settings、输入源等原有控件）**；保持 GNOME panel 原有交互与无障碍。所有用户默认启用。
- **非目标（明确不做）**：
  - 不实现应用菜单内容与动作（属 FEAT-2026-12-18-007 全局菜单栏）；本 Feature 左侧仅显示当前聚焦应用名称（无聚焦应用时显示“桌面”）。
  - 不 monkeypatch/覆盖 Shell 私有方法或字段，不修改 `gnome-shell` 包；只使用公开扩展入口、actor 属性与 CSS（若实现中发现必须依赖私有内部，停止并回到 ADR 闸门）。
  - 不改 GDM 登录界面、不改 Overview 内的面板行为、不改锁屏。
  - 不改动右侧状态区控件的原有功能（Quick Settings、通知、输入源、辅助功能菜单）。
- **用户价值 / 成功指标**：登录即见左应用名、中时钟、右状态区的三段式顶栏；时钟在任意窗口宽度下保持屏幕几何居中；原有状态区按钮、日历通知弹层、快捷键全部可用；卸载后顶栏恢复 GNOME 50 默认布局。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 登录进入桌面 | 顶栏左端显示当前聚焦窗口所属应用名称；屏幕正中显示日期/时间；右端保留状态区图标（Quick Settings/输入源/通知等） | 无聚焦应用时左侧显示“桌面”；应用名过长以省略号截断，不挤压时钟或状态区 |
| 悬停 / 按下 / 禁用 | 悬停/点击时钟、状态区按钮、应用名区域 | 时钟点击打开日历/通知弹层（原生）；状态区按钮行为原生；左侧应用名区域点击打开真实应用/窗口动作菜单（见 [FEAT-2026-12-20-003](FEAT-2026-12-20-003-app-name-menu-real-actions.md)） | 保留原生 tooltip、键盘可达与焦点环；应用名区域不抢状态区按钮状态 |
| 键盘操作 | Super+V 通知、Super+S 等系统快捷键；焦点在顶栏时方向键/Tab | 保持 GNOME 50 默认快捷键与顶栏焦点行为；左侧应用名不新增 Tab 焦点陷阱；应用菜单内键盘导航见 FEAT-2026-12-20-003 | 不新增/占用全局快捷键；面板元素键盘可达性与基线一致 |
| 触控 / 指针 | 触控点击时钟/状态区；顶部边缘手势 | 与 GNOME 默认行为一致（点击弹出日历/Quick Settings，顶部热区不变） | 不改 upper-edge 手势/热区逻辑 |
| 空态 / 加载 / 错误 / 边界 | 无聚焦窗口/桌面；全屏应用（视频/游戏）；多显示器；RTL 语言 | 无聚焦应用显示“桌面”；全屏时顶栏显隐遵循 GNOME 原生自动隐藏；多显示器仅主屏显示；RTL 下左右区域镜像（状态区在左、应用区在右，时钟仍居中） | 不出现时钟与左/右区域重叠；应用名不进入状态区 |
| 辅助功能 | 读屏、高对比度、减少动画、200% 缩放 | 左侧应用名的可访问名称/角色正确（可读“当前应用：<名称>”）；状态区与时钟的可访问名称保持原生；高对比度下背景与文字可辨 | 不依赖颜色/位置单独传达信息；缩放后无截断 |

- **状态定义与转移**：应用名区域随聚焦窗口变化（focus-app-changed 由扩展监听）更新文本；面板显隐遵循 Shell 原生状态（overview、全屏、锁屏）。扩展自身状态：启用 ↔ 禁用。
- **输入校验与失败提示**：应用名来自 `Shell.WindowTracker.get_focus_app()`，空值回退“桌面”；扩展禁用或加载失败时顶栏保持 GNOME 默认（时钟在中间偏左？），不阻断 Shell 启动。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 顶栏保持 GNOME 50 默认高度；左侧应用名距左边缘 12 px；时钟以屏幕中心线居中对齐（不随左右内容宽度漂移）；状态区保持靠右原生间距；三区互不重叠 |
| 字体 / 字重 / 层级 | 应用名使用系统顶栏字体 token（约 12–13 px、semibold），颜色使用 panel foreground token；时钟与状态区沿用 Yaru/Adwaita 默认样式 |
| 颜色 / 主题 token | 背景、前景、阴影全部复用系统顶栏主题（Yaru/Adwaita）；不写死颜色；明暗自动跟随 |
| 图标 / 图片 / 资源 | 左侧可选使用聚焦应用小图标或纯文本（默认纯文本，避免额外资源）；不新增图片资源 |
| 明暗主题 / 高对比度 | 亮色/暗色下应用名对比度 ≥ 4.5:1；高对比度模式下使用系统高对比度面板样式，不遮盖时钟 |
| HiDPI / 缩放 | 100% 与 200% 缩放下文字/图标清晰、不截断；带分数缩放时居中仍按逻辑像素对齐 |
| 动画 / 时长 / 缓动 | 应用名切换不新增动画（直接更新）；系统关闭动画时无残留；若加淡入淡出需 ≤ 150 ms 并遵守 `enable-animations=false` |
| 参考图 | 无（实现后在 `Features/assets/FEAT-2026-12-18-005/` 补亮/暗、焦点、RTL、200%、全屏截图） |

- **与 GNOME HIG / libadwaita 的一致性说明**：扩展只重排/增添 actor 与 CSS 类，不改上游主题色；使用系统主题 token（`-st-` / GNOME Shell CSS 变量）并朝上游 HIG 的 panel 样式靠拢。

## 4. 验收标准

- [x] **AC-1** Given 已启用 `macos-top-bar` 扩展的 26.04 新用户登录 when 打开并切换不同应用 then 顶栏左端显示聚焦应用名称，屏幕正中显示时钟，右端为状态区；时钟中心与屏幕中心水平偏差 ≤ 1 px（截图/像素测量证据）。
- [ ] **AC-2** Given 时钟、状态区按钮、应用名区域 when 悬停/点击 then 时钟日历与 Quick Settings 等原生交互全部可用，tooltip 与状态无回归；点击应用名打开真实应用菜单（验收见 FEAT-2026-12-20-003）。
- [ ] **AC-3** Given 键盘用户/读屏用户 when 操作顶栏 then 快捷键行为与基线一致；左侧应用名可被读屏读出且角色/名称正确；无新增 Tab 焦点陷阱；键盘可到达时钟与状态区。
- [ ] **AC-4** Given 无聚焦窗口（桌面）、长应用名、全屏应用、多显示器、RTL 语言、200% 缩放 when 观察 then 分别显示“桌面”、省略号截断不重叠、全屏自动隐藏遵循原生、仅主屏显示、RTL 镜像、缩放无截断；`journalctl -b` 无新增错误。
- [ ] **AC-5** Given 明暗主题、高对比度、关闭动画 when 切换 then 对比度达标、高对比度下三区可辨、无动画残留或不必要动画。
- [ ] **AC-6** Given 禁用或卸载扩展并重新登录 when 观察顶栏 then 恢复 GNOME 50 默认面板布局（时钟回到右侧状态区），Shell 正常启动，无错误日志、无残留文件。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/gnome-shell/extensions/macos-top-bar@macos-ui.local/metadata.json`（`shell-version: ["50"]`；26.10 另建 `"51"` 构建）
  - `extension.js`、`stylesheet.css`（随 FEAT-2026-12-18-010 的 `macos-ui-shell` 包交付）
  - 启用默认值：`/usr/share/glib-2.0/schemas/99-macos-ui.gschema.override` 的 `[org.gnome.shell:ubuntu] enabled-extensions`
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（默认值包）、FEAT-2026-12-18-010（扩展包交付）；FEAT-2026-12-18-007 将填充左侧菜单内容。
- 需要新增或更新的测试：`tests/top-bar/verify-layout.sh`（扩展启用状态、读取 actor 几何位置）、截图矩阵（亮/暗/高对比度/RTL/200%/全屏/多屏）、禁用回滚检查。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：仅新增并启用 GNOME Shell 扩展（上游支持的扩展机制）与 CSS，不改 gnome-shell/mutter 包、不覆盖私有方法；若实现需要 monkeypatch Shell 私有内部再触发 ADR 闸门。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/`（`extension.js`、`stylesheet.css`、`metadata.json`），由 `macos-ui-shell` 包安装到 `/usr/share/gnome-shell/extensions/`
- 实现说明：GNOME 50.1 的 user/ubuntu 会话模式已原生把 `dateMenu` 放在面板 `center` 盒（`js/ui/sessionMode.js`：`center: ['dateMenu']`），因此“时钟居中”由系统原生提供；扩展负责在左侧插入聚焦应用名指示器（`PanelMenu.Button`，经公开的 `Main.panel.addToStatusArea(..., 0, 'left')`）、隐藏 Activities 胶囊、监听 `Shell.WindowTracker notify::focus-app` 更新名称（无聚焦应用为“桌面”）；点击行为自 2026-12-20 起由 [FEAT-2026-12-20-003](FEAT-2026-12-20-003-app-name-menu-real-actions.md) 提供真实应用/窗口动作菜单（原不可交互占位已移除）
- 测试环境：Ubuntu 26.04.1 / GNOME 50.1，`macos-ui-shell 0.1.1` 系统级安装；无头会话验证
- 视觉证据（`Features/assets/FEAT-2026-12-18-005/`）：
  - `m2-01-desktop.png` / `m2-03-ubuntu-desktop.png`：顶栏左端“桌面”（Activities 胶囊已隐藏）、时钟居中、右端状态区
  - `m2-02-editor.png` / `m2-04-ubuntu-editor.png`：打开 Text Editor 后左端显示“Text Editor”，时钟与状态区保持；GTK4 交通灯按钮同时保持左置
- 日志：`m2home/gs.log` 无 macos-top-bar / extension.js 相关 JS ERROR 或 St-CRITICAL（启动期曾因在入舞台前测宽触发 St critical，已在 0.1.1 改为 `notify::mapped` 后截断并释放时断开 tracker 信号；修复后 grep 为空）
- 未验证项（因此状态为 implemented，不置 verified）：
  - AC-2 时钟点击日历/通知弹层与状态区按钮点击的实测（沿用原生控件，未在无头环境点开）
  - AC-3 读屏可访问名称与 Tab/键盘导航实测（代码设置 `accessible_name` 为应用名）
  - AC-4 长应用名省略、RTL 镜像、全屏自动隐藏、多显示器、200% 缩放
  - AC-5 暗色主题与高对比度下的顶栏截图、关闭动画
  - AC-6 禁用扩展/卸载 `macos-ui-shell` 后恢复 Activities 胶囊与默认面板；`journalctl` 回归
- 验证人 / 日期：2026-12-18（无头安装版 + Ubuntu 模式截图）；状态 implemented

> **2026-12-19 设计走查落地与 v1.3 几何修正**（`DESIGN.md` v1.3 §2.3–2.4 / §11.3）：顶栏 28px、面板字重 500、应用名 13/600 最大宽 240、菜单标题 13/500；可见胶囊 24px/圆角 6px（2px 透明边框 + 外半径 8px），命中区仍 28px；截图 `Features/assets/DESIGN-v1.3/v13-03-topbar-appname-hover.png`、`v13-05-global-menu-hover.png`。本记录 §3 早期数值为历史规划，后续以 `DESIGN.md` 为准。

> **2026-12-20 更新**：应用名响应式宽度/截断与顶栏文案本地化分别见 [FEAT-2026-12-20-004](FEAT-2026-12-20-004-common-display-compatibility.md) 与 [FEAT-2026-12-20-005](FEAT-2026-12-20-005-system-language-localization.md)。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；顶栏布局、视觉规范与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级（11 条 Feature 规划）；待所属里程碑开工 |
| 2026-12-18 | implemented（核心布局验证通过） | 新增 `macos-ui-shell` 0.1.1 与扩展 `macos-top-bar@macos-ui.local`；无头会话与 `--mode=ubuntu` 截图显示左应用名（桌面/Text Editor）、中时钟、右状态区，Activities 隐藏；日志无扩展错误；其余交互/无障碍/主题项待补，保持 implemented |
| 2026-12-19 | implemented（v1.1 顶栏细节落地） | `macos-ui-shell 0.6.0`：`#panel` 高度 28px、字重 500；应用名 13px/600、最大宽 240px；菜单标题 13px/500、padding 0 8px；panel-button padding 8/4、圆角 6；截图 `Features/assets/DESIGN-v1.1/v11-01-desktop.png`、`v11-02-editor-light.png`、`v11-06-global-menu.png`；`DESIGN.md` v1.2 §11.1 |
| 2026-12-19 | implemented（v1.3 顶栏几何修正） | `macos-ui-shell 0.6.2` 用 `border:2px solid transparent; border-radius:8px` 抵消 Yaru 3px 透明边框裁剪：可见胶囊由 22px/≈3px 修正为 **24px/6px**，命中区仍为 28px 顶栏高；证据 `Features/assets/DESIGN-v1.3/v13-03-topbar-appname-hover.png`、`v13-05-global-menu-hover.png`；`DESIGN.md` v1.3 §2.3–2.4/§11.3 |
| 2026-12-20 | implemented（应用名点击改为真实动作，边界变更） | 用户反馈应用名点击只有占位、没有实际用途；新增 [FEAT-2026-12-20-003](FEAT-2026-12-20-003-app-name-menu-real-actions.md)（真实应用/窗口动作菜单）并写 `ADR/v2.0/ADR-0007` 替代 ADR-0001；`macos-top-bar` metadata version 2、`macos-ui-shell` 0.11.0；本 Feature 的应用名点击行为改为引用新 Feature，布局/时钟/状态区不变；目标机验证待执行 |
| 2026-12-20 | implemented（响应式几何 + 本地化） | 应用名最大宽度改响应式 `min(240px,max(96px,16vw))` 并在 Pango 布局后 idle 截断（960×540→153px…≥1500→240px），15 逻辑视口无时钟/菜单重叠（`tests/display-compat/` 300 PASS，FEAT-2026-12-20-004）；顶栏应用名“桌面/Desktop”与应用名菜单全部文案改 gettext 跟随系统语言（en_US/zh_CN，FEAT-2026-12-20-005）；`macos-ui-shell 0.12.0` |
