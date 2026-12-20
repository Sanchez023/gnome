---
id: ADR-0006
type: adr
title: "远程/软件渲染会话中以 global.force_animations + easing 包装恢复 Shell 过渡（macos-motion）"
status: accepted
version: v1.1
date: 2026-12-20
updated: 2026-12-20
triggers: [FEAT-2026-12-20-002]
supersedes: []
superseded_by: null
revisit_after: 2027-06-20
review_when:
  - "升级 GNOME Shell 51/52：原生 reduced-motion 与远程抑制逻辑变化"
  - "Shell 移除或重命名 global.force-animations 属性或重构 AnimationsSettings"
  - "environment.js 不再在 JS 原型上安装 easing 方法（迁至 C 或改名）"
  - "RDP/软件渲染下动画造成明显卡顿或带宽问题"
---

# ADR-0006: 远程/软件渲染会话中以 `global.force_animations` + easing 包装恢复 Shell 过渡

> **一句话结论**：为了让 FEAT-2026-12-20-002 在 GNOME Remote Desktop（RDP）/软件渲染把 Shell 动画整体抑制时仍能按用户偏好播放过渡，我们在系统 Shell 扩展 `macos-motion@macos-ui.local` 中临时置位公开属性 `global.force_animations` 并包装 `environment.js` 安装的 Clutter/St easing 原型（注入 `animationRequired: true`）；边界是仅在用户 `enable-animations=true` 且 `reduced-motion != 'reduce'` 时生效、不改 gnome-shell/mutter 包、不直接操作 `St.Settings` 抑制计数；代价是远程会话重新承担动画开销、改变全局 `force_animations` 状态与回调时序；当上游提供按用户/会话选择动画的原生能力或项目不再使用远程会话时重审并移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-20-002](../../Features/FEAT-2026-12-20-002-restore-window-transitions-under-inhibit.md)：要求在远程桌面/软件渲染抑制下，用户允许动画时恢复窗口状态过渡（最大化/还原/贴靠/全屏、打开/关闭、工作区切换、Overview、菜单、CSS 过渡）、修复 Spotlight 门控与全局菜单悬停切换过渡。

## 2. 背景与约束（Context）

- 目标 GNOME / Shell / Mutter 版本（含基线）：Ubuntu 26.04 LTS、GNOME Shell 50.1（`--mode=ubuntu`，Wayland）、libmutter 50、libst 18；GNOME Shell 51/52 作为能力门控与复审边界。
- 上游现有行为或限制：
  - `gnome-remote-desktop`（GRD）建立 RDP 的 ScreenCast 会话时传入 `disable-animations=true`（`grd-session.c`）；Mutter 将其转为 `MetaRemoteAccessHandle.disable_animations`，在 `new-handle` 信号交给 Shell。
  - Shell 50 `AnimationsSettings`（`main.js`）在存在此类 handle、非硬件加速渲染（llvmpipe/无 GPU 虚拟机）或 X11 VNC 下调用 `St.Settings.inhibit_animations()`；`St.Settings.enable_animations` 变为 `false`。
  - `adjustAnimationTime()` 在 `!St.Settings.enable_animations && !animationRequired` 时返回 0：所有 `actor.ease()` / `ease_property()` / `St.Adjustment.ease()`（窗口 map/destroy/size-change、工作区切换、Overview、BoxPointer 菜单、Dock、CSS）瞬切；`st-widget.c` 的 St CSS 过渡直接读取 `St.Settings.enable_animations`，同样关闭；`wiggle()`、Overview 双 Super 判断与 Introspect `AnimationsEnabled` 也读该值。
  - 目标机实测：活跃 RDP 会话（`Remote=yes`，`gnome-remote-desktop-daemon --handover`，ScreenCast `Session/u1`）中 `enable-animations=true` 但 `org.gnome.Shell.Introspect.AnimationsEnabled=false`；仅手写 GLib tick 的 `macos-magic-lamp` 仍播放。
  - Shell 50.1 不消费 `org.gnome.desktop.a11y.interface reduced-motion`（GNOME 51 才内建）。
- 为什么配置、扩展或上游原生路径不能满足：GSettings 无法覆盖 Shell 的抑制启发式；`--force-animation` 启动参数会全局、无条件强开动画（且需改会话启动配置，无法随扩展/用户偏好动态开关，对 `reduced-motion` 无感知）；不抑制则 RDP 中除最小化外全部门窗过渡瞬切。
- 必须保持的约束：用户 `enable-animations=false` 与 `reduced-motion='reduce'` 必须仍然禁用动画；不修改 gnome-shell/mutter 包；不改变窗口/焦点/键盘/菜单/Dock/应用语义；最小化/还原仍由 FEAT-008 的 Genie/Scale/Suck 接管；扩展禁用后完整恢复 GNOME 基线；不得让窗口/菜单状态卡住；RDP/llvmpipe 性能需在证据中记录（当前未测，状态 implemented）。

## 3. 决策（Decision）

- **决定做什么**（一段话，可判定）：新增系统扩展 `macos-motion@macos-ui.local`（schema `org.gnome.shell.extensions.macos-motion`，键 `restore-animations` 默认 `true`）。当用户 `enable-animations=true`、`reduced-motion != 'reduce'` 且 `restore-animations=true` 时：
  1. 保存并置位 `Shell.Global.force-animations = true`（`gnome-shell --force-animation` 的公开开关），触发 `Main.AnimationsSettings` 重新求值并 `St.Settings.uninhibit_animations()`，使 St CSS 过渡、`wiggle`、Introspect、锁屏淡入时长、Dock 图标动画与所有 JS easing 一致恢复；`enable-animations=false` 时 `St.Settings` 仍按用户值返回 false；
  2. 包装 Shell `environment.js` 安装的六个公开 JS easing 入口——`Clutter.Actor.prototype.set_easing_duration`、`set_easing_delay`、`ease_property`、`ease_property_async`、`St.Adjustment.prototype.ease`、`easeAsync`——在策略激活时注入 `animationRequired: true`（`actor.ease`/`easeAsync` 经 `set_easing_duration` 间接覆盖），作为第三方直接调用 `St.Settings.inhibit_animations()` 或 `force_animations` 被改写时的防线；
  3. 策略变为不满足（用户关动画/减少动画/键关闭/扩展禁用）时立即释放：包装透传并恢复原型、恢复 `force_animations` 原值（仅在仍由本扩展拥有时）；监听 `notify::force-animations`，若其它写者关闭则放弃所有权不再争抢。
  同一触发源顺带修改：`macos-spotlight` 的 `_animationsEnabled()` 改读用户 Gio.Settings 并遵守 `reduced-motion`（不再读受抑制的 `St.Settings`）；`macos-global-menu` 悬停切换采用 80 ms 防抖 + `BoxPointer.PopupAnimation.FULL` 开关动画（属普通扩展改动，不涉及本 ADR 边界）。
- **落点层级**：`GNOME Shell`（扩展进程内；公开 `Shell.Global` 属性 + `environment.js` 的 JS 原型方法）。
- **对外可观察行为**：活跃 RDP/软件渲染会话中、用户允许动画时，窗口/工作区/Overview/菜单/Dock/Spotlight 按原生时长播放过渡，`Introspect.AnimationsEnabled` 变为 `true`；用户关闭/减少动画或禁用扩展后回到 GNOME 基线（受抑制时即时），无残留原型包装或 `force_animations` 变更。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-shell/src/extensions/macos-motion@macos-ui.local/`、`src/schemas/org.gnome.shell.extensions.macos-motion.gschema.xml`、`src/99-macos-ui-shell.gschema.override`、`debian/{rules,control,changelog}`；同触发源的 `macos-spotlight`/`macos-global-menu` 扩展 JS；测试 `tests/motion/`、`tests/window-controls/harness-extension/`、`tests/system-shell-package/`；文档/ADR |
| 明确不修改、不承诺的部分 | 不修改 gnome-shell/mutter/St/Cogl 包源码或二进制（L2 通道不动）；不改变 Shell 原生动画时长/曲线/几何；不替代/覆盖 magic-lamp 普通窗口最小化/还原；不改变窗口类型规则、焦点、快捷键、菜单模型、Dock 语义；不承诺 RDP/软件渲染帧率、延迟或带宽；不承诺覆盖第三方扩展直接 `inhibit_animations()` 后的 St CSS 过渡（仅 JS easing 包装生效）；不承诺 GNOME Shell 50 核心原生 honoring `reduced-motion` |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | 公开属性 `Shell.Global:force-animations`（G_PARAM_READWRITE）；`environment.js` 在 JS 原型上安装的 `Clutter.Actor.prototype.set_easing_duration/set_easing_delay/ease_property/ease_property_async`、`St.Adjustment.prototype.ease/easeAsync`（Shell 内部 JS 约定，非稳定 ABI）；GSettings `org.gnome.desktop.interface enable-animations`、`org.gnome.desktop.a11y.interface reduced-motion`；`BoxPointer.PopupAnimation.FULL`（全局菜单）；可观察副作用 `org.gnome.Shell.Introspect.AnimationsEnabled` |
| 补丁规模与侵入性 | `小`（扩展 ~250 行 JS + schema + 包装六个原型方法 + 一个全局只读/可写属性置位；无包补丁） |
| 与上游最可能冲突的位置 | GNOME 51/52 重塑 `AnimationsSettings` / 新增原生 reduced-motion 与远程动画偏好 / 将 `force-animations` 改为构造期只读或移除；`environment.js` 将 easing 方法迁往 C 或改名/签名变化；St CSS 过渡的抑制逻辑变化；GNOME 重构 `PopupMenu`/`BoxPointer` 动画常量 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：无（Shell 50 无“远程会话仍按用户偏好播放动画”的原生开关；`--force-animation` 仅命令行全局标志）。
- **可删除本改动的前提（满足任一）**：
  - 上游（GNOME Shell 51+）提供按用户/会话控制远程/软件渲染下动画的原生设置或默认行为满足本需求；
  - 项目不再使用 RDP/软件渲染桌面，或产品决定接受 GNOME 基线（远程下瞬切）；
  - Shell 重构使 `global.force_animations` 或 JS easing 原型不可用，且无等价公开接口。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-20）。
- **提前触发复审的条件**：升级 GNOME 51/52；Shell 移除/改名 `force-animations` 或重构 `AnimationsSettings`；`environment.js` easing 包装消失；RDP/llvmpipe 下出现明显卡顿或带宽问题；出现新的动画抑制方（第三方扩展/远程工具）与所有权冲突。
- **移除时要同步回滚的测试 / 配置 / 文档**：删除 `macos-motion` 扩展/schema/启用列表/`rules` 安装；删除或改写 `tests/motion/verify-motion.sh` 与 harness 探针；还原 `tests/system-shell-package/verify-{install,uninstall}.sh` 的 U6 断言；回退 `macos-spotlight` 门控与 `macos-global-menu` 悬停动画（或保留后者因其不依赖本 ADR）；更新本 ADR 状态与新基线；DESIGN.md §11 记录与 Feature 闭环。

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：依赖 `environment.js` 在原型上安装的 JS easing 方法名与 `Shell.Global` 的 `force-animations` 属性；GNOME 51/52 若迁到 C 或改名，需重新适配或改为 L2 补丁（另立 ADR）。包装在扩展启用时安装、禁用时条件恢复，若其它扩展后包装则本扩展成为惰性透传层（不破坏其链）。
- **行为漂移 / 兼容风险**：
  - `global.force_animations` 是进程级全局开关；其它扩展或后续 Shell 逻辑若写入该属性，本扩展监听 `notify::force-animations` 并在被外部关闭时放弃所有权，不强行争抢；但无法完全消除竞态。
  - 第三方/测试直接调用 `St.Settings.inhibit_animations()`（如 harness）时 `AnimationsSettings` 不知情，`force_animations` 不会解除该计数；此时仅 JS easing 包装恢复 JS 过渡，St CSS 过渡仍关闭（已在 Feature §7 边界记录）。
  - 从抑制态变为恢复后，回调/信号完成语义由同步变为过渡结束触发（`shellwm.completed_*`、按 `onCompleted` 的 Promise 等），与正常硬件会话一致；依赖同步完成的测试/扩展可能观察到时序变化。
  - `St.Adjustment.ease/ease_property` 在关联 actor 未映射（或为空）时刻意保持 0ms（Shell 原生 `!actor?.mapped` 守卫），不可被包装恢复；icon-grid 等 `animate=false` 路径同理。
- **性能 / 安全 / 无障碍影响**：
  - RDP/VNC/llvmpipe 下恢复全部过渡会增加重绘/编码帧与带宽，可能增加远程延迟；用户可随时通过 `enable-animations=false`、`reduced-motion='reduce'` 或 `restore-animations=false` 关闭；`tests/motion` 未测帧时间/CPU，需在目标机补测。
  - 锁屏/登录/切换到锁屏的淡入淡出在用户允许动画时会恢复（与正常 GNOME 一致），`screenShield` 锁超时直接 `adjustAnimationTime` 在 `force_animations` 生效后被解除抑制，时间一致；但 RDP 下安全 UI 的视觉变化需在证据中复核。
  - 无障碍：尊重 `enable-animations=false` 与 `reduced-motion='reduce'`；读屏状态播报/焦点/角色不变；不依赖动画传达信息。GNOME Shell 50 自身仍不消费 reduced-motion，本 ADR 不承诺修复核心；Spotlight 的门控修复使我们的组件在 reduced-motion 下停用位移/缩放。
- **测试与维护成本**：新增 harness 探针（动画抑制/偏好查询、ease/ease_property/Adjustment、最大化/还原、动效采样、启用/禁用）与 `tests/motion/verify-motion.sh`（27 断言）；维护六个原型包装与全局属性所有权；`tests/motion` 依赖 Shell 私有的 `WindowManager._resizing/_pending` 字段（仅测试）。
- **不做的代价**：在活跃 RDP（项目目标机的主要使用方式）下最大化/还原、打开/关闭、工作区/Overview/菜单/Spotlight 全部瞬切（除最小化外），与 DESIGN.md §2.7 规定的 150–400 ms 过渡和用户对 macOS 风格连续动效的预期直接冲突；用户已明确反馈“窗口变化的过渡动画依旧欠缺：都是突然切换”。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 上游原生 / 上游补丁 | GNOME 50 无原生开关；改核心 `AnimationsSettings`/St 需 L2 包补丁与长期 rebase 成本，且 ADR 边界更重 | 上游合入等价能力失败且扩展方案不可行时，走 L2 补丁通道（FEAT-011）另立 ADR |
| 仅 `gnome-shell --force-animation` 启动参数 | 全局无条件、需改会话启动配置，无法随用户 `enable-animations`/`reduced-motion` 与扩展开关动态切换，卸载后残留 | 不需要用户级偏好/动态开关，或仅测试机强制验证 |
| 直接用 `St.Settings.uninhibit_animations()` | C 侧抑制计数无下界，直接减计数会与 `Main.AnimationsSettings` 的记录脱节：远程句柄停止时会多减成负数，之后抑制失效/计数错乱；无公开查询计数 API | 上游提供带配对的公开 API（如 acquire/release token）时 |
| 仅包装 easing 原型（不置 `global.force_animations`） | 无法恢复 St CSS 过渡（`st-widget.c` 直接读 `St.Settings`）、`wiggle`、Introspect、锁屏淡入时长、Dock 图标动画；用户仍会看到面板/菜单悬停 CSS 瞬切 | `force-animations` 属性被移除/只读，且可接受 CSS 过渡保持关闭时 |
| 为每类窗口变化自写手工 tick/Shader 动效（如 magic-lamp 模式） | 工作量大且与原生几何/时序重复；需逐一接管窗口/工作区/Overview/菜单并处理并发，维护成本高、易与 Shell 冲突；用户本轮要求的是“不再瞬切”而非新视觉风格 | 需要专门的 macOS 式最大化/全屏几何形变时，另立 Feature/ADR 自写效果 |
| 不做 / 接受远程瞬切 | 与用户明确反馈和 DESIGN §2.7 冲突；目标机正是通过 RDP 使用 | 远程性能问题无法接受且无法通过设置关闭时（可用 `restore-animations=false` 单独关闭） |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：活跃 RDP/软件渲染会话下，用户允许动画时原生过渡恢复（JS easing + St CSS + 全部窗口/工作区/Overview/菜单/Dock/Spotlight），用户可在运行时用设置或扩展开关即时退回基线；不修改 Shell 包，升级/卸载可逆；Spotlight 门控与全局菜单悬停切换同步改善。
- **负面结果 / 已接受的取舍**：远程会话承担动画开销（带宽/延迟，未测）；`global.force_animations` 为进程全局、存在外部写者竞争（已监听并让出所有权）；直接 `St.Settings.inhibit_animations()` 下 CSS 仍关闭；动画完成回调时序变化与正常 GNOME 相同；依赖 Shell 50 JS 原型与公开属性，GNOME 51+ 需复审。
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归/功能测试：`tests/motion/verify-motion.sh`（无头模拟抑制 + 策略 + 禁用/重启用，当前 27 PASS，日志 `Features/assets/FEAT-2026-12-20-002/motion-verify.log`）；`tests/system-shell-package/verify-{install,uninstall}.sh`（目标机打包后运行，待补）。
  - 目标机实时基线：`Features/assets/FEAT-2026-12-20-002/host-rdp-animation-inhibit.log`（RDP 活跃、`Introspect.AnimationsEnabled=false`）；安装后同命令复验应为 `true` 并附实际操作录屏（待补）。
  - 未验证项：真实 RDP 安装后录屏/帧时间、全局菜单悬停切换、Spotlight reduced-motion 门控、明暗/高对比度/200%/RTL/读屏、打包安装卸载、多写者竞争。

## 9. 版本与来源

- 首次进入基线：[v1.1 基线清单](./README.md)
- 替代旧 ADR：`无`
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
