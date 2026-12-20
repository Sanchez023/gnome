---
id: FEAT-2026-12-18-009
type: feature
title: "macOS 风格触控板手势（3 指/4 指分指识别）"
status: implemented
priority: P3
area: "gnome-shell"
created: 2026-12-18
updated: 2026-12-18
adr_decision: linked
adr_refs: [ADR-0003]
commits: []
verified_at: null
---

# FEAT-2026-12-18-009: macOS 风格触控板手势（3 指/4 指分指识别）

## 1. 目标与非目标

- **目标**：在 Ubuntu 26.04（GNOME 50.1，Wayland-only）上通过 L1 系统 Shell 扩展（`macos-gestures@macos-ui.local`）区分 3 指与 4 指触控板手势并映射到 macOS 惯用动作：
  - 3 指上滑/下滑：显示/收起 Overview（与 GNOME 默认一致，保持可用）；
  - 3 指左滑/右滑：切换左右工作区（与 GNOME 默认一致，保持可用）；
  - 4 指捏合（向内 pinch in）：打开 Overview 的应用网格（Launchpad 近似）；4 指张开（pinch out）：退出应用网格/Overview；
  - 手势进行中提供跟手反馈（SwipeTracker 式进度），取消手势恢复原状态。
- **非目标（明确不做）**：
  - 不修改 `gnome-shell`/`mutter` 源码或打包补丁（L2 见 FEAT-2026-12-18-011）；不改 Mutter 输入后端。
  - 不映射 3 指/4 指到鼠标中键/右键点击、不做应用级手势、不处理触屏（触摸屏）手势、不做鼠标拖拽手势。
  - 不改变 `org.gnome.desktop.peripherals.touchpad` 的现有键（自然滚动、敲击等）语义。
  - 不在没有触控板的设备上显示任何设置或日志噪音。
- **用户价值 / 成功指标**：触控板用户可分别做出 3 指与 4 指手势且**不双触发**（例如 4 指滑动不会同时触发 3 指默认动作）；捏合打开应用网格可用；键盘快捷键始终可作为替代入口；禁用扩展后所有 GNOME 原生手势完整恢复。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 触控板 3 指上下/左右滑动 | Overview 显隐、工作区切换，与 GNOME 50 原生行为一致且跟手 | 3 指手势不改变原生映射；与 4 指手势互斥识别 |
| 悬停 / 按下 / 禁用 | 4 指捏合（内）/张开（外） | 捏合：从当前状态平滑进入 Overview 并切到应用网格；张开：从应用网格退出回 Overview/窗口；中途松手取消则回弹 | 仅在应用网格可用的会话状态（Normal 模式）响应；在已有模态弹层/锁屏时不触发 |
| 键盘操作 | 既有 Super 等快捷键（打开 Overview/应用网格、工作区切换） | 快捷键行为与基线一致，作为手势的无障碍替代路径 | 不占用新的键盘快捷键；不要求“必须用手势”才能完成动作 |
| 触控 / 指针 | 真实触控板 3/4 指触摸滑动/捏合；外接鼠标滚轮/按键 | 仅触摸板手势事件（Clutter touchpad 事件）被扩展识别；鼠标滚轮与按键不受影响 | 手势阈值与方向判断参考系统默认（如 ≤ 16 单位内不判定为切换），避免误触 |
| 空态 / 加载 / 错误 / 边界 | 无触控板；2 指滚动/捏合交应用（缩放网页/图片）；手势中途切换窗口/锁屏；快速连续手势；Overview 已打开时做 3 指；全屏应用 | 无触控板时扩展不注册无意义监听；2 指事件原样透传给应用；中断手势时结束并回弹；不重复入队 | 不拦截 2 指及以下的滚动手势；不拦截应用内 pinch zoom（仅 4 指捏合归系统） |
| 辅助功能 | 减少动画/关闭动画、读屏、只能使用键盘的用户 | `enable-animations=false` 或 `reduced-motion='reduce'` 时手势切换无动画直接完成；读屏可感知 Overview/工作区/应用网格状态变化；全部动作有键盘/菜单替代 | 手势不是达成任何功能的唯一方式 |

- **状态定义与转移**：`idle → tracking(3指/4指, 方向/捏合) → progress → commit（触发动作并回弹/完成）或 cancel（恢复原状态）→ idle`；同一时刻仅一个手势活跃；遇到模态/锁屏强制 `cancel`。
- **输入校验与失败提示**：以设备具备触控板能力为准；对异常事件序列（如缺少开始阶段）直接忽略并记录 debug 日志；内部状态机异常时清理监听并回退原生（禁用扩展即恢复）。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不新增自定义布局；过渡沿用 Overview/应用网格/工作区的既有动画与几何 |
| 字体 / 字重 / 层级 | 不适用（不新增文字） |
| 颜色 / 主题 token | 不适用（复用系统 Overview/网格主题 token） |
| 图标 / 图片 / 资源 | 不新增资源；应用网格使用系统自带图标与布局 |
| 明暗主题 / 高对比度 | 触发的界面均为系统原生 Overview/应用网格/工作区，自动适配明暗与高对比度 |
| HiDPI / 缩放 | 手势手感与像素密度无关（按逻辑单位判定），缩放不影响触发 |
| 动画 / 时长 / 缓动 | 手势跟手；完成/取消回弹时长沿用原生（约 250 ms 量级）；关闭/减少动画时无动画直接完成 |
| 参考图 | 无（实现后在 `Features/assets/FEAT-2026-12-18-009/` 补应用网格捏合录屏与关键帧） |

- **与 GNOME HIG / libadwaita 的一致性说明**：只复用系统原生 Overview/应用网格/工作区界面，不新增自定义可视化；遵循 GNOME 手势跟手与可取消交互约定。

## 4. 验收标准

- [ ] **AC-1** Given 触控板设备 + 扩展启用 when 做 3 指上下/左右滑动 then 分别触发 Overview 显隐与工作区切换，行为与 GNOME 50 原生一致，且不出现重复触发/卡顿。
- [ ] **AC-2** Given Normal 会话状态 when 4 指捏合 then 进入 Overview 并切到应用网格；4 指张开 then 退出应用网格（回到 Overview 或窗口原状态）；手势中途松手取消并回弹，不残留半开状态。
- [ ] **AC-3** Given 4 指滑动/滑动中夹带手指数量变化 when 手势进行 then 4 指手势不会同时触发 3 指默认动作（无双触发）；只有 ≤2 指的滚动/缩放事件原样透传给应用（网页/图片缩放正常）。
- [ ] **AC-4** Given 关闭动画或 reduced-motion、锁屏、模态弹窗、全屏应用、快速连续手势 when 操作 then 动画设置生效、锁屏/模态下不触发、全屏与 Overview 已打开时行为符合第 2 节边界；键盘替代入口（Super 等）全部可用；读屏可感知状态变化。
- [ ] **AC-5** Given 无触控板设备 when 登录 then 扩展不报错不产生日志噪音；有触控板时 `journalctl -b` 无新增错误；性能证据显示手势跟手无明显掉帧。
- [ ] **AC-6** Given 禁用扩展或卸载 `macos-ui-shell` when 重新登录 then 3 指原生手势完整恢复、4 指捏合不再触发应用网格、无残留监听与错误日志。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/gnome-shell/extensions/macos-gestures@macos-ui.local/`（`extension.js`、`metadata.json`）
  - 可能触碰的 Shell 内部（在 ADR 中列明）：`Clutter` 触控板手势/原始事件、`Main.overview._swipeTracker`、`Main.wm._workspaceAnimation._swipeTracker`、`Main.overview._overview.controls._workspacesDisplay._swipeTracker` 等私有字段路径（Shell 50.1 基线），或捕获阶段事件拦截
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（默认值包）、FEAT-2026-12-18-010（扩展包）。
- 需要新增或更新的测试：`tests/gestures/`（3/4 指手工用例表、双触发检测步骤、松手取消、通用设备无触控板用例）、录屏证据、日志对比。

## 6. ADR 判定

- 判定：`linked`
- 关联 ADR：[ADR-0003](../ADR/v0.2/ADR-0003-trackpad-gestures-extension-capture.md)
- 需要 ADR 的原因：GNOME 48–51 没有任何手势动作的 GSettings 键，3 指默认状态机写死在 `js/ui/swipeTracker.js`；扩展必须在捕获阶段拦截原始触控板事件或接管私有 `SwipeTracker` 字段，依赖私有 API（GNOME 49 已替换手势动作类、51 继续迁移到 ClutterGesture），存在长期断裂风险、双触发风险与明确退出条件，必须由 ADR 记录边界与代价。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-shell/src/extensions/macos-gestures@macos-ui.local/`（`extension.js`、`metadata.json`、`stylesheet.css`），由 `macos-ui-shell 0.4.0` 安装并默认启用
- 实现说明（ADR-0003）：在 `global.stage` 捕获阶段监听 `captured-event`：
  - `TOUCHPAD_SWIPE`：手指数 ≥4 时返回 `EVENT_STOP` 吞掉（避免 GNOME SwipeTracker 的 `GESTURE_FINGER_COUNT=3`/`≥3 指` 匹配导致 4 指触发 3 指默认动作）；<4 指全部 `EVENT_PROPAGATE`，3 指上下/左右继续由原生 SwipeTracker 处理（Overview / 工作区），2 指滚动与缩放透传给应用
  - `TOUCHPAD_PINCH`：仅手指数为 4 时接管；`BEGIN` 记录初始 `get_gesture_pinch_scale()`，`UPDATE` 累计 scale，`END` 时 scale ≤0.9 调 `Main.overview.show(OverviewControls.ControlsState.APP_GRID)` 打开应用网格，scale ≥1.1 且 Overview 可见时 `Main.overview.hide()` 退出；`CANCEL` 重置状态；无触控板设备时不注册有效事件源、无日志输出
- 目标机加载验证（Ubuntu 26.04.1 / GNOME 50.1，全新无 dconf 用户的无头 GNOME 会话，`Features/assets/FEAT-2026-12-18-009/`、`host-gestures-load.log`）：
  - 默认 `enabled-extensions` 包含 `macos-gestures@macos-ui.local`（连同 top-bar/spotlight/magic-lamp/global-menu 共 5 项）
  - `gnome-extensions info macos-gestures@macos-ui.local` → `Enabled: Yes`、`State: ACTIVE`；`m4-01-gestures-loaded.png` 顶栏正常；`gs.log` 无 `macos-gestures` / JS ERROR / St-/Gjs-CRITICAL
- 未验证项（状态保持 implemented，不置 verified）：**服务器为无头环境，且 Clutter 虚拟输入设备不提供手势注入 API，无法合成真实触控板 swipe/pinch 事件**；因此所有 AC 均待真实触控板设备手工验证：
  - AC-1 3 指上下/左右跟手与原生一致、无卡顿
  - AC-2 4 指捏合/张开触发应用网格、中途松手取消回弹
  - AC-3 4 指滑动不双触发、2 指滚动/缩放透传
  - AC-4 减少动画/锁屏/模态/全屏/Overview 已打开等边界，及键盘替代入口
  - AC-5 有触控板时的日志与性能（无触控板启动无报错已加载验证）
  - AC-6 禁用扩展/卸载后原生手势恢复
- 验证人 / 日期：2026-12-18（仅加载/启用/无报错验证）；状态 implemented

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；手势映射、边界与验收标准起草；ADR 闸门判定为需要 ADR（`pending`）；等待范围确认后建 ADR |
| 2026-12-18 | proposed → accepted | ADR 草案获接受并落入 `ADR/v0.2/ADR-0003-trackpad-gestures-extension-capture.md`；`adr_decision: linked`、`adr_refs: [ADR-0003]`；开始实现 |
| 2026-12-18 | accepted → implemented（未留痕手势实测） | 新增 `macos-gestures@macos-ui.local`（`macos-ui-shell 0.4.0`）：4 指 pinch 开关应用网格、≥4 指 swipe 在捕获阶段吞掉、3 指及 ≤2 指透传；无头会话确认默认启用且 `State: ACTIVE`、无错误日志；真实触控板手势/双触发/取消回弹等 AC 待硬件人工验证 |
