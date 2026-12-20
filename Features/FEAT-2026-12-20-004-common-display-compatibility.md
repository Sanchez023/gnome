---
id: FEAT-2026-12-20-004
type: feature
title: "常见显示屏尺寸兼容（响应式几何与工作区适配）"
status: implemented
priority: P1
area: "gnome-shell"
created: 2026-12-20
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-20-004: 常见显示屏尺寸兼容（响应式几何与工作区适配）

## 1. 目标与非目标

- **目标**：让本项目的顶栏与 Spotlight 在常见物理分辨率/缩放比例形成的逻辑视口（4:3、16:9、16:10、21:9；最小 960×540 到 3840×2160）下都不溢出、不互相遮挡、不贴边：
  - **Spotlight**：定位/尺寸以显示器**工作区**（work area，排除顶栏/常驻 Dock struts）为准；宽 `min(680px, 90% 工作区宽)`，水平在显示器居中；顶部优先 `20% 工作区高` 并向下取整到 4px 倍数；若卡片高度会越过工作区底部安全边距（12px），则仅向上移动到 4px 网格位置，保证卡片完整位于工作区内；7 行建议/结果在 960×540 等小逻辑视口仍完整可见。
  - **顶栏**：应用名最大宽度改为响应式 `min(240px, max(96px, 16vw))`（例如 960×540→153px、1024×768→163px、1366×768→218px、≥1500px→240px），并在 Pango 完成文本布局后的空闲回调中截断，确保长应用名不会与居中时钟或右侧状态区重叠；完整名称保留在可访问名称中。
  - **其他组件**：全局菜单/应用菜单保持原生 360px 上限与工作区翻转；Dock 保持 48px 图标与底部居中；所有尺寸仍为 GNOME 逻辑像素，不手写物理 DPI 缩放。
  - **覆盖矩阵**：在 15 个逻辑视口上自动化验证顶栏/时钟/左右区、长应用名截断、7 行 Spotlight 几何与工作区包含关系。
- **非目标（明确不做）**：
  - 不改变 GNOME 的显示/缩放/分数缩放实现（不修改 mutter/gdm/gnome-shell 包），不绕过系统 `text-scaling-factor`、`scale-monitor-framebuffer` 或用户物理分辨率设置；
  - 不按分辨率改变字号、图标尺寸、Dock 图标 48px、Spotlight 680px 上限或间距 token（保持 DESIGN.md 逻辑 px 语言）；
  - 不实现移动/手机竖屏布局、动态分辨率热切换测试、多显示器跨屏 Spotlight 布局或 Dock 多行溢出重排；
  - 不改变窗口/应用布局、GTK4/GTK3 用户 CSS 或动效参数。
- **用户价值 / 成功指标**：在 1024×768、1366×768、1280×720/800、1440×900、1536×864、1600×900、1707×1067、1920×1080/1200、2560×1440/1600、3440×1440、3840×2160 等常见逻辑视口下，顶栏应用名/菜单/时钟/状态区无重叠；Spotlight 卡片始终完整在屏幕工作区内且优先保持 20% 顶部锚点。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 常见桌面显示器（1080p/1440p/4K@系统缩放） | 登录后打开 Spotlight（Super+Slash）或查看顶栏 | Spotlight 卡片在显示器水平居中、宽不超过 680px；顶部保持 20% 工作区高度锚点；顶栏左侧应用名在窄视口自动缩短 | 不改变用户窗口、Dock、系统缩放设置；不占用新快捷键 |
| 窄/小逻辑视口（960×540、1024×768、1366×768、1707×1067 等） | 同上 | 顶栏应用名按 16vw 上限截断并省略，左侧应用名/全局菜单组右缘与应用名按钮与居中时钟保持 ≥2px 间距，右侧状态区不压时钟；Spotlight 7 行建议完整显示在屏幕内 | 应用名可访问名称保持完整；不隐藏全局菜单标题或时钟 |
| 短工作区（工作区高度不足以容纳 20% 顶部偏移 + 卡片 + 12px 底部安全距） | 打开 Spotlight（7 行结果） | 卡片在 4px 网格上向上移动最小距离；底部至少保留 12px（允许时 ≥8px 实测），顶部不低于工作区顶边；不改变宽度/居中/内容 | 不压住顶栏（工作区已排除 panel）；不裁剪卡片内最后一行 |
| 超宽屏（21:9 3440×1440 / 2560×1080） | 打开 Spotlight | 卡片保持 680px 上限并在物理显示器水平居中，顶部保持 20% 工作区高度（4px 网格） | 不拉伸卡片宽度到整屏；不因水平空间充足改变字号/行高 |
| 4K / HiDPI（3840×2160@100%、2560×1440@150%、2560×1600@150%、1920×1080@200%） | 系统缩放后使用 | 所有几何以逻辑像素计算；工作区/显示器坐标由 Shell/Mutter 提供；窗口/顶栏居中与坐标匹配 | 不读取/假设物理分辨率做二次缩放；不依赖固定 1280×800 尺寸 |
| 多显示器/不同分辨率 | 在焦点显示器打开 Spotlight | 使用 `Main.layoutManager.currentMonitor` 及其 `getWorkAreaForMonitor(index)` 的工作区；退回 `primaryMonitor` 安全回退 | 不跨显示器拉伸；不在另一显示器中心弹出 |
| 空态 / 加载 / 错误 / 边界 | 无 `getWorkAreaForMonitor`、显示器索引异常、工作区尺寸为 0 | 回退到 monitor 矩形；卡片 clamp 仍保证非负宽度/位置；不崩溃 | 不写死 1280×800 或固定 x/y |
| 辅助功能 | 200% 文字缩放、高对比度、长本地化应用名 | 应用名过长仍截断并保持完整 accessible name；文本不被遮挡；高对比度/明暗主题沿用现有样式 | 本次仅验证逻辑视口与英文长名；高对比度/RTL/200% 文字缩放作为后续矩阵项 |

- **状态定义与转移**：布局为纯函数式重算（`_layout()` / `_truncateLabel()`），在打开 Spotlight、文本/结果变化、显示器/工作区改变时重新计算；无持久状态。模式/语言切换不改变布局算法。
- **输入校验与失败提示**：`Init/WorkArea` 返回异常时回退 monitor 矩形；`get_preferred_height` 异常时使用工作区高度回退，clamp 不出现负坐标；无用户可见错误。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | **Spotlight**：`width = min(680, floor(workArea.width × 0.90))`；`x = monitor.x + floor((monitor.width − width)/2)`；`preferredTop = workArea.y + floor((workArea.height × 0.20)/4) × 4`；`maxTop = workArea.y + workArea.height − cardHeight − 12`；`y = max(workArea.y, min(preferredTop, floor(maxTop/4)×4))`；遮罩仍覆盖整个显示器；卡片自然高度（St BoxLayout）。**顶栏**：应用名最大宽度 `min(240, max(96, floor(16vw)))`；其余元素保持 28px 顶栏、13px 字号；时钟绝对居中；左右组与时钟/状态区不重叠（≥2px）。 |
| 字体 / 字重 / 层级 | 不按分辨率改字号/字重；顶栏 13px/500-600、Spotlight 既有 18/14/12/11 层级保持不变；超长文案尾部省略并保留完整可访问名称。 |
| 颜色 / 主题 token | 不新增颜色；沿用既有亮/暗/高对比度 token 与系统主题。 |
| 图标 / 图片 / 资源 | 不新增资源；图标逻辑尺寸不变（顶栏 16、Spotlight 24、Dock 48）。 |
| 明暗主题 / 高对比度 | 布局计算与主题无关；亮/暗截图保持相同几何；高对比度沿用系统主题（未单独新增规则）。 |
| HiDPI / 缩放 | 全部使用 GNOME 逻辑像素；系统 100/125/150/200% 缩放由 GNOME 生成逻辑视口，本 Feature 不二次缩放；Dock 与字体保持统一逻辑尺寸。 |
| 动画 / 时长 / 缓动 | 不改变打开/关闭动效（160ms/100ms）；布局重算即时，不做缩放/位移动画。 |
| 参考图 | `Features/assets/FEAT-2026-12-20-004/display-{960x540,1024x768,1280x720,1280x800,1366x768,1440x900,1536x864,1600x900,1707x1067,1920x1080,1920x1200,2560x1440,2560x1600,3440x1440,3840x2160}.png` |

**常见显示矩阵（逻辑视口 = 物理分辨率 ÷ 缩放倍率，结果按 GNOME 取整）**

| 物理分辨率 | 系统缩放 | 典型逻辑视口 | 自动化覆盖 |
|---|---|---|---|
| 1366×768 | 100% | 1366×768 | ✓ |
| 1920×1080 | 100% / 125% / 150% / 200% | 1920×1080 / 1536×864 / 1280×720 / 960×540 | ✓ |
| 2560×1440 | 100% / 150% / 200% | 2560×1440 / 1707×960* / 1280×720 | ✓（含 2560×1440、1707×1067 近似） |
| 2560×1600（当前 RDP） | 150% | 1707×1067 | ✓ |
| 3440×1440（21:9） | 100% | 3440×1440 | ✓ |
| 3840×2160（4K） | 100% / 150% / 200% | 3840×2160 / 2560×1440 / 1920×1080 | ✓ |
| 1080×1200/1280×800/1440×900/1600×900 | 100% | 同左 | ✓ |
| 1024×768（4:3） | 100% | 1024×768 | ✓ |

\* 1707×960 与 1707×1067 同宽同规则；测试用 1707×1067 覆盖 2560×1600@150%。更小逻辑视口（如 1366×768@200%=683×384）低于本 Feature 支持的 960×540 下限：仍由顶部 clamp 保证可显示但不保证 7 行卡片不超高。

- **与 GNOME HIG / libadwaita 的一致性说明**：使用公开 `Main.layoutManager.currentMonitor/primaryMonitor/getWorkAreaForMonitor`；不修改系统面板/窗口管理器；逻辑 px 与 GNOME 缩放语义一致。

## 4. 验收标准

- [x] **AC-1** Given 15 个常见逻辑视口（960×540 至 3840×2160，4:3/16:9/16:10/21:9）when 无头 Shell 中打开长应用名窗口与 Spotlight（7 行建议）then 顶栏高度 28px、时钟居中误差 ≤2px、左侧应用名/菜单组与时钟无重叠、右侧状态区不压时钟、Spotlight 水平居中且完整位于工作区内；`tests/display-compat/verify-display-sizes.sh` **300 passed / 0 failed**。
- [x] **AC-2** Given 各逻辑视口 when Spotlight 宽度/顶部计算 then 宽度=`min(680, floor(工作区宽×0.9))`、x 居中、顶部=`工作区 y + floor(0.2×工作区高/4)×4` 或按 12px 底部安全距向上 clamp（4px 网格）；实测与期望偏差 ≤1px；卡片底边距工作区底 ≥8px（所有 15 视口通过）。
- [x] **AC-3** Given 超宽/4K（2560×1440、2560×1600、3440×1440、3840×2160）when 打开 Spotlight then 卡片保持 680px 上限居中、不拉伸、`工作区` 顶部锚点正确；通过。
- [x] **AC-4** Given 故意使用超长应用名（`a-very-long-application-name-for-display-compatibility-testing.py`）when 在 960×540 到 3840×2160 各视口聚焦该应用 then 顶栏应用名标签被截断至响应式上限（960→153px、1024→163px、1280→204px、1366→218px、1440→230px、≥1536→240px），左组不与时钟重叠；通过。
- [ ] **AC-5** Given 真实 RDP/物理显示器 with 分数缩放/高对比度/200% 文字缩放/RTL when 操作 then 布局无截断/重叠且与逻辑视口结果一致；当前仅在此 RDP 会话读取到 `DisplayConfig` 2560×1600@1.5（逻辑约 1707×1067）并通过对应逻辑视口自动化；未做真实会话重登截图、RTL、HC 与 200% 文字缩放实测。
- [x] **AC-6** Given 安装 `macos-ui-shell 0.12.0` when 运行 `tests/system-shell-package/verify-install.sh` then 打包/默认值检查 **ALL PASS**；Spotlight/顶栏现有交互（Super+Slash、Esc、应用菜单、全局菜单、7 行结果）在测试中无回归、日志无 JS ERROR。
- [ ] **AC-7** Given 多显示器不同分辨率/负坐标显示器/热插拔 when 把窗口移到副屏并打开 Spotlight then 使用焦点显示器工作区正确；本次仅在单虚拟显示器矩阵验证，多屏热插拔待真机补验。

## 5. 涉及面

- 组件 / 文件：
  - `packaging/macos-ui-shell/src/extensions/macos-spotlight@macos-ui.local/extension.js`（`_layout()`：work area、响应式宽度、4px 顶部/底部 clamp）
  - `packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/extension.js`（`_truncateLabel()` 16vw 响应式上限；`_scheduleTruncate()` idle 布局后截断）
  - `tests/display-compat/verify-display-sizes.sh`、`verify-display-sizes.py`（15 视口、长应用名、Spotlight/顶栏/时钟/状态断言与截图）
  - `tests/window-controls/harness-extension/extension.js`（测试用 `LayoutInfo` 返回 monitor/workArea；`DumpUi` 文本/hint 支持）
  - `packaging/macos-ui-shell/debian/changelog`（0.12.0）；metadata version 顶栏/Spotlight 升至 3（与本地化同批）
- 依赖 / 前置 Feature：FEAT-2026-12-18-005（顶栏布局）、FEAT-2026-12-18-006（Spotlight）、FEAT-2026-12-20-003（应用名菜单，长标题/应用名来源）。
- 需要新增或更新的测试：`tests/display-compat/`（新增）；`tests/window-controls/harness-extension`（`LayoutInfo`）；现有 `tests/system-shell-package/verify-install.sh`。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：只使用公开 Shell/Mutter API（`Main.layoutManager.currentMonitor/primaryMonitor/getWorkAreaForMonitor`）与本地数学 clamp，不新增 monkeypatch/私有接口、不改 gnome-shell/mutter 包或主题；属于纯扩展布局规则调整，无需新 ADR。

## 7. 验证证据

- 实现版本：`macos-ui-shell 0.12.0`（目标机 Ubuntu 26.04.1 / GNOME Shell 50.1 / 1280×800 等 15 个虚拟显示器；真实 RDP 当前 `DisplayConfig`：2560×1600@60、缩放 1.5，逻辑约 1707×1067）。
- 自动化：`tests/display-compat/verify-display-sizes.sh` — **DISPLAY COMPAT SUMMARY: 300 passed, 0 failed — ALL PASS**（日志 `display-verify.log`，明细 `display-verify.json`）。
  - 每个视口断言：monitor 逻辑尺寸、workArea 存在（面板 28px 扣除）、顶栏应用名可见、28px 高度、时钟居中（实测与屏幕中心误差≤2px，实际 0）、左侧 4 项（长应用名+ File/Edit/View）右缘 < 时钟左缘、右侧状态区 > 时钟右缘、长应用名截断到 cap（960→153/1024→163/1280→204/1366→218/1440→230/≥1536→240）、Spotlight 卡片可见、7 条建议行、宽=`min(680,0.9×工作区宽)`、x 居中、y=prefer/4px clamp、卡片在 workArea 内且底部安全距 ≥8px。
  - 视口：960×540、1024×768、1280×720、1280×800、1366×768、1440×900、1536×864、1600×900、1707×1067、1920×1080、1920×1200、2560×1440、2560×1600、3440×1440、3840×2160。
  - 截图证据：`Features/assets/FEAT-2026-12-20-004/display-*.png`（含 960×540 紧凑视口、1024×768 4:3、1366×768 笔记本、2560×1600 16:10、3440×1440 21:9、3840×2160 4K）。
- 打包验证：`tests/system-shell-package/verify-install.sh` — **SHELL INSTALL VERIFY: ALL PASS**（`Features/assets/FEAT-2026-12-20-004/shell-package-verify-0.12.0.log`），确认 0.12.0 安装/扩展/默认值/localization catalog 无回归。
- 关键修复记录：
  - Spotlight 旧实现用 `monitor.height` 计算 20% 顶部（忽略 28px 顶栏 workArea 偏移），且无底部防越界；现改为 `getWorkAreaForMonitor()` 并 clamp 12px 安全距；
  - 顶栏旧应用名上限 22% / 最小 120px 在 960–1024 逻辑宽度下过长；改为 16vw / 96px 下限；同时发现 `_truncateLabel` 紧接 `label.text=` 读取 Pango 自然宽度存在布局竞态（长名偶发不截断），改为 `GLib.idle_add` 布局后截断并保存 `_truncateId` 防重入/清理。
- 未验证/待补：AC-5（实际 RDP 重登截图、分数缩放视觉、高对比度、200% 文字缩放、RTL）、AC-7（多显示器/热插拔/负坐标）；Dock 固定 48px 与默认 8 收藏在 960 宽内宽度约 496px 已按公式评估但未单独启用 Ubuntu Dock 截图；小于 960×540 逻辑视口仅保证 clamp 不越界，不保证 7 行完整显示。状态保持 `implemented`，不置 `verified`。
- 验证人 / 日期：2026-12-20（无头多分辨率会话 + 像素/actor 断言 + 安装验证）。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → proposed | 用户提出“要兼容常用显示屏的尺寸”；起草 15 个逻辑视口的响应式规则、边界与验收标准；ADR 判定 `no_adr` |
| 2026-12-20 | proposed → accepted | 确认按 GNOME 逻辑像素与 workArea 适配 Spotlight/顶栏，不改系统缩放/Dock/图标 token |
| 2026-12-20 | accepted → in_progress | 修改 Spotlight `_layout()` 与顶栏 `_truncateLabel()`/idle 调度；新增 `tests/display-compat/` 与 harness `LayoutInfo` |
| 2026-12-20 | → implemented | `macos-ui-shell 0.12.0` 构建安装；15 逻辑视口 300/300 断言 PASS（`display-verify.log`）；`verify-install.sh` ALL PASS；截图 15 张；AC-5/7 真机/多屏项待补，状态 implemented |
