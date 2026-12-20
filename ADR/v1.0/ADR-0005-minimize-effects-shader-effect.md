---
id: ADR-0005
type: adr
title: "最小化动效改用 Clutter.ShaderEffect 片段着色器并扩展 Genie/Scale/Suck 模式"
status: accepted
version: v1.0
date: 2026-12-19
updated: 2026-12-19
triggers: [FEAT-2026-12-18-008]
supersedes: [ADR-0002]
superseded_by: null
revisit_after: 2027-06-19
review_when:
  - "升级到 GNOME 51 / 52 时"
  - "GNOME Shell 重构 WindowManager / ShellWM / ClutterEffect API 时"
  - "Clutter.ShaderEffect 或 Cogl 片段着色器语法在 GNOME 目标版本失效时"
  - "上游提供原生最小化效果或稳定窗口动画扩展 API 时"
---

# ADR-0005: 最小化动效改用 Clutter.ShaderEffect 片段着色器并扩展 Genie/Scale/Suck 模式

> **一句话结论**：为了让 FEAT-2026-12-18-008 的 Genie/Scale/Suck 最小化与还原动效真正可见且可切换，保留 ADR-0002 的 Shell 扩展 monkeypatch 边界（不改 gnome-shell/mutter 包），但把不工作的 `Clutter.DeformEffect` 替换为 `Clutter.ShaderEffect` 片段着色器（Genie/Suck）与纯 actor 缩放淡出（Scale）；代价是依赖 Shell 私有完成回调、片段着色器兼容性与短暂全屏 quad 渲染开销，升级 GNOME 51/52 或上游提供原生动画 API 时复审/移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-18-008](../../Features/FEAT-2026-12-18-008-magic-lamp-minimize.md)：要求普通顶层窗口的最小化/还原提供可辨识、可切换的 macOS 风格动效（Genie 魔术灯 / Scale 缩放 / Suck 吮吸），遵守减少动画设置且不阻塞窗口状态。

## 2. 背景与约束（Context）

- 目标基线：Ubuntu 26.04 LTS / GNOME Shell 50.1（Wayland-only）/ Clutter 18 / Cogl 18。
- 上游限制：窗口最小化/还原动画由 `WindowManager._minimizeWindow/_unminimizeWindow` 内部驱动，无原生效果配置；`_shouldAnimateActor` 与 `ShellWM` 完成信号是私有内部接口。
- 实测发现：在 GNOME Shell 50.1 / Clutter 18 中，把 `Clutter.DeformEffect`（含 no-op 子类）挂到 `MetaWindowActor` 或普通 `St.Widget` 上时画面完全不绘制（窗口消失）；标准 `Clutter.DesaturateEffect` 在同一窗口上正常。`Clutter.ShaderEffect`（fragment shader）挂到 `MetaWindowActor` 正常绘制，且可通过 uniform 驱动纹理坐标扭曲。
- 约束：不修改 gnome-shell/mutter 包；不改变最小化/还原语义、焦点、Dock 逻辑；普通顶层窗口适用，对话框/transient/全屏/Overview 打开时走原生路径；关闭动画或 `reduced-motion='reduce'` 时全部效果即时跳过；任意动画中断/销毁不得卡住窗口；不得为测试引入生产服务或常驻进程。

## 3. 决策（Decision）

- **决定做什么**：
  - 保留 ADR-0002 的扩展 monkeypatch：`Main.wm._shouldAnimateActor` 对可处理普通窗口在最小化/还原调用栈中返回 false，替换 `_shellwm.completed_minimize/completed_unminimize` 播放动画后再转发原始完成回调。
  - 新增 GSettings schema `org.gnome.shell.extensions.macos-magic-lamp`，键 `minimize-effect`（enum）：`genie`（默认）、`scale`、`suck`；扩展读取并监听 `changed::minimize-effect`，无效值回退 `genie`。
  - `genie` / `suck`：用 `Clutter.ShaderEffect`（fragment shader）在临时扩大至覆盖窗口/显示器/Dock 目标区域的 actor quad 上绘制变形轮廓与纹理扭曲；进度由 uniform 驱动（16ms tick，ease-out cubic）。Genie 为漏斗收拢/展开，Suck 为以 Dock 目标为中心的半径收缩 + 半径相关旋涡。
  - `scale`：不挂 Clutter 效果，直接用 actor 位置/等比 scale 与 opacity 向 Dock 图标中心收缩/淡出并反向展开。
  - 目标几何优先 `Meta.Window.get_icon_geometry()`；不可用时回退到窗口所在显示器底部居中的 48px Dock 图标槽位。
  - 时长：Genie 380/300ms（最小化/还原），Scale 300/220ms，Suck 400/320ms；`enable-animations=false` 或 `reduced-motion='reduce'` 时直接走原完成回调；shader 创建失败回退 Scale。
- **落点层级**：`GNOME Shell 扩展（L1）`
- **对外可观察行为**：三种效果均可通过 `gsettings set org.gnome.shell.extensions.macos-magic-lamp minimize-effect genie|scale|suck` 切换；最小化/还原播放对应动画并完成窗口状态；减少动画时无特效；禁用/卸载扩展后恢复原生动画。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-shell/src/extensions/macos-magic-lamp@macos-ui.local/{extension.js,metadata.json,stylesheet.css}`；`packaging/macos-ui-shell/src/schemas/org.gnome.shell.extensions.macos-magic-lamp.gschema.xml`；`packaging/macos-ui-shell/debian/{rules,changelog}`；`tests/magic-lamp/`、`tests/window-controls/harness-extension/`（测试增强）、`tests/system-shell-package/`；对应的 Feature/ADR/设计文档与证据 |
| 明确不修改、不承诺的部分 | 不修改 gnome-shell / mutter / Clutter 源码或包；不改变最小化语义/快捷键/焦点/Dock 逻辑；不为对话框/通知/Overview 添加变形；不承诺软件渲染/NVIDIA 等所有 GPU 的帧率，不把未测的性能写成已通过 |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | 私有：`Main.wm._shouldAnimateActor`、`Main.wm._shellwm` 的 `completed_minimize`/`completed_unminimize`；公开：`Clutter.ShaderEffect`（fragment shader、`set_uniform_value`）、`Clutter.Actor` 位置/缩放/透明度、`Meta.Window.get_icon_geometry()`、`Clutter.DeformEffect` 已弃用（不再使用）、`Gio.Settings`/`GObject.Value`；测试专用 harness D-Bus（不随包安装） |
| 补丁规模与侵入性 | 小（单扩展 + 单 schema；无系统包补丁） |
| 与上游最可能冲突的位置 | GNOME 51/52 可能重构 WindowManager/ShellWM 私有方法或 Clutter 渲染/ShaderEffect API；Cogl GLSL 片段着色器语法与 GL/GLES 驱动差异 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：无（GNOME Shell 无原生 Genie/Scale/Suck 最小化效果接口；reduced-motion 支持在 GNOME 51 加入，届时扩展仍自读以兼容 50）。
- **可删除本改动的前提（满足任一）**：
  - 上游合入原生可配置最小化效果或稳定的窗口动画扩展 API 并进入目标 Ubuntu 版本；
  - 触发源 FEAT-2026-12-18-008 被移除/不再要求该能力。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-19）。
- **提前触发复审的条件**：升级 GNOME 51/52；Shell 重构 WindowManager/ShellWM/Clutter Effect；`Clutter.ShaderEffect` 或 Cogl shader 编译失败/出现渲染空白；上游提供原生最小化效果 API。
- **移除时要同步回滚的测试 / 配置 / 文档**：删除扩展与 schema、移除默认启用列表中的 uuid、删除 `tests/magic-lamp/` 与 harness 增量、更新 DESIGN.md/Feature 008/本 ADR 基线清单。

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：每次 GNOME 大版本需复测私有 monkeypatch 路径与 shader 编译；Clutter/Cogl shader 语法或 ShaderEffect uniform API 变化需适配。
- **行为漂移 / 兼容风险**：不同 GPU/软件渲染（llvmpipe）上片段着色器表现与性能可能不同；`ShaderEffect` 在最小化期间把窗口 actor quad 临时扩大到覆盖显示器（shader 内按原窗口坐标还原），极端窗口/多显示器情形需观察裁剪。
- **性能 / 安全 / 无障碍影响**：Genie/Suck 的 220–400ms 全屏四边形片段着色器有 GPU/软件渲染开销，尚未记录真实硬件帧时间；减少动画/关闭动画时不创建效果；无网络/无特权代码；无障碍窗口状态与播报不受影响。
- **测试与维护成本**：`tests/magic-lamp/verify-effects.sh`（69 项状态断言）、`capture-effects.sh` + 快速截图 helper 需在目标机维护；真实桌面录屏、并发中断、200%/高对比度仍待补。
- **不做的代价**：继续使用已证实不渲染的 `Clutter.DeformEffect` 会使最小化动画不可见或窗口消失，直接违背 FEAT-008 的用户价值。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 继续用 `Clutter.DeformEffect` | GNOME Shell 50.1 / Clutter 18 实测不绘制（窗口消失） | Clutter 修复 DeformEffect 在窗口 actor 的绘制后，可评估换回更轻量的网格变形 |
| 上游补丁修改 Mutter/Shell 动画实现 | 需维护 L2 包补丁与发行版 SRU 成本，用户仅要求扩展能力 | 出现长期原生能力缺口且 L2 通道立项（FEAT-011）时 |
| 只保留原生 GNOME 最小化动画 | 没有 Genie/Scale/Suck 的 macOS 风格可切效果 | 上游原生支持并稳定后 |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：在无头 GNOME Shell 50.1 中三种效果均实际可见并可通过 schema 切换；Genie/Suck 为片段着色器扭曲，Scale 为 actor 缩放淡出；减少动画/关闭动画三种模式均即时绕过；动画结束/还原后窗口几何与效果清理干净。
- **负面结果 / 已接受的取舍**：全屏 quad 渲染开销、shader 兼容性风险、扩展仍依赖私有完成回调；Scale 在无 Dock 测试环境的目标位置为底部居中 48px 图标槽位（真实桌面优先使用 `get_icon_geometry`）。
- **验证要求与位置**：
  - 回归测试：`tests/magic-lamp/verify-effects.sh`（详见触发源 FEAT-008 §7 证据 `Features/assets/FEAT-2026-12-18-008/magic-lamp-verify.log`）；`tests/system-shell-package/verify-install.sh` 校验 schema/默认值。
  - 功能验收：`Features/assets/FEAT-2026-12-18-008/m5-{genie,scale,suck}-{min,unmin}.png` 与 `capture-effects.sh`。

## 9. 版本与来源

- 首次进入基线：[v1.0 基线清单](./README.md)
- 替代旧 ADR：[ADR-0002](../v0.1/ADR-0002-magic-lamp-minimize-extension-monkeypatch.md)（旧 ADR frontmatter 已更新为 `superseded`、`superseded_by: ADR-0005`，正文冻结）
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
