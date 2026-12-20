---
id: FEAT-2026-12-18-006
type: feature
title: "Spotlight 风格启动器（居中浮动搜索浮层）"
status: implemented
priority: P2
area: "gnome-shell"
created: 2026-12-18
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-006: Spotlight 风格启动器（居中浮动搜索浮层）

## 1. 目标与非目标

- **目标**：通过 L1 系统 Shell 扩展（`macos-spotlight@macos-ui.local`）提供 macOS Spotlight 式启动器：`Super+slash`（`/`）呼出屏幕中上方居中浮动搜索框，输入即搜索并展示结果列表，方向键选择、Enter 启动、Esc 关闭并归还焦点；搜索后端复用 GNOME Shell 自带搜索提供者（应用、设置、计算器、文件等已安装 provider），不重写 provider。GNOME 原生 `Super+Space` 输入源切换保持不动。
- **非目标（明确不做）**：
  - 不替换或删除 GNOME Overview 与原生搜索，不修改 `gnome-shell` 源码或私有方法（不使用 monkeypatch；若实现必须依赖私有内部则回到 ADR 闸门）。
  - 不实现新的搜索索引/文件内容全文检索 provider（既有 provider 能力边界内）。
  - 不实现剪贴板历史、窗口切换器（属其它 Feature/既有 Alt+Tab）。
  - 不改变输入法框架本身；只处理快捷键冲突与 IME 组合输入。
- **用户价值 / 成功指标**：按 `Super+slash` ≤ 200 ms 内浮层可见且输入可打字；键盘全程完成“查→选→启动”；输入法组合输入不误触发启动；Esc 后焦点回到先前窗口；不破坏 Overview 搜索、输入源切换（`Super+Space` 仍为原生）与新用户默认设置。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 按 `Super+slash`（或点击入口预留） | 屏幕中上方出现居中浮动搜索浮层（宽度约 680 px 逻辑像素、距屏幕顶部约 20% 高度），搜索框获得焦点；空查询时显示“最近/常用应用”占位列表（来自已安装应用 provider） | 优先保留 Ubuntu/GNOME 原生设计：`Super+Space` / `Shift+Super+Space` 输入源切换保持原生默认，不被启动器占用；启动器使用非冲突的 `Super+slash` |
| 悬停 / 按下 / 禁用 | 悬停/单击结果行；选中态按下 | 结果行悬停/选中高亮；单击启动该结果并关闭浮层；无结果时显示“无匹配结果”提示 | 点击不抢搜索框焦点（点击结果行直接执行） |
| 键盘操作 | 输入文本；↑/↓ 选择；Enter 启动；Esc 关闭；Tab 不离开浮层 | ↑/↓ 在结果间移动选中并保持可见；Enter 执行当前选中项；Esc 关闭浮层并把键盘焦点还给之前的窗口；查询变化时选中回到第一项 | 全键盘可完成全部流程；输入法组合态（preedit）下 Enter/方向键先交给 IME，不误启动结果 |
| 触控 / 指针 | 触控点击结果行/关闭；触屏呼出入口 | 轻触行为与单击一致；浮层外区域点击关闭浮层 | 触控目标行高 ≥ 36 px；不拦截未打开时的任何事件 |
| 空态 / 加载 / 错误 / 边界 | 空查询、无匹配、provider 异步加载、provider 抛出错误/超时、多显示器、已打开 Overview 时触发 | 空查询显示占位建议；无匹配显示空态文案；加载中显示 spinner（≤ 300 ms 不显示避免闪烁）；单个 provider 失败不影响其它 provider 结果并记录日志；浮层在焦点显示器居中打开 | 不显示未初始化完成的空白闪屏；连续快速按键不重复创建浮层；Esc/外点总能关闭 |
| 辅助功能 | 读屏、高对比度、减少动画、200% 缩放、屏幕键盘 | 搜索框角色为 search box、有可访问名称与描述；结果数变化通过读屏可感知；每行有应用/结果名称；高对比度下背景不透明、文字可辨 | 焦点在浮层内循环并可通过 Esc 退出；不依赖毛玻璃/动画传达状态 |

- **状态定义与转移**：`closed → opening → open(query empty) ↔ open(query typing / results / no-results / loading) → closed`；Esc、点击外部、结果启动、失去焦点均回到 `closed` 并恢复此前窗口焦点。异常态：provider 单项失败降级继续显示其余结果。
- **输入校验与失败提示**：查询字符串仅作 provider 输入，不落盘；对 IME preedit 期间屏蔽 Enter/↑↓ 的触发；provider 超时（如 1 s）标记该 provider 未返回并在日志记录（不弹窗打扰）。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 浮层水平居中，垂直位于屏幕上方约 20% 处；宽度 `min(680px, 90vw)`；搜索框高约 48 px；结果行高约 36 px；结果区最多显示约 7 行后滚动；内边距 12–16 px |
| 字体 / 字重 / 层级 | 搜索输入 18 px 常规；结果主文本 14 px、副文本 12 px 次级色；分组标题 12 px semibold；全部来自系统字体 token |
| 颜色 / 主题 token | 背景使用 Shell 主题的 panel/overview 半透明表面语义 + 模糊（`backdrop-filter` 或 Shell 主题等效 token）；文字/高亮/分隔线全部使用系统主题 token；选中行用 accent token；明暗自动跟随系统 |
| 图标 / 图片 / 资源 | 结果行左侧显示应用/结果自身图标（系统图标主题）；搜索框左侧放大镜 symbolic 图标；不新增位图资源 |
| 明暗主题 / 高对比度 | 亮/暗主题下文字与背景对比度 ≥ 4.5:1；高对比度模式下禁用透明/模糊，改为不透明高对比背景与清晰边框；选中态不靠颜色单独区分（加边框/加粗） |
| HiDPI / 缩放 | 100%/200% 缩放下文字与图标清晰，宽度按逻辑像素限制不溢出屏幕；多显示器在焦点屏居中 |
| 动画 / 时长 / 缓动 | 打开 160 ms（opacity + translateY −6→0 + scale 0.985→1，`--ease-out`）、关闭 100 ms opacity（`--ease-in`）；`org.gnome.desktop.interface enable-animations=false` 或 `org.gnome.desktop.a11y.interface reduced-motion='reduce'` 时无动画直接显隐；RDP/软件渲染抑制下由 `macos-motion`（FEAT-2026-12-20-002）恢复 |
| 参考图 | 无（实现后在 `Features/assets/FEAT-2026-12-18-006/` 补亮/暗、高对比度、空态/无结果、200% 截图） |

- **与 GNOME HIG / libadwaita 的一致性说明**：优先复用 Shell 主题已有表面/圆角/焦点样式 token，不自造配色；遵循 GNOME 无障碍对比度与焦点可见性要求。

## 4. 验收标准

- [ ] **AC-1** Given 已启用扩展的 26.04 用户 when 按 `Super+slash` then 浮层在焦点屏中上方出现且搜索框获得焦点（200 ms 内）；再次按 Esc 浮层关闭且焦点回到之前窗口；GNOME 原生 `Super+Space` / `Shift+Super+Space` 输入源切换保持可用且未被启动器占用。（0.8.0 新默认 `Super+slash` 待目标机复验；历史 `Super+Space` 无头会话实测见 §7）
- [x] **AC-2** Given 浮层打开 when 输入应用名（如“终端”）then 结果列表实时更新；↑/↓ 移动选中、Enter 启动选中应用、Esc 关闭；全程不使用鼠标可完成。
- [ ] **AC-3** Given 中文输入法组合输入（preedit） when 按 Enter 或方向键 then 仅 IME 处理，不误启动结果；组合确认后再按 Enter 才启动选中项。
- [ ] **AC-4** Given 空查询、无匹配查询、provider 加载中/超时/抛错 when 观察 then 分别显示占位列表、空态文案、加载指示或降级其余结果；不卡死、可 Esc 关闭；日志记录 provider 失败。
- [ ] **AC-5** Given 读屏/高对比度/200% 缩放/多显示器/关闭动画 when 使用启动器 then 读屏可读出搜索框角色、名称与结果数；高对比度下不透明且可辨；缩放与多屏无溢出；关闭动画时无动画残留。
- [ ] **AC-6** Given 既有功能 when 验证回归 then GNOME Overview 搜索、Super 打开 Overview、输入法切换、Alt+Tab 均正常；`journalctl -b` 无新增错误；禁用扩展后浮层不可触发且无残留 actor。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/gnome-shell/extensions/macos-spotlight@macos-ui.local/`（`metadata.json`、`extension.js`、`stylesheet.css`）
  - 默认快捷键：`org.gnome.shell.extensions.macos-spotlight toggle-spotlight` 默认 `['<Super>slash']`；不修改 `switch-input-source` / `switch-input-source-backward`（保留 GNOME 原生 `Super+Space` / `Shift+Super+Space`）
  - 打包入口：FEAT-2026-12-18-010 的 `macos-ui-shell` 包
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（默认值包）、FEAT-2026-12-18-003（快捷键语义）、FEAT-2026-12-18-010（扩展包）；搜索 provider 依赖 Shell 自带搜索。输入源切换保持 GNOME 原生，启动器改为 `Super+slash`（见 BUG-2026-12-20-002）。
- 需要新增或更新的测试：`tests/spotlight/`（快捷键冲突迁移检查脚本、手工键盘/IME 验证表、日志检查）、截图矩阵。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：以 Shell 扩展 + GSettings 默认键实现，复用 Shell 搜索 provider；不修改 gnome-shell 源码、不 monkeypatch 私有内部、不保留补丁；快捷键冲突处理为可回退的 GSettings 默认值。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-shell/src/extensions/macos-spotlight@macos-ui.local/`（`extension.js`、`stylesheet.css`、`metadata.json`）、`src/schemas/org.gnome.shell.extensions.macos-spotlight.gschema.xml`（默认 `toggle-spotlight=['<Super>slash']`，0.8.0 起），由 `macos-ui-shell 0.8.0` 安装；不再迁移输入源切换（`macos-ui-defaults 0.5.0` 已移除 `switch-input-source*` 覆盖，恢复 GNOME 原生 `Super+Space` / `Shift+Super+Space`）
- 目标机验证（Ubuntu 26.04.1 / GNOME 50.1，`Features/assets/FEAT-2026-12-18-006/host-m3-verify.log`，历史：macos-ui-shell 0.2.1 + macos-ui-defaults 0.3.0 旧方案）：`verify-install.sh` 全部 PASS（旧方案含 `switch-input-source=['<Ctrl>space','XF86Keyboard']`、`switch-input-source-backward=['<Shift><Ctrl>space', ...]`、`Super+space` 已让出）；0.5.0/0.8.0 新默认（原生 `Super+Space` + Spotlight `Super+slash`）待目标机复验，脚本断言已更新
- 无头会话实测（`gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800`，测试用 `harness-extension` 注入虚拟键盘 Super+Space/字符/方向键/Enter/Esc；历史证据在 `Features/assets/FEAT-2026-12-18-006/`，当时旧默认 `Super+Space`）：
  - `m3-01-spotlight-empty.png`：按 `Super+Space`（旧默认，历史）打开居中浮动浮层（距顶约 20%，宽 680px），搜索框获得焦点，空查询显示 7 条应用建议（XTerm/Calculator/Language Support/Characters/Google Chrome/TexInfo/btop++），首项以主题 accent 高亮
  - `m3-02-spotlight-results.png`：键入 `calc` 后 150ms 防抖查询，实时显示 Calculator（应用 provider，选中）以及 Characters 远程 provider 返回的 `Runic Letter Calc` / `Pocket Calculator`（含描述/Unicode 码位），结果卡片高度随行数正确包裹
  - `m3-03-spotlight-down.png`：按 ↓ 选择移动到第二行
  - `m3-04-spotlight-closed.png`：按 Esc 关闭浮层并恢复桌面
  - `m3-05-spotlight-launch.png`：键入 `calculator` 后按 Enter 启动 Calculator 并关闭浮层；顶栏左端随之显示 Calculator
- 日志：`m3home/gs.log` 与 `gs-enter.log` 中无 `macos-spotlight`/`extension.js` 相关 JS ERROR / St-CRITICAL
- 未验证项（因此状态为 implemented，不置 verified）：
  - AC-1 的“≤200ms 打开延迟”未用计时器量化，以及 `Super+slash` 新默认按下的打开/关闭与 GNOME 原生 `Super+Space` 输入源切换的实际按键验证（待目标机复验）
  - AC-3 中文输入法 preedit 组合输入时 Enter/方向键行为（代码已用 `has_preedit()` 保护，未实际接 IME 测试）
  - AC-4 的“无匹配结果”与 provider 加载/超时/抛错降级实测（空态建议与远程 provider 正常路径已验证）
  - AC-5 读屏（搜索框/结果数可访问角色与播报）、高对比度、200% 缩放、多显示器在焦点屏打开、关闭动画实测；当前浮层复用 `popup-menu-content`/`search-entry`/`popup-menu-item` 主题样式与 `-st-accent-color`
  - AC-6 扩展禁用后无残留 actor/信号的自动化断言、Overview 搜索与 Super 打开 Overview/输入法/Alt+Tab 回归的完整手测（日志无扩展错误）
- 验证人 / 日期：2026-12-18（目标机 + 无头会话）；状态 implemented

> **2026-12-19 设计走查落地与 v1.3 几何统一**（`DESIGN.md` v1.3 §2.3–2.4 / §11.3）：卡片圆角 20（同心 12+8）、内边距 12、自然高度；搜索框外高 44/圆角 10/水平内边距 12；“建议”分节 padding 4/2/10；结果行 38/圆角 8/间距 2；深橙实心选中白字、160/100ms 动效、亮/暗主题均验证；截图 `Features/assets/DESIGN-v1.3/v13-01/02/06/07`；偏差 D1 搜索图标、D6 焦点环近似保留。本记录 §3 早期数值为历史规划，后续以 `DESIGN.md` 为准。

> **2026-12-20 更新**：Spotlight 工作区响应式定位见 [FEAT-2026-12-20-004](FEAT-2026-12-20-004-common-display-compatibility.md)，全部可见文案本地化见 [FEAT-2026-12-20-005](FEAT-2026-12-20-005-system-language-localization.md)。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；交互/视觉规范与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级（11 条 Feature 规划）；待所属里程碑开工 |
| 2026-12-18 | → implemented（AC-1/AC-2 通过） | 新增 `macos-spotlight@macos-ui.local`（`macos-ui-shell 0.2.1`）与输入源切换迁移（`macos-ui-defaults 0.3.0`）；无头会话虚拟键盘实测 Super+Space 打开、空态建议、`calc` 实时结果、↓ 选择、Esc 关闭、Enter 启动 Calculator；日志无扩展错误；其余 AC 待补 |
| 2026-12-19 | implemented（v1.1 视觉/建议/动效落地） | `macos-ui-shell 0.6.0`：44px/10px 矩形搜索框（自有类，去 Yaru 胶囊）、16px/12px 卡片 + 边框 + 深阴影、38px 结果行、深橙实心选中 + 白字、打开 160ms 位移/缩放/透明 + 关闭 100ms、空态“建议”按使用频率 + 收藏 ≤7、亮/暗双主题；截图 `Features/assets/DESIGN-v1.1/v11-04…v11-08`；搜索图标缺失登记 D1，St 阴影/模糊近似 D4；`DESIGN.md` v1.2 §11.1 |
| 2026-12-19 | implemented（v1.3 统一几何语言） | `macos-ui-shell 0.6.2`：卡片 R20（=内边距 12 + 行 R8 严格同心）、搜索框外高 44（内容 42 + 1px 边框）/R10/水平内边距 12、分节标题 padding 4/2/10、行高 38/R8/间距 2、状态块 padding 4/12/0/12、`_layout()` 改 St 自然高度（底部留白 12px 对齐顶/左/右；空态建议 680×227、结果态 680×196）；证据 `Features/assets/DESIGN-v1.3/v13-01/02/06/07`；D1 搜索图标、D6 焦点环近似保留 |
| 2026-12-20 | implemented（快捷键默认值修正，待目标机复验） | BUG-2026-12-20-002：按“优先 Ubuntu 原生设计”停止迁移输入源切换，移除 `switch-input-source*` 覆盖恢复 `Super+Space` / `Shift+Super+Space`（macos-ui-defaults 0.5.0）；Spotlight 默认 `toggle-spotlight` 改为 `['<Super>slash']`（macos-ui-shell 0.8.0）；`verify-install.sh`（两包）断言已更新 |
| 2026-12-20 | implemented（远程抑制下动画门控修正，待自动化/视觉验证） | FEAT-2026-12-20-002 / ADR-0006：`_animationsEnabled()` 不再读受 Shell 远程/软件渲染抑制的 `St.Settings.enable_animations`，改读用户 `org.gnome.desktop.interface enable-animations` 与 `org.gnome.desktop.a11y.interface reduced-motion`；与 `macos-motion` 配合使 160/100ms 打开/关闭过渡在 RDP 抑制下恢复，`reduced-motion='reduce'` 或关闭动画时直接显隐；metadata version 2；定向门控测试与视觉证据见 FEAT-2026-12-20-002 §7 待补项 |
| 2026-12-20 | implemented（工作区响应式 + 本地化） | `_layout()` 使用当前显示器 `getWorkAreaForMonitor()`：宽 `min(680,90%工作区宽)` 居中，顶 `工作区 y + 20%工作区高` 按 4px 网格，短视口按 12px 底部安全距上移；15 逻辑视口（960×540–3840×2160）300 PASS（FEAT-2026-12-20-004）；提示“Search apps, settings and calculator…/搜索应用、设置和计算器…、Suggestions/建议、Searching…/搜索中…、No results/无匹配结果、No suggestions/无可用建议”改 gettext 跟随系统语言（en_US/zh_CN 7+7 PASS，FEAT-2026-12-20-005）；`macos-ui-shell 0.12.0` |
