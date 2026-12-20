---
id: FEAT-2026-12-18-008
type: feature
title: "窗口最小化/还原动画（Genie 魔法灯 / Scale 缩放 / Suck 吮吸）"
status: implemented
priority: P2
area: "gnome-shell"
created: 2026-12-18
updated: 2026-12-20
adr_decision: linked
adr_refs: [ADR-0005]
commits: []
verified_at: null
---

# FEAT-2026-12-18-008: 窗口最小化/还原动画（Genie / Scale / Suck）

## 1. 目标与非目标

- **目标**：通过 L1 系统 Shell 扩展（`macos-magic-lamp@macos-ui.local`）为普通顶层窗口的最小化/还原提供可切换的 macOS 风格动效：
  - **Genie（神奇效果 / 魔术灯，默认）**：窗口内容呈漏斗状向目标几何（Dock 图标）收拢折叠，还原时反向展开；
  - **Scale（缩放效果）**：窗口围绕自身中心等比缩小并淡出到 Dock 图标位置，还原时反向放大淡入；
  - **Suck（吮吸效果）**：窗口以 Dock 图标为中心被旋涡状吸入/吐出（半径收缩 + 扭曲）。
  效果通过 `org.gnome.shell.extensions.macos-magic-lamp` 的 `minimize-effect` enum（`genie`/`scale`/`suck`，默认 `genie`）切换；遵守 `org.gnome.desktop.interface enable-animations` 与 `org.gnome.desktop.a11y.interface reduced-motion`（Shell 50 自身不读 reduced-motion，由扩展自行读取并跳过全部效果）。
- **非目标（明确不做）**：
  - 不改 `gnome-shell`/`mutter` 源码或打包补丁（L2 路线另见 FEAT-2026-12-18-011）；采用扩展方案并通过 ADR-0005 边界。
  - 不改变最小化/还原的语义、窗口状态或快捷键（Alt+F9 等），不改变 Dock 点击还原逻辑。
  - 不修改 Overview 进入/退出、工作区切换、窗口打开的默认动画。
  - 不为对话框/弹出菜单/通知添加最小化动效；不为所有渲染后端承诺零回归（需记录性能数据）。
  - 不在本轮添加图形化首选项窗口；通过 GSettings / dconf 设置（后续可加 prefs UI）。
- **用户价值 / 成功指标**：三种效果均实际可见、风格鲜明且可即时切换（`gsettings set org.gnome.shell.extensions.macos-magic-lamp minimize-effect …`），时长 220–400 ms；连续快速最小化、中断/还原不卡死、不残留 actor/残影；关闭/减少动画设置下无特效；卸载后原生动画恢复。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 模式选择（新增 v1.4） | `gsettings set org.gnome.shell.extensions.macos-magic-lamp minimize-effect genie\|scale\|suck`（或 dconf 同路径） | 下一次最小化/还原即使用所选效果；默认 `genie`；非法/未知值回退 `genie` | 枚举键由 schema 校验；切换不打断进行中的动画（在动画开始时读取模式） |
| 默认态（Genie） | 点击标题栏最小化按钮 / 快捷键最小化普通窗口 | 窗口以漏斗形收拢并扭曲到目标几何（Dock 图标/最小化几何）；窗口正常进入最小化状态 | 最小化 380ms；目标几何取自 `Meta.Window.get_icon_geometry()`，无则回退窗口显示器底部居中的 48px Dock 图标槽位 |
| Scale 模式 | 同上 | 窗口围绕中心等比缩小 + 淡出（opacity 255→0）移向图标中心；窗口正常最小化 | 最小化 300ms；保持等比（不拉伸变形）；不挂 Clutter 效果，仅 actor 位置/缩放/透明度 |
| Suck 模式 | 同上 | 窗口以图标中心为焦点做半径收缩 + 近图标集中扭转 + 径向拉伸 + 竖向压扁被“吸入”Dock；窗口正常最小化 | 最小化 400ms；Suck 由片段着色器在紧致包围盒 quad 上绘制（窗口 ∪ 图标变形轮廓） |
| 悬停 / 按下 / 禁用 | 点击 Dock 图标或 Shift+点击标题栏还原 | 播放所选效果的**反向**展开动画（Scale 为放大淡入）至窗口原位置；随后正常聚焦窗口 | Genie 还原 300ms / Scale 220ms / Suck 320ms；仅普通顶层窗口；模态对话框、弹出层使用原生默认动画 |
| 键盘操作 | 最小化/还原快捷键、Overview 中选中窗口操作 | 快捷键语义不变；动画不阻塞输入，播放中可继续操作其它窗口 | 播放期间 Focus/窗口状态立即可查询（Shell 状态不被延迟） |
| 触控 / 指针 | 触控点击最小化/Dock 还原 | 与鼠标行为一致 | 触控目标几何与动画终点一致 |
| 空态 / 加载 / 错误 / 边界 | 最小化过程中还原/关闭窗口；连续快速最小化多个窗口；最小化到不同显示器；Overview 已打开时最小化；工作区切换中 | 中断时立即结束动画并完成窗口状态回调（`completed_minimize`/`completed_unminimize` 必须被调用），无残留 actor/残影；多窗口各自独立动画不串位 | 不得出现窗口卡在中间状态、无法再次还原或 Shell 崩溃；ShaderEffect 创建失败回退 Scale 效果 |
| 辅助功能 | 关闭动画（`enable-animations=false`）、减少动画（`reduced-motion='reduce'`）、读屏 | 关闭/减少动画时跳过全部效果（Genie/Scale/Suck），直接使用系统默认即时/淡出效果；读屏的窗口状态与名称播报不受影响 | 不依赖动画传达窗口状态；高对比度下动画不改变窗口内容可读性 |

- **状态定义与转移**：窗口动画：idle → minimizing（所选效果收拢/缩小/吸入）→ 完成回调；idle → unminimizing（反向展开）→ 完成回调；任意动画态遇中断 → 立即完成并回到 idle。模式设置：`genie`(默认) ↔ `scale` ↔ `suck`，由 GSettings `changed::minimize-effect` 更新，未知值回退 `genie`。
- **输入校验与失败提示**：扩展启动时读取 schema 与私有接口；schema 缺失/未知值回退 Genie；ShaderEffect 创建或着色器初始化失败时记录 `console.debug` 并回退 Scale（仍调用原生完成回调），禁止卡住窗口。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 变形/缩放锚点与终点为目标图标几何中心；真实桌面取 `Meta.Window.get_icon_geometry()`；无 Dock 图标几何时回退显示器底部居中 48×48 图标槽位（Dock 规范：图标 48、底部留白 8）；动画期间不改变窗口最终布局位置 |
| 字体 / 字重 / 层级 | 不适用（纯窗口几何/纹理变换，不新增文字） |
| 颜色 / 主题 token | 不改变窗口内容颜色；阴影/透明度沿用系统窗口主题；不写死颜色 |
| 图标 / 图片 / 资源 | 不新增图片资源；终点图标由 Dock 自身渲染 |
| 明暗主题 / 高对比度 | 动画过程不改变窗口内容明暗；高对比度模式下内容仍可辨；明/暗主题下动画行为一致 |
| HiDPI / 缩放 | 100%/200% 与分数缩放下坐标按逻辑像素换算；着色器坐标基于窗口像素尺寸，放缩不改变形状比例 |
| 动画 / 时长 / 缓动 | 三种效果统一 `ease-out cubic`（`1-(1-p)^3`）、`Clutter.Timeline` 帧时钟逐帧计算；Genie 380/300ms、Scale 300/220ms、Suck 400/320ms（最小化/还原）；不做弹跳/过冲；减少动画时跳过 |
| 参考图 | `Features/assets/FEAT-2026-12-18-008/m5-genie-min.png` / `m5-genie-unmin.png`、`m5-scale-min.png` / `m5-scale-unmin.png`、`m5-suck-min.png` / `m5-suck-unmin.png`、`m5-restored.png`、`contact-minimize-effects.png`（v1.6 目标机无头会话重拍；v1.4 历史帧归档于 `v14-history/`；历史 m3-* 见 §7） |

**效果实现要点（v1.4 起 / v1.6 Suck 优化）**

| 模式 | 时长 最小化/还原 | 实现机制 | 视觉差异 |
|---|---|---|---|
| `genie`（默认） | 380 / 300 ms | `Clutter.ShaderEffect` fragment shader：漏斗逆映射（顶部收拢较晚、底部变窄并汇入图标，宽度随进度收窄 + 轻量羽化） | 经典魔术灯/漏斗收拢，窗口内容向 Dock 拉长收束 |
| `scale` | 300 / 220 ms | 无 Clutter 效果；actor 位置/等比 scale 围绕中心移向图标中心，opacity 255→0（还原反向） | 简洁的整窗等比缩小淡出，不变形 |
| `suck` | 400 / 320 ms | `Clutter.ShaderEffect` fragment shader：扭转集中在图标附近（0.55×最大半径外衰减为 0，远端不整窗倾斜）+ 径向拉伸与 `e²` 加速收缩 + 竖向压扁（目标中心以下额外 0.5×，折回图标上方，抑制底边被屏幕裁切）+ 末段 `e 0.82–1` 淡出；屏幕空间约 1.5px 羽化 | 窗口如被旋涡吸入 Dock，带扭转/拉伸/收束感 |

- **技术边界说明**：GNOME Shell 50.1 / Clutter 18 中 `Clutter.DeformEffect` 挂在 `MetaWindowActor`（甚至普通 `St.Widget`）上不绘制（no-op 子类也会使窗口/控件消失；标准 `Clutter.DesaturateEffect` 正常）；因此 Genie/Suck 改用 `Clutter.ShaderEffect` 片段着色器，最小化/还原期间把窗口 actor quad 临时扩大，由 shader 在原始窗口坐标内绘制未变形（progress=0）或变形轮廓。v1.6 起 quad 只覆盖紧致包围盒（Genie 为窗口 ∪ 图标的轴对齐包围盒 + 水平羽化边距 `ceil(2.5*winW/targetW)+2px`；Suck 由 JS 前向映射 12×12×49 采样实际变形轮廓 +8px 边距），不再覆盖整块显示器；动画由公开 `Clutter.Timeline` 按合成器帧时钟驱动（ease-out cubic 每帧计算），uniform 复用 `GObject.Value`，Suck 用向量旋转省去 `atan`；`kill-window-effects` 时清理自定义动画，Shell 原生跳过条件（`skipNextEffect`/工作区手势/Overview/减少动画）通过先调用原 `_shouldAnimateActor` 保留并在完成回调中直通；结束后恢复 actor 位置/缩放/透明度并移除效果，Scale 结束同样还原位置，minimize/unminimize 使用同一静止坐标基准。Scale 不挂效果。
- **与 GNOME HIG / libadwaita 的一致性说明**：作为用户显式可选的动效增强，不改系统主题与窗口装饰；遵循 GNOME 的“减少动画/关闭动画”无障碍约定（扩展自行读取 `reduced-motion` 补齐 Shell 50 的缺口）。

## 4. 验收标准

- [x] **AC-1** Given GNOME 50.1 + 扩展启用（默认 `genie`）when 最小化普通窗口 then 播放 Genie 漏斗收拢动画并在 380ms 内完成；还原时反向展开；中间帧/状态采样证据齐全。（v1.6 目标机无头复验：`magic-lamp-verify.log` 155 PASS、`m5-genie-*` 重拍）
- [ ] **AC-2** Given 键盘/指针/Dock 交互 when 最小化与还原 then 快捷键与点击语义、窗口焦点、Dock 运行状态与基线一致；模态对话框使用原生默认动画。
- [ ] **AC-3** Given 连续快速最小化多个窗口、最小化中途还原/关闭窗口、Overview 打开时最小化、跨显示器最小化 when 操作 then 状态回调均完成、无窗口卡死/残影/串位、Shell 无崩溃；`journalctl -b` 无新增错误。（v1.6 已实测单窗口 Suck 最小化中途还原中断；连续多窗口/关闭/Overview/跨显示器仍待补）
- [x] **AC-4** Given `enable-animations=false` 或 `reduced-motion='reduce'` when 最小化/还原 then 不播放任何效果，使用系统默认即时/淡化效果；读屏窗口状态播报正常。（v1.6 目标机复验：reduced-motion 与 enable-animations=false 均覆盖 genie/scale/suck 三模式及还原，155 PASS）
- [ ] **AC-5** Given 100%/200% 缩放、高对比度、亮/暗主题 when 最小化/还原 then 终点位置正确（对齐 Dock 图标），无错位、撕裂、内容不可辨；提供性能证据（参考机 CPU/帧时间无持续异常，具体阈值记录于证据）。
- [ ] **AC-6** Given 禁用扩展或卸载 `macos-ui-shell` when 重新登录 then 最小化/还原恢复 GNOME 50 原生动画；无残留 actor、无错误日志。
- [x] **AC-7（v1.4 新增，v1.6 扩展断言）** Given `minimize-effect` 分别设为 `genie` / `scale` / `suck` when 最小化并还原普通窗口 then 三种模式分别触发对应效果（Genie/Suck 使用 ShaderEffect 片段着色器并有非零 progress，Scale 使用无效果等比缩放与透明度过渡），动画期间 shader quad 小于显示器（紧致包围盒：实测 Genie 834×657 / Suck 766×669，窗口 750×570），结束后 actor 缩放/透明度/位置/可见性恢复且无残留 effect；v1.6 目标机 `verify-effects.sh` 155 PASS 与新 `m5-*` 截图通过。
- [x] **AC-8（v1.4 新增）** Given `reduced-motion='reduce'` 或 `enable-animations=false` when 在 genie/scale/suck 任一模式最小化/还原 then 不创建效果、不改缩放/透明度（baseline 状态）并立即完成状态回调；v1.6 目标机 `verify-effects.sh` 155 PASS 覆盖两种设置 × 三模式 × 最小化/还原。
- [ ] **AC-9（v1.4 新增）** Given 真实桌面会话与目标 GPU when 录制 Genie/Scale/Suck 动画 then 视觉与 `m5-*` 关键帧一致、无撕裂/残影，并记录帧时间/CPU；当前仅无头 llvmpipe 截图与状态采样，待真机录屏/性能证据。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/gnome-shell/extensions/macos-magic-lamp@macos-ui.local/`（`extension.js`、`stylesheet.css`、`metadata.json`，扩展包含 Genie/Scale/Suck 实现与清理逻辑）
  - `/usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-magic-lamp.gschema.xml`（`minimize-effect` enum: genie/scale/suck）
  - `packaging/macos-ui-shell/debian/{rules,changelog}`
  - 测试与证据：`tests/magic-lamp/`（`verify-effects.sh`、`capture-effects.sh`、`capture-minimize.py`）、`tests/window-controls/harness-extension/`（`WindowState` 新增 `width/height/quadWidth/quadHeight` 字段）
  - 可能触碰的私有内部（ADR-0005）：`Main.wm._shouldAnimateActor`、`Main.wm._shellwm` 的 `completed_minimize`/`completed_unminimize`；公开 `Clutter.ShaderEffect` 片段着色器、`Clutter.Timeline` 帧时钟、`Clutter.Actor` 变换、`Meta.Window.get_icon_geometry()`
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（默认值包）、FEAT-2026-12-18-010（扩展包）。
- 需要新增或更新的测试：`tests/magic-lamp/verify-effects.sh`、`tests/magic-lamp/capture-effects.sh`、`tests/system-shell-package/verify-install.sh`（schema 与 enum 默认值检查）、`tests/window-controls/harness-extension/`（`WindowState` 报告 opacity/effectKind/effectClass）。

## 6. ADR 判定

- 判定：`linked`
- 关联 ADR：[ADR-0005](../ADR/v1.0/ADR-0005-minimize-effects-shader-effect.md)（替代 [ADR-0002](../ADR/v0.1/ADR-0002-magic-lamp-minimize-extension-monkeypatch.md)：保留扩展 monkeypatch 边界，但将不绘制的 `Clutter.DeformEffect` 换为 `Clutter.ShaderEffect` 片段着色器并扩展三模式）
- 需要 ADR 的原因：需 monkeypatch GNOME Shell 私有内部（`Main.wm`、WindowManager 内部字段与 ShellWM 完成信号）并依赖 Clutter ShaderEffect/Cogl shader 接口；存在升级/驱动兼容风险与退出条件，必须记录边界、代价与复审条件。
- v1.6 优化（紧致 quad、Suck 形态与淡出、公开 `Clutter.Timeline` 帧同步、坐标/恢复整理、中断队列）不改变 ADR-0005 的决策与修改边界，未新增 ADR；仅更新本 Feature 与 DESIGN.md v1.6。说明：已接受的 ADR-0005 正文（冻结）中“16ms tick / 覆盖显示器的 actor quad / 触碰接口清单”描述的是 v1.4 的实现细节；v1.6 仅在同一 monkeypatch 边界内改用公开 `Clutter.Timeline` 与紧致 quad（未新增私有接口），不构成决策替代，故无须新 ADR。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-shell/src/extensions/macos-magic-lamp@macos-ui.local/`，由 `macos-ui-shell` 安装并默认启用（0.7.0 起；v1.6 随 0.10.0 发布）；schema `org.gnome.shell.extensions.macos-magic-lamp`（`gsettings range … minimize-effect` 返回 enum `'genie' 'scale' 'suck'`，默认 `'genie'`）。
- 设计落地（ADR-0005）：保留 ADR-0002 的 `_shouldAnimateActor` + `completed_minimize/completed_unminimize` monkeypatch；Genie/Suck 使用 `Clutter.ShaderEffect`（fragment shader，`shader_type: 1`，uniform 通过复用的 `GObject.Value(float)` 设置）在紧致包围盒 actor quad 上执行逆映射变形（Genie：窗口∪图标；Suck：`_suckQuad()` 以 JS 前向映射采样实际轮廓）；Scale 使用 actor 等比 scale/position/opacity 无效果路径并在结束时还原位置；动画由公开 `Clutter.Timeline` 帧时钟驱动（ease-out cubic 每帧计算）；目标几何优先 `get_icon_geometry()`，无则回退底部居中 48px 图标槽位；`enable-animations=false`、`reduced-motion='reduce'`、Overview 打开/非普通窗口走原生路径；ShaderEffect 异常回退 Scale；actor 销毁/禁用清理效果与时间线。
- **v1.4 无头会话实测（历史，2026-12-19）**（Ubuntu 26.04.1 / GNOME 50.1 / 1280×800，私有 D-Bus；v1.4 证据文件已归档到 `Features/assets/FEAT-2026-12-18-008/v14-history/`，下列文件名均位于该目录）：
  - `tests/magic-lamp/verify-effects.sh`（日志 `v14-history/magic-lamp-verify.log`）：**69 PASS / 0 FAIL — MAGIC-LAMP VERIFY: ALL PASS**。覆盖：
    - baseline：scaleX/scaleY=1、opacity=255、hasEffect=false；
    - **genie**：最小化中段 `effectKind=genie`、`effectClass=Clutter_ShaderEffect`、`progress=0.4269`；还原中段 `progress=0.3900`；结束后恢复 baseline 且无 effect；
    - **scale**：最小化中段 `hasEffect=false`、`scaleX=0.5179`、`opacity=124`；还原中段 `scaleX≈0.7627`、`opacity=190`；结束后 baseline；
    - **suck**：最小化中段 `effectKind=suck`、`effectClass=Clutter_ShaderEffect`、`progress=0.4105`；还原中段 `progress=0.4168`；结束后 baseline；
    - **reduced-motion='reduce'**：genie/scale/suck 三模式最小化/还原中段均 `hasEffect=false`、`scaleX=1`、`opacity=255`、无窗口卡住；
    - **enable-animations=false**：genie 最小化中段 `hasEffect=false`、`scaleX=1`，正常完成。
  - `tests/magic-lamp/capture-effects.sh`（`capture-minimize.py` 在同一进程先持有 `org.gnome.SettingsDaemon.MediaKeys`，触发后 110/90ms 同步截图）：实际捕获到三模式中间帧（不再依赖历史因截图延迟漏采的 m3-*-mid）：
    - `m5-genie-min.png`（漏斗收拢中段，顶部保留窗口形、下缘收窄）、`m5-genie-unmin.png`（反向展开中段）；
    - `m5-scale-min.png`（零效果等比缩小+半透明中段）、`m5-scale-unmin.png`（放大淡入中段）；
    - `m5-suck-min.png`（旋涡扭转吸入中段）、`m5-suck-unmin.png`（旋涡吐出展开中段）；
    - `m5-restored.png`（动画结束后窗口正常恢复）；汇总见 `contact-minimize-effects.png`。
  - 历史证据（2026-12-18）：`host-magic-lamp-state.log`（当时 DeformEffect 状态采样 progress 0.65/0.30、scale 0.35/0.70）、`host-magic-lamp-reduced-motion.log`、`m3-10-before-minimize.png`/`m3-12-minimize-after.png`/`m3-14-unminimize-after.png` 保留作 v0.3 记录；当时 m3-11/13 中间帧实际为桌面（`DeformEffect` 未绘制且截图延迟），已在 v1.4 更正为 `Clutter.ShaderEffect` 并补齐真实中间帧。
  - 包检查：`tests/system-shell-package/verify-install.sh` 校验新 schema 文件存在、metadata `settings-schema`、`minimize-effect` 默认 `'genie'` 且范围含 `genie/scale/suck`（全部 PASS，日志 `shell-package-verify-0.7.0.log`）。
- **v1.6 Suck 优化目标机无头实测（2026-12-20，Ubuntu 26.04.1 / GNOME Shell 50.1 / 1280×800 私有 D-Bus）**：
  - 运行方式：将当前 v1.6 源码部署到测试会话的 `TESTHOME/.local/share/gnome-shell/extensions/macos-magic-lamp@macos-ui.local/`（GNOME Shell 启动日志确认加载该用户扩展目录并跳过 `/usr/share/gnome-shell/extensions` 的旧 0.10.0 系统副本）；`/usr/share/glib-2.0/schemas` 的已安装 schema 未变（`minimize-effect` enum 默认 `genie`）。**系统包安装文件尚未替换为最终源码（需 root 重新打包安装）**。
  - `tests/magic-lamp/verify-effects.sh`（日志 `magic-lamp-verify.log`）：**155 PASS / 0 FAIL — MAGIC-LAMP VERIFY: ALL PASS**。测试窗口实测 750×570（基线 x=265, y=131）。关键证据：
    - baseline：`scaleX/scaleY=1`、`opacity=255`、`hasEffect=false`、`minimized=False`、`visible=True`；
    - **genie**：最小化中段 `effectKind=genie`、`effectClass=Clutter_ShaderEffect`、`progress=0.5218`、`quadWidth=834`/`quadHeight=657`（窗口 750×570，`<1280`/`<800`）；还原中段 `progress=0.3754`、quad 834×657；完成后 `minimized=True/visible=False`（最小化）与 `minimized=False/visible=True/scale=1/opacity=255/x,y` 还原（还原）；
    - **scale**：最小化中段 `hasEffect=false`、`scaleX=0.5054`、`opacity=120`；还原中段 `scaleX=0.7774`、`opacity=194`；结束后 baseline/位置/可见性还原；
    - **suck**：最小化中段 `effectKind=suck`、`effectClass=Clutter_ShaderEffect`、`progress=0.4955`、`quadWidth=766`/`quadHeight=669`；还原中段 `progress=0.4032`、quad 766×669；结束后 baseline/位置/可见性还原；
    - **中断（Suck 最小化 80ms 后还原）**：中断前 `hasEffect=true/effectKind=suck/progress=0.4180/minimized=True`，调用还原后 80ms `hasEffect=true/effectKind=suck/progress=0.4650`，结束后无 effect、`scale=1`、`opacity=255`、`minimized=False`、`visible=True`、`x=265,y=131` 还原；
    - **reduced-motion='reduce'**：genie/scale/suck 三模式最小化/还原均 `hasEffect=false`、`scaleX/scaleY=1`、`opacity=255`；
    - **enable-animations=false**：genie/scale/suck 三模式最小化/还原均 `hasEffect=false`、`scaleX/scaleY=1`、`opacity=255`。
  - `tests/magic-lamp/capture-effects.sh` 重拍并在 `Features/assets/FEAT-2026-12-18-008/` 更新：`m5-genie-min/unmin.png`、`m5-scale-min/unmin.png`、`m5-suck-min/unmin.png`、`m5-restored.png`、`contact-minimize-effects.png`。新 Suck 帧显示集中于图标附近的扭转/收束，窗口底边不再被屏幕下缘裁切；旧 v1.4 帧与日志归档到 `v14-history/`。
  - 源码/测试更新明细（v1.6，`macos-ui-shell 0.10.0`）：`SUCK_SHADER` 重写（0.55×`targetR` 集中扭转、径向拉伸与 `e²` 加速收缩、`1-0.6·smoothstep(0.15,0.7,e)` 竖向压扁且目标中心以下 `e 0→0.15` 渐入额外 `0.5×`、`e 0.82–1` 淡出、含 `ky` 补偿的屏幕空间约 1.5px 羽化、`progress=0` 精确恒等、向量旋转去掉 `atan`、`targetR` 替代 `targetW/H`）；Genie 羽化边距计入 quad 且 `progress=0` 精确恒等；`Clutter.Timeline` 替代 16ms `GLib.timeout_add`；quad 紧致化（Genie 窗口∪图标 + 水平羽化边距；Suck `_suckQuad()` 12×12×49 采样 +8px）；复用 `GObject.Value`；统一坐标基准与 Scale 位置还原；中断队列化、活动动画先收尾、保留原生跳过条件、`kill-window-effects` 清理、异常安全转发与原型安全模式判断。测试新增 quad 上下界、`scaleY`/位置/`visible`/`minimized` 还原、中断前置/后置活跃断言、`enable-animations=false` 三模式；harness 修复 `minimized` 并新增 `visible/width/height/quadWidth/quadHeight`。
  - 非目标机辅助检查：`node --input-type=module --check` 扩展/harness 语法通过、`bash -n verify-effects.sh` 通过；`Features/assets/FEAT-2026-12-18-008/v16-suck-preview/suck-v16-preview-render.mjs` 离线合成帧 `v16-suck-preview-e25/38/55/72/85/92.png`：轮廓不超出 1280×800 屏幕、`e=0` 恒等误差 0.000000px（含窗口越过图标中心）、Suck 紧致 quad `x=282,y=148,w=716,h=644`；另以离线前向映射检查 1080p/1440p 较大窗口中心以下额外 0.5× 压缩后不超出屏幕底边；仅合成/离线计算，**不替代目标机证据**。
  - 包检查：`tests/system-shell-package/verify-install.sh` 本次未重跑（schema 未改动；仍需 root 安装最终 `macos-ui-shell` 包后复验；历史日志 `shell-package-verify-0.7.0.log`）。
  - 已知边界（v1.6）：目标机 750×570 窗口全程不触碰底边；极端贴底且接近显示器大小的窗口（离线估算如 1440p 的 2200×1250、4K 的 3200×1800）末段仍可能超出屏幕底边约 9–30px，中心以下额外 0.5× 压缩已显著缓解，后续如需严格保证可按显示器底边余量自适应加强压缩。
- **仍未验证 / 状态保持 `implemented`（不置 `verified`）**：
  - AC-2 的快捷键/Alt+F9、Dock 点击还原、模态对话框原生动画的逐一实测；
  - AC-3 连续快速最小化多窗口、最小化中途还原/关闭、Overview 打开时最小化、跨显示器最小化中断/并发；
  - AC-5/AC-9 真实桌面 GPU 录屏、200% 缩放/高对比度、CPU/帧时间（当前仅无头 llvmpipe 截图与状态采样；紧致 quad 后的 shader 开销与 `Clutter.Timeline` 帧同步待目标机量测）；
  - AC-6 禁用扩展/卸载后恢复原生动画与无残留 actor 的自动断言；
  - 真实 Ubuntu Dock 下 `get_icon_geometry()` 目标位置与图标真实渲染（无头环境走 48px 槽位回退，截图验证的是回退目标）；
  - 最终 `macos-ui-shell` 系统包的 root 重新安装/卸载回滚与 `tests/system-shell-package/verify-install.sh` 复验。
- 验证人 / 日期：2026-12-19（v1.4 无头会话 + 状态采样 + 中间帧截图）；2026-12-20 v1.6 目标机无头会话 `verify-effects.sh` 155 PASS、`capture-effects.sh` 新 `m5-*` 截图；AC-1/AC-4/AC-7/AC-8 通过并勾选，其余 AC 待补，状态保持 `implemented`。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；动画规范与验收标准起草；ADR 闸门判定为需要 ADR（`pending`）；等待范围确认后建 ADR |
| 2026-12-18 | proposed → accepted | ADR 草案获接受并落入 `ADR/v0.1/ADR-0002-magic-lamp-minimize-extension-monkeypatch.md`；`adr_decision: linked`、`adr_refs: [ADR-0002]`；开始实现 |
| 2026-12-18 | accepted → implemented（ADR-0002 落地） | 新增 `macos-magic-lamp@macos-ui.local`；`WindowState` 采样证实 DeformEffect 生效（progress 0.65/0.30）并完成状态回调；reduced-motion 下单次采样为即时完成（hasEffect=false, scale=1）；无扩展错误；中间帧录屏、对话框/中断/缩放等 AC 待补 |
| 2026-12-19 | implemented（v1.4 范围扩展：三效果 + ShaderEffect） | 用户要求加入 Scale/Suck 效果；新增 schema `minimize-effect=genie|scale|suck`；排查发现 `Clutter.DeformEffect` 在 Shell 50/Clutter 18 不绘制（no-op 亦空白），改用 `Clutter.ShaderEffect` fragment shader（Genie/Suck）+ actor 缩放淡出（Scale）；新增 ADR-0005/v1.0 基线替代 ADR-0002；`tests/magic-lamp/verify-effects.sh` 69 PASS；`capture-effects.sh` 取得 `m5-*` 中间帧；AC-7/AC-8 通过，真机录屏/性能/并发中断仍待补，保持 implemented |
| 2026-12-20 | implemented（v1.6 Suck 优化，待目标机复验） | 用户要求优化 Suck 最小化动效：`SUCK_SHADER` 集中旋涡扭转 + 径向拉伸 + 竖向压扁（中心以下渐入额外 0.5×防出屏）+ 末端淡出 + 屏幕空间羽化（含 ky）/向量旋转；`progress=0` 精确恒等（Suck/Genie）；`Clutter.Timeline` 帧同步、紧致 quad（Genie 羽化边距；Suck `_suckQuad()` 12×12×49 采样 +8px）、复用 GValue、统一坐标基准与 Scale 位置还原、中断重入队列与完成兜底、保留原生跳过条件、`kill-window-effects` 清理与异常安全；`verify-effects.sh` 新增 quad 上下界/位置/visible/minimized/中断断言与 enable-animations=false 三模式，harness `WindowState` 修复 `minimized` 并新增 `visible/width/height/quadWidth/quadHeight`；更新 DESIGN.md v1.6（现基线 v1.7 保留 v1.6 记录）、changelog 0.10.0、metadata version 3；AC-1/AC-4/AC-7/AC-8 暂取消勾选待目标机重跑，ADR-0005 边界不变，状态 implemented |
| 2026-12-20 | implemented（v1.6 目标机无头复验部分通过） | 目标机 Ubuntu 26.04.1 / GNOME Shell 50.1 无头会话（1280×800）部署 v1.6 源码到 TESTHOME 用户扩展目录运行：`tests/magic-lamp/verify-effects.sh` **155 PASS / 0 FAIL**（紧致 quad Genie 834×657、Suck 766×669 < 显示器；Suck 中断前后 effect 活跃并恢复；三模式 reduced-motion / enable-animations=false 全绕过）；`capture-effects.sh` 重拍 7 张 `m5-*` 与 `contact-minimize-effects.png`，Suck 中间帧无底边裁切；v1.4 旧帧/日志归档 `v14-history/`；AC-1/AC-4/AC-7/AC-8 勾选；系统 `/usr/share` 安装副本仍为旧 0.10.0 快照（需 root 重装最终包），AC-2/3/5/6/9 仍待补，状态保持 implemented |
