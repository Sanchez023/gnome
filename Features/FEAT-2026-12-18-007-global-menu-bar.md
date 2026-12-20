---
id: FEAT-2026-12-18-007
type: feature
title: "顶栏全局菜单栏（读取 GTK 应用导出的 org.gtk.Menus）"
status: implemented
priority: P2
area: "gnome-shell"
created: 2026-12-18
updated: 2026-12-20
adr_decision: linked
adr_refs: [ADR-0007]
commits: []
verified_at: null
---

# FEAT-2026-12-18-007: 顶栏全局菜单栏（读取 GTK 应用导出的 org.gtk.Menus）

## 1. 目标与非目标

- **目标**：在 FEAT-2026-12-18-005 的顶栏左侧应用区展示**当前聚焦应用**的菜单（文件/编辑/视图/窗口/帮助等）。对通过 D-Bus `org.gtk.Menus`（对象路径 `/menus/menubar`）导出菜单的 GTK3/GTK4 应用，读取真实菜单模型并在顶栏下拉显示，激活菜单项时通过 `org.gtk.Actions` 触发应用动作；焦点在应用间切换时菜单即时更新。
- **非目标（明确不做）**：
  - 不为不导出菜单的应用（典型：libadwaita/headerbar 应用、Qt、Electron、Firefox、Chromium）伪造/合成假菜单（如“文件/编辑”占位）；这些应用的顶栏左侧不显示任何菜单标题；应用名按钮自身的真实应用/窗口动作菜单属 [FEAT-2026-12-20-003](FEAT-2026-12-20-003-app-name-menu-real-actions.md)（并非伪造的应用菜单）。未来若做合成菜单须另立 Feature 并复审 ADR。
  - 不实现应用内窗口菜单的替代入口，不修改应用本身，不修改 `gnome-shell`/GTK 源码。
  - 不承诺 Qt/Electron/沙盒应用（Flatpak/Snap）的菜单导出覆盖（仅记录实测结果）。
- **用户价值 / 成功指标**：支持菜单导出的 GTK 应用无需窗口内菜单栏即可在顶栏操作全部菜单项；鼠标与键盘均可达；不导出的应用无崩溃、无误导性菜单；切换应用后菜单同步延迟 ≤ 100 ms。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 聚焦一个导出了 menubar 的 GTK 应用 | 顶栏左侧应用名右侧显示顶级菜单标题（如 文件 编辑 视图 …）；无导出应用时仅显示应用名、不显示菜单标题 | 菜单来自 `org.gtk.Menus` 真实模型；菜单项文字与顺序与应用导出一致 |
| 悬停 / 按下 / 禁用 | 点击顶级菜单打开下拉；菜单打开后悬停其它顶级菜单切换；悬停/点击菜单项 | 点击打开下拉列表；打开状态悬停其它顶级菜单直接切换（macOS 行为）；禁用项灰显不可激活；带子菜单的项箭头展开子菜单 | 选中项高亮；点击外部/Esc 关闭；菜单动作只通过 `org.gtk.Actions` 触发，不猜测快捷键行为 |
| 键盘操作 | 进入菜单栏（入口快捷键，如可配置的 `Super+Shift+M` 或 `F10`，实现时校验不冲突并写入证据）；←/→ 切换顶级菜单、↑/↓ 移动、→/Enter 进入子菜单、Esc 关闭并还原焦点 | 焦点环可见；活动顶级/菜单项高亮；Esc 逐级关闭；动作触发后焦点回到先前窗口 | 不占用已有系统快捷键；全键盘可完成打开菜单→选择→激活 |
| 触控 / 指针 | 触控点击/滑动菜单 | 单击等价点击；子菜单可展开；点击外部关闭 | 菜单项行高 ≥ 28 px；触控目标不重叠 |
| 空态 / 加载 / 错误 / 边界 | 无聚焦窗口；应用无导出菜单；导出菜单异步加载/超时/失败；应用退出或菜单变化（`Changed` 信号）；模态对话框焦点；长菜单/多级子菜单；全屏应用 | 无聚焦窗口显示“桌面”无菜单；无导出应用只显示应用名；加载失败静默降级不显示菜单并记日志；菜单模型变化时刷新；对话框菜单跟随聚焦窗口所属应用；长菜单可滚动 | 不因应用 D-Bus 响应慢阻断 Shell UI；连续切换应用不串单（显示旧应用的菜单） |
| 辅助功能 | 读屏、键盘、高对比度、200% 缩放 | 菜单条与菜单项具可访问名称/角色（menubar/menu/menuitem），展开状态可感知；菜单项不靠颜色单独表意；焦点位置可被读屏朗读 | 读屏能逐项朗读菜单标题、禁用状态、子菜单与勾选状态 |

- **状态定义与转移**：菜单条随焦点应用切换（应用 A 菜单 → 应用 B 菜单）；下拉：关闭 ↔ 顶级菜单展开 ↔ 子菜单展开；应用退出/D-Bus 服务消失时立即清空菜单。
- **输入校验与失败提示**：解析 `org.gtk.Menus` 模型时跳过未知/非法节点并记录日志，不显示半截菜单导致误操作；D-Bus 调用设超时（如 500 ms）；动作调用失败记录日志并不重复触发。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 菜单标题位于顶栏左侧应用名之后，项间距约 12 px；下拉菜单宽度自适应，最小约 160 px；每项高约 28–32 px、左右内边距约 12 px；子菜单向右展开并留 2 px 重叠边 |
| 字体 / 字重 / 层级 | 顶级菜单标题使用顶栏字体；下拉项 13–14 px 常规；禁用项降低不透明度；快捷键提示列右对齐次级色 |
| 颜色 / 主题 token | 下拉表面、边框、阴影、选中/accent、禁用文字全部复用 Shell 主题 token；不写死颜色；明暗自动跟随 |
| 图标 / 图片 / 资源 | 菜单项图标（若菜单模型含图标）使用系统图标主题；勾选/子菜单箭头使用 symbolic 图标；不新增位图资源 |
| 明暗主题 / 高对比度 | 亮/暗主题下文字对比度 ≥ 4.5:1；高对比度模式下面板不透明、边框清晰、选中态加边框或加粗而非仅变色 |
| HiDPI / 缩放 | 100%/200% 缩放下菜单文字与箭头清晰、不截断；菜单不超出屏幕边界（靠近屏幕底部时上翻） |
| 动画 / 时长 / 缓动 | 下拉展开/关闭沿用 `BoxPointer.PopupAnimation.FULL`（原生 150 ms `--ease-out` 淡入+滑移）；展开状态下悬停其它顶级标题 80 ms 防抖 + FULL 动画切换（FEAT-2026-12-20-002，DESIGN.md §4）；`enable-animations=false` 或 `reduced-motion='reduce'` 时无强制动画 |
| 参考图 | 无（实现后在 `Features/assets/FEAT-2026-12-18-007/` 补亮/暗、高对比度、键盘焦点、200%、子菜单截图） |

- **与 GNOME HIG / libadwaita 的一致性说明**：菜单弹层复用 GNOME Shell 的 popup menu 样式与主题 token，保持焦点环、键盘导航与无障碍语义与 GNOME 原生控件一致。

## 4. 验收标准

- [x] **AC-1** Given 一个通过 `org.gtk.Menus` 导出 menubar 的 GTK 应用获得焦点 when 查看顶栏左侧 then 显示真实顶级菜单标题；点击打开对应下拉并可通过菜单项触发应用动作（效果与应用内菜单一致）。
- [ ] **AC-2** Given 菜单已展开 when 悬停其它顶级菜单 then 直接切换；点击外部或 Esc 关闭；焦点从一个应用切到另一个应用时菜单在 ≤ 100 ms 内更新，不残留旧应用菜单。
- [ ] **AC-3** Given 键盘用户 when 用约定入口进入菜单栏并操作 then 可仅用键盘完成 打开→切换顶级→进入子菜单→激活→Esc 退出，焦点环可见；未占用已确认冲突的系统快捷键。
- [x] **AC-4** Given 不导出菜单的应用（libadwaita/headerbar、Qt、Electron、Firefox、Chromium）when 聚焦 then 仅显示应用名占位、不伪造菜单、不崩溃；D-Bus 超时/失败时静默降级并记录日志。
- [ ] **AC-5** Given 读屏/高对比度/200% 缩放/多级子菜单 when 使用 then 菜单条与菜单项角色/名称正确可朗读；高对比度与缩放无截断、不超出屏幕；明暗主题截图齐全；`journalctl -b` 无新增错误。
- [ ] **AC-6** Given 禁用扩展或卸载 `macos-ui-shell` when 重新登录 then 顶栏菜单标题消失、仅剩 FEAT-005 的应用名占位；Shell 正常启动、无残留 D-Bus 监听与角色/错误日志。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/gnome-shell/extensions/macos-global-menu@macos-ui.local/`（`extension.js`、`stylesheet.css`、`metadata.json`；必要时含独立 D-Bus 读取模块/伴侣进程，架构在 ADR 中确定）
  - 复用 005 顶栏左侧区域与 010 扩展包交付
- 依赖 / 前置 Feature：FEAT-2026-12-18-005（顶栏布局）、FEAT-2026-12-18-010（扩展包）、FEAT-2026-12-18-002（默认值包）。
- 需要新增或更新的测试：候选咨询程序（列出应用 org.gtk.Menus 导出与动作触发）、`tests/global-menu/`（快捷键无冲突检查、D-Bus 超时手工步骤）、截图矩阵、读屏检查表。

## 6. ADR 判定

- 判定：`linked`
- 关联 ADR：[ADR-0007](../ADR/v2.0/ADR-0007-app-name-menu-real-window-app-actions.md)（2026-12-20 起替代 ADR-0001，完整延续“全局菜单只读真实 `org.gtk.Menus` 导出、不合成假菜单”的决定，并新增应用名菜单的真实应用/窗口动作边界）
- 需要 ADR 的原因：存在需要长期解释的边界与代价——跨工具包菜单导出能力不一致（多数应用不导出，必须明确“不合成假菜单”的承诺边界）、读取 `org.gtk.Menus`/`org.gtk.Actions` 的架构选择（Shell 扩展内 D-Bus 代理 vs 独立伴侣进程）、随 GNOME Shell 51+ 私有 API 变化的维护成本与退出条件。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-shell/src/extensions/macos-global-menu@macos-ui.local/`（`extension.js`、`stylesheet.css`、`metadata.json`），由 `macos-ui-shell 0.3.3` 安装并默认启用（`99-macos-ui-shell.gschema.override`）
- 设计落地（ADR-0001）：扩展连接会话总线，使用聚焦窗口的 Mutter GTK 元数据（`Meta.Window.get_gtk_unique_bus_name()` / `get_gtk_application_object_path()` / `get_gtk_menubar_object_path()`）定位应用菜单对象；调用 `org.gtk.Menus.Start([group])` 取得菜单组（root group 0 + submenu/section groups），递归解析真实菜单项与 `:section`/`:submenu`，在顶栏使用 `Main.panel.addToStatusArea` 依次添加顶级菜单按钮（PanelMenu.Button），弹出菜单用 `PopupMenu`/`PopupSubMenuMenuItem` 渲染；动作通过 `org.gtk.Actions.Activate` 调回应用；不合成假菜单、不引入守护进程；支持 `org.gtk.Menus.Changed` 去抖刷新；所有 D-Bus 调用异步且 500ms 超时
- 目标机实测（Ubuntu 26.04.1 / GNOME 50.1，无头会话 + 测试用 GTK3 `tests/window-controls/menubar-test-app.py` 导出真实 menubar/actions，`Features/assets/FEAT-2026-12-18-007/`、`host-global-menu-test.log`）：
  - `m3-20-global-menu.png`：聚焦导出 menubar 的应用时，顶栏左端应用名后显示真实顶级菜单 `File` / `Edit` / `View`
  - `m3-21-global-menu-file.png`：点击 `File` 弹出下拉：`New` / `Open` / 分隔线（来自 `:section`）/ `Save` / `Save As…`，卡片由 Shell 主题渲染
  - `m3-22-global-menu-edit-hover.png`：File 菜单打开时悬停 `Edit` 自动切换到 `Edit` 菜单（`Copy` / `Paste`）
  - 键盘 `Down` + `Return` 激活首项 `New`：测试应用动作日志写入 `new`（`host-global-menu-test.log` 中 `actionlog=new`），确认动作经 `org.gtk.Actions` 真实触发；随后浮层菜单正常关闭
  - `m3-08-text-editor-no-menu.png`：聚焦不导出 menubar 的 Text Editor 时顶栏仅显示应用名，无任何合成菜单；日志无 `macos-global-menu` / JS ERROR
- 未验证项（状态保持 implemented，不置 verified）：
  - AC-2 的“应用焦点切换后菜单 ≤100ms 更新、不残留旧应用菜单”实测（菜单打开时的顶级菜单悬停切换已验证；焦点切换代码在 `notify::focus-window`/`notify::focus-app` 时清空并重载，但未做跨应用自动化断言）
  - AC-3 的“仅键盘从顶栏进入菜单栏并完成打开→切换→子菜单→Esc”全键盘流程（已验证打开菜单后的 Down/Enter 激活）
  - AC-4 的 D-Bus 超时/异常降级路径实测（无导出应用路径已验证）
  - AC-5 读屏角色/名称、高对比度、200% 缩放、多级子菜单超屏上翻的截图与实测
  - AC-6 禁用扩展/卸载 `macos-ui-shell` 后菜单标题消失与无残留 D-Bus 监听的自动断言（包卸载将在最终 cycle 复验）
- 验证人 / 日期：2026-12-18（无头会话 + 动作日志）；状态 implemented

> **2026-12-19 设计走查落地与 v1.3 几何放宽**（`DESIGN.md` v1.3 §2.3–2.4 / §11.3）：菜单标题 13/500；下拉浮层圆角 16/padding 10/项间距 2/item 高 28/圆角 6/左右 10；分隔线 inset 10、上下 clear 8；子菜单同几何；深橙实心悬停激活 + 白字；截图 `Features/assets/DESIGN-v1.3/v13-04-global-menu-open.png`、`v13-05-global-menu-hover.png`；偏差 D3 Shell 深色弹层材质保留。本记录 §3 早期数值为历史规划，后续以 `DESIGN.md` 为准。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；交互/视觉规范与验收标准起草；ADR 闸门判定为需要 ADR（`pending`）；等待范围确认后建 ADR |
| 2026-12-18 | proposed → accepted | ADR 草案获接受并落入 `ADR/v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md`；`adr_decision: linked`、`adr_refs: [ADR-0001]`；开始实现 |
| 2026-12-18 | accepted → implemented（ADR-0001 落地） | 新增 `macos-global-menu@macos-ui.local`（`macos-ui-shell` 0.3.0→0.3.3 修复：使用 Meta.Window GTK 元数据定位菜单、解包 GVariant item）；实测真实 File/Edit/View 菜单、点击展开、悬停切换、Down/Enter 触发 `New` 动作；无导出应用仅显示应用名；其余 AC 待补 |
| 2026-12-19 | implemented（v1.1 菜单样式落地） | `macos-ui-shell 0.6.0`：菜单标题 13px/500；下拉圆角 10、padding 6、阴影恢复、item 高 28/圆角 6、悬停与激活深橙实心 + 白字；截图 `Features/assets/DESIGN-v1.1/v11-09-global-menu-open.png`、`v11-10-global-menu-hover.png`；Shell 弹层保留 Yaru 深色材质（偏差 D3）；`DESIGN.md` v1.2 §11.1 |
| 2026-12-19 | implemented（v1.3 几何放宽） | 响应用户反馈“global-menu 边角到 item 太近”：`macos-ui-shell 0.6.2` 修复按钮中真正 `.popup-menu-content` 表面选择器（旧 class 只挂 BoxPointer，Yaru 20px 仍生效），外框 **R16/padding 10/项间距 2/项 R6/项高 28/左右 10**，分隔块 13（线 inset10、上下视觉 clear 8），子菜单同 class；角部到 item 留白由 ≈4.1px 提升到 ≈11px（同心误差≤1px）；证据 `Features/assets/DESIGN-v1.3/v13-04-global-menu-open.png`、`v13-05-global-menu-hover.png`；`DESIGN.md` v1.3 §2.3–2.4/§11.3；D3 保留 |
| 2026-12-20 | implemented（悬停切换过渡，待自动化/视觉验证） | FEAT-2026-12-20-002：菜单展开时悬停另一顶级标题改为 80ms 防抖 + `previous.menu.close(BoxPointer.PopupAnimation.FULL)` / `indicator.menu.open(BoxPointer.PopupAnimation.FULL)`（DESIGN.md §4 的 80ms 切换与 150ms 原生 FULL 动画）；快速划过 <80ms 不切换；`_clearIndicators`/`disable` 取消待切换定时器；metadata version 2；定向测试待补 |
| 2026-12-20 | implemented（ADR 关联更新） | 新增 [FEAT-2026-12-20-003](FEAT-2026-12-20-003-app-name-menu-real-actions.md)：应用名按钮改为真实应用/窗口动作菜单；为划清“不伪造应用菜单”边界，写 `ADR/v2.0/ADR-0007` 替代 ADR-0001（完整延续本 Feature 的 `org.gtk.Menus` 只读决定），`adr_refs` 改为 `[ADR-0007]`；`macos-global-menu@macos-ui.local` 代码与行为未改 |
| 2026-12-20 | implemented（BoxPointer import 热修） | 目标机首次安装 0.10.0 后 `macos-global-menu` 报 `ImportError: resource:///org/gnome/shell/ui/boxPointer.js`（GNOME 50 实际资源名小写 `boxpointer.js`）；修正 import、重打包 0.10.0 并重登后复验 `state=1 (ACTIVE)`、`error=''`、当前会话无错误（`Features/assets/FEAT-2026-12-20-002/host-rdp-after-install.log`） |
