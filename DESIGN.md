# DESIGN.md — Mac 风格 GNOME 交互体系 · 设计语言与样式规范

| 项 | 值 |
|---|---|
| 文档 ID | `DESIGN-2026-12-19` |
| 版本 | v1.8（2026-12-20 常见显示屏响应式兼容 + 系统语言 gettext 本地化：§2.9、§4、§7、§9.7、§10、§11.8） |
| 上一版 | v1.7（2026-12-20 远程/软件渲染会话恢复过渡：macos-motion + 菜单悬停切换：§2.7、§9.3、§10、§11.7） |
| 日期 | 2026-12-20 |
| 适用基线 | Ubuntu 26.04 LTS（resolute）/ GNOME Shell 50.1 / Wayland-only / GTK 4.22 / libadwaita 1.9 / Yaru 26.04 |
| 作用域 | 本项目的所有视觉与交互呈现：窗口装饰、顶栏与菜单、下拉/弹出层、Dock、Spotlight 启动器、图标、焦点与状态、动效 |
| 关系 | 本文是视觉/交互规范的**上游**：`Features/` 的“视觉规范/验收标准”应引用本文的章节与 token；`ADR/` 决定实现边界（能否改 Shell/Mutter、使用私有 API、补丁通道等），本文不替代 ADR |

> **规范用语**：**MUST** = 必须满足，验收可判失败；**SHOULD** = 强烈建议，偏离须在设计偏差表登记并说明；**MAY** = 可选。除非特别说明，所有尺寸均为**逻辑像素（logical px，@1x）**，在 200% 缩放下按比例保持视觉效果；时间单位为 **ms**。

---

## 0. 为什么要一份全局设计语言

当前实现是“功能正确、视觉拼装”：顶栏继承 GNOME 的粗体与 ~32px 高度、Spotlight 搜索框继承 Yaru 的 999px 胶囊并配 Ubuntu 橙色选中态、Dock 图标是 Ubuntu 默认的 40px、窗口交通灯沿用 Adwaita 调色板。单个控件都能用，但放在一起不像 macOS 的秩序感——因为**度量、层级、色彩预算和运动语法不是一套系统**。

本文从设计师视角重新定义整套系统：先确定设计观点与原则，再给出可执行的 token（颜色、字体、间距、圆角、阴影、材质、图标、动效），最后落到每个组件的精确尺寸/位置/状态/曲线，并附上“当前实现差距清单”和平台降级边界，让任何实现者不看截图也能做出同一套观感。

参考基线（公开 HIG 经验值 + 在目标机实测的 GNOME/Yaru 数据，详见 §12）：

- macOS 人机界面指南的经典视觉语法：克制的表面、层级分明的材质、12px 圆形交通灯、24px 菜单栏、居中 Spotlight、底部浮动 Dock、以 `ease-out` 为主的短动效；
- GNOME HIG / libadwaita 1.9 / Yaru 26.04 的可实现边界（实测：`#panel` 高 `2.2em` 且 `font-weight: bold`；`.popup-menu-content` 圆角 `20px`/`16.8px`、内边距 `6px`；`.search-entry` 圆角 `999px`；Ubuntu Dock 默认 `dash-max-icon-size=40`；默认 accent `orange`、字体 `Adwaita Sans 11`）；
- 可用性研究：Fitts 定律（屏幕边缘/顶栏与底部 Dock 的无限深度）、Doherty 阈值（<400ms 才感觉连贯）、WCAG 2.2（对比度 4.5:1/3:1、24×24 目标尺寸、焦点可见、减少动画）。

---

## 1. 设计观点与原则

### 1.1 我们做的是“Mac 的秩序”，不是“把 GNOME 涂成 macOS”

保留 GNOME/Yaru/libadwaita 的底层能力与系统设置（深色模式、强调色、高对比度、缩放、RTL），在此之上移植 macOS 的**设计语法**：几何比例、字体层级、表面/材质关系、留白节奏、运动节奏。凡是 Linux 工具包画不到或会破坏稳定性的部分（Qt/Firefox/Chromium 自绘标题栏、St 无背景模糊、libadwaita 窗口控制内部尺寸），按 §10 显式降级，不用“看起来差不多”的硬造近似。

### 1.2 五条原则

1. **克制（Restraint）**：85% 的中性表面 + 10% 的层级阴影/材质 + ≤5% 的强调色。颜色是信息，不是装饰。没有必要的颜色不出现。
2. **层级由明度与留白建立**：surface 级别差 3–8% 明度 + 1px 发丝边框 + 低透明大模糊阴影；禁止重描边、重投影、渐变堆叠。
3. **光学对齐优于几何对齐**：图标居中以视觉重心为准（2px 光学留白），标题在窗口中居中而非在剩余空间居中，圆点组与窗口左缘留 12px 呼吸。
4. **动效服务因果，不表演**：状态反馈 ≤100ms，进入 150–250ms，退出比进入快 20–30%；结构性界面不用弹跳/过冲；直接操纵（拖拽、Dock 放大）才允许 spring。
5. **可读性与可达性是硬约束**：对比度、24px 最小命中区、键盘焦点、减少动画、200% 缩放、RTL 镜像优先于逐像素复刻；无法同时满足时在偏差表记录。

### 1.3 视觉比例预算（每屏）

| 元素 | 预算 |
|---|---|
| 中性表面/文字（背景、分隔、正文） | ≥ 85% 可视面积 |
| 材质与层级（阴影、模糊、边框） | 约 10% |
| 强调色（accent：焦点、选中、主要动作） | ≤ 5%；单一视图中实心 accent 填充面积 ≤ 2%（一个选中行/按钮为上限） |
| 语义色（红/黄/绿） | 仅限窗口交通灯、状态徽标、错误提示；不得用作装饰或大面积背景 |

---

## 2. 设计 Token

Token 名是**规范的公共接口**。实现应将本表落地为单一 token 源（建议 `design/tokens.css` + `design/tokens.json`），扩展/主题 CSS 只引用 token 或系统 token，**MUST NOT** 在组件内散落魔法色值与魔法时长。亮/暗值必须成对定义。

### 2.1 颜色 Token

**基础表面与文本（亮色 / 暗色）**

| Token | 亮色 | 暗色 | 用途与约束 |
|---|---|---|---|
| `--bg-window` | `#F6F6F7` | `#242426` | 窗口外框/标题栏/工具栏背景 |
| `--bg-content` | `#FFFFFF` | `#1C1C1E` | 窗口内容区、列表底 |
| `--bg-sidebar` | `#EFEFF1` | `#202022` | 侧边栏、分栏面板 |
| `--bg-elevated` | `#FFFFFF` | `#2C2C2E` | 不透明弹层/卡片（材质降级时的实体） |
| `--bg-control` | `#FFFFFF` | `#3A3A3C` | 按钮/分段控件静止表面（配 1px `--border`） |
| `--bg-input` | `#FFFFFF` | `#2C2C2E` | 输入框、搜索框 |
| `--text-primary` | `#1D1D1F` | `#F5F5F7` | 正文/标题（对比：亮 16.8:1 on white；暗 15.3:1 on window） |
| `--text-secondary` | `#6E6E73` | `#A1A1A6` | 说明、副标题、时间/码位（对比：亮 5.07:1 on white，4.66:1 on window；暗 6.5:1+） |
| `--text-tertiary` | `#86868B` | `#8E8E93` | 仅用于 ≥18px 文本、禁用态或图标/图形；**MUST NOT** 用于 ≤13px 的正文/说明（不足 4.5:1） |
| `--text-disabled` | `#AEAEB2` | `#5E5E63` | 禁用文字/图标（不承担必须可读的信息） |
| `--text-on-accent` | `#FFFFFF` | `#FFFFFF` | accent 实心上的文字（对比 5.57:1 亮 / 4.93:1 暗） |
| `--accent` | `#E95420` | `#F37329` | 焦点环主色、开关、图形/图标高亮；亮色 on white 3.65:1（图形 ≥3:1），暗色 on #1C1C1E 5.91:1；文字请用 `--accent-text` |
| `--accent-text` | `#C7461A` | `#F37329` | accent 色文字/链接（≤13px 文本：亮 4.86:1 on white；暗 5.91:1 on #1C1C1E） |
| `--accent-fill` | `#C7461A` | `#C7461A` | 选中行、主按钮、菜单激活项实心填充（配白字 4.86:1） |
| `--accent-fill-hover` | `#B33E16` | `#B33E16` | 实心 accent 悬停（白字 5.87:1） |
| `--accent-fill-active` | `#A03612` | `#A03612` | 实心 accent 按下（白字 6.5:1） |
| `--accent-subtle` | `rgba(233,84,32,0.12)` | `rgba(243,115,41,0.20)` | 非文本选中/提示底色、图标选中底 |
| `--focus-ring` | `#E95420` | `#F37329` | 键盘焦点环主色：2px 实心环 + 2px 同色 25% 外晕（见 §8.1） |
| `--border` | `rgba(0,0,0,0.10)` | `rgba(255,255,255,0.12)` | 控件/卡片 1px 发丝边框 |
| `--border-strong` | `rgba(0,0,0,0.18)` | `rgba(255,255,255,0.22)` | 输入框、分段控件、需要强调的边界 |
| `--separator` | `rgba(0,0,0,0.08)` | `rgba(255,255,255,0.10)` | 分隔线/菜单分隔 |
| `--control-hover` | `rgba(0,0,0,0.06)` | `rgba(255,255,255,0.10)` | 悬停覆盖层（非 accent） |
| `--control-active` | `rgba(0,0,0,0.12)` | `rgba(255,255,255,0.18)` | 按下覆盖层 |
| `--overlay-dim` | `rgba(0,0,0,0.20)` | `rgba(0,0,0,0.42)` | Spotlight/模态遮罩 |

> **底色与 accent 的决策（2026-12-19 确认）**：**保留 Ubuntu 系统本身的底色与默认 accent**——默认 accent 保持 **Ubuntu 橙 `#E95420`**，不做 macOS 蓝默认；本设计语言只做细节调整（尺寸、间距、圆角、层级、状态、动效）。底色（窗口/内容/侧栏/控件表面）来自 Yaru 26.04 系统主题；表中表面色为与 Yaru 等效的参考值（Yaru 亮色窗口/内容≈`#F6F6F7`/`#FFFFFF`，暗色≈`#242426`/`#1C1C1E`），落地时 **MUST** 优先引用系统/Yaru 主题 token（GTK `@theme_bg_color`/`@theme_base_color`、Shell 主题 surface）；若表值与系统主题实际值有出入，**以系统主题为准**，不覆盖 Yaru 底色。
>
> 用户在系统设置中切换 accent 时，`--accent` / `--accent-fill` 按所选 accent 派生：`--accent-fill` 取"白字对比 ≥4.5:1"的加深档（默认橙即 `#C7461A`），`--accent-text` 取"在内容底色上 ≥4.5:1"的加深/提亮档。

**材质 Token（半透明 + 背景模糊；不可模糊时按降级列取值）**

| Token | 亮色 | 暗色 | 模糊/降级 |
|---|---|---|---|
| `--material-bar` | `rgba(246,246,248,0.80)` | `rgba(28,28,30,0.78)` | `backdrop-filter: blur(24px) saturate(180%)`；无模糊能力时用 `#F6F6F8` / `#1C1C1E` 96% 不透明，禁止低于 0.92 的纯色叠加 |
| `--material-popover` | `rgba(246,246,248,0.82)` | `rgba(40,40,42,0.80)` | `blur(32px) saturate(180%)`；降级 `--bg-elevated` + 1px `--border` |
| `--material-dock` | `rgba(246,246,248,0.62)` | `rgba(32,32,34,0.66)` | `blur(28px) saturate(180%)`；降级 `rgba(246,246,248,0.94)` / `rgba(32,32,34,0.94)` |
| `--material-tooltip` | `rgba(255,255,255,0.92)` | `rgba(44,44,46,0.92)` | 小面积；`blur(16px)` 可选；降级 solid |

**交通灯语义色（不随 accent 变化；明暗主题共用同一组色，靠边框/字形保证可见性）**

| Token | 静止 | 悬停/组内激活 | 按下 | 说明 |
|---|---|---|---|---|
| `--traffic-close` | `#FF5F57` | `#F2524A` | `#D94138` | 关闭 |
| `--traffic-minimize` | `#FEBC2E` | `#F0AA1B` | `#D49210` | 最小化 |
| `--traffic-maximize` | `#28C840` | `#22B337` | `#1B9A2E` | 最大化/全屏 |
| `--traffic-glyph` | `rgba(0,0,0,0.55)` | `rgba(0,0,0,0.62)` | `rgba(0,0,0,0.70)` | × / − / + 字形；仅在组悬停或按下时显示 |
| `--traffic-border` | `rgba(0,0,0,0.14)` | — | — | 每个圆点内描边 1px（亮）；暗色标题栏用 `rgba(0,0,0,0.28)` |

**状态色（仅用于状态反馈/危险操作/成功提示，不得用于装饰）**

| Token | 亮色 | 暗色 | 用途 |
|---|---|---|---|
| `--status-danger` | `#D70015` | `#FF453A` | 错误、破坏性按钮文字/图标 |
| `--status-warning` | `#B25000` | `#FF9F0A` | 警告文字/图标 |
| `--status-success` | `#1F8A2E` | `#30D158` | 成功状态 |
| `--status-info` | `#0066CC` | `#64D2FF` | 信息提示 |

> 语义色对文字使用时必须满足 4.5:1（上表已按目标背景挑选）；仅作图形/状态点时 ≥3:1，并且**不得仅靠颜色传达状态**（配图标形状/文字/读屏名称）。

### 2.2 字体与字阶 Token

**字体栈（Linux 无 SF Pro 版权字体时）**

```
--font-ui: "SF Pro Text", "SF Pro Display", "Inter", "Adwaita Sans", "Ubuntu Sans",
           "Noto Sans CJK SC", "Source Han Sans SC", system-ui, sans-serif;
--font-mono: "SF Mono", "JetBrains Mono", "Adwaita Mono", "Ubuntu Mono", "DejaVu Sans Mono", monospace;
```

- macOS 的 SF Pro 不可再分发。**SHOULD** 随主题打包 **Inter**（SIL OFL，与 SF 度量相近）作为主 UI 字体，CJK 回退 `Noto Sans CJK SC`；若暂不打包字体，则以系统 `Adwaita Sans / Ubuntu Sans` 回退，但字号/字重层级仍按本表执行。
- 等宽字体仅用于代码/终端；时钟、计数器等需要等宽数字的场景使用 `font-variant-numeric: tabular-nums`（或对应 OpenType `tnum`），不切换字体族。

| Token | 字号/行高 (px) | 字重 | 字距 | 用途 |
|---|---|---|---|---|
| `--type-large-title` | 26 / 32 | 700 | -0.02em | 欢迎/关于等大标题页（少用） |
| `--type-title-1` | 22 / 28 | 700 | -0.015em | 设置页主标题 |
| `--type-title-2` | 17 / 22 | 600 | -0.01em | 对话框/卡片标题、搜索结果分组标题可选 |
| `--type-title-3` | 15 / 20 | 600 | -0.005em | 小标题、设置分组标题 |
| `--type-headline` | 13 / 18 | 600 | 0 | 窗口标题、面板标题、重要标签 |
| `--type-body` | 13 / 18 | 400 | 0 | 默认正文、控件文字、菜单项 |
| `--type-callout` | 12 / 16 | 400 | 0 | 辅助说明、次级信息、菜单快捷键 |
| `--type-subheadline` | 11 / 14 | 600 | 0.01em | 分区标题、表头、小标签 |
| `--type-footnote` | 11 / 14 | 400 | 0.01em | 元数据、状态、时间戳 |
| `--type-caption` | 10 / 13 | 500 | 0.02em | 徽标/角标；仅短标签 |
| `--type-menubar` | 13 / 18 | 500 | 0 | 顶栏菜单标题、应用名（应用名 600） |
| `--type-menu-item` | 13 / 18 | 400 | 0 | 下拉菜单项（激活/选中 500 可选） |
| `--type-spotlight-input` | 18 / 24 | 400 | 0 | Spotlight 输入文字/占位符 |
| `--type-spotlight-title` | 14 / 18 | 500 | 0 | Spotlight 结果标题 |
| `--type-spotlight-meta` | 12 / 16 | 400 | 0 | Spotlight 结果描述/码位、状态文案 |
| `--type-label` | 12 / 16 | 500 | 0 | 按钮/分段控件标签；小按钮可降 11/14 |
| `--type-tooltip` | 12 / 16 | 400 | 0 | 工具提示 |

规则：
- 正文（≤13px）**MUST** 不小于 11px；10px 仅限短徽标（≤6 字符/数字），不可承载完整句子。
- 不允许伪造斜体或假粗体；中文使用系统 CJK 字体的 400/500/600/700 对应档。
- 单行说明/标题溢出用尾部省略号（`…`），**MUST** 保留完整名称的可访问名称/tooltip；多行正文最大宽度约 68–72 个西文字符（约 680px @13px），超过需换行而非缩小字号。
- 顶栏/菜单栏/窗口标题不得继承 GNOME/Yaru 的 `font-weight: bold`（700）；按上表 500/600 使用。

### 2.3 间距、网格与布局 Token（统一间距语法）

本设计采用**三层网格**，禁止在组件内写无来源的孤立数值：

- **光学半步 2px**：仅用于紧凑控件内部、同一列表可选中项之间的缝隙，以及允许的圆角光学容差；不得用于页面/区块留白。
- **结构单位 4px**：控件高度、内边距、图标与文字间隙的整数倍（24/28/32/36/40/44/48/52/56/64 等）。
- **布局节奏 8px**：容器内边距、卡片块间距、分组/分区节奏；12/16/20/24/32/40/48/64 由此派生。

**间距 Token（唯一允许值表）**

| Token | 值 (px) | 语义与允许用途 |
|---|---|---|
| `--space-0-5` | 2 | 紧凑可选中项的项间隙（菜单/Spotlight 行）、允许的圆角光学容差 |
| `--space-1` | 4 | 微间距：工具提示垂直内边距、Dock 命中槽间距、工具栏紧邻目标间隔 |
| `--space-1-5` | 6 | 紧凑内边距：Spotlight 行上下内边距、菜单分隔 block 上下内边距、工具提示目标偏移 |
| `--space-2` | 8 | 标准间距：16px 图标↔文字、卡片块间距、状态区图标间距、Dock 上下内边距、顶栏可见胶囊水平 padding、分隔线上下视觉留白 |
| `--space-2-5` | 10 | 紧凑列表/菜单水平内边距：菜单外内边距、菜单项/Spotlight 行/分节标题左右内边距、Dock 左右内边距、24px 图标↔文字 |
| `--space-3` | 12 | 标准容器内边距：Spotlight 卡片、搜索框水平内边距、顶栏/窗口外侧留白、状态块左右内边距、交通灯左缘（目标）与圆点间隙（目标） |
| `--space-4` | 16 | 内容区边距、分组间距、Spotlight 标题↔右侧元信息最小间距 |
| `--space-5` | 20 | 大容器内边距、展示型空态留白 |
| `--space-6` | 24 | 分区间距、浮层距屏幕边缘安全值 |
| `--space-8` | 32 | Dock 分隔条高度、页面区块间距 |
| `--space-10` | 40 | 大留白（引导、空态） |
| `--space-12` | 48 | 页面级留白 |
| `--space-16` | 64 | Dock 容器高度/展示型留白 |

**四类间距职责（同一间距只能由一个角色负责，禁止双重计算）**

| 角色 | 定义 | 使用规则 |
|---|---|---|
| 容器 Inset | 容器外缘→内容的距离 | 菜单 10、Spotlight 卡片 12、搜索框水平 12、Dock 10/8（左右/上下）、工具提示 8/4（左右/上下）、窗口/顶栏 12（目标）；1px 发丝描边不计入 inset |
| 项内边距 Item padding | 可点击项包围盒内部到内容/图标 | 顶栏胶囊 0 8、菜单项 0 10、Spotlight 行 6 10、搜索框 0 12、工具提示 4 8、Dock 槽位 56 内居中 48 图标（各留 4 命中余量） |
| 项间隙 Item gap | 同级可选中项包围盒之间 | 菜单/子菜单/Spotlight 行统一 **2px**；Dock 命中槽 **4px**；顶栏相邻按钮命中区相接（可见胶囊间有 ≥4px 透明缝）；交通灯圆点目标间隙 12px（当前实际偏差见 §11.3） |
| 分组/块间距 Stack/Section gap | 容器内不同功能块之间 | 卡片内 block gap 8（搜索框↔分节↔结果↔状态）；菜单分隔线视觉上下留白 8（2px flow gap + 6px wrapper padding）；分组/分区 16/24；列表内分隔线左右 inset 10、上下 clear 8 |

- **单一归属**：相邻元素之间的距离由父容器 `spacing`（或等价布局属性）唯一提供，或由子项单侧 padding 提供，二者不得叠加；Spotlight 的卡片块间距固定 8px、行间距固定 2px，均由父布局 `spacing` 提供（卡片高度由 St 自然布局决定，不再 JS 手工累加）。
- **分隔线**：1px 线为描边不属于间距；菜单/Spotlight 线左右内缩 10px（与项内边距对齐）、上下视觉留白 8px；Dock 分隔条 1×32px、左右 8px 留白；线不参与圆角。
- **文本/图标对齐**：Spotlight 分节标题文字左缘与行图标左缘同为卡片内边距 12 + 行内边距 10 = 22px（相对卡片外缘）；图标与文字垂直居中；16px 图标→文字 8px，24px 图标→文字 10px，标题→右侧元信息 ≥16px。
- **布局常量（v1.3 校对）**：`--topbar-height 28`、`--menu-padding 10`、`--menu-item-height 28`、`--menu-item-inline 10`、`--menu-item-gap 2`、`--spotlight-width 680`、`--spotlight-top 20% 工作区高（向下取整到 4px 倍数）`、`--spotlight-entry-height 44（外高，含 1px 上下边框；内容 42）`、`--spotlight-row-height 38`、`--spotlight-row-inline 10`、`--dock-icon 48`、`--dock-slot 56`、`--dock-container-height 64`、`--size-hit-min 24×24`、标题栏 28/38/52。

### 2.4 圆角与形状 Token（统一圆角语法）

圆角不是装饰参数，而是**包含层级的函数**：同一层级的控件使用同一圆角，嵌套关系由同心公式决定，状态不改变形状。

| Token | 值 (px) | 形状层级与用途 |
|---|---|---|
| `--radius-none` | 0 | 窗口内容、全宽顶栏/Dock 边缘、分隔线、纯文本标签 |
| `--radius-xs` | 4 | 最内层嵌套填充：16px 容器内缩 12px 的填充（16−12=4）；复选框、徽标、文档缩略图（24px） |
| `--radius-sm` | 6 | 紧凑控件（可见高度 ≤28px）：顶栏可见胶囊、菜单/子菜单项、工具提示、分隔条；菜单项 16−10=6 |
| `--radius-md` | 8 | 常规控件（高度 29–40px）：Spotlight 结果行（38）、常规按钮/输入框；Spotlight 卡片 20−12=8 |
| `--radius-lg` | 10 | 大控件（高度 41–52px）：Spotlight 搜索框（44，独立 1px 描边控件，光学容差 +2）、大输入框/按钮 |
| `--radius-xl` | 12 | 窗口外圆角（与 GNOME 50 窗口一致）、常规弹层/中型卡片 |
| `--radius-2xl` | 16 | 菜单/子菜单浮层（16 = 内边距 10 + 菜单项 6）、Dialog/Sheet、中型卡片 |
| `--radius-3xl` | 20 | 大型浮动表面：Spotlight 卡片（20 = 内边距 12 + 行 8）、Dock 容器（别名 `--radius-dock`） |
| `--radius-full` | 999 | **仅**正圆与胶囊：交通灯圆点、Dock 运行点（3px）、开关、头像、滚动条滑块（半宽 3px = 胶囊）；搜索框/输入框/菜单/卡片/按钮禁止使用 |

**三层形状模型（硬规则）**

1. **贴合嵌套填充（Flush nested fill，严格同心）**：无独立描边、只提供悬停/选中背景的可选中子项，其圆角由 `r_inner = R_outer − P_inset` 唯一决定，且结果必须命中上表 token；1px 发丝描边是描边不是间距（忽略描边产生的 ≤1px 光学差）。示例：菜单/子菜单浮层 `R=16, P=10 → r_item=6`（v1.3 将外框从 10/12 调到 16、内边距从 6 调到 10，使边角到 item 的留白从约 4px 提升到约 11px 且同心）；Spotlight 卡片 `R=20, P=12 → r_row=8`；Dialog `R=16, P=12 → r_fill=4`（若用 8px inset 则 `16−8=8`）。
2. **独立描边控件（Inset control，有限光学容差）**：自带 1px 边框/底色/焦点环的控件（如 Spotlight 搜索框）按高度选择圆角：`r_control = 高度 20–52px 时 ≤ h/4 的最大阶梯 token`（24→6、28→6、32/36/38→8、40/44→10），且必须满足 `R_outer − P_inset − 2 ≤ r_control ≤ h/4`；`+2px` 是唯一允许的光学半步容差，超过即必须改容器半径/内边距，不得保留任意差值。Spotlight 搜索框：`h=44 → 10`，所在卡片 `20−12=8`，差 2px 合规。
3. **自由形状（Free shape）**：窗口/容器/Dock/焦点环/滚动条直接取阶梯 token；禁止超椭圆、多套圆角、按状态改变圆角；状态仅改变颜色/透明度/阴影。圆点/胶囊只能用 `--radius-full`。
4. **焦点环形状**：必须跟随控件圆角，形状定义为 `r_control + ring offset`（向外 1px 偏移的 2px 实心 accent + 2px 25% 外晕；顶栏内用内嵌 clamp 模式）；焦点环不改变布局尺寸与圆角层级；St 实现允许近似并登记（见 §11.1 D6）。
5. **缩放/方向/高对比度**：所有值为逻辑 px，200% 等比放大；RTL 下左右内边距对称镜像；高对比度仅加粗描边（1px→2px）不改变圆角；减少动画不影响几何。

**组件几何矩阵（v1.3 执行表）**

| 组件 | 外层圆角 | 容器 inset | Item 圆角 | Item gap | 关键尺寸 / 备注 |
|---|---|---|---|---|---|
| 窗口/标题栏 | 12 (`--radius-xl`) | 交通灯组左缘 12 | — | 交通灯中心距 24（间隙 12，目标；见 D2） | 标题栏高 28/38/52；交通灯直径 12 正圆；1px 发丝边框 |
| 顶栏 | 0 | 顶栏边距 12（目标，Shell 原生定位有偏差） | 6 (`--radius-sm`) | 相邻命中区相接；可见胶囊透明缝 ≥4px | 高 28；可见胶囊高 24（2px 透明边框内缩）/左右 8；图标 16、间距 8、命中 28×28 |
| 菜单/子菜单浮层 | 16 (`--radius-2xl`) | 10 (`--space-2-5`) | 6 (`--radius-sm`) | 2 (`--space-0-5`) | 项高 28、左右 padding 10、图标 16+8；分隔行 1px 线、左右 inset 10、上下视觉 clear 8；子菜单同为 16/10/6/2、侧向 gap 2（Shell 原生 inline 子菜单结构见 §10） |
| 工具提示 | 6 (`--radius-sm`) | 左右 8 / 上下 4 | — | 目标偏移 6 | 最大宽 280；1px 边框 |
| Spotlight 卡片 | 20 (`--radius-3xl`) | 12 (`--space-3`) | 行 8 (`--radius-md`) | 块 8；行 2 | 宽 680 / 顶 20% 取 4 倍数；搜索框、分节、结果、状态共用 12 内边距；底部留白与顶部/左右一致 |
| Spotlight 搜索框 | 10 (`--radius-lg`，独立控件 +2 容差) | 水平 12 | — | 图标↔文字 8 | 外高 44（内容 42 + 1px 上下边框）；16px 图标（D1 待补）；搜索框↔下块 block gap 8 |
| Spotlight 分节标题 | 0 | 上 4 / 下 2 / 左右 10 | — | 由卡片 block gap 8 负责 | 11/14 600 secondary；文字左缘与结果行图标左缘对齐（22px from 卡片外缘） |
| Spotlight 结果行 | 8 (`--radius-md`) | 左右 10 / 上下 6 | 8 | 2 | 高 38（内容 26 + 6×2）；图标 24 + 文字 gap 10；标题 14/18 500、元信息 12/16；标题↔元信息 ≥16 |
| Spotlight 状态块（无结果/无建议） | 0 | 上 4 / 下 0 / 左右 12 | — | 卡片 block gap 8 | 12/16 secondary 居中；卡片自然高度≈98px（96 内容目标 + 1px 边框），无强制空白高度 |
| Dock 容器 | 20 (`--radius-3xl`/`--radius-dock`) | 视觉左右 10 / 上下 8；命中槽 bleed 4 | 悬停板 12（20−8） | 槽位 4 | 容器高 64；图标 48、槽 56；运行点 3px 正圆、图标下 4px；底距 8；分隔条 1×32、左右 8 |
| 焦点环 | 跟随 `r_control` | 外偏移 1 | — | — | 2px 实心 accent + 2px 25% 外晕；不改变布局；顶栏内为 inset clamp |
| 滚动条 | 胶囊 `--radius-full` | 距内容右缘 2 | — | — | 宽 6、滑块圆角 3（半宽胶囊），最小滑块长 24；覆盖式不重排 |

**验收口径**：任何新增/修改圆角与间距必须引用上表 token 或语义角色；代码评审与 `tests/design-geometry/verify-geometry.sh` 检查 CSS 数值与同心公式；截图走查重点看“角部留白是否与直边一致、item 间距是否统一 2px、容器底部/顶部 inset 是否对称”。

### 2.5 阴影与层级 Token（Elevation）

阴影只表达“浮在内容之上”，永远配合 1px 发丝边框；亮色用柔和低透明黑影，暗色**提高表面明度 + 边缘高光**优先，阴影更深但面积大而模糊。

| Token | 亮色 | 暗色 | 用途 |
|---|---|---|---|
| `--shadow-0` | `none` | `none` | 窗口内容、平面控件 |
| `--shadow-1` | `0 2px 8px rgba(0,0,0,0.12), 0 0 0 1px rgba(0,0,0,0.06)` | `0 4px 12px rgba(0,0,0,0.40), 0 0 0 1px rgba(255,255,255,0.08)` | 工具提示、菜单项拖拽、轻浮层 |
| `--shadow-2` | `0 12px 32px rgba(0,0,0,0.18), 0 2px 8px rgba(0,0,0,0.08), 0 0 0 1px rgba(0,0,0,0.08)` | `0 16px 40px rgba(0,0,0,0.50), 0 0 0 1px rgba(255,255,255,0.10)` | 下拉菜单、弹出层、Dock |
| `--shadow-3` | `0 28px 70px rgba(0,0,0,0.28), 0 6px 18px rgba(0,0,0,0.12), 0 0 0 1px rgba(0,0,0,0.08)` | `0 32px 80px rgba(0,0,0,0.60), 0 0 0 1px rgba(255,255,255,0.12)` | Spotlight、模态对话框 |
| `--shadow-4` | `0 12px 40px rgba(0,0,0,0.16)` | `0 18px 48px rgba(0,0,0,0.48)` | 窗口（仅无合成器时的兜底；有 Mutter 圆角合成时不加外阴影） |

### 2.6 内容不透明度与状态 Token

| 状态 | 规则 |
|---|---|
| 悬停（hover） | 加 `--control-hover` 覆盖层（不改文字颜色）；圆角按控件；指针设备才触发 |
| 按下（active） | 加 `--control-active`；实心 accent 用 `--accent-fill-active`；不做 Material 水波纹/缩放 |
| 选中（selected） | 列表/菜单/Spotlight：`--accent-fill` 底 + `--text-on-accent` 字（白字 ≥4.5:1）；非文本选择/标签：`--accent-subtle` 底 + 原文字色 |
| 键盘焦点（focus-visible） | 2px 实心 `--focus-ring` 外环 + 2px 同色 25% 外晕（外偏移 1px）；仅键盘/无障碍导航显示；高对比度下为 2px 实心 `--text-primary` |
| 禁用（disabled） | 文字 `--text-disabled`；容器背景保留但降到 `opacity 0.55`；无悬停/按下；不显示焦点环 |
| 窗口失焦（backdrop） | 交通灯 opacity 0.55；标题栏文字 `--text-secondary`；不做整体降饱和 |

### 2.7 动效 Token（时长 / 曲线 / 编排）

**时长（ms）**

| Token | 值 | 典型用途 |
|---|---|---|
| `--dur-0` | 0 | 减少动画 / 即时切换（配合 opacity 无位移时 ≤80ms 可选） |
| `--dur-1` | 80 | 颜色/悬停/按下/焦点环反馈 |
| `--dur-2` | 120 | 关闭 Spotlight/菜单、工具提示淡出、选中切换 |
| `--dur-3` | 160 | 打开菜单、打开 Spotlight、Dock 显隐、小型弹出层 |
| `--dur-4` | 220 | 按钮/分段控件切换、列表重排、页面级淡入淡出 |
| `--dur-5` | 300 | 对话框/Sheet、工作区切换增强（原生 250 保持即可） |
| `--dur-6` | 380 | 窗口最小化空间动效基准（Genie 380ms；还原 300ms，见下方模式表） |

**曲线**

| Token | CSS cubic-bezier | Clutter AnimationMode 近似 | 用途 |
|---|---|---|---|
| `--ease-out` | `cubic-bezier(0.22, 1, 0.36, 1)` | `EASE_OUT_CUBIC`（<200ms）/ `EASE_OUT_QUART`/`EXPO`（≥300ms） | 默认进入/出现/展开/位移结束（减速到位） |
| `--ease-out-quiet` | `cubic-bezier(0.25, 0.46, 0.45, 0.94)` | `EASE_OUT_QUAD` | 透明度、颜色、小范围状态变化 |
| `--ease-in` | `cubic-bezier(0.55, 0.06, 0.68, 0.19)` | `EASE_IN_QUAD` | 退出/收起/关闭（比进入快） |
| `--ease-in-out` | `cubic-bezier(0.45, 0, 0.55, 1)` | `EASE_IN_OUT_CUBIC` | 屏内移动、重排、进度/滑动回弹 |
| `--ease-spring` | `cubic-bezier(0.34, 1.56, 0.64, 1)` | `EASE_OUT_BACK`（过冲 ≤6%） | **仅** 直接操纵释放（Dock 图标放大回落、拖拽松手）；面板/菜单/对话框禁用 |

**编排规则**

1. 常规动效总时长（进入）**SHOULD** 在 120–260ms；超过 400ms 的只有窗口最小化/还原/全屏切换这类空间变化。
2. 退出时长 = 进入时长 × 0.7–0.8；关闭优先只做 opacity 淡出，减少位移叠加。
3. 同一事件至多 2 个属性动画（例：opacity + translateY）；列表项可 30ms 错峰（≤5 项），面板/弹层不做逐项错峰。
4. 只动画 `opacity` 与 `transform`（translate/scale）；不动画宽度/高度/布局（除非原生 Shell 已这么做且无法避免）；不对模糊半径做动画。
5. **减少动画**（`org.gnome.desktop.a11y.interface reduced-motion='reduce'` 或 `org.gnome.desktop.interface enable-animations=false`）：结构性位移/缩放/形变 MUST 取消；保留 ≤80ms 的 opacity 或直接即时完成；Genie、Spotlight 位移、Dock 放大、菜单缩放全部关闭。
6. **性能预算**：60fps（每帧 ≤16.7ms）；扩展动画按帧时钟驱动（`Clutter.Timeline`）+ 仅重绘动画覆盖区域；DeformEffect/自定义 effect 不得造成持续掉帧；测试机参考帧时间须记录在 Feature 证据中。

**窗口最小化/还原效果模式（v1.4，`org.gnome.shell.extensions.macos-magic-lamp minimize-effect`）**

| 值 | 默认 | 最小化 | 还原 | 曲线 | 视觉 / 实现 |
|---|---|---|---|---|---|
| `genie`（神奇 / 魔术灯） | ✓ | 380ms | 300ms | ease-out cubic | 漏斗收拢/反向展开；`Clutter.ShaderEffect` fragment shader（顶部收拢较晚、下缘变窄汇入图标、宽度随进度收窄；边缘羽化宽度随收拢增大，约 `1.25/halfW` 逻辑 px） |
| `scale`（缩放） | | 300ms | 220ms | ease-out cubic | 围绕窗口中心等比缩小 + opacity 255→0 到图标中心，还原反向；纯 actor 位置/缩放/透明度，不挂 Clutter 效果 |
| `suck`（吮吸） | | 400ms | 320ms | ease-out cubic | 以图标为中心的旋涡吮吸：扭转集中在图标附近（衰减到窗角为 0，远端不整窗倾斜）＋ 径向拉伸、加速收缩（`e²`）＋ 竖向压扁（目标中心以下额外 0.5×，折回图标上方，抑制底边甩出屏幕）＋ 末段 `e 0.82–1` 淡出到图标；`Clutter.ShaderEffect` fragment shader + 屏幕空间约 1.5px 边缘羽化（含 `ky` 补偿） |

- **统一节奏**：三种模式均由 `Clutter.Timeline` 按合成器帧时钟驱动（时长 220–400ms），每帧按 ease-out cubic 计算 progress；只变换窗口纹理/窗口 actor，不重排其它 UI；模式在动画开始时读取，运行中切换不影响当前动画；非法值回退 `genie`；ShaderEffect 创建失败回退 `scale`。
- **实现约束（实测）**：GNOME Shell 50.1 / Clutter 18 中 `Clutter.DeformEffect` 对窗口 actor 不绘制（画面空白），故 Genie/Suck 使用 `Clutter.ShaderEffect`（fragment shader，`shader_type` 片段模式）并把窗口 actor quad 临时扩大；quad 仅覆盖窗口 ∪ 图标的紧致包围盒（Genie 额外计入水平羽化边距；Suck 用前向映射 12×12×49 采样求实际变形轮廓包围盒 +8px 边距），不再覆盖整块显示器；shader 用窗口归一化坐标映射，`progress=0` 精确还原原窗口，随后扭曲变形；结束后恢复 actor 位置/缩放/透明度并移除效果。Scale 不走 quad 扩展。目标几何优先 `Meta.Window.get_icon_geometry()`，无则回退显示器底部居中 48×48 图标槽（Dock 图标 48、底部留白 8）。
- **减少动画/关闭动画**：`enable-animations=false` 或 `reduced-motion='reduce'` 时三模式全部跳过（不创建效果、不缩放/淡出），直接走原生完成回调。

**远程/软件渲染会话中的过渡恢复（v1.7，`macos-motion@macos-ui.local` / `org.gnome.shell.extensions.macos-motion restore-animations`）**

- **问题来源**：GNOME Remote Desktop（RDP）在 ScreenCast 会话上设置 `disable-animations=true`，Mutter 以 `MetaRemoteAccessHandle` 交给 Shell 50 `AnimationsSettings`，后者调用 `St.Settings.inhibit_animations()`；非硬件加速（llvmpipe/VM）与 X11 VNC 同路径。`St.Settings.enable_animations=false` 使 `adjustAnimationTime()` 归零，所有 JS easing（窗口 map/destroy/size-change、工作区、Overview、菜单、Dock、Spotlight）瞬切；`st-widget.c` 同时停用全部 St CSS 过渡（面板、菜单项/按钮/开关悬停等）。仅手写帧时钟的 magic-lamp 最小化不受影响。
- **用户偏好契约（MUST）**：仅当 `org.gnome.desktop.interface enable-animations=true` 且 `org.gnome.desktop.a11y.interface reduced-motion != 'reduce'` 且扩展键 `restore-animations=true`（默认）时恢复；任一不满足 → 释放并完全退回 GNOME 基线（即时）。运行中切换即时生效（下一次过渡起）。
- **恢复机制**：`macos-motion` 置位公开属性 `Shell.Global.force-animations=true`（即 `gnome-shell --force-animation` 开关），让 `AnimationsSettings` 解除 `St.Settings` 抑制（St CSS 过渡、`wiggle`、Introspect、锁屏淡入时长、Dock 图标动画与 JS easing 一并恢复）；同时包装 Shell `environment.js` 安装的 6 个公开 JS easing 入口（`Clutter.Actor.set_easing_duration/set_easing_delay/ease_property/ease_property_async`、`St.Adjustment.ease/easeAsync`），策略激活时注入 `animationRequired: true`，在第三方直接 `inhibit_animations()`（`AnimationsSettings` 不知情）时仍恢复 JS 过渡。禁用扩展/策略关闭 → 恢复原型与 `force_animations` 原值（外部写者关闭时让出所有权）。
- **恢复的原生时长（不改 Shell 数值）**：窗口打开 150ms `EASE_OUT_EXPO`、关闭 150ms `EASE_OUT_QUAD`、最大化/还原/贴靠/全屏 250ms `EASE_OUT_QUAD`、非普通窗口最小化 400ms `EASE_OUT_EXPO`（普通窗口见上文 Genie/Scale/Suck）、工作区切换 250ms `EASE_OUT_CUBIC`、BoxPointer 菜单开合 150ms、St CSS 沿用主题（面板 250ms、按钮/菜单项 100–150ms 等）；Spotlight 160ms 打开 / 100ms 关闭；全局菜单悬停切换按 §4 的 80ms 防抖 + `BoxPointer.PopupAnimation.FULL`（150ms）；减少动画时全部即时。
- **边界**：直接 `St.Settings.inhibit_animations()` 且 `AnimationsSettings` 未记录时，`force_animations` 不解除该计数，仅 JS easing 包装生效、CSS 过渡仍关闭；非映射 actor 的 `ease_property`/`St.Adjustment` 保持 Shell 原生 0ms；GNOME Shell 50 核心不消费 `reduced-motion`，本契约只约束本扩展与我们的组件门控。

### 2.8 图标与图形 Token

| 场景 | 尺寸（逻辑 px） | 说明 |
|---|---|---|
| 顶栏状态/托盘符号图标 | 16×16（视觉 16，命中 28–32） | 单色 symbolic，继承 `--text-primary`；不填色块；线宽约 1.5px |
| 顶栏应用区/菜单区 | 无应用图标（仅文字，保持 macOS 菜单栏左侧应用名） | 可选应用名左侧 16px 小图标仅在用户开启时；默认不显示 |
| 下拉菜单项图标 / 勾选 / 子菜单箭头 | 16×16 | 左对齐；勾选用 accent；子菜单箭头向右 8×12 |
| 按钮/输入框内图标 | 16×16（大控件 20×20） | 与文字间距 6–8px；居中垂直 |
| Spotlight 结果图标 | 24×24（应用图标可占满 24；文档缩略图 24×24 圆角 4） | 与标题间距 10px；空查询建议同样 24 |
| 工具提示/状态小图标 | 12×12 | 与 12px 文字基线居中对齐 |
| Dock 应用图标 | 视觉 48×48（槽位 56×56，视觉留白 4） | 原始应用图标，不重绘/不强行圆角；不叠加彩色蒙版 |
| 应用网格（未来） | 64–96 | 图标网格间距 24；标签 12/16 最多两行 |
| 窗口交通灯符号（× − +） | 8×8 描边（1.5px） | 居中于 12px 圆点；默认隐藏，组悬停显示 |

**图标规则**
- 优先系统 symbolic/应用图标主题（Yaru/Adwaita）；项目只新增必要的功能符号图标（SVG，24×24 画布、2px 安全内边距、1.5–1.75px 描边、圆角端点），**MUST NOT** 使用位图或第三方未授权 macOS 图标资源。
- 单色图标不得靠颜色区分状态：默认继承当前前景色，禁用用 `--text-disabled`，选中用 `--accent`/白（在 accent 底上）。
- 图标对齐按 2px 光学补偿；与文本并排时以文本行高中心对齐。
- 用户应用图标按原始比例缩放到槽位内（contain，不裁切）；禁止给应用图标统一加白色圆角底板（会改变品牌识别）。

### 2.9 常见显示屏与响应式几何规则（v1.8）

**坐标与缩放原则**：所有尺寸、间距、圆角均为 GNOME **逻辑像素**；物理分辨率 ÷ 系统缩放 = 逻辑视口（GNOME 负责取整/分数缩放），本设计不读取物理像素做二次缩放。字号、图标（16/24/48）、圆角阶与间距 token 不随分辨率改变；只调整**大容器宽度、锚点与安全边距**。

| 典型物理分辨率 | 系统缩放档 | 逻辑视口（验收矩阵） | 主要检查点 |
|---|---|---|---|
| 1024×768（4:3） | 100% | 1024×768 | 顶栏长应用名截断、Spotlight 680 宽居中、7 行不越界 |
| 1366×768 | 100% | 1366×768 | 同上；左组/时钟间距 |
| 1280×800 / 1440×900 / 1600×900（16:10/16:9） | 100% | 1280×800 / 1440×900 / 1600×900 | 顶栏/卡片居中 |
| 1920×1080 | 100/125/150/200% | 1920×1080 / 1536×864 / 1280×720 / 960×540 | 全档位；960×540 为支持下限 |
| 1920×1200（16:10） | 100% | 1920×1200 | 高度充裕，卡片保持 20% 顶部锚点 |
| 2560×1440 | 100/150% | 2560×1440 / 1707×960* | 超宽/高分屏居中、680 宽上限 |
| 2560×1600（16:10，含当前 RDP@150%） | 150% | 1707×1067* | 16:10 逻辑视口；顶栏与 Spotlight 不越界 |
| 3440×1440（21:9） | 100% | 3440×1440 | 保持 680 宽居中，不拉伸 |
| 3840×2160（4K） | 100/150/200% | 3840×2160 / 2560×1440 / 1920×1080 | 4K@100% 布局不溢出；建议系统 150–200% 以保持可读字号 |

\* 1707×960 与 1707×1067 同宽同规则；自动化使用 1707×1067 覆盖 2560×1600@150% 的逻辑宽度。

**响应式公式（实现 MUST 与 §11.8 断言一致）**

| 组件 | 公式 / 规则 |
|---|---|
| Spotlight 宽度/水平 | `width = min(680px, floor(workArea.width × 0.90))`；`x = monitor.x + floor((monitor.width − width) / 2)`（在显示器居中；窄视口 90% 工作区宽，宽屏上限 680 不放大）；最小可用宽度由 90vw 自动收缩，不设置强制 480 导致溢出 |
| Spotlight 顶部/底部 | `preferredTop = workArea.y + floor((workArea.height × 0.20) / 4) × 4`；`maxTop = workArea.y + workArea.height − cardHeight − 12`；`y = max(workArea.y, min(preferredTop, floor(maxTop / 4) × 4))`；卡片底部保持 12px 工作区安全距（可行时），绝不越过工作区底；卡片自然高度由 St 布局决定 |
| Spotlight 最小支持 | 逻辑视口 **≥ 960×540**（1080p@200%）；7 行建议卡片高约 387px，在 960×540 工作区 512px 高时仍完整显示（实测底边距 25px）；更小视口（如 683×384）仅保证 clamp 不越界，不作为支持矩阵 |
| 顶栏应用名 | `maxWidth = min(240px, max(96px, floor(monitor.width × 0.16)))`；Pango 文本布局后由空闲回调重算；左侧应用名 + 全局/应用菜单组右缘须 ≤ 时钟左缘 − 2px；应用名完整文本保留在 `accessible_name` |
| 顶栏时钟/状态区 | 时钟保持屏幕绝对居中（实测误差 ≤2px）；右侧状态区左缘 ≥ 时钟右缘 + 2px；顶栏高度固定 28px |
| 全局菜单/应用菜单 | 宽度保持 `min(max-content, 360px)`、最小 180px；在触发项所在显示器内按边缘翻转；不因分辨率改变菜单项 28px/圆角 6px/间距 2px |
| Dock | 保持 48px 图标/56px 槽/4px 槽距/底部 8px；默认 8 个收藏时容器宽约 496px（960×540 逻辑宽度下仍完整居中）；更多收藏由 Ubuntu Dock 原生行为负责，不按分辨率缩小图标 |
| 极端/异常 | `getWorkAreaForMonitor` 缺失回退 monitor 矩形；索引异常/workArea 为空回退显示器；失败不得抛异常、不得产生负宽高/负坐标 |

---

## 3. 窗口装饰与交通灯（Window Chrome）

| 项 | 规范 |
|---|---|
| 窗口圆角 | 12px（`--radius-xl`），1px 内描边 `--border`；与 GNOME 50 原生圆角一致，不额外强改 |
| 标题栏高度 | Compact 28px（工具/小窗）/ Regular 38px（标准）/ Unified 52px（含工具栏，标题居中 13/18 600） |
| 标题栏背景 | `--bg-window`，底部 1px `--separator`；非活动窗口文字降到 `--text-secondary`，不整体灰化 |
| 标题文字 | `--type-headline`（13/18 600），水平居中于整个窗口，省略号尾部截断，距按钮组安全间距 ≥ 80px |
| 交通灯圆点 | 直径 **12px**；左缘距窗口 12px；中心间距 **24px**（可见间隙 12px）；垂直居中标题栏 |
| 交通灯命中区 | 每枚按钮 24px 宽 × 标题栏全高（≥24px）；圆点居中；命中区相邻不重叠 |
| 圆点顺序 | 左→右：关闭（红）、最小化（黄）、最大化/全屏（绿）；RTL 下镜像到右侧并保持同序镜像 |
| 默认态 | 纯色圆点，不显示符号；1px 内描边 `--traffic-border`（亮）/`rgba(0,0,0,0.28)`（暗） |
| 组悬停 | 指针进入三枚圆点任一命中区时，三枚圆点同时显示 × / − / + 字形（`--traffic-glyph`）；悬停的那枚背景用对应 hover 色；移出组后符号消失 |
| 按下 | 对应圆点用按下的深色；执行原生动作（关闭/最小化/最大化↔还原） |
| 最大化状态 | 第三枚按钮在最大化时显示“还原”语义（切换后图标/动作由窗口管理器原生处理；若使用原生控件则贴合其符号） |
| 失焦窗口 | 三枚圆点整体 `opacity: 0.55`，悬停时恢复 1.0 并显示符号；仍可操作 |
| 禁用/不可用 | 无关闭等能力的对话框只显示可用按钮；按钮不可用时不显示对应圆点（由窗口类型决定） |
| 键盘与读屏 | 不进入 Tab 焦点顺序；可访问名称保持 Close / Minimize / Maximize（本地化）；不依赖颜色单独区分（符号 + 名称） |
| 非目标/边界 | libadwaita 的 CSD 内部 padding/结构不能被 CSS 完全控制时：以颜色、圆点形状、组悬停符号为 MUST，尺寸允许按 §10 登记偏差；Qt/Firefox/Chromium 自绘按钮只承诺位置与顺序左置 |

> **与 macOS 的刻意差异**：圆点间距 12px（macOS 约 8px）是为了给每枚按钮完整的 24×24 命中区；视觉上仍保持 12px 圆点 + 12px 左留白的光学比例。

---

## 4. 顶栏 / 菜单栏（Top Bar）

| 项 | 规范 |
|---|---|
| 高度 | **28px**（`--topbar-height`）；全宽、贴顶、无圆角；底部 1px `--separator`（overview 中可隐藏分隔） |
| 背景 | `--material-bar`（模糊 24px）+ 亮色/暗色自适应；不可模糊时按材质降级列（≥96% 不透明）；高对比度用实体 `--bg-window` + 2px 底部边线 |
| 水平留白 | 左缘/右缘各 12px；顶栏内容行高 28px，垂直居中 |
| 左侧：应用名 | 距左 12px；`--type-menubar` 但字重 600；响应式最大宽度 **`min(240px, max(96px, 16vw))`**（960×540→153、1024×768→163、1366×768→218、≥1500→240）；超出省略号截断（Pango 布局后 idle 重算），可访问名称保留完整；颜色 `--text-primary`；无聚焦窗口显示本地化 “Desktop/桌面” |
| 应用名悬停/按下 | 命中区占满顶栏高 28px；可见悬停/激活胶囊高 **24px**（2px 透明边框内缩）、圆角 **6px**、左右 padding 8px；悬停 `--control-hover`；按下 `--control-active`；点击展开**应用菜单**（真实应用/窗口动作：`新建窗口`→`窗口` 子菜单→`最小化`/`最大化`·`还原`/`关闭窗口`→`退出 <应用名>`，按能力动态出现；几何与下方菜单项规则一致；规格见 FEAT-2026-12-20-003） |
| 左侧：菜单标题 | 紧随应用名右侧（Shell 面板按钮命中区相接，靠左右各 2px 透明边形成 ≥4px 可见胶囊缝）；每个标题 `--type-menubar`（13/18 500），左右 padding 8px，可见胶囊高 24px、圆角 6px；未激活无背景 |
| 菜单标题悬停 | 悬停 `--control-hover`；菜单展开时该标题保持 `--control-active` 或 `--accent-subtle` 底 + 文字 accent 加深（二选一，全系统统一用 `--control-active`） |
| 菜单标题键盘焦点 | 2px 实心 `--focus-ring` + 2px 25% 外晕（偏移 1px），形状跟随控件圆角 6px（顶栏内用内嵌 clamp 模式，见 §2.4 规则 4）；可用 F10 进入菜单栏，←/→ 切换顶级菜单、↓ 打开、Esc 退出并把焦点还给窗口 |
| 菜单打开时的悬停切换 | 已有菜单打开时，悬停到另一顶级标题 **80ms 内** 关闭旧菜单并打开新菜单（防抖，避免快速划过时闪烁） |
| 时钟 | 绝对水平居中于屏幕；`--type-menubar`、字重 500、表格数字（`tnum`）；单行无截断；点击打开原生日历/通知弹层；悬停/展开态与菜单标题同规则 |
| 右侧状态区 | 靠右 12px（与左侧 12px 对称，目标值）；图标 16×16，间距 8px；每个图标命中区 28×28（可见胶囊高 24、圆角 6），悬停/按下同 `--control-hover/active`；保留 Quick Settings、输入源等原生控件与 tooltip |
| RTL | 左/右区镜像：应用名与菜单标题在右，状态区在左；时钟仍绝对居中；文本方向随 locale |
| 多显示器 | 仅主显示器显示；全屏应用按系统自动隐藏策略；Overview 中保持可见但可用半透明表面 |
| 动效 | 切换应用名/菜单标题：**80ms** 透明度交叉淡入或即时替换（禁止滑动/缩放文字）；悬停背景 **80ms**；菜单下拉展开 **160ms** `--ease-out`（透明度 + translateY -4→0 + scaleY 0.98→1，transform-origin 顶部） |

---

## 5. 菜单与弹出层（Menus / Popovers）

| 项 | 规范 |
|---|---|
| 容器 | 宽 `min(max-content, 360px)`，最小 180px；内边距 **10px**；圆角 **16px**（= 内边距 10 + 菜单项圆角 6，严格同心；覆盖 Yaru 的 16.8/20px）；表面 `--material-popover` 或 `--bg-elevated`；1px `--border`；阴影 `--shadow-2`；内部项间距 **2px** |
| 菜单项 | 高 **28px**；左右 padding 10px；圆角 **6px**；文字 `--type-menu-item`（13/18 400）；图标 16px + 间距 8px；项与项间距 **2px**（同一列表统一节奏） |
| 悬停项 | `--control-hover` 底；文字不变 |
| 激活/选中项 | `--accent-fill` 实心底 + `--text-on-accent` 白字（100% 对比达标）；右箭头/快捷键同白字；不能出现琥珀底黑字（当前橙色选中态整改点） |
| 快捷键/次要文本 | 右侧对齐，`--type-callout`、`--text-secondary`（选中时 `rgba(255,255,255,0.82)`） |
| 禁用项 | `--text-disabled` 文字与图标，无悬停；不显示为可点击 |
| 分隔线 | 1px `--separator`，左右 **10px** 内缩（与项内边距对齐），上下视觉留白 **8px**（2px 项间距 + 分隔 wrapper 上下各 6px padding，分隔块高 13px）；不画双线、不与项间距叠加成 14px 空白 |
| 子菜单 | 右侧展开，箭头 8×12 `--text-secondary`；父项悬停 **150ms** 后展开，移出子菜单 150ms 后收起；子菜单与父项垂直顶部对齐、侧向间隙 2px、圆角 **16px**、内边距 10px、项高 28/圆角 6/间距 2、同阴影（GNOME Shell 原生 `PopupSubMenuMenuItem` 为内联展开结构，无法改为右侧飞出：几何与父菜单一致，结构属 §10 平台边界） |
| 勾选/单选 | 左侧 16px 勾选符号（accent）；文字保持原位置不变（预留 16+8px 槽位）；状态同时通过可访问选中态告知 |
| 滚动 | 超过可用高度时上下出现 16px 渐隐提示，内容滚动；最大高度 = 工作区高度 − 24px |
| 打开/关闭动效 | 打开 **160ms** `--ease-out`（opacity 0→1 + translateY -4px + scale 0.98→1，原点在触发元素方向）；关闭 **100ms** `--ease-in`（仅 opacity/轻微位移）；减少动画时 ≤80ms opacity 或即时 |
| 键盘/读屏 | 菜单角色 menu/menuitem，名称=标签，方向键遍历，Enter/Space 激活，Esc 关闭并还原焦点，Type-ahead（字母跳转） | 
| 定位边界 | 距离屏幕边缘 ≥ 8px；贴近底部时向上翻转；不超出屏幕；多显示器在触发元素所在显示器内定位 |

---

## 6. Dock

| 项 | 规范 |
|---|---|
| 位置与几何 | 主显示器底部水平居中；底部距屏幕 **8px**；容器高 `48 + 2×8 = 64px`（图标 48 + 上下内边距 8；56px 命中区居中伸入内边距 4px）；容器宽度随图标数自适应（`2×10 + n×56 + (n−1)×4`），最小容纳 1 个槽位 |
| 容器外观 | 圆角 **20px**（`--radius-3xl`，别名 `--radius-dock`）；表面 `--material-dock` + 1px 亮色 `rgba(0,0,0,0.08)` / 暗色 `rgba(255,255,255,0.10)` 内边；阴影 `--shadow-2`（亮）或暗色等效；不使用直角/全高侧栏，不贴底边 |
| 图标间距与槽位 | 应用图标视觉 **48×48px**；水平槽位宽 56px（左右光学留白各 4px）、槽位间距 **4px**（视觉图标间 12px）；命中区 56×56px 垂直居中（上下各伸入容器内边距 4px，不与相邻重叠）；容器左右内边距 10px、上下内边距 8px；悬停/聚焦视觉底板 48×48px、圆角 **12px**（20−8 同心），不改应用图标本身形状 |
| 图标来源 | 原始应用图标（Yaru 主题 + Flatpak/Snap 自带，不重绘、不加统一圆角底板、不改色）；缺失时用 48px 通用应用占位符号 |
| 运行指示 | 圆点：直径 **3px**（运行中）；居中于槽位底部内侧，距图标下缘 4px；颜色 `--text-primary` opacity 0.55（运行）、0.95（活动/聚焦）；不使用长条/方块；运行状态同时由读屏名称（如“运行中”）传达 |
| 悬停 | 图标悬停 0.15s 后显示 tooltip（`--type-tooltip`，`--shadow-1`，圆角 6，padding 4/8，延迟 300ms，移出 120ms 淡出）；非放大模式下不改变图标大小（若未来启用放大见下） |
| 按下 | 图标轻微压暗 `--control-active`；启动时可有 1 次 ≤280ms 的轻微弹起（translateY −6px 回落，`--ease-spring`，可选，默认关闭） |
| 点击/中键/右键/滚轮 | 沿用 FEAT-004 的 Ubuntu Dock 语义：单击聚焦或启动、Shift+单击新窗口、中键启动、滚轮切工作区、右键应用菜单；行为不改，视觉反馈用本规范 |
| 隐藏/显示 | 活动窗口与 Dock 重叠时 intellihide 隐藏：隐藏延迟 **250ms**，动画 **160ms** `--ease-in`（opacity→0 + translateY 12px）；指针触及屏幕底边 2px 内（Fitts 无限边缘）**0ms** 触发显示，动画 **180ms** `--ease-out`（opacity 1 + translateY 0）；减少动画时只做 80ms opacity |
| 悬停放大（已确认采用；P2 独立 Feature，参数固定） | 最大放大 1.40×；相邻 ±1 槽位 1.20×、±2 1.06×、≥±3 1.0×；图标上浮最多 8px；放大过渡 120ms `--ease-spring`（仅此场景允许过冲）；移出后 180ms `--ease-out` 回落；不改变槽位间距和容器高度；减少动画时关闭放大与上浮 |
| 分隔条 | 1px × 32px，垂直居中，左右 8px 外边距；颜色 `--separator` |
| 空态 | 无收藏/运行应用时仍显示空容器（宽 72px，仅留内边距）或按设置隐藏（不出现半截背景）；不显示占位图标文案 |
| 辅助功能 | Dock 图标可访问名称=应用名+运行状态；焦点/选中态清晰；高对比度用实体 `--bg-elevated` + 2px `--border-strong`；200% 缩放下槽位/图标按比例，不使用模糊位图 |

> **当前 Ubuntu Dock 配置边界**：Ubuntu 26.04 自带 `ubuntu-dock@ubuntu.com` 支持 `dash-max-icon-size`（默认 40）、`dock-position`、`intellihide`、`running-indicator-style='DOTS'`、`custom-theme-shrink` 等，但容器圆角/阴影/内边距由 Yaru 主题 CSS 决定、无原生放大镜。必须通过设置可达的项（48px、间距观感）先落地；圆角/阴影/放大按 §10 偏差/后续 Feature 处理。

---

## 7. Spotlight 启动器

| 项 | 规范 |
|---|---|
| 遮罩 | 全屏 `--overlay-dim`；不透明度亮 0.20 / 暗 0.42；打开时 160ms 淡入，关闭 100ms 淡出（随卡片一起）；禁止遮罩上再加网格/噪点 |
| 卡片定位 | 位于焦点显示器**水平居中**（监控器中心，x=monitor.x+floor((monitor.width−width)/2)）；顶部偏移 **20% 工作区高度**（向下取整到 4px 倍数，工作区排除顶栏/Dock struts）；若卡片自然高度会越过工作区底部 12px 安全边距，则仅向上移动到 4px 网格（不低于工作区顶部）；不随内容高度上下移动（优先顶部锚定） |
| 卡片尺寸 | 宽 `min(680px, 90vw)`，最小 480px（窗口小于 520px 时用 90vw）；高度由 St 自然布局随内容自适应（不手工累加高度）；内边距 **12px** 四边一致（内容与卡片边缘）；卡片内块间距 **8px** |
| 卡片形状/材质 | 圆角 **20px**（= 内边距 12 + 结果行圆角 8，严格同心；v1.3 由 16 调至 20）；表面 `--material-popover` + `backdrop blur 32px saturate(180%)`；1px `--border` 内描边；阴影 `--shadow-3`；无背景模糊能力时用 `--bg-elevated` 不透明 + `--border` + `--shadow-3`（96%+ 不透明） |
| 搜索框 | **外高 44px**（内容 42px + 上下各 1px 边框）；宽 100%（撑满卡片内宽）；**圆角 10px（矩形，禁止胶囊 999px；独立描边控件按高度阶梯 44→10，较同心理想 8 允许 +2px 光学容差）**；背景 `--bg-input`；1px `--border-strong`；水平内边距 **12px**；搜索图标 16×16 `--text-secondary`，与输入文字间距 8px（当前图标缺失见 D1） |
| 搜索框文字 | `--type-spotlight-input`（18/24 400）`--text-primary`；占位符 `--text-secondary`（不使用低对比浅灰）；闪烁光标 2px 宽、`--accent`、闪烁周期 1.0s（不闪烁为减少动画） |
| 搜索框焦点 | 目标：2px 实心 `--focus-ring` + 2px 25% 外晕（外偏移 1px），形状跟随控件 10px 圆角且不占布局；当前 St 实现为 1px accent 焦点边框 + 3px 透明 accent 外晕（近似，登记 D6）；始终为焦点态（打开即聚焦），点击浮层其它区域不丢焦点 |
| 图标按钮 | 搜索框无清除按钮；辅助功能菜单等入口不放入卡片，保持 Spotlight 单输入范式 |
| 结果区 | 与搜索框/分节/状态块间距 **8px**（父布局统一提供）；最多显示 **7 行**（超出滚动，滚动条覆盖式细条）；行高 **38px**（内容 26 + 上下 padding 6×2，固定）；左右内边距 **10px**；行间距 **2px**；行圆角 **8px**（20−12 同心） |
| 结果行布局 | 图标 24×24（垂直居中，无白底）；图标与标题间距 **10px**；标题 `--type-spotlight-title`（14/18 500）`--text-primary`，单行省略；描述/右侧元信息 `--type-spotlight-meta`（12/16 400）`--text-secondary`，靠右单行省略，与标题最小间距 16px |
| 结果行状态 | 静止透明；悬停/非选中 `--control-hover`；**选中（键盘/默认首项）`--accent-fill` 实心底 + `--text-on-accent` 白字**，描述/元信息 `rgba(255,255,255,0.80)`；同一时刻恰有一行选中；鼠标悬停改变选中行，键盘上下键也改变选中行（单一选中模型） |
| 空查询（默认） | 显示分组标题“建议”`--type-subheadline`（11/14 600）`--text-secondary`，padding 上 4 / 下 2 / 左右 10（文字左缘与结果行图标左缘对齐）；列表最多 7 项，按**最近/常用优先**（`Shell.AppUsage` 最多使用 + 收藏补齐，不以字母序全量填充）；无数据时显示空态状态块“无可用建议”`--type-footnote` 居中 `--text-secondary`，状态块 padding 上 4 / 下 0 / 左右 12，卡片自然高度约 98px（96px 内容目标 + 1px 边框） |
| 无结果 | 显示状态块（padding 上 4 / 下 0 / 左右 12，与搜索框间距 8px），卡片自然高度约 98px（上下内容留白对称 12px）；居中 `--type-spotlight-meta` 文案“无匹配结果”，`--text-secondary`；不显示空白行；可按 Esc 关闭 |
| 搜索中（加载） | 输入后不立即闪加载符；**>150ms** 未返回时在结果区显示居中“搜索中…” `--text-secondary`（保留已有结果则不闪）；结果到达后替换；provider 超时 1s 时忽略该 provider 的后续返回 |
| provider 降级 | 单 provider 失败/超时不影响其它 provider 结果；失败只写 `console.debug`（不弹窗、不红字打扰）；全部失败时按“无匹配结果”处理 |
| 分隔/分组 | 分组用分节标题；若需分隔线统一为 1px `--separator`、左右内缩 10px、上下视觉留白 8px（仅在同时存在时）；不显示 provider logo 标题；线不参与圆角 |
| 键盘操作 | 打开即聚焦搜索框；↑/↓ 循环切换选中（到顶回底，到底回顶）；Enter/KP_Enter 执行选中项；Esc 关闭并把焦点还给此前窗口；Tab/Shift+Tab 被浮层捕获不离开（不改变选中或仅聚焦搜索框）；输入法 preedit 组合期间 Enter/↑/↓/Esc 交给 IME（`has_preedit()` 为真时不触发结果动作） |
| 指针/触控 | 单击结果行执行并关闭（不依赖双击）；单击卡片外遮罩关闭；点击结果区滚动不关闭；触控行高 38px ≥ 24px 目标 |
| 打开动效 | **160ms** `--ease-out`：遮罩 opacity 0→1；卡片 opacity 0→1 + translateY **−6px→0** + scale **0.985→1**（transform-origin 顶部中心）；无回弹 |
| 关闭动效 | **100ms** `--ease-in`：opacity→0（仅遮罩+卡片），无位移/缩放；关闭后焦点归还此前窗口 |
| 减少动画 | 取消位移/缩放，仅 ≤80ms opacity 或即时显隐；无卡顿感 |
| 打开延迟 | 快捷键到卡片可见 **≤ 200ms**（含 Shell 调度与单次重绘）；查询防抖 150ms；本地应用/provider 结果首屏 ≤ 300ms（未返回按搜索中处理） |
| 多显示器/缩放 | 在**当前焦点显示器**展开，按该显示器 `getWorkAreaForMonitor(index)` 定位；100%/125%/150%/200% 等缩放均使用 GNOME 逻辑视口 px，不二次缩放、不跨显示器拉伸；常见逻辑视口矩阵与公式见 §2.9；1280×800 下卡片宽 680、工作区顶约 148（4px 网格）、内边距 12 |
| 辅助功能 | 搜索框角色 search box、名称“搜索”、结果列表 listbox/listitem 角色；选中项 `selected` 状态播报；结果数量变化通过可访问名称/状态通知；读屏可朗读结果名称与描述；背景 dim 不影响对比度；焦点环始终可见 |
| 边界 | 与 Overview 搜索并存不互斥；不重写 provider；不索引本地文件内容（仅 provider 能力内）；应用图标/文档元信息缺失用 24px 通用文档/应用符号（`--text-secondary`） |

**Spotlight 视觉速查（1280×800，@1x）**：卡片 680×自适应，x=300，y=160（顶 20% 向下取 4px 倍数）；圆角 20；内边距 12；搜索框外高 44（内容 42 + 1px 边框）、圆角 10；结果行 38、圆角 8、行间距 2、左右 inset 10；图标 24、图标↔标题 10；分节标题 padding 4/2/10；文本基线 18/16；遮罩 rgba(0,0,0,.20)。选中行使用系统 accent 派生的实心 `--accent-fill`（默认 Ubuntu 橙的深色 `#C7461A`）配白字，而不是当前的低透明橙棕底色。

---

## 8. 交互状态、焦点与反馈规范

### 8.1 状态模型（所有可交互控件）

| 状态 | 触发 | 视觉 | 动效 |
|---|---|---|---|
| Rest | 默认 | 按组件基础表面/边框 | — |
| Hover | 指针进入（仅 hover-capable 设备） | 覆盖 `--control-hover`（或 accent-fill hover） | 80ms `--ease-out-quiet` 颜色过渡；不做位移/放大（Dock 可选放大、菜单项不做） |
| Active/Pressed | 指针按下或 Space/Enter 按下 | 覆盖 `--control-active`（或 accent-fill active）；保持文字对比 | 80ms 进入；松开 120ms 恢复 |
| Focus-visible | 键盘 Tab/方向导航进入 | 2px 实心 `--focus-ring` 外环 + 2px 25% 外晕（偏移 1px）；不改变背景（除非同时 Hover） | 80ms 显现；指针点击不显示焦点环（但组件仍聚焦供键继续操作） |
| Selected | 被选中/当前项 | 文本型：`--accent-fill`+白字；非文本：`--accent-subtle`+accent 边框/图标 | 120ms 颜色过渡 |
| Disabled | 不可用 | `--text-disabled`，图形/容器 opacity 0.55，无 Hover/Active/Focus | 无动画 |
| Loading | 异步操作 | 文字保留 + 16px 旋转/spinner（原生样式）；>150ms 才显示；不做整块骨架闪烁 | 原生 spinner；减少动画时静态图标/文字 |
| Error | 操作失败 | `--status-danger` 文字/1px 边框 + 明确文案；不得仅变色 | 出现 160ms 淡入；不抖动 |

- 任何两态叠加（如 Hover + Focus）都不得降低文字对比度或隐藏焦点环。
- 状态不以“位置移动/尺寸变化”作为主要反馈；按下不做整体缩放（Dock 弹起、按钮弹起等仅点缀 ≤2px 且 SHOULD 关闭）。
- 点击热区 ≥24×24；相邻目标之间至少 2px 间距或共享边界清晰。

### 8.2 焦点顺序与键盘

- 焦点顺序遵循视觉阅读顺序（左→右、上→下；RTL 镜像）；弹层打开后焦点进入顶部第一个可交互项并在弹层内循环（focus trap），Esc 关闭后回到触发元素。
- 焦点环形状跟随控件圆角：`r_ring = r_control + ring offset`（外偏移 1px 的 2px 实心 accent + 2px 25% 外晕；高对比度/复杂背景用外 2px 对比底）；顶栏内用内嵌 clamp 环；环不改变布局尺寸；St 近似实现见 §11.1 D6。
- 不使用仅 hover 可达的功能；所有 hover 出现的操作（如交通灯符号）必须同时具备键盘/菜单等价入口。

### 8.3 工具提示（Tooltip）

| 项 | 规范 |
|---|---|
| 触发 | 指针悬停 300ms 后显示；鼠标离开 120ms 后消失；键盘聚焦时不自动显示（读屏名称应已包含） |
| 外观 | `--material-tooltip`/`--bg-elevated`；圆角 6px；padding 4px 8px；`--type-tooltip`（12/16 400）；`--shadow-1`；1px `--border`；最大宽度 280px，超长换行 |
| 位置 | 相对目标居中，优先下方 6px；碰到屏幕边缘翻转并保持 8px 安全边距；不遮挡目标本身 |

### 8.4 滚动条与分隔

- 覆盖式细滚动条宽 6px，滑块圆角 3px（半宽胶囊，允许的 `--radius-full` 例外），最小滑块长 24px，距内容右缘 2px；滑块 `--text-tertiary` opacity 0.5（悬停 0.8），轨道透明；滚动停止 1.2s 后淡出（减少动画时始终隐藏但可滚）。
- 列表内分隔线 1px `--separator`，左右内缩 10px 与项内边距对齐，上下视觉留白 8px；不在每行之间画线（用 2px 项间距/悬停底区分）；分组间用 8px 间距 + 可选 1px 线。

---

## 9. 辅助功能与主题适配

### 9.1 硬性对比度与可读性（WCAG 2.2 AA）

| 项 | 要求 | 本语言对应 |
|---|---|---|
| 正常文本（≤13px） | ≥ **4.5:1** | `--text-primary/secondary` 成对取值已满足；`--text-tertiary` 禁止用于此类文本；accent 上的白字用 `--accent-fill`（默认橙 `#C7461A` 白字 4.86:1） |
| 大文本（≥18px 或 ≥14px 粗体） | ≥ 3:1 | 标题/输入 18px 可用 `--text-primary`（远超） |
| 控件/图形/图标/焦点环 | ≥ 3:1 相对相邻颜色 | 交通灯靠 1px 边框 + 形状；开关/复选框用 accent 与背景对比；焦点环 2px 实色 + 25% 外晕（≥3:1） |
| 不靠颜色单独传达 | 所有状态有第二线索 | 运行中点 + 可访问名称“运行中”；错误有图标+文字；选中项有实心背景+白字/勾选；禁用有不可交互语义 |
| 文本缩放 200% | 不截断关键操作、可重排 | 布局容器弹性：固定宽高仅用于图标/圆点；文字容器允许换行/省略并在 tooltip/读屏给出全文；顶栏高度可随系统 text-scaling 放宽到 28→32px |

### 9.2 高对比度（`org.gnome.desktop.a11y.interface high-contrast` / 系统 HC 主题）

- 所有材质（bar/popover/dock/tooltip）MUST 改为 **不透明实体**：亮色 `#FFFFFF` / 暗色 `#000000`；禁止 backdrop blur 与半透明覆盖。
- 边框升为 **2px `--text-primary` 或系统高对比边框**；控件边界不再仅靠底色差区分；选中项用系统高对比 highlight（优先纯色反差 + 边框），焦点环 2px 实色（对比 ≥3:1）。
- 交通灯保留色相但加 2px 深色外描边/高对比符号；不依赖圆点颜色，悬停/聚焦时显示 × − +。
- 阴影移除或减为 1px 轮廓（高对比下阴影不可作为层级唯一线索）。

### 9.3 减少动画与减少透明度

- 减少动画（`reduced-motion='reduce'` 或 `enable-animations=false`）：
  - 禁止：位移、缩放、旋转、形变（Genie）、Dock 放大/弹起、Spotlight 位移缩放、菜单缩放、弹簧过冲、逐项错峰；
  - 允许：≤80ms 的透明度交叉淡入淡出（或即时切换）；原生控件自带的进度指示保持静态/低帧率语义；
  - Spotlight/menus 打开关闭立即显隐；窗口最小化/还原即时完成（见 FEAT-008 实现）。
  - v1.7：`macos-motion` 在上述任一设置满足时不得恢复/强制任何过渡——释放 `global.force_animations` 并让 easing 包装透传；Spotlight 门控直接读取用户 GSettings（含 `reduced-motion`）；Shell 50 核心本身不读 `reduced-motion`，属已登记的上游限制（ADR-0006）。
- 减少透明度（若有对应系统键）：材质改为 ≥96% 不透明纯色 + 1px 边框，保留阴影；不改变布局。
- 高对比度与减少动画可叠加，叠加时以高对比度为最高优先级。

### 9.4 明暗主题与强调色

- `color-scheme` 跟随系统：`prefer-dark` ↔ 暗色表，`prefer-light`/`default` ↔ 亮色表；不支持“半自动”壁纸取色。所有 token 成对切换，不允许单一组件写死 hex（除交通灯语义色与品牌状态色，它们两主题共用并在表中明确）。
- 应用界面主体使用中性色阶与 **Ubuntu/Yaru 底色**（见 §2.1）；**默认 accent 保持 Ubuntu 橙 `#E95420`**（不改为 macOS 蓝）；用户在系统中切换 accent 时，`--accent`/`--accent-text`/`--accent-fill` 按系统 accent 派生（见 §2.1 注释），语义红/黄/绿不随 accent 变。
- 暗色模式的层级：背景更暗、表面逐级变亮（content 1C → elevated 2C → control 3A），**不用**亮色那样的低透明黑阴影表达层级；阴影仍保留但更柔和大面积。
- 亮暗切换过渡：80ms 颜色交叉或即时（不做整页扫光）。

### 9.5 RTL、文字与本地化

- 所有水平镜像：交通灯组右置并镜像顺序视觉位置（关闭仍最靠窗口外缘）、顶栏左右区镜像、Spotlight 图标/文本间距镜像、箭头方向翻转；时钟仍绝对居中。
- 仅翻译可见文案时预留 30% 字符串扩展空间；截断用省略号且不隐藏必要操作；数字/时钟用 locale 格式。

### 9.6 目标尺寸与输入

| 项 | 规范 |
|---|---|
| 最小可点击目标 | 24×24px（WCAG 2.2）；常规控件 ≥28×28（推荐 32×32）；Dock 槽位 56×56；交通灯每枚 24px 宽 × 标题栏高 |
| 间距 | 相邻交互目标间距 ≥4px（密集工具条 ≥2px 并有清晰 1px 分隔/边界） |
| 拖拽手柄 | 至少 8×24px 可见抓握区，命中区 ≥24×24；拖拽中目标高亮 `--accent-subtle` + 2px accent 边框，放下动画 120ms `--ease-out` |
| 触控/触控板 | 同尺寸逻辑目标；不提供仅 hover 的操作；滚轮/双指滚动交给应用；系统级 3/4 指手势按 FEAT-009 |

### 9.7 系统语言与文案本地化（v1.8）

- **跟随系统语言**：所有本体系自绘/弹出 UI 文案 MUST 通过 GNOME Shell 扩展公开 gettext API（`Extension.initTranslations()` + `gettext()`）解析，禁止在扩展 JS/源码中写死中文或英文可见文案；系统会话语言由 `LANG`/`LANGUAGE`/locale 决定，更改语言后重新登录生效。
- **源语言与回退**：源 msgid 使用英文；未提供对应语言 `.mo` 的系统语言由 gettext 自动回退英文（不显示空白/不崩溃）。
- **目录与安装**：每个扩展自带 `locale/<lang>/LC_MESSAGES/<uuid>.mo`（当前 `zh_CN`：`macos-top-bar@macos-ui.local`、`macos-spotlight@macos-ui.local`），由 `packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/*.po` 经 `msgfmt --check` 生成并安装；新增语言只需放入对应 `.po` 并扩展安装循环。
- **当前覆盖文案**：顶栏（Desktop/桌面、No active window/没有活动窗口、New Window/新建窗口、Windows/窗口、Minimize/最小化、Maximize/最大化、Restore/还原、Close Window/关闭窗口、Quit %s/退出 %s）；Spotlight（Search apps, settings and calculator…/搜索应用、设置和计算器…、Suggestions/建议、Searching…/搜索中…、No results/无匹配结果、No suggestions/无可用建议）。
- **动态内容不二次翻译**：应用名、窗口标题、菜单项来自 Shell/应用/desktop 文件自身本地化；`Quit %s` 等模板由 gettext 翻译后替换动态 `%s`，保留占位。
- **布局与无障碍**：本地化文案沿用既有截断/响应式上限与可访问名称（完成截断仍保留完整名称）；文本扩展预留 30% 空间；高对比度/减少动画不因语言变化。
- **不覆盖**：第三方应用、Yaru/GNOME 原生字符串、扩展 `metadata.json` 英文源名称/描述；不做应用内运行时语言切换 UI。

---

## 10. 实现映射与平台边界（降级登记）

本设计语言的要求按实现层分级；遇到平台不可达时，**MUST** 在实现 Feature 的“视觉规范/验证证据”中登记偏差与截图，不得静默降级。

| 组件 | Token/样式落点（计划/现状） | 能力与降级 |
|---|---|---|
| 窗口装饰/交通灯 | `packaging/macos-ui-defaults/src/macos-ui-tokens.css`（GTK4/libadwaita，`~/.config/gtk-4.0/gtk.css`）+ `macos-ui-tokens-gtk3.css`（GTK3 CSD，`~/.config/gtk-3.0/gtk.css`）+ `99-macos-ui.gschema.override`；`macos-ui-user-css` 双目标受管块 | 可改：GTK4 圆点颜色/内描边/字形显隐（hover/active）/backdrop 透明度/窗口 `button-layout` 顺序；GTK3 CSD 通过 `button.titlebutton:not(.appmenu).close/.minimize/.maximize` 的 radial-gradient 背景与子图标颜色，实现 12px 红/黄/绿圆点、hover/active 色、backdrop 0.55、逐按钮字形显隐（FEAT-2026-12-20-001），布局/命中区参数不变。受限：GTK4 圆点尺寸/间距/标题栏内部结构由 libadwaita 1.9 决定；GTK3 无组悬停容器、无 `:is/:where/:has/@media/!important/var()`、无 `-gtk-icon-size`，仅读 `gtk-3.0/gtk.css`（不读 `gtk-dark.css`），深色描边无法分支（D7）。Qt6 Adwaita 插件、Firefox、Chromium/Electron/Steam、XWayland/SSD、Flatpak/Snap 严格沙盒只承诺左置/顺序或各自外观（位置经 portal 生效） |
| 顶栏 | Shell 扩展 `macos-top-bar@macos-ui.local` stylesheet（覆盖 panel 高度/字体/内边距/按钮边框与圆角）+ 系统主题 token | 可改：新增应用名/菜单标题、隐藏 Activities、顶栏 CSS 高度与文字、图标间距、悬停圆角底；`border:2px solid transparent; border-radius:8px` 将 Yaru 3px 透明边框裁剪后的 22px/3px 胶囊修为可见 24px/6px。受限：GNOME panel 的 `panel-button` 内建 padding/hover 类与 Overview/全屏插值逻辑部分继承；`#panel` 高度与 `font-weight` 需扩展 stylesheet 覆盖（Yaru 基线 `height:2.2em; font-weight:bold`）；**St 不支持 backdrop blur** → 材质降级为 ≥96% 不透明纯色 + 1px 边框。偏差容忍：顶栏高度 28±2px（亮/暗截图记录），应用名/菜单字体必须 500/600 非 bold；左右边缘 12px 由 Shell panel 原生布局决定 |
| 菜单/弹出层 | Shell 扩展覆盖 `.macos-global-menu-content .popup-menu-content` / `.popup-menu-item` / `.popup-separator-menu-item` 样式 + PopupMenu；子菜单同样加 class | 可改：外层圆角 16、padding 10、项间距 2、item 高 28/圆角 6、分隔块 6+1+6 线内缩 10、悬停/选中底色（accent 实心白字）、阴影近似（St `box-shadow` 可调但无模糊背景）、动画时长。受限：St 阴影扩散/模糊与原生命令菜单结构；GNOME Shell 原生 `PopupSubMenuMenuItem` 为内联展开（非右侧飞出），位置/结构由 Shell 决定；高对比度走系统主题时自定义颜色会被覆盖（可接受：HC 以系统高对比为准） |
| Dock | `ubuntu-dock@ubuntu.com`（Dash to Dock fork）GSettings + Yaru/Dock 主题样式；本设计 token 指导 | 可改（FEAT-004）：`dock-position='BOTTOM'`、`dock-fixed=false`、`intellihide`、`custom-theme-shrink`、`running-indicator-style='DOTS'`、`dash-max-icon-size=48`、`icon-size-fixed=true`、`autohide=false`。受限：容器圆角 20/阴影/边距/图标槽位/点径由 Yaru dock 样式决定，精确值可能偏差；Dock 放大镜 Ubuntu Dock 不支持，需后续独立 Feature（扩展/补丁+ADR）；材质模糊不可用 → 不透明/主题暗色收缩背景（当前截图即近似）；偏差须登记（图标 48 与底部居中为 MUST，圆角/内边距为 SHOULD） |
| Spotlight | Shell 扩展 `macos-spotlight@macos-ui.local` stylesheet + extension.js 自然布局（完全自有 St actor） | 可改：卡片 20/12 同心、搜索框外高 44/圆角 10、结果行 38/圆角 8/间距 2、accent 实心选中、自然 BoxLayout 高度、动画、文本、空态建议。受限：St 无 backdrop blur → 用高不透明度（0.96）`--bg-elevated` 等效材质；`St.Entry.primary_icon` 需要 Actor 而非 GIcon（D1 搜索图标待补）；清空/滚动/原生 IME 行为沿用 GNOME；provider 图标大小由扩展控制（24px）；St `search-entry` 主题类不再引用（避免 999 胶囊），改用自有 `macos-spotlight-entry` 类 |
| 响应式显示 / 本地化 | 扩展 `macos-spotlight`（`_layout` 工作区/clamp）、`macos-top-bar`（16vw 上限 + idle 截断）与 `packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/*.po`→`locale/zh_CN/LC_MESSAGES/<uuid>.mo` | 可改：逻辑视口 960×540–3840×2160 下顶栏/Spotlight 响应式几何（FEAT-2026-12-20-004）；所有自绘 UI 文案经 `Extension.initTranslations()/gettext()` 跟随系统语言（FEAT-2026-12-20-005），当前源英文+zh_CN 目录，其他语言回退英文。受限：物理分辨率与系统缩放由 GNOME 控制（不二次缩放）；多屏热插拔/分数缩放视觉与高对比度/200% 文字缩放/RTL 未真机全测；第三方应用/窗口标题/元数据不在翻译范围；极小逻辑视口（<960×540）仅保证 clamp 不越界 |
| 窗口最小化/还原动效 | Shell 扩展 `macos-magic-lamp@macos-ui.local`（monkeypatch `Main.wm._shouldAnimateActor` + `_shellwm.completed_*`）+ schema `org.gnome.shell.extensions.macos-magic-lamp minimize-effect` | 可改：Genie/Suck 为 `Clutter.ShaderEffect` 片段着色器（窗口纹理扭曲、紧致包围盒 quad：窗口∪图标；Suck 为前向映射采样轮廓），Scale 为 actor 缩放/透明度；`Clutter.Timeline` 帧同步；时长、缓动、目标几何、回退 Scale、三模式选择与 reduced-motion 全部在扩展内（ADR-0005）。受限：GNOME 51/52 可能重构私有 WindowManager 字段与 ClutterEffect/Cogl shader 语法；`Clutter.DeformEffect` 在 GNOME 50.1 不绘制（已弃用）；紧致 quad 片段着色器在软件渲染/部分 GPU 的帧时间未测；真实桌面目标位置依赖 Dock 设置 `get_icon_geometry()` |
| 动效 | CSS transition + Clutter/GLib JS 动画（FEAT-006/008 等） + 过渡恢复（FEAT-2026-12-20-002） | CSS transition 支持 duration/timing；自定义动画用 `actor.ease` / `Clutter.Timeline` 帧时钟 + `Clutter.AnimationMode` 近似表；`--ease-spring` 用 `EASE_OUT_BACK` 或手写关键帧，仅 Dock 放大/直操纵；减少动画由组件读取 GSettings（Shell 50 核心不读 reduced-motion，扩展需自读） |
| 远程/软件渲染动画抑制与恢复 | Shell 扩展 `macos-motion@macos-ui.local`（`global.force_animations` + 6 个 `environment.js` easing 原型包装）+ schema `org.gnome.shell.extensions.macos-motion restore-animations`（默认 true）；ADR-0006 | 可改：用户 `enable-animations=true` 且 `reduced-motion != 'reduce'` 时恢复 JS easing 与 St CSS 过渡（含窗口状态、工作区/Overview、菜单、Dock、Spotlight），策略关闭/禁用时恢复原型与 force 原值。受限：`global.force_animations` 为进程级全局（其它写者可关闭，本扩展让出所有权）；第三方直接 `St.Settings.inhibit_animations()` 时 CSS 过渡仍受 `St.Settings` 限制（仅 JS 包装生效）；非映射 actor 的 `ease_property`/`St.Adjustment` 保持 0ms；GNOME 51/52 若重构 `AnimationsSettings`/`force-animations` 或把 easing 迁入 C 需复审；RDP/llvmpipe 性能/带宽未测 |
| 字体 | 建议打包 Inter + 设置 `font-name` / 扩展 stylesheet font-family；CJK 回退系统 Noto Sans CJK | 若不打包字体，系统 `Adwaita Sans/Ubuntu Sans` 作为回退；字号/字重 MUST 按 §2.2（当前顶栏 bold 需改）；字距（tracking）在 St CSS 中支持 `letter-spacing`（可近似） |
| 图标 | 复用 Yaru/Adwaita symbolic；新增 SVG 按 24 画布 | 应用图标由系统主题（Yaru/Snap/Flatpak）；不改第三方图标；缺失时通用符号（`--text-secondary`）；symbolic 图标尺寸在 St 中取整数逻辑 px（16/24） |
| 色板落地 | `macos-ui-tokens.css` 作为用户级/扩展共享 token；`org.gnome.desktop.interface accent-color` 设默认 blue | libadwaita 自带主题不读任意 hex token；仅能用 CSS 覆盖窗口控制等少量节点；其余组件（GTK 标准控件）保留系统主题观感，不强行重绘；accent-color 系统级生效可统一焦点/开关底色 |

**实现原则**：优先用系统/上游支持的 GSettings、系统 accent、主题类；其次扩展自有 CSS；最后才考虑向系统文件打补丁（必须 ADR）。不得为“看起来更像 macOS”引入常驻进程、字体/图标版权资源或修改 Ubuntu 归档包。

---

## 11. 当前实现审计与整改清单（对照本规范）

> 审计日期：2026-12-19。现状来自仓库代码与服务器截图/实测（`/usr/share/gnome-shell/theme/Yaru/gnome-shell.css`、`gsettings`、`Features/assets/`）。优先级 P0 = 决定第一眼“像不像 macOS”，P1 = 完成度，P2 = 打磨。
>
> **版本说明**：本表是 v1.0/v1.1 时的原始审计快照；v1.3 已在 §2.3/§2.4 建立统一几何语言并调整了若干目标值（菜单外框 16/内边距 10、Spotlight 卡片 20、搜索框外高 44、顶栏可见胶囊 24/6 等），最新落地与实测见 §11.3。

| # | 项 | 现状（实测/代码） | 目标（本规范） | 优先级 | 归属 |
|---|---|---|---|---|---|
| 1 | 底色与 accent 策略 / 选中色 | Ubuntu 底色与 `accent-color='orange'` **保留**；但 Spotlight/菜单的选中底为 Yaru 橙色低透明叠底（呈橙棕、文字对比不稳） | **不改 Ubuntu 底色与默认 accent**；选中行/菜单激活项改为 `--accent-fill` 深橙实心（默认 `#C7461A`）+ 白字（4.86:1）；焦点环为 2px 橙实环+外晕；链接/小字用 `--accent-text` `#C7461A` | P0 | FEAT-006/007（002 不覆盖 accent） |
| 2 | Spotlight 搜索框 | 继承 `.search-entry`：圆角 999px 胶囊、min-height 36px、主题灰底 | 高 44px、**圆角 10px 矩形**、`--bg-input` + 1px `--border-strong`、18px 输入/占位符、搜索图标 16px、无胶囊 | P0 | FEAT-006 |
| 3 | Spotlight 卡片 | 继承 `popup-menu-content` 的 Yaru 圆角 16.8/20px；padding 12（覆盖 6）；`--shadow` 为 Yaru 极轻阴影 | 圆角 16px、padding 12、`--shadow-3`（柔和深阴影）、`--material-popover`（St 用 0.96 不透明 + 边框）、宽 680、顶 20% 保持不变 | P0 | FEAT-006 |
| 4 | Spotlight 空态建议 | 无收藏/使用数据时回退为“已安装应用前 7 个（字母/安装序）”，例如 XTerm/Calculator/Language Support/Characters/Chrome/TexInfo/btop++ | 按最近/常用（`Shell.AppUsage` 最多使用 + 收藏补齐）取 ≤7 项，分组标题“建议”11/14 600 secondary；无数据显示“无可用建议”，高 96px | P1 | FEAT-006 |
| 5 | Spotlight 动效 | 打开仅 150ms 淡入（无位移/缩放）；关闭直接 hide | 打开 160ms `--ease-out` 透明度 + translateY −6→0 + scale .985→1；关闭 100ms `--ease-in` opacity；减少动画仅 ≤80ms opacity | P1 | FEAT-006 |
| 6 | Spotlight 结果行 | padding 6/10 + min-height 26（约 38px），标题 14/500 文字来自 Yaru 字体；选中底为 accent 35% 透明（橙） | 行高 38、圆角 8、左右 10、图标 24 + 间距 10、标题 14/18 500、描述 12/16 400；选中 `--accent-fill` 实心（默认深橙）+ 白字；悬停 `--control-hover` | P0 | FEAT-006 |
| 7 | 顶栏高度与字重 | 继承 Yaru `#panel { height: 2.2em; font-weight: bold }`（约 30–32px，粗体）；应用名 `font-weight:600; padding 0 8px`；菜单标题同主题 | 高 28px（±2 记录）；菜单栏/应用名 13/18 500（应用名 600），非 700 bold；应用名最大宽 **240px**（当前 22% 屏宽=281px@1280、4K 会过宽）；顶部/两侧留白 12px 对齐 | P0 | FEAT-005/007 |
| 8 | 顶栏悬停/状态底 | 继承 Yaru panel-button 的灰色胶囊（圆角较大），激活状态为 Yaru 样式 | 菜单标题/应用名：高 24、圆角 6、左右 8；Hover `--control-hover`，激活/展开 `--control-active`；状态图标 16px、间距 8、命中 28×28；顶栏底部 1px separator（overview 可隐） | P1 | FEAT-005 |
| 9 | 交通灯颜色/边框 | `macos-ui-tokens.css` 使用 Adwaita 调色板：`#e01b24/#f6d32d/#33d17a`；active `#c01c28/#c88800/#26a269`；`box-shadow` 1px rgba(0,0,0,.22)；hover 时逐按钮单显字形 | 经典 macOS 色：`#FF5F57/#FEBC2E/#28C840`；hover `#F2524A/#F0AA1B/#22B337`；active `#D94138/#D49210/#1B9A2E`；圆点内描边 `rgba(0,0,0,.14)`（亮）/`.28`（暗）；**指针进入任一点时三点同时显示 ×/−/+**；失焦组 opacity .55 | P0 | FEAT-001 |
| 10 | 交通灯尺寸/间距 | 依赖 libadwaita 默认圆形控件大小与按钮间距，未控制尺寸/间距/标题栏 | 视觉圆点 12px、可见间隙 12px（中心 24px）、左缘 12px、命中 24×标题栏高；标题栏 28/38/52、标题 13/18 600 居中；若 libadwaita 内部不可达则登记偏差（见 §10） | P1 | FEAT-001 |
| 11 | 下拉菜单/弹出层 | 继承 Yaru `.popup-menu-content` 圆角 16.8px/20px、padding 6、浅阴影；选中项橙色系 | 圆角 10px、padding 6、item 高 28、圆角 6、`--shadow-2`、`--material-popover`；激活项 `--accent-fill` 实心底 + 白字；分隔 1px/内缩 8/上下 6；子菜单 150ms 延迟 | P0 | FEAT-007（及 005 占位菜单） |
| 12 | 菜单栏键盘/可访问性 | 顶级菜单可由 Tab/鼠标；无 F10 进入菜单栏；自定义 PanelMenu.Button 可访问名有，选中状态/菜单角色依赖原生 PopupMenu | F10 进入菜单栏（或可配置），←/→/↓/Esc；菜单/菜单项角色与名称；Fitts 顶边可用 | P1 | FEAT-007 |
| 13 | Dock 图标尺寸 | Ubuntu 默认 `dash-max-icon-size=40`；槽位/容器取自 Yaru | 视觉图标 **48px**（`dash-max-icon-size=48`），命中槽 56×56，图标间距 12（槽间距 4），容器内边距 10/8 | P0 | FEAT-004 |
| 14 | Dock 容器/材质/点 | `custom-theme-shrink=true` + Yaru 收缩背景（近黑圆角条）；`DOTS` 运行点；默认底部居中已实现；圆角/内边距/阴影由 Yaru 决定 | 底部 8px、容器高 64、圆角 20（SHOULD，受 Yaru 限制则登记）、`--material-dock`（模糊不可用时 94% 不透明）+ 1px 边 + `--shadow-2`；运行点 3px（opacity .55/.95）；分隔 1×32 | P1 | FEAT-004 |
| 15 | Dock 放大/隐藏动效 | 无放大；intellihide 显隐动画由 Ubuntu Dock 默认（约 200ms）；触底唤出已实现 | 隐藏 250ms 延迟 + 160ms `--ease-in` 下移 12px 淡出；触底 2px 显示 180ms `--ease-out`；放大 1.40/1.20/1.06 为可选 P2 独立 Feature，仅 spring；减少动画只 opacity/即时 | P2 | FEAT-004（放大为新 Feature） |
| 16 | 全局字体 | 系统 `Adwaita Sans 11`（GNOME 默认），顶栏粗体；正文大多继承系统 | 字体栈 SF→Inter（建议打包）→Adwaita Sans；正文 13/18、说明 12/16、caption 11；顶栏/标题/Spotlight 按 §2.2；数字 tabular | P1 | FEAT-002（字体默认）/各扩展 CSS |
| 17 | 焦点环 | 依赖 Yaru/GNOME 默认（2px accent，随主题）；部分自绘按钮无自己的焦点态样式 | 2px 实心 `--focus-ring`（默认橙）+ 2px 25% 外晕（偏移 1px）；键盘可见/指针不显；高对比度 2px 实色；形状跟圆角；任意背景 ≥3:1 | P1 | 全组件（006/007/005） |
| 18 | 悬停/按下覆盖与禁用 | 各组件各自继承 Yaru（部分颜色不同）；禁用多为主观感受 | 统一 `--control-hover .06/.10`、`--control-active .12/.18`、禁用 opacity .55 + `--text-disabled`；不做波浪/缩放；无位移反馈 | P2 | 全组件 |
| 19 | 魔灯动效参数 | 最小化 380ms / 还原 340ms；ease-out cubic；DeformEffect 中心收拢 + 折痕 | `--dur-6` 360ms（最小化）/ 还原 320ms；`--ease-out`（`EASE_OUT_CUBIC` 等效；大范围可用 `EASE_OUT_QUART`）；减少动画即时；保留当前形变风味但统一时长 token | P2 | FEAT-008 |
| 20 | 窗口标题栏/圆角 | 由 libadwaita 默认（窗口圆角约 12px 已有）；标题栏高度/标题字重主题决定；未统一 28/38/52 | 圆角 12（与系统一致，不另改）；标题 13/18 600 居中、非活动文字 secondary；标题栏高度按 28/38/52 目标尽量映射，做不到则登记偏差 | P2 | FEAT-001（CSS/主题层可及部分） |
| 21 | 统一 token 落地 | 目前色值/尺寸散落于 `macos-ui-tokens.css` 与各扩展 CSS（`#e01b24`、`rgba(...)`、`st-transparentize` 等） | 建立 `design/tokens.css`（或打包的 token 文件）作为唯一值源，扩展 CSS 通过 `@import`/构建生成引用；禁止新增散落魔法值；截图验收按 §11 表逐项对照 | P1 | 新增设计 token 文件 + 各 Feature 整改 |
| 22 | 系统主题默认 (prefer-dark) | 测试机用户色为 `prefer-dark`（之前的测试状态）；默认设计需亮暗均验收 | 恢复/默认 `color-scheme='default'`（跟随用户设置），并对 light/dark 两套 token 出截图；不把暗色设成强制默认 | P2 | FEAT-002 验证环境 |

### 11.1 v1.1 细节落地与验证记录（2026-12-19）

> 实现版本：`macos-ui-defaults 0.4.0` + `macos-ui-shell 0.6.0`（目标机 Ubuntu 26.04.1 / GNOME Shell 50.1 / Wayland，无头会话 + 私有 D-Bus + 系统级安装包）。证据：`Features/assets/DESIGN-v1.1/`（`v11-01…v11-10` 截图、`final-verify-defaults.log`、`final-verify-shell.log`）。验收脚本：`tests/system-defaults/verify-install.sh` 48 PASS、`tests/system-shell-package/verify-install.sh` ALL PASS。
>
> **v1.3 更新**：以下 v1.1/v1.2 记录保留为历史快照；菜单外框、Spotlight 卡片/搜索框高度/底部留白与顶栏可见胶囊已在 `macos-ui-shell 0.6.2` 按 v1.3 几何语言更新，见 §11.3。

| 项 | 落地结果（实测/代码） | 证据与状态 |
|---|---|---|
| 1 底色与 accent | **不改 Ubuntu/Yaru 底色与默认 accent 橙**；选中行/菜单激活项统一为 `st-mix(#000000, -st-accent-color, 20%)` 深橙实心 + 白字；焦点环为 2px accent 实环 + `st-transparentize` 外晕 | `DESIGN-v1.1/v11-05`、`v11-08`、`v11-10`；**已落地** |
| 2–3 Spotlight 搜索框与卡片 | 44px 高、圆角 10px 矩形（不再引用 `search-entry` 999px 胶囊）、18px 输入/占位符；卡片圆角 16、padding 12、1px 发丝边框、深阴影（St 单层 `box-shadow` 近似 `--shadow-3`）、宽 680 / 顶 20%、12px gap；自有 `macos-spotlight-*` 类 | `v11-04/05/07/08`；**已落地（搜索图标待补，见偏差 D1）** |
| 4 Spotlight 空态建议 | 分组标题“建议”（11px/600/secondary + 上下左右间距），“使用频率（`Shell.AppUsage`）→ 收藏（`AppFavorites`）补齐、最多 7 项”，不再按字母序全量回退；无数据时显示“无可用建议” | `v11-07`（Suggestions 顺序随 favorites 配置）；**已落地** |
| 5 Spotlight 动效 | 打开 160ms：overlay opacity 0→255 + card translateY −6→0 + scale .985→1，`EASE_OUT_CUBIC`，pivot (0.5,0)；关闭 100ms opacity 淡出，`EASE_IN_QUAD`；遵循 `enable-animations`/`reduced-motion` | 代码 `macos-spotlight@macos-ui.local/extension.js`；**已落地**（静态截图无法录动效） |
| 6 Spotlight 结果行 | 行 padding 6/10、min-height 26（约 38px）、圆角 8；图标 24 + 间距 10；标题 14/500、描述 12/400；悬停中性叠色；选中深橙实心 + 白色标题/描述 | `v11-05/08`；**已落地** |
| 7–8 顶栏 | `#panel { height: 28px; font-weight: 500 }`；应用名 13px/600、最大宽 240px、padding 0 8px；菜单标题 13px/500 padding 0 8px；panel-button 左右 padding 8/4、圆角 6（悬停/激活沿用 Shell/Yaru 状态底） | `v11-01/02/06/09/10`；**已落地**（时钟与状态区图标保持原生） |
| 9–10 交通灯 | `macos-ui-tokens.css` 改为 macOS 经典色：close `#FF5F57`、minimize `#FEBC2E`、maximize `#28C840`；hover/active 对应 token；12px 视觉圆点 + 1px inset `box-shadow`；失焦组 opacity .55 | `v11-02/03`；**部分落地（组悬停见偏差 D2；Qt/GTK3 自绘见 §10）** |
| 11 下拉菜单/弹出层 | 全局菜单标题 13/500；下拉内容圆角 10、padding 6、阴影恢复；item min-height 28、padding 0 10、圆角 6；悬停/激活深橙实心 + 白字；分隔线/子菜单/键盘沿用原生 PopupMenu | `v11-09/10`（打开 File、悬停 New）；**已落地** |
| 12 菜单栏键盘/可访问性 | 保持原生 PopupMenu 键盘/角色语义，未新增 F10 入口 | 未变（沿用 FEAT-007 未验项） |
| 13 Dock 图标尺寸 | `[org.gnome.shell.extensions.dash-to-dock:ubuntu] dash-max-icon-size=48`；真实用户显式 dconf 清理后 Ubuntu 模式实测 `48`，`dock-position='BOTTOM'`、`dock-fixed=false` 生效 | `final-verify-defaults.log`（`PASS: dock dash-max-icon-size = 48`）；**已落地** |
| 14–15 Dock 容器/放大 | 容器圆角/阴影/内边距仍由 Yaru Dock 主题决定；Dock 悬停放大仍为 P2 独立 Feature（未开始） | 保留偏差（§10）；放大未开始 |
| 16 字体 | 不打包新字体；已安装环境沿用 Ubuntu Sans / Adwaita Sans 回退，自定义组件显式设置 13/500、13/600、14/500、18px 等字阶 | **部分**（Inter 打包未做；按 v1.1 裁决不强制全局替换） |
| 17–18 焦点/状态 | Spotlight 输入焦点 accent 环；菜单项与 Spotlight 行统一深橙实心选中 + 白字；禁用/insensitive 沿用系统/扩展 opacity .5 | `v11-05/07/08/10`；**部分**（全组件统一焦点/禁用仍为后续） |
| 19–20 魔灯/标题栏 | 魔灯仍为 380/340ms（未改为 360/320 token）；libadwaita 窗口标题栏内部高度未重写 | 保持已登记边界 |
| 21–22 token/明暗 | token 落在 `macos-ui-tokens.css` 与各扩展 stylesheet（未建独立构建期 `design/tokens.css`）；亮/暗两套 Spotlight 均验证并截图；真实用户 `color-scheme='default'` 已恢复 | `v11-05`（亮）/`v11-08`（暗）及 `v11-04/07`；**已落地明暗验证** |

**登记偏差（v1.2）**：

- **D1（Spotlight 搜索图标）**：`St.Entry.primary_icon` 在 GNOME Shell 50 接受 `Clutter.Actor` 而非 `Gio.Icon`，直接移除图标以避免崩溃；当前 44/10 搜索框无内嵌 16px 搜索图标。后续可在卡片内将 `St.Icon` 与 `St.Entry` 组成水平布局并同步焦点态补上。
- **D2（交通灯尺寸/间距与组悬停记录更正，v1.3）**：`v11-03` 逐像素复核证实 `windowcontrols:hover > button > image` 组选择器**已生效**：指针在按钮组内时三枚圆点同时显示符号（红 ×、黄 −、绿为 libadwaita 的最大化方框图标 □，颜色仅悬停的那枚取 hover 色）；v1.2 曾误记为“仅悬停的那枚按钮显示字形”，现更正。实际圆点直径 16px、圆心距 37px、相邻间隙 21px、左缘距窗口 15px（libadwaita 1.9 内部结构），与目标 12px/24px/12px/12px 不符，登记为平台偏差；圆点为正圆 `--radius-full`，不受圆角阶梯约束。
- **D3（Yaru Shell 弹层底色）**：在保留 Ubuntu 底色的裁决下，GNOME Shell 下拉菜单沿用 Yaru 深色 popover 材质（亮色桌面下也是深色浮层）；选中态按本规范使用 accent 深橙实心 + 白字（`v11-09/10`）。若未来要求亮色模式白色菜单，需要另立 Shell 主题层 ADR。
- **D4（St 阴影/模糊）**：St 无 backdrop blur，Spotlight/菜单用不透明/高不透明表面 + 1px 边框 + 单层大范围 `box-shadow` 近似 `--shadow-3/2`；文案已说明。
- **D5（非 GTK4/GTK3-CSD 交通灯边界；v1.5 修订）**：GTK3 CSD 已由 FEAT-2026-12-20-001 的 `~/.config/gtk-3.0/gtk.css` 受管 CSS 覆盖（红黄绿圆点/状态/backdrop，保留 GTK3 布局）。仍仅保证左置/顺序或保持各自外观的边界：Qt6 Adwaita 装饰插件、Firefox、Chromium/Electron/Steam 自绘标题栏、XWayland/SSD 服务器端装饰、Flatpak/Snap 严格沙盒（不读宿主 CSS）、以及不携带 `button.titlebutton` 类的自绘标题栏。
- **D7（GTK3 CSD 交通灯的平台偏差）**：按 FEAT-2026-12-20-001 实测：GTK3/Yaru HeaderBar 按钮盒约 30×30（分配 34×30、中心距约 40px）保持不变，12px 圆点居中（目标 24px 中心距/12px 左缘不可达，属布局保持取舍）；悬停时仅被悬停按钮显示 ×/−/□（无组悬停容器）；单份静态 `gtk-3.0/gtk.css` 无法按明暗切换 1px 内描边透明度，统一用 `rgba(0,0,0,0.14)`；高对比度/其他 GTK3 主题不单独限制（用户 CSS 优先级 800 仍生效）；这些均登记为可接受偏差。
- **D6（焦点环几何近似）**：规范目标为 2px 实心 accent 环 + 2px 25% 外晕（外偏移 1px）；当前 St 组件（如 Spotlight 搜索框）用 1px accent 焦点边框 + 3px `st-transparentize` 外晕近似，形状跟随控件圆角且不占布局；顶栏按钮焦点沿用 Shell 原生。

### 11.3 v1.3 统一几何语言落地与验证（2026-12-19）

> 实现版本：`macos-ui-defaults 0.4.0` + `macos-ui-shell 0.6.2`。证据目录：`Features/assets/DESIGN-v1.3/`（`v13-01…v13-07` 截图、`final-verify-*.log`、`geometry-verify.log`）。runtime 几何来自测试用 harness `DumpUi` 与截图逐像素测量（1280×800 @1x，私有 D-Bus + 无头 Shell 50.1）。

| 项 | v1.3 落地结果 | 实测 / 证据 |
|---|---|---|
| 统一间距语法 | §2.3 明确 2px 光学半步 / 4px 结构单位 / 8px 布局节奏，补齐 `--space-0-5/-1-5/-2-5` token，定义 Inset / Item padding / Item gap / Stack gap 四类职责与“单一归属”规则；所有清单项/菜单/卡片/分隔/滚动/工具提示的值均可在表中追溯 | 文档 §2.3；`tests/design-geometry/verify-geometry.sh` PASS |
| 统一圆角语法 | §2.4 定义 0/4/6/8/10/12/16/20/full 阶梯、三层形状模型（贴合嵌套严格同心 / 独立描边控件 h/4 + 最大 +2px 光学容差 / 自由形状）、状态不改圆角、焦点环跟圆、组件几何矩阵 | 文档 §2.4；`tests/design-geometry/verify-geometry.sh` PASS |
| Global menu 外框与角部留白 | 修复此前 class 只挂在 BoxPointer、实际 `.popup-menu-content` 仍为 Yaru 20px 的问题；表面圆角 **16px**、内边距 **10px**、项间距 **2px**、项高 28px/圆角 **6px**/左右 padding 10px；分隔块 6+1+6=13px、线内缩 10px；子菜单加同一 class 继承同一几何。角部到 item 的直线/对角距离：**11px / ≈11.4px**（旧 20px 外框 + 7px inset 仅 ≈4.1px），同心误差 ≤1px（1px 发丝边框 + 2px 公差内） | `v13-04-global-menu-open.png`、`v13-05-global-menu-hover.png`；`DumpUi`：popup-menu-content 220×155，item 198×28 @ y=45/75/120/150，间距 2，separator 198×13 @ y=105 |
| Spotlight 卡片/搜索框/行 | 卡片圆角 **20px**、padding 12px（20−12=8 与行圆角 8 严格同心）；搜索框外高 **44px**（内容 42 + 1px 边框，旧 46）、圆角 10（独立控件 +2 容差）、水平内边距 12；结果行 38px/圆角 8/间距 2；`_layout()` 改由 St 自然高度（`set_height(-1)`），底部留白与顶/左/右一致：空态建议 680×**227**、结果态 680×**196**，行底到底边 12px（旧底部多 16/20px） | `v13-01/02`（亮）、`v13-06/07`（暗）；`DumpUi`：容器 x=300 y=160，entry 654×44 @ y=173，rows 654×38 y=225/265/305，results h=118；空态 label h=23、容器 h=227 |
| 顶栏可见胶囊 | 用 `border: 2px solid transparent; border-radius: 8px` 抵消 Yaru 3px 透明边框裁剪：可见胶囊由 22px/约 3px 圆角修正为 **24px 高 / 6px 圆角**，命中区仍为 28px 顶栏高；按钮文字左右 padding 8、字号 13/500・600 不变 | `v13-03-topbar-appname-hover.png`（像素 bbox y=2..25 高 24；角部覆盖符合 r=6）；`DumpUi`：panel-button 28px 高，tx 0/158/211/266 |
| 交通灯记录更正 | 见 D2：组悬停三符号已生效；圆点正圆 `--radius-full`，尺寸/间距（16/37/15）保持 libadwaita 平台偏差 | `v11-03-editor-hover.png` 复核 |
| 不在本次范围/沿用偏差 | D1 搜索图标缺失；D3 Yaru 深色 Shell 弹层；D4 St 无模糊/单层阴影；D5 GTK3/Qt/Chrome；D6 焦点环近似；Dock 容器圆角/边距仍由 Yaru Dock 主题控制；顶栏 12px 外侧留白在无头会话中由 Shell 原生定位（可见胶囊 x=2，文字墨迹 x≈16）；菜单原生 `PopupSubMenuMenuItem` 为内联结构 | 见 §10 与 D1–D6 |

### 11.4 v1.4 最小化动效三模式落地与验证（2026-12-19）

> 实现版本：`macos-ui-shell 0.7.0`。触发源：`Features/FEAT-2026-12-18-008-magic-lamp-minimize.md`；ADR：[ADR-0005](ADR/v1.0/ADR-0005-minimize-effects-shader-effect.md)（替代 ADR-0002，v1.0 基线）。证据目录：`Features/assets/FEAT-2026-12-18-008/v14-history/`（v1.4 历史 `m5-*`、`contact-minimize-effects.png`、`magic-lamp-verify.log`；根目录同名文件已由 §11.6 v1.6 复验更新）。

| 项 | v1.4 落地结果 | 证据 |
|---|---|---|
| 模式选择 | schema `org.gnome.shell.extensions.macos-magic-lamp`，键 `minimize-effect` enum：`genie`（默认）/`scale`/`suck`，`changed::minimize-effect` 即时生效，非法缺失回退 genie | `gsettings range`/`get`；`tests/system-shell-package/verify-install.sh` PASS |
| Genie（神奇） | 380/300ms；`Clutter.ShaderEffect` fragment shader 漏斗逆映射（顶部晚收拢、底部收窄入图标、宽度收窄 + 边缘羽化）；中间帧实际可见 | `m5-genie-min.png` / `m5-genie-unmin.png`；状态日志 `effectKind=genie`、`effectClass=Clutter_ShaderEffect`、progress 0.4269/0.3900 |
| Scale（缩放） | 300/220ms；无效果均匀缩放 + opacity 255→0 向图标中心，反向展开；状态采样 scale/opacity 连续变化 | `m5-scale-min.png` / `m5-scale-unmin.png`；`scaleX=0.5179/opacity=124`（最小化中段）、`scaleX≈0.7627/opacity=190`（还原中段） |
| Suck（吮吸） | 400/320ms；`Clutter.ShaderEffect` fragment shader 半径收缩 + 半径相关旋涡（扭转/收缩 + 边缘羽化）；无头帧可见旋涡吸入/吐出 | `m5-suck-min.png` / `m5-suck-unmin.png`；状态 `effectKind=suck`、progress 0.4105/0.4168 |
| 关键修复 | 实测发现 `Clutter.DeformEffect` 在 GNOME Shell 50.1 / Clutter 18 对 `MetaWindowActor`/`St.Widget` 均不绘制（no-op 也为空白；`DesaturateEffect` 正常），因此弃用 DeformEffect，改用 ShaderEffect fragment shader；Scale 保持纯 actor 变换；旧 m3-*-mid 为空白桌面已作历史记录 | `verify-effects.sh` 69 PASS / 0 FAIL；`capture-effects.sh` 实测中间帧；`m5-restored.png` |
| 减少动画/关闭动画 | `reduced-motion='reduce'` 下 genie/scale/suck 三模式均不创建效果、不改几何/透明度；`enable-animations=false` 下 genie 同样绕过 | `magic-lamp-verify.log` 中 69 项断言覆盖 |
| 仍待补 | 真实桌面 GPU 录屏、CPU/帧时间、200% 缩放/高对比度、并发快速最小化/中断、Dock 点击还原、真实 Ubuntu Dock `get_icon_geometry()` 目标位置、禁用/卸载恢复原生动画自动断言 | AC-2/3/5/6/9 未勾选；状态保持 `implemented`，不置 `verified` |

### 11.5 GTK3 CSD 交通灯用户 CSS 落地与验证（2026-12-20）

> 实现版本：`macos-ui-defaults 0.6.0`；触发源：[FEAT-2026-12-20-001](Features/FEAT-2026-12-20-001-gtk3-csd-traffic-lights.md)（`no_adr`：纯用户级 GTK3 CSS 与数据包配置，无 Shell/Mutter 私有接口）。证据目录：`Features/assets/FEAT-2026-12-20-001/`。

| 项 | 落地结果 | 证据 |
|---|---|---|
| 部署与受管区块 | 新增 `macos-ui-tokens-gtk3.css` payload；`macos-ui-user-css` 扩展为 gtk-4.0 + gtk-3.0 双目标（`apply\|remove\|status [gtk-4.0\|gtk-3.0]`），逐目标标记校验/缺失 payload 清理/幂等；`/etc/skel/.config/gtk-3.0/gtk.css`；prerm 双目标清理；service 描述更新 | `verify-user-css.sh` ALL PASS（`verify-user-css-src.log`）；安装版 `verify-install.sh` ALL PASS（`verify-install-0.6.0.log`）；真实用户 `status`：`gtk-4.0: present` / `gtk-3.0: present` |
| 颜色/尺寸规则 | GTK3 HeaderBar `button.titlebutton:not(.appmenu)` 的 close/minimize/maximize 使用 radial-gradient + `background-size: 12px 12px` 绘制 12px 红黄绿圆点，hover/active token 与字形显隐、backdrop 0.55、禁用隐藏；不修改按钮 padding/margin/min-size | `gtk3-01-light-rest.png`、`gtk3-02-light-hover-close.png`、`gtk3-03-light-active-maximize.png`、`gtk3-04-light-backdrop.png`、`gtk3-05-dark-rest.png` |
| 视觉断言 | 无头隔离会话（独立 `XDG_RUNTIME_DIR` + 私有 D-Bus + 测试-only harness 指针）**21 PASS / 0 FAIL**：light rest 三圆点像素色/12px 尺寸/左→右顺序/无字形；hover close `#F2524A` + 字形；active maximize `#1B9A2E` + 字形；backdrop 大窗 55% 混合色 + 聚焦小窗全色；dark `GTK_THEME=Yaru:dark` 三圆点正确且无字形 | `gtk3-verify-installed.log`、`gtk3-verify.json`；`tests/window-controls/capture-gtk3-states.sh` |
| 文档与边界 | §10 行更新 GTK3 CSD 能力；D5 修订移除 GTK3 CSD；D7 登记 GTK3 偏差（间距/逐按钮字形/暗色描边/主题边界）；FEAT-001 交叉引用 | 本文档 §10、§11.1 D5/D7；FEAT-2026-12-18-001 |
| 未验证/后续 | 高对比度/200% UI 缩放/非 Yaru 主题/真实第三方 GTK3/libhandy 应用截图；真实多用户 purge→verify-uninstall→reinstall 循环；Qt6/Firefox/Chromium/Steam/Flatpak/Snap/SSD 仍为 D5 边界 | FEAT-2026-12-20-001 AC-4/AC-6/AC-8 未勾选；状态保持 implemented |

### 11.6 v1.6 Suck 最小化动效优化落地记录（2026-12-20）

> 实现版本：`macos-ui-shell 0.10.0`。触发源：[FEAT-2026-12-18-008](Features/FEAT-2026-12-18-008-magic-lamp-minimize.md)；ADR：[ADR-0005](ADR/v1.0/ADR-0005-minimize-effects-shader-effect.md) 边界不变（仍为 ShaderEffect + 私有完成回调，未新增 Monkeypatch 接口；帧驱动改用公开 `Clutter.Timeline`；ADR-0005 正文中 16ms tick/覆盖显示器的 quad/接口清单为 v1.4 实现细节，属同一边界内的细节细化，不另立 ADR）。**目标机无头复验（2026-12-20，Ubuntu 26.04.1 / GNOME Shell 50.1 / 1280×800）**：当前源码经 TESTHOME 用户扩展目录加载，`verify-effects.sh` **155 PASS / 0 FAIL**，`capture-effects.sh` 重拍 7 张 `m5-*` 与 `contact-minimize-effects.png`（Suck 中间帧集中扭转/收束且无底边裁切）；v1.4 旧帧与日志归档到 `Features/assets/FEAT-2026-12-18-008/v14-history/`。AC-1/AC-4/AC-7/AC-8 通过，AC-2/3/5/6/9 仍待补（含最终系统包 root 重装与 `verify-install.sh`），状态保持 `implemented`。离线合成预览：`Features/assets/FEAT-2026-12-18-008/v16-suck-preview/`（`suck-v16-preview-render.mjs` + `v16-suck-preview-e25/38/55/72/85/92.png`，仅按 shader 公式模拟，不是目标机证据）。

| 项 | v1.6 优化结果（2026-12-20 目标机无头复验 155 PASS） | 设计 / 证据位置 |
|---|---|---|
| 旋涡形态 | 扭转衰减改为图标周围 0.55×最大半径内（`falloff²`），窗角处旋转为 0，不再整窗刚体倾斜；新增径向拉伸与加速收缩（`mix(1,0.06,e²)`，除以 `1+0.45e` 防止外扩）；竖向压扁 `1-0.6·smoothstep(0.15,0.7,e)` 且目标中心以下在 `e 0→0.15` 渐入额外 0.5× 把下方旋涡折回图标上方，抑制底边甩出屏幕；`progress=0` 精确恒等（Suck/Genie，含窗口越过图标中心几何） | §2.7 `suck` 行；离线合成预览 `v16-suck-preview/`（非目标机证据） |
| 末端与边缘 | `e 0.82–1` 的 alpha 淡出消除最后一帧硬消失；源坐标羽化按当前收缩比例与 `ky` 补偿，屏幕空间保持约 1.5px；去掉未使用 uniform（Suck 用 `targetR` 替代 `targetW/H`）；Genie quad 计入水平羽化边距 | `packaging/.../extension.js`；`m5-suck-min/unmin.png`（v1.6 目标机重拍，Suck 中间帧无底边裁切） |
| 性能 | quad 由整块显示器改为紧致包围盒（Genie：窗口∪图标 + 水平羽化边距；Suck：JS 前向映射 12×12×49 采样实际轮廓 +8px 边距），窗口 750×570 实测 Genie quad 834×657、Suck 766×669（<1280×800）；用向量旋转省去 `atan`；16ms `GLib.timeout_add` 改为 `Clutter.Timeline` 帧时钟；复用 `GObject.Value`；Scale 结束恢复位置并统一 minimize/unminimize 坐标基准 | `tests/magic-lamp/verify-effects.sh` 目标机 155 PASS（`magic-lamp-verify.log`）；新增 `quadWidth/quadHeight` 上下界断言、位置/可见性还原断言与中断用例 |
| 中断健壮性 | 动画重启重入改为队列化；活动动画遇新完成请求先收尾；先调用原 `_shouldAnimateActor` 保留 `skipNextEffect`/工作区手势等原生跳过条件；连接 `kill-window-effects` 释放自定义动画；`Clutter.Timeline` 停止信号、启动/连接/tick/setup 异常均兜底转发原完成并重置 actor；`verify-effects.sh` 新增 Suck 最小化途中还原中断用例（含 effect 活跃前置/后置断言） | 目标机 `magic-lamp-verify.log`：**155 PASS / 0 FAIL**（中断前 progress 0.4180 → 还原后 0.4650 → 完成 restored）；`m5-*` 新截图；状态 `implemented`，不置 `verified`；AC-1/AC-4/AC-7/AC-8 已勾选，AC-2/3/5/6/9 待补 |

### 11.7 v1.7 远程/软件渲染会话过渡恢复落地与验证（2026-12-20）

> 实现版本：`macos-ui-shell`（0.9.0 起含 `macos-motion@macos-ui.local`；随后并行任务升至 0.10.0）。触发源：[FEAT-2026-12-20-002](Features/FEAT-2026-12-20-002-restore-window-transitions-under-inhibit.md)；ADR：[ADR-0006](ADR/v1.1/ADR-0006-restore-animations-past-shell-inhibit.md)（v1.1 minor 基线）。证据目录：`Features/assets/FEAT-2026-12-20-002/`（`host-rdp-animation-inhibit.log`、`host-rdp-after-install.log`、`motion-verify.log`、`smoke-ext.log`）。

| 项 | v1.7 落地结果 | 证据 |
|---|---|---|
| 根因（目标机实时） | 活跃 RDP 会话（`Remote=yes`、`RemoteHost=127.0.0.1`、GRD `--handover`、Mutter `ScreenCast/Session/u1`）中 `enable-animations=true`、`reduced-motion='no-preference'`，但 `org.gnome.Shell.Introspect.AnimationsEnabled=false`：Shell 因 GRD `disable-animations=true` 抑制 `St.Settings`，全部 JS easing 与 St CSS 过渡瞬切，仅手写帧时钟的 magic-lamp 播放 | `host-rdp-animation-inhibit.log`（2026-12-20 14:48 +0800） |
| 机制 | 新增 `macos-motion`：策略允许时置位 `global.force_animations`（解除 `AnimationsSettings` 抑制 → CSS/Introspect/wiggle/锁屏/JS easing 一致恢复）+ 包装 6 个 Clutter/St easing 原型注入 `animationRequired: true`（直接 `inhibit_animations()` 时兜底 JS 过渡）；策略关闭/禁用时恢复原型与 force 原值，外部写者关闭时让出所有权；schema `restore-animations` 默认 true；默认启用 | `packaging/.../macos-motion@macos-ui.local/extension.js`、schema、`99-macos-ui-shell.gschema.override`、`debian/rules` |
| 无头自动化 | `tests/motion/verify-motion.sh` **27 PASS / 0 FAIL**：直接抑制基线（ease opacity=0、最大化 maxScaleDev=0/瞬切）→ 启用 motion（force=true、ease 127/142、ease_property 143、Adjustment 56.25、最大化 maxScaleDev=0.453/maxTrans=290、还原 0.829/290）→ `enable-animations=false`/`reduced-motion=reduce`/`restore-animations=false` 即时并释放 force → 禁用/重启用恢复 | `motion-verify.log`（私有 runtime/DBus 无头会话，`hardwareAccelerated=true`，抑制由 `St.Settings.inhibit_animations()` 模拟） |
| 同触发源前端修复 | `macos-spotlight._animationsEnabled()` 改读用户 Gio.Settings 并遵守 `reduced-motion`；`macos-global-menu` 悬停切菜单 80ms 防抖 + `BoxPointer.PopupAnimation.FULL`（代码已落，自动化/视觉待补） | `macos-spotlight/extension.js`、`macos-global-menu/extension.js` |
| 目标机安装后实时复验 | 安装 `macos-ui-shell 0.10.0`、把 `macos-motion@macos-ui.local` 追加到既有用户 enabled-extensions 并重登（gnome-shell pid 96253）：`Introspect.AnimationsEnabled` 由 `false` → **`true`**；motion / global-menu / spotlight / magic-lamp / top-bar 均 `state=1 (ACTIVE)`、`error=''`；当前 Shell 进程 journal 无 JS 错误。过程：首次重登发现新增的 `macos-global-menu` import 大小写错误（`boxPointer.js` → GNOME 50 为 `boxpointer.js`）致 ImportError；修正重打包后 `ReloadExtension` 为 deprecated 空实现且 GJS 缓存失败模块，第二次重登后恢复 | `host-rdp-after-install.log`（2026-12-20 15:33 +0800） |
| 未验证/待补 | 目标机 RDP 下实际操作录屏/帧时间与 CSS 过渡视觉；全局菜单悬停切换与 Spotlight 门控自动化；`verify-install/uninstall.sh` 结果归档；明暗/高对比度/200%/RTL/读屏；第三方直接抑制下 CSS 边界 | FEAT-2026-12-20-002 AC-2/5/6/7/8 未勾选；状态保持 `implemented` |

### 11.8 v1.8 常见显示屏适配与系统语言本地化落地验证（2026-12-20）

> 实现版本：`macos-ui-shell 0.12.0`；触发源：[FEAT-2026-12-20-004](Features/FEAT-2026-12-20-004-common-display-compatibility.md)（响应式显示，`no_adr`）与 [FEAT-2026-12-20-005](Features/FEAT-2026-12-20-005-system-language-localization.md)（gettext 本地化，`no_adr`）。证据目录：`Features/assets/FEAT-2026-12-20-004/`、`Features/assets/FEAT-2026-12-20-005/`。用户请求：“兼容常用显示屏的尺寸”“不要忘记语言统一性问题，跟随系统语言”。

| 项 | v1.8 落地结果 | 证据 |
|---|---|---|
| 显示器尺寸矩阵 | 15 个逻辑视口（960×540、1024×768、1280×720/800、1366×768、1440×900、1536×864、1600×900、1707×1067、1920×1080/1200、2560×1440/1600、3440×1440、3840×2160）全部通过；每视口校验顶栏 28px、时钟居中、左组（长应用名+3 菜单）与右状态区不重叠、长应用名截断至 `min(240,max(96,16vw))`（960→153/1024→163/1280→204/1366→218/1440→230/≥1536→240）、Spotlight 7 行卡片宽/居中/顶部公式/工作区内 | `tests/display-compat/verify-display-sizes.sh`：**300 passed / 0 failed**；`display-verify.log`、`display-verify.json`、15 张 `display-*.png` |
| Spotlight 工作区修复 | `_layout()` 用 `Main.layoutManager.getWorkAreaForMonitor()`（fallback monitor）；宽度 `min(680,90% workArea.w)`；顶部 `workArea.y + 20% workArea.h` 4px 网格；超出底部时按 12px 安全距向上 clamp；overlay 仍覆盖全屏；960×540 下卡片 680×387、底距工作区 25px | `display-960x540.png` 等；`display-verify.json` |
| 顶栏截断竞态修复 | 应用名上限改 `16vw`（96px 下限/240px 上限）；发现紧接 `label.text=` 读 Pango 自然宽存在偶发未截断，改为 `GLib.idle_add`（`_scheduleTruncate`/`_truncateId`）布局后重算并清理；长名测试 15 视口全部精确截断 | `m2` 源码与 300 PASS；`display-1366x768.png` 等 |
| 系统语言（en_US） | 顶栏 `Desktop`；Spotlight 占位 `Search apps, settings and calculator…`、`Suggestions`、`No results`；UI dump 无中文字符；应用名菜单 en 33/33 PASS | `localization-en-spotlight.png`、`localization-verify.log`、`app-menu-verify-en.log` |
| 系统语言（zh_CN） | 顶栏 `桌面`；Spotlight `搜索应用、设置和计算器…`、`建议`、`无匹配结果`；应用名菜单 zh 33/33 PASS | `localization-zh-spotlight.png`、`app-menu-verify-zh.log` |
| 本地化机制 | `Extension.initTranslations()` + `gettext()`；英文源 msgid + `zh_CN.po` 经 `msgfmt --check` 编译安装为扩展 `locale/zh_CN/LC_MESSAGES/<uuid>.mo`；源码无硬编码中文 UI 字符串；其他语言回退英文；metadata version 顶栏/Spotlight→3 | `packaging/macos-ui-shell/src/locale/`、`debian/rules`、`debian/control`（Build-Depends gettext） |
| 打包验证 | `verify-install.sh` ALL PASS（含两扩展 `.mo` 存在性）；`macos-ui-shell 0.12.0` 已安装（真实 RDP 当前 Shell 进程仍为旧 0.10.0，重登后加载新扩展） | `shell-package-verify-0.12.0.log` |
| 仍未验证/边界 | 真实 RDP 重登后的本地化/响应式截图与多屏/热插拔/分数缩放视觉；高对比度、200% 文字缩放、RTL、读屏；<960×540 超小视口（仅 clamp）；Dock 多收藏溢出由原生控制；其他语言（仅 en/zh 实测）；扩展 metadata 名称/描述未本地化；`metadata.json` 中英文源文保持 | FEAT-004 AC-5/7、FEAT-005 AC-5/6/7 未勾选；状态保持 `implemented` |

---

## 12. 参考、治理与验收

### 12.1 参考基线

- **Apple Human Interface Guidelines（macOS）**：Layout（边距、紧凑性、窗口/菜单/Spotlight 几何与 Fitts 顶边/底边、居中时钟）、Typography（SF 字阶、字重与数字等宽）、Color（system colors、语义色、深色模式表面层级）、Materials（vibrancy 材质）、Motion（时长、ease-out、减少动态效果）、Icons & Window controls（交通灯 12pt 圆点语义顺序与符号）。本规范取 macOS 11–15 的经典度量作为主要参照；对 macOS 26+ 的 Liquid Glass 视觉趋势只作为“更通透材质”方向参考，不在未验证前照搬。
- **GNOME HIG / libadwaita 1.9 / Yaru 26.04**：控件结构、无障碍语义、`SearchEntry`/`PopupMenu`/`HeaderBar` 现状；目标机实测值：`#panel { height: 2.2em; font-weight: bold; transition-duration: 250ms; }`、`.popup-menu-content { padding:6px; border-radius:20px/16.8px }`、`.search-entry { border-radius:999px }`、`dash-max-icon-size=40`、默认 `accent-color=orange`、`font-name='Adwaita Sans 11'`（见审计表）。
- **可用性/无障碍**：Fitts 定律（屏幕边缘目标优势）、Doherty 阈值（<400ms 反馈）、WCAG 2.2 SC 1.4.3/1.4.11（对比度）、SC 2.5.8（24×24 目标尺寸）、SC 2.3.3（动画交互）、prefers-reduced-motion 理念。

### 12.2 治理与变更

1. 本文档是本项目的视觉/交互唯一上游规范；`Features/` 中的视觉规范与验收标准 **MUST** 引用本文档章节/token，不得另写一套冲突数值。
2. 任何改变全局 token（色/字/间距/圆角/时长/曲线）的改动：先改本文档（版本 +1，记录变更），再更新受影响 Feature 的视觉规范与验收证据；涉及 Shell/Mutter 边界或补丁方案时按 `ADR/` 流程。
3. 每个 Feature 的验收证据（截图/录屏/状态）**必须**覆盖：亮/暗主题、悬停/选中/焦点/禁用态、高对比度、100%/200% 缩放、RTL（涉及文本布局时）、减少动画（涉及动效时）；文本类需附与背景对比度核算值。
4. 设计走查（Design QA）清单：灯光/阴影是否克制；是否有魔法数值/散落色；选中态是否统一为 accent 实心白字；顶栏/菜单/Spotlight 的字体与高度是否按表；图标是否 16/24/48 正确档位；动效时长/曲线是否用 token；减少动画/高对比度是否仍可用；截图是否逐项对照 §11。
5. **已确认的审美取向（2026-12-19）**：
   - **保留 Ubuntu 系统底色与默认 accent（橙 `#E95420`）**：不改为 macOS 蓝、不替换 Yaru 底色；本设计只做细节调整（尺寸、间距、圆角、层级、状态、动效）。
   - **顶栏 28px**：采纳（`--topbar-height`）。
   - **字体**：采纳"字体栈优先 Inter（如随主题打包）→ Ubuntu Sans / Adwaita Sans 回退"；不强制重写系统全局字体，只用于本体系自定义组件与可配置默认。
   - **Dock 悬停放大**：采纳为 P2 独立 Feature，参数按 §6。
   - **Spotlight 空查询**：采纳按使用频率/收藏的建议列表，不按字母序。

### 12.3 变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0（提案） | 2026-12-19 | 首版：确立 5 条设计原则、颜色/字体/间距/圆角/阴影/材质/动效/图标 token、窗口交通灯/顶栏/菜单/Dock/Spotlight/状态/辅助功能规格、平台边界、现状审计 22 项及整改优先级 |
| v1.1 | 2026-12-19 | 审美裁决：**保留 Ubuntu/Yaru 底色与默认 accent 橙**（撤销默认 macOS 蓝）；accent token 改为 Ubuntu 橙派生（`--accent-fill #C7461A` 白字 4.86:1、`--accent-text`）；焦点环改为 2px 实心 accent + 外晕；确认 2–5 细节方向（顶栏 28px、Inter 优先字体栈、Dock 悬停放大 P2、Spotlight 常用/收藏建议）；审计表更新 |
| v1.2 | 2026-12-19 | 落地记录：v1.1 P0 细节在 `macos-ui-shell 0.6.0`/`macos-ui-defaults 0.4.0` 实现并截图验证（顶栏 28px、Spotlight 44/10 搜索框与 16px 卡片/建议/亮暗、菜单 28px 项深橙选中、交通灯 macOS 色、Dock 48px）；新增 §11.1 验证表与 D1–D5 偏差登记；真实用户 dconf 恢复为原始 5 扩展 + 5 个 macos 扩展、默认收藏、Dock 48 |
| v1.3 | 2026-12-19 | 统一几何语言：重写 §2.3（2/4/8 网格、token、四类间距职责、单一归属、分隔/对齐规则）与 §2.4（圆角阶梯、三层形状模型、同心公式、组件几何矩阵）；响应用户“global-menu 边角到 item 太近”，菜单外框改 R16/padding 10/item R6/gap 2（角部留白 ≈4.1→11px）；Spotlight 卡片 R20、搜索框外高 44、自然高度（底部留白统一 12px）、顶栏可见胶囊修正为 24/6；新增 `tests/design-geometry/verify-geometry.sh` 与 §11.3 实测记录；更正 D2（组悬停实际生效，圆点 16/37 偏差）、新增 D6 焦点环近似 |
| v1.4 | 2026-12-19 | 用户要求加入 Scale/Suck 最小化效果：§2.7 新增 `minimize-effect` 模式表（Genie 380/300ms、Scale 300/220ms、Suck 400/320ms，ease-out cubic，16ms tick）；记录 `Clutter.DeformEffect` 在 Shell 50.1 不绘制 → 改用 `Clutter.ShaderEffect` fragment shader（Genie/Suck）与 actor 变换（Scale）；目标几何回退底部居中 48px 图标槽；新增 §10 动效边界行与 §11.4 验证记录（69 PASS、`m5-*` 中间帧）；治理：ADR-0005 加入 v1.0 基线并替代 ADR-0002；FEAT-008 扩展三模式与 AC-7/8/9 |
| v1.5 | 2026-12-20 | 新增 GTK3 CSD 交通灯用户 CSS（FEAT-2026-12-20-001）：§10 更新窗口装饰行（双目标受管 CSS：gtk-4.0 + gtk-3.0；GTK3 12px 圆点/hover/active/backdrop/逐按钮字形）；D5 移除 GTK3 CSD、新增 D7 偏差登记；新增 §11.5 落地验证（`macos-ui-defaults 0.6.0`，verify-user-css/verify-install ALL PASS，GTK3 视觉断言 21 PASS）；`macos-ui-user-css` 双目标受管块/损坏标记保护/缺失 payload 单目标清理；其余 Qt6/Firefox/Chromium/Steam/Flatpak/Snap/SSD 保持 D5 边界 |
| v1.6 | 2026-12-20 | Suck 最小化动效优化（FEAT-2026-12-18-008）：§2.7 更新 `suck` 视觉/实现（集中旋涡扭转、径向拉伸、`e²` 加速收缩、竖向压扁防底边裁切、`e 0.82–1` 淡出、屏幕空间 1.5px 羽化）；性能改为紧致 quad（窗口∪图标/Suck 前向采样轮廓）、向量旋转免 `atan`、`Clutter.Timeline` 帧同步、复用 GValue、统一坐标基准与 Scale 位置还原；§11.6 目标机无头复验 `verify-effects.sh` 155 PASS、`m5-*` 重拍，AC-1/4/7/8 通过 |
| v1.7 | 2026-12-20 | 远程/软件渲染会话恢复窗口/弹层过渡（FEAT-2026-12-20-002 / ADR-0006）：§2.7 新增抑制根因、用户偏好契约（`enable-animations` + `reduced-motion` + `restore-animations`）、`global.force_animations` + 6 个 easing 原型包装机制与恢复的原生时长；§9.3 增补减少动画约束；§10 新增远程抑制/恢复边界行并更新动效行；§11.7 记录目标机 RDP 基线（`Introspect.AnimationsEnabled=false`）与无头 `verify-motion.sh` 27 PASS；Spotlight 门控改读用户偏好并遵守 reduced-motion、全局菜单悬停 80ms 防抖 + FULL 切换；真实 RDP 安装后复验/录屏待补 |
| v1.8 | 2026-12-20 | 常见显示屏适配 + 系统语言本地化（FEAT-2026-12-20-004 / 005）：新增 §2.9 逻辑视口矩阵（15 个 960×540–3840×2160）与响应式公式（Spotlight workArea 宽/顶/12px 底部 clamp；顶栏应用名 `min(240,max(96,16vw))` + idle 截断；Dock/菜单边界）；§4/§7 对应更新；§9.7 规定所有自绘 UI 文案经 `Extension.initTranslations()/gettext()` 跟随系统语言（英文源 msgid + zh_CN `.mo`，其他语言回退英文）；§10 新增响应式/本地化映射行；§11.8 记录 `macos-ui-shell 0.12.0` 实测：显示矩阵 300 PASS，en_US/zh_CN 本地化 7+7 PASS、应用名菜单 33+33 PASS，`verify-install.sh` ALL PASS；真机 RDP 重登/多屏/HC/200%/RTL/其他语言待补 |

---

*本文档只规定视觉与交互呈现；功能范围与验收追踪仍以 `Features/` 各记录为准，实现边界与补丁取舍以 `ADR/` 为准。*
