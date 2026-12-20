---
id: ADR-0002
type: adr
title: "魔术灯最小化以 Shell 扩展 monkeypatch 实现，不打 Shell 包补丁"
status: superseded
version: v0.1
date: 2026-12-18
updated: 2026-12-19
triggers: [FEAT-2026-12-18-008]
supersedes: []
superseded_by: ADR-0005
revisit_after: 2027-06-18
review_when:
  - "升级到 GNOME 51 / 52 时"
  - "GNOME Shell 重构 WindowManager / ShellWM / 动画 API 时"
  - "上游提供原生 genie 效果或稳定动画扩展 API 时"
---

# ADR-0002: 魔术灯最小化以 Shell 扩展 monkeypatch 实现，不打 Shell 包补丁

> **一句话结论**：为了让 FEAT-2026-12-18-008（Genie/魔术灯最小化与还原动画）成立，我们选择在 Shell 扩展内 monkeypatch `Main.wm` / `Main.wm._shellwm` 私有完成信号并用 `Clutter.DeformEffect` 实现变形；边界是仅作用于普通顶层窗口、不改 gnome-shell/mutter 包、遵守动画/减少动画设置；代价是依赖 Shell 私有内部、每个 GNOME 版本需复测；当上游提供原生效果或私有结构重构导致失效时重审/移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-18-008](../../Features/FEAT-2026-12-18-008-magic-lamp-minimize.md)：要求为普通窗口最小化/还原提供可辨识的 macOS Genie 动画，且可逆、不阻塞窗口状态、遵守减少动画。

## 2. 背景与约束（Context）

- 目标基线：Ubuntu 26.04 LTS / GNOME Shell 50.1（Wayland-only）。
- 上游限制：窗口映射/最小化/还原动画写死在 `js/ui/windowManager.js`（`WindowManager._minimizeWindow/_unminimizeWindow`，默认 `EASE_OUT_EXPO`，400 ms），没有 Genie 效果也没有动画曲线配置；GNOME 50 Shell 尚未消费 `org.gnome.desktop.a11y.interface reduced-motion`（51 才加入）。
- 为什么配置/扩展原生路径不足：GSettings 与主题无法改变窗口动画形状；只能通过扩展替换 WindowManager 的动画路径或向下游打补丁。
- 约束：不能破坏最小化语义、焦点、Dock 还原、窗口状态回调（`completed_minimize`/`completed_unminimize` 必须调用）；不能卡住窗口；关闭动画/减少动画时不得播放 Genie；不修改 gnome-shell/mutter 源码或包。

## 3. 决策（Decision）

- **决定做什么**：新增系统扩展 `macos-magic-lamp@macos-ui.local`（由 `macos-ui-shell` 包安装），在扩展中替换 `Main.wm._shouldAnimateActor` 对最小化/还原的处理，拦截 `_shellwm` 的 `completed_minimize`/`completed_unminimize`，连接 `global.window_manager` 的 `minimize`/`unminimize` 信号并附加 `Clutter.DeformEffect` 执行 Genie 收拢/展开，完成后调用原始完成逻辑。扩展自行读取 `org.gnome.desktop.interface enable-animations` 与 `org.gnome.desktop.a11y.interface reduced-motion`，任一要求减少/关闭动画时使用原生默认路径。扩展禁用时恢复原始方法/信号并移除全部效果。
- **落点层级**：`GNOME Shell`（扩展内 monkeypatch 私有内部；不改上游二进制/包）
- **对外可观察行为**：普通窗口最小化/还原播放 Genie 收拢/展开；对话框/弹层保持原生；连续/中断操作不残留 actor 与状态；卸载扩展后恢复原生动画。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-shell/src/extensions/macos-magic-lamp@macos-ui.local/`（新增扩展源码/样式/metadata）；`packaging/macos-ui-shell` 打包清单与默认启用 override；`tests/` 下对应验证脚本 |
| 明确不修改、不承诺的部分 | 不修改 gnome-shell / mutter 源码或包（L2 补丁通道 FEAT-2026-12-18-011 另行决策）；不改变最小化语义/快捷键/窗口焦点/Dock 逻辑；不为对话框/弹窗/通知添加 Genie；不承诺特定 GPU 后端的绝对帧率 |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | 私有：`Main.wm._shouldAnimateActor`、`Main.wm._shellwm`（`completed_minimize`、`completed_unminimize`）；信号：`global.window_manager` `minimize`/`unminimize`；公开：`Clutter.DeformEffect`、`Meta.Window.get_icon_geometry()`、`St.Settings`/`Gio.Settings` |
| 补丁规模与侵入性 | 中（扩展 JS 内替换私有方法；无上游补丁） |
| 与上游最可能冲突的位置 | GNOME Shell 51+ 对 `windowManager.js` 的内部重构（`_init→constructor`、reduced-motion 内建、信号连接方式变化）；Mutter 动画/合成器接口变化 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：无（无原生 genie 计划；上游仅新增 reduced-motion 支持）。
- **可删除本改动的前提（满足任一）**：
  - 上游提供原生 genie/可配置窗口动画扩展 API 并进入目标 Ubuntu 版本；
  - GNOME Shell 51/52 内部重构使 monkeypatch 不再稳定可行且不值得维护（此时若仍需该效果，另立 ADR 评估 L2 补丁或移除）；
  - 触发源 FEAT-2026-12-18-008 被废弃。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-18）
- **提前触发复审的条件**：升级到 GNOME 51/52；`windowManager.js` / ShellWM 信号或字段变化；出现崩溃、残影或无障碍问题
- **移除时要同步回滚的测试 / 配置 / 文档**：移除扩展目录与 override 中的 uuid、移除 `tests/` 动画验证项、在 FEAT-008 记录结论

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：无补丁包重建成本，但每个 GNOME 大版本需验证 monkeypatch 点位（`_shouldAnimateActor`、`_shellwm`、完成信号）。
- **行为漂移 / 兼容风险**：依赖私有内部；若 Shell 改变连接方式（例如构造期 `.bind(this)`）会静默失效或报错，必须做特征检测并回退原生动画；GNOME 51 起内建 reduced-motion 我们的替换效果需继续遵守。
- **性能 / 安全 / 无障碍影响**：DeformEffect 对软件渲染/NVIDIA 可能有 CPU 开销；需在证据中记录参考机性能；关闭/减少动画时不得播放；不引入特权代码。
- **测试与维护成本**：需中断/连续最小化/多窗口/跨屏/关闭动画等用例与录屏；每次 GNOME 升级复测。
- **不做的代价**：无法实现 FEAT-008 的 Genie 动效，系统只有原生缩放淡出动画。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 上游原生 / 上游补丁 | 上游无计划；下游补丁需维护 gnome-shell 包并随每次 SRU 重基（成本见 FEAT-011 通道） | 上游接受补丁或 FEAT-011 补丁通道已建立且效果无法通过扩展稳定实现 |
| GNOME 扩展 monkeypatch（本决策） | 依赖私有 API、有版本断裂风险 | 若被证实无法在目标 GNOME 版本稳定工作，改选补丁通道（需新 ADR 替代）或移除 |
| 独立进程/合成器自定义 | 无法介入 Wayland 窗口合成；不现实 | 不采用 |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：无需改包即可获得 Genie 最小化/还原；可随时禁用卸载回退原生动画。
- **负面结果 / 已接受的取舍**：私有 API 耦合带来的升级重测成本。
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归测试：`tests/system-shell-package/verify-install.sh`（包/启用）+ `tests/window-controls/` 下的最小化/还原/中断/减少动画验证
  - 功能验收：见 FEAT-2026-12-18-008 的 AC-1..AC-6

## 9. 版本与来源

- 首次进入基线：[v0.1 基线清单](./README.md)
- 替代旧 ADR：`无`
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
