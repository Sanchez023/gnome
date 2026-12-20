---
id: FEAT-2026-12-20-002
type: feature
title: "远程/软件渲染会话中恢复窗口过渡动效（macos-motion + 菜单悬停切换过渡）"
status: implemented
priority: P1
area: "gnome-shell"
created: 2026-12-20
updated: 2026-12-20
adr_decision: linked
adr_refs: [ADR-0006]
commits: []
verified_at: null
---

# FEAT-2026-12-20-002: 远程/软件渲染会话中恢复窗口过渡动效

## 1. 目标与非目标

- **目标**：当 GNOME Shell 50.1 因远程桌面会话（`gnome-remote-desktop` RDP 在 ScreenCast 会话上设置 `disable-animations=true`）、X11 VNC 或非硬件加速渲染而调用 `St.Settings.inhibit_animations()` 时，只要用户自己的偏好允许（`org.gnome.desktop.interface enable-animations=true` 且 `org.gnome.desktop.a11y.interface reduced-motion != 'reduce'`），恢复 Shell 原生过渡而不是硬切：
  - 窗口状态：最大化/还原、贴靠/平铺、全屏切换（`size-change`，250 ms `EASE_OUT_QUAD`）、窗口打开/关闭（150 ms）、对话框打开/关闭（100 ms）、非普通窗口的原生最小化/还原（普通窗口仍由 FEAT-2026-12-18-008 的 Genie/Scale/Suck 接管）；
  - Shell 空间：工作区切换（250 ms `EASE_OUT_CUBIC`）、Overview 进入/退出、应用网格与缩略图；
  - 弹层与悬停：下拉菜单开合（`BoxPointer` 150 ms）、面板/菜单项/按钮/开关/交通灯/Ubuntu Dock 的 St CSS 过渡、Dock intellihide；
  - 我们自己的组件：Spotlight 打开 160 ms / 关闭 100 ms（改为读取用户偏好并遵守 reduced-motion）；全局菜单打开时悬停切换另一顶级标题（80 ms 防抖 + `BoxPointer.PopupAnimation.FULL` 开关动画，见 DESIGN.md §4）。
  - 通过新扩展 `macos-motion@macos-ui.local`（schema `org.gnome.shell.extensions.macos-motion` 键 `restore-animations`，默认 `true`）实现；默认随 `macos-ui-shell` 安装并启用。
- **非目标（明确不做）**：
  - 不修改 `gnome-shell` / `mutter` 包源码或 L2 补丁通道（FEAT-011）；不改变 Shell 原生动效的时长、曲线与几何。
  - 不替换/覆盖 magic-lamp 的 Genie/Scale/Suck 最小化动效（普通顶层窗口的最小化/还原路径不变）。
  - 不为 GNOME Shell 50 核心补全 `reduced-motion` 的全局支持（Shell 50 本身不读该键；本 Feature 只让本扩展自己的机制与新增/修改的动效遵守它）。
  - 不自创 macOS 式最大化/全屏几何形变（本轮先恢复原生过渡；需要时另立 Feature）。
  - 不改变菜单模型、焦点/键盘语义、窗口类型规则、Dock 行为或任何应用数据；不承诺 RDP/软件渲染下的帧率或延迟数值。
- **用户价值 / 成功指标**：用户在 RDP（或软件渲染）会话中最大化/还原、打开/关闭窗口、切换工作区、打开菜单/Overview 时看到连续过渡而非瞬切；关闭动画或启用减少动画时仍即时完成；`macos-motion` 运行时禁用/重新启用能完整恢复/重新应用，无残留原型包装或 `force_animations` 状态；Spotlight 与全局菜单悬停切换不再突兀。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态（RDP/软件渲染 + 用户允许动画） | 安装 `macos-ui-shell` 并启用 `macos-motion@macos-ui.local`（默认启用）；用户 `enable-animations=true`、`reduced-motion='no-preference'` | Shell 原生过渡恢复：窗口最大化/还原/贴靠/全屏、打开/关闭、工作区切换、Overview、菜单开合、CSS 悬停过渡、Dock 显隐均按原生时长播放；Spotlight 与全局菜单切换也播放过渡 | 用户偏好优先；扩展不修改 Shell 原生数值；不引入常驻进程 |
| 用户关闭动画 | `enable-animations=false` 或 `macos-motion restore-animations=false` | `macos-motion` 立即释放 `global.force_animations` 并停用 easing 包装（透传）；所有过渡保持 GNOME 基线（受抑制时即时；Spotlight 直接显隐） | 运行中切换即时生效（下一次过渡起）；不打断已开始的过渡 |
| 减少动画 | `reduced-motion='reduce'` | 同上：不强制任何过渡；Spotlight 打开/关闭直接显隐（≤80 ms opacity 或即时） | 与 `enable-animations=false` 等效处理 |
| 全局菜单已展开时的悬停切换 | 一个顶级菜单展开时，将指针移到另一顶级标题并停留 ≥80 ms | 旧菜单关闭、新菜单打开均使用 `BoxPointer.PopupAnimation.FULL`（原生 150 ms 淡入+滑移），避免瞬切 | 防抖 80 ms：快速划过 <80 ms 不切换；指示器销毁/重建时取消待切换 |
| Spotlight 动效 | `Super+Slash` 打开/`Esc` 关闭 | 允许动画时 160 ms 打开（opacity + translateY −6→+0 + scale 0.985→1）；关闭 100 ms opacity 淡出；macos-motion 解除 Shell 抑制时同样生效 | `enable-animations=false`、`restore-animations=false`（仅关 JS 动画由 force 阻断时）或 `reduced-motion='reduce'` 时直接显隐 |
| 键盘操作 | `Super+Tab`、`Super+↑/↓/←/→`、`Super+PageUp/PageDown`、`Super`（Overview）等既有快捷键 | 快捷键语义、焦点、窗口状态与原 GNOME 一致；过渡播放期间输入不阻塞，可继续操作/中断 | 不新增/占用快捷键；中断/快速连续操作由 Shell 原生的 `onStopped`/完成回调收尾 |
| 触控 / 指针 | 触控点击/拖动窗口/触控板工作区手势 | 与鼠标路径一致；恢复原生手势回弹/切换过渡 | 不改变手势识别与方向 |
| 空态 / 加载 / 错误 / 边界 | RDP 连接或断开；Shell 抑制来自 `AnimationsSettings` 或第三方直接 `inhibit_animations()`；扩展启用时动画已进行；第三方扩展后包装原型；GNOME 50.x 小版本改动 easing 方法 | RDP 连接后 `force_animations` 阻止 `AnimationsSettings` 再次抑制；直接抑制时 JS easing 包装仍生效，但 St CSS 过渡仍受 St.Settings 限制（记录为边界）；缺失的 hook 跳过并记 `console.debug`；包装安装失败回滚；禁用时只恢复仍属于本扩展的包装 | 不得卡住窗口状态；不得破坏其它扩展的包装；无残留 actor/计时器/force 状态 |
| 辅助功能 | 读屏、键盘、高对比度、200% 缩放、减少动画 | 读屏可访问名称/角色与焦点顺序不变；高对比度/缩放仅沿用原生几何与主题；减少动画下无强制过渡 | 不依赖动画传递信息；焦点环与高对比度不受影响 |

- **状态定义与转移**：扩展状态 `inactive`（默认、禁用、用户关动画/减少动画/`restore-animations=false`）↔ `active`（用户允许 && `restore-animations=true`）。进入 `active`：安装/保持 6 个 easing 包装为激活态，并保存/置位 `global.force_animations=true`（若原为 true 或其它写者改回 false 则不争抢）；进入 `inactive`：包装透传，释放我们持有的 `force_animations`（恢复原值）。扩展 `disable()`：断开 GSettings/force 监听、释放 force、恢复原型、清空引用。
- **输入校验与失败提示**：schema/键缺失时回退 `restore=true`、`enable-animations=true`、`reduced-motion='no-preference'`；单键连接失败不影响其余键；`global.force_animations` 写入失败或 hook 缺失时记录 `console.debug`，仍保留其余可用机制（至少 JS easing 包装）。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不新增布局；所有过渡沿用 GNOME Shell 50 原生几何（窗口 frame/buffer rect、菜单 BoxPointer、Overview 控件） |
| 字体 / 字重 / 层级 | 不适用（不新增文字） |
| 颜色 / 主题 token | 不新增颜色；恢复的 St CSS 过渡由系统/Yaru 主题的既有 `transition-duration` 与 token 驱动；明/暗主题一致 |
| 图标 / 图片 / 资源 | 不新增资源；过渡只改变既有 actor 属性 |
| 明暗主题 / 高对比度 | 不改变颜色/对比；高对比度下仍遵循系统主题；过渡不降低内容可读性 |
| HiDPI / 缩放 | 沿用原生逻辑坐标/缩放；包装仅注入 `animationRequired: true`，不改变几何或时间换算（仍乘 `slow_down_factor`） |
| 动画 / 时长 / 缓动 | 恢复 GNOME Shell 50 原生值：`map/正常窗口打开` 150 ms `EASE_OUT_EXPO`；`destroy/关闭` 150 ms `EASE_OUT_QUAD`；`size-change`（最大化/还原/贴靠/全屏）250 ms `EASE_OUT_QUAD`；`minimize/unminimize` 原生 400 ms `EASE_OUT_EXPO`（普通窗口由 magic-lamp 按 §2.7 接管）；工作区切换 250 ms `EASE_OUT_CUBIC`；BoxPointer 菜单开合 150 ms `EASE_OUT_QUAD`；St CSS 沿用主题（面板 250 ms、按钮/菜单项 100–150 ms 等）。全局菜单悬停切换：80 ms 防抖后旧/新菜单 `BoxPointer.PopupAnimation.FULL`；Spotlight 保持 160 ms 打开 / 100 ms 关闭。用户 `enable-animations=false` 或 `reduced-motion='reduce'` 时不强制（即时完成）。 |
| 参考图 | 无视觉截图（动效以状态采样与日志验证，见第 7 节）；证据目录 `Features/assets/FEAT-2026-12-20-002/` |

- **与 GNOME HIG / libadwaita 的一致性说明**：本 Feature 恢复的是 GNOME 自己的原生过渡，不引入冲突的时长/曲线；通过 Shell 公开的 `global.force_animations` 属性与 `environment.js` 安装的 easing 入口实现，不修改 gnome-shell/mutter 包。`reduced-motion`/关闭动画仍按项目 DESIGN.md §2.7 规则 5 处理（Shell 50 本身尚未消费 reduced-motion，本扩展只在自己的策略与门控中遵守）。

## 4. 验收标准

- [x] **AC-1** Given 无头会话中经 `St.Settings.inhibit_animations()` 模拟远程/软件渲染抑制且 `enable-animations=true`、`reduced-motion='no-preference'` when 启用 `macos-motion@macos-ui.local` then `global.force_animations=true` 被置位，`ease()`、`ease_property()`、`St.Adjustment.ease()` 采样中段可见（opacity/调整值处于中间值），最大化与还原的 `size-change` 过渡出现 `scaleX/tx/resizing` 中间样本；证据为 `motion-verify.log` 27 PASS。
- [ ] **AC-2** Given 活跃 RDP 会话（gnome-remote-desktop）安装并启用 `macos-ui-shell`（含 `macos-motion`） when 读取 `org.gnome.Shell.Introspect.AnimationsEnabled` 并实操最大化/还原、打开/关闭、工作区切换、菜单/Overview then 属性为 `true`，各过渡肉眼/录屏可见且无瞬切；附录屏证据。（当前仅记录抑制基线 `AnimationsEnabled=false`；安装后待复验）
- [x] **AC-3** Given `enable-animations=false`、`reduced-motion='reduce'` 或 `restore-animations=false` when 操作 then `macos-motion` 释放 `force_animations=false`、easing 包装透传，ease 采样即时（opacity=0），无残留强制动画；恢复允许后重新生效。
- [x] **AC-4** Given `macos-motion` 运行时禁用（DisableExtension）并重新启用 when 触发过渡 then 禁用后原型恢复为即时基线且 `force_animations=false`，重新启用后包装与 force 重新生效、动画恢复，且无 `journalctl` 新增错误/残留包装。
- [ ] **AC-5** Given 全局菜单已展开 when 指针停留另一顶级标题 ≥80 ms / 快速划过 <80 ms then 停留时旧/新菜单使用 `FULL` 动画切换；快速划过不切换、不闪烁；指示器销毁/禁用时不残留待定时器。待自动化/目标机视觉验证。
- [ ] **AC-6** Given Spotlight when `reduced-motion='reduce'` 或 `enable-animations=false` then 打开/关闭直接显隐；允许动画时（含 macos-motion 生效时）播放 160/100 ms 过渡。待自动化/目标机视觉验证。
- [ ] **AC-7** Given 明暗主题、高对比度、100%/200% 缩放、键盘/读屏 when 操作 then 布局/颜色/角色/焦点顺序无回归，既有 magic-lamp/Spotlight/全局菜单/手势/默认值行为不回归；待目标机视觉与可访问性复核。
- [ ] **AC-8** Given 安装/卸载 `macos-ui-shell` when 执行 `tests/system-shell-package/verify-install.sh` / `verify-uninstall.sh` then 新扩展/ schema / 默认启用断言全部 PASS、卸载后无残留；RDP 下禁用/卸载后恢复 GNOME 基线瞬时行为。待目标机打包复验。

## 5. 涉及面

- 组件 / 文件：
  - 新增 `packaging/macos-ui-shell/src/extensions/macos-motion@macos-ui.local/`（`extension.js`、`metadata.json`、`stylesheet.css`）
  - 新增 `packaging/macos-ui-shell/src/schemas/org.gnome.shell.extensions.macos-motion.gschema.xml`
  - `packaging/macos-ui-shell/src/99-macos-ui-shell.gschema.override`（默认启用列表加入 `macos-motion@macos-ui.local`）
  - `packaging/macos-ui-shell/debian/{rules,control,changelog}`（安装新扩展/schema、版本说明）
  - `packaging/macos-ui-shell/src/extensions/macos-spotlight@macos-ui.local/extension.js`（`_animationsEnabled()` 改读用户 Gio.Settings 并遵守 reduced-motion）
  - `packaging/macos-ui-shell/src/extensions/macos-global-menu@macos-ui.local/extension.js`（80 ms 悬停防抖 + `BoxPointer.PopupAnimation.FULL`）
  - `tests/window-controls/harness-extension/extension.js`（测试用：Inhibit/Uninhibit、AnimationPrefs、Ease/Property/Adjustment 探针、Maximize/Unmaximize、动效采样、Disable/EnableExtension）
  - `tests/motion/verify-motion.sh`（新增无头验证）
  - `tests/system-shell-package/verify-{install,uninstall}.sh`（扩展/schema/默认值/卸载断言）
  - 文档：本记录、ADR-0006、ADR/v1.1/README.md、DESIGN.md v1.7、FEAT-2026-12-18-006/007/010 时间线
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（默认值包）、FEAT-2026-12-18-006（Spotlight）、FEAT-2026-12-18-007（全局菜单）、FEAT-2026-12-18-008（magic-lamp）、FEAT-2026-12-18-010（扩展包）。
- 需要新增或更新的测试：`tests/motion/verify-motion.sh`、`tests/system-shell-package/verify-install.sh`、`tests/system-shell-package/verify-uninstall.sh`；全局菜单悬停切换与 Spotlight 门控的自动化/目标机视觉验证待补。

## 6. ADR 判定

- 判定：`linked`
- 关联 ADR：[ADR-0006](../ADR/v1.1/ADR-0006-restore-animations-past-shell-inhibit.md)
- 需要 ADR 的原因：需要覆盖 GNOME Shell 的远程/软件渲染动画抑制启发式（`global.force_animations`）并包装 `environment.js` 安装的 Clutter/St easing 原型；这是在远程会话中主动恢复动画的长期取舍（性能/带宽、全局状态所有权、回调时序、GNOME 51 原生 reduced-motion 交互），需记录边界、代价与退出条件。

## 7. 验证证据

- **实现位置**：`macos-ui-shell` source（本轮对应包版本条目 0.9.0；之后并行任务升至 0.10.0）；新扩展 `macos-motion@macos-ui.local` 默认启用；schema 默认 `restore-animations=true`。
- **目标机实时根因基线**（2026-12-20 14:48:07 +0800，`lyobin@cheapchik.top` 桌面会话，`Features/assets/FEAT-2026-12-20-002/host-rdp-animation-inhibit.log`）：
  - `gsettings get org.gnome.desktop.interface enable-animations` → `true`；`reduced-motion` → `'no-preference'`；
  - `loginctl show-session 10` → `Remote=yes`、`RemoteHost=127.0.0.1`、`Type=wayland`、`Active=yes`；
  - `gnome-remote-desktop-daemon --handover` 运行中（pid 21583）；Mutter `ScreenCast/Session/u1`、`RemoteDesktop/Session/u1` 存在；
  - `org.gnome.Shell.Introspect.AnimationsEnabled` → `(<false>,)`：Shell 因 RDP ScreenCast 句柄的 `disable-animations=true` 抑制全部 `St.Settings` 过渡（窗口/工作区/Overview/菜单/Spotlight 瞬切），仅手写 tick 的 magic-lamp 仍在播放。这与用户在 RDP 中“除了最小化，其它窗口变化都是突然切换”的观察一致。
- **无头自动化验证**（`tests/motion/verify-motion.sh`，同一目标机，私有 runtime/DBus，`Features/assets/FEAT-2026-12-20-002/motion-verify.log`）：**27 passed, 0 failed — MOTION VERIFY: ALL PASS**。
  - 基线（`DisableExtension` + `St.Settings.inhibit_animations()`）：`stEnableAnimations=false`、`gsEnableAnimations=true`、`forceAnimations=false`；ease 探针 `opacity=0`（即时）；最大化采样 `maxScaleDev=0.000, maxTrans=0.00`（瞬切）。
  - 启用 `macos-motion`（仍直接抑制）：`forceAnimations=true`；`ease()` 中段 `opacity=127/142`、`ease_property()` `opacity=143`、`St.Adjustment.ease()` `adjustmentValue=56.25`；最大化 `maxScaleDev=0.453, maxTrans=290.00`、还原 `maxScaleDev=0.829, maxTrans=290.00`，均捕获 `resizing=true` 中间样本。
  - 策略：`enable-animations=false` / `reduced-motion='reduce'` / `restore-animations=false` 时 ease 即时且 `forceAnimations=false`，恢复后重新生效；扩展禁用后即时基线且 `forceAnimations=false`，重新启用后恢复。
  - 备注：该无头会话 `hardwareAccelerated=true`，抑制由 harness 直接调用 `St.Settings.inhibit_animations()` 模拟；因此验证覆盖 JS easing 包装与 `force_animations` 所有权/释放，不覆盖 `AnimationsSettings` 自身抑制→`force_animations` 解除→St CSS 过渡的完整真实 RDP 路径（见 AC-2 待补）。
- **冒烟加载**（`Features/assets/FEAT-2026-12-20-002/smoke-ext.log`）：无头会话同时启用 `macos-ui-pointer@harness.local`、`macos-motion@macos-ui.local`、`macos-spotlight@macos-ui.local`、`macos-global-menu@macos-ui.local`，日志无 `JS ERROR`/加载失败；经 harness `KeyCombo 47`（Super+slash）打开 Spotlight，`DumpUi` 显示 `macos-spotlight-overlay/container/entry vis=true`，Esc 关闭流程正常退出。
- **目标机安装后实时复验**（`Features/assets/FEAT-2026-12-20-002/host-rdp-after-install.log`，2026-12-20 15:33:21 +0800，`lyobin-MS-7D76` 活跃 RDP 会话，安装 `macos-ui-shell 0.10.0` 并重登后，gnome-shell pid 96253）：
  - `org.gnome.Shell.Introspect.AnimationsEnabled` → `(<true>,)`（安装前为 `false`）；`enable-animations=true`、`reduced-motion='no-preference'`、`restore-animations=true`；
  - 既有用户 `enabled-extensions` 已追加 `macos-motion@macos-ui.local`；`macos-motion` / `macos-global-menu` / `macos-spotlight` / `macos-magic-lamp` / `macos-top-bar` 均 `state=1 (ACTIVE)`、`error=''`；当前 Shell 进程 journal 无 `JS ERROR` / `ImportError` / 扩展加载失败；
  - 安装过程记录：首次重登发现新增的 `macos-global-menu` 悬停动画 import 路径大小写错误（`boxPointer.js`，GNOME 50 实际为 `boxpointer.js`）导致 `ImportError`；修正源码并重打包后，GNOME Shell 50 的 `ReloadExtension` 为 deprecated 空实现且 GJS 缓存失败模块，需再次重登才加载修复文件；第二次重登后 `macos-global-menu` 恢复 ACTIVE、无 ImportError。
- **仍未验证 / 状态保持 `implemented`（不置 `verified`）**：
  - 目标机 RDP 下最大化/还原、打开/关闭、工作区切换、Overview、菜单、CSS 悬停、Dock 显隐的肉眼/录屏验证与帧时间/CPU（状态层已确认 `AnimationsEnabled=true` 与扩展 ACTIVE）；
  - 全局菜单 80 ms 悬停防抖 + `FULL` 切换、Spotlight 在 `reduced-motion='reduce'`/关闭动画下的显隐自动化或视觉验证；
  - 打包 `verify-install.sh`/`verify-uninstall.sh` 目标机复核（安装脚本已调用，结果待归档）、卸载后 RDP 基线恢复；
  - 明/暗主题、高对比度、100%/200% 缩放、RTL、读屏与键盘可达性复核；与其它扩展包装顺序竞争、以及无头/直接抑制下 CSS 过渡仍受 St.Settings 限制的边界记录；
  - 验证人 / 日期：2026-12-20（无头会话 + 目标机只读基线与安装后状态复验；视觉/性能待补）；状态 `implemented`。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → proposed | 创建；由目标机 RDP `Introspect.AnimationsEnabled=false` 与 `gnome-remote-desktop` `disable-animations=true` 链路确认根因；ADR 闸门判定需要 ADR（交互/行为策略 + 长期边界） |
| 2026-12-20 | proposed → accepted | ADR-0006 落入 `ADR/v1.1/`（minor 基线）；`adr_decision: linked`、`adr_refs: [ADR-0006]`；开始实现 |
| 2026-12-20 | accepted → implemented | 新增 `macos-motion@macos-ui.local` + schema + 默认启用 + 打包/测试；Spotlight 门控与全局菜单悬停切换更新；`tests/motion/verify-motion.sh` 27 PASS（抑制模拟、ease/ease_property/Adjustment、maximize/unmaximize、策略、禁用/重启用）；目标机 RDP 基线日志落盘；真实 RDP 复验/录屏/打包验证待补，保持 implemented |
| 2026-12-20 | implemented（目标机 0.10.0 安装并重登生效；含 ImportError 热修） | 目标机安装 `macos-ui-shell 0.10.0`，追加 `macos-motion@macos-ui.local` 到现有用户 enabled-extensions；首次重登发现 `macos-global-menu` BoxPointer 资源路径大小写错误（`boxpointer.js`）并修复重打包；GNOME 50 `ReloadExtension` 已废弃且 GJS 缓存失败模块，第二次重登后复验：`Introspect.AnimationsEnabled=true`，motion/global-menu/spotlight/magic-lamp/top-bar 全部 ACTIVE、无 JS 错误（`host-rdp-after-install.log`）；录屏/帧时间/交互视觉与打包卸载复验仍待补，保持 implemented |
