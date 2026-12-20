---
id: ADR-0001
type: adr
title: "全局菜单栏采用 Shell 扩展读取 org.gtk.Menus，不合成假菜单"
status: superseded
version: v0.1
date: 2026-12-18
updated: 2026-12-20
triggers: [FEAT-2026-12-18-007]
supersedes: []
superseded_by: ADR-0007
revisit_after: 2027-06-18
review_when:
  - "升级到 GNOME 51 / 52 时"
  - "GNOME Shell 或 GTK 改变 org.gtk.Menus / org.gtk.Actions 导出或消费方式时"
  - "上游原生提供全局菜单栏时"
---

# ADR-0001: 全局菜单栏采用 Shell 扩展读取 org.gtk.Menus，不合成假菜单

> **一句话结论**：为了让 FEAT-2026-12-18-007 在 Ubuntu 26.04（GNOME 50.1）成立，我们在 Shell 扩展内用 Gio D-Bus 代理读取聚焦 GTK 应用导出的 `org.gtk.Menus`/`org.gtk.Actions` 并在顶栏渲染；边界是只读真实导出、不引入独立守护进程、不为不导出的应用合成假菜单；代价是工具包覆盖有限且依赖应用导出语义；当上游原生支持或导出接口变化时重审/移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-18-007](../../Features/FEAT-2026-12-18-007-global-menu-bar.md)：要求在顶栏左侧显示聚焦应用的菜单，复用真实导出的菜单，不合成假菜单。

## 2. 背景与约束（Context）

- 目标基线：Ubuntu 26.04 LTS / GNOME Shell 50.1（Wayland-only）。
- 上游限制：GNOME Shell 48–51 不消费 `org.gtk.Menus`；GTK3/GTK4 应用仍会在 D-Bus 导出 `/menus/menubar` 等菜单模型与 `org.gtk.Actions`，但 libadwaita/headerbar、Qt、Electron、Firefox/Chromium 等通常不导出可用菜单栏。
- 为什么配置/扩展原生路径不足：GSettings 与主题无法读取应用菜单；上游没有公开的“把应用菜单放到顶栏”扩展点，只能在扩展里自行对接 D-Bus 菜单协议。
- 约束：不修改 gnome-shell/GTK/应用；不伪造菜单；不因应用 D-Bus 慢响应阻塞 Shell UI；支持键盘操作与无障碍名称。

## 3. 决策（Decision）

- **决定做什么**：新增系统扩展 `macos-global-menu@macos-ui.local`（随 `macos-ui-shell` 包安装，依赖 FEAT-2026-12-18-005 的顶栏左应用区），在扩展进程内通过 `Gio.DBusProxy` 连接会话总线的聚焦应用，读取 `org.gtk.Menus`（menubar 对象路径）与 `org.gtk.Actions`，在顶栏渲染顶级菜单并在点击时打开下拉；激活项通过 `org.gtk.Actions` 调用对应 action。对不导出菜单的应用只保留应用名占位，不显示菜单。
- **落点层级**：`GNOME Shell`（扩展；不改上游源码，不打补丁）
- **对外可观察行为**：聚焦导出 menubar 的 GTK 应用时顶栏左应用名右侧出现真实菜单标题；点击展开下拉、键盘可导航并触发动作；无导出应用仅显示应用名；应用切换/退出时菜单即时更新。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-shell/src/extensions/macos-global-menu@macos-ui.local/`（新增扩展源码、样式、metadata）；`packaging/macos-ui-shell` 打包清单与默认启用 override；`tests/` 下对应测试 |
| 明确不修改、不承诺的部分 | 不修改 gnome-shell / mutter / GTK 源码或包；不修改应用；不承诺 Qt、Electron、Firefox/Chromium、libadwaita/headerbar 应用显示菜单；不合成假菜单；不保证应用私有菜单导出完整 |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | 扩展 API（`Extension`）、`Main.panel.addToStatusArea`、`Shell.WindowTracker` 的 `notify::focus-app`、D-Bus `org.gtk.Menus` / `org.gtk.Actions`（公开应用协议） |
| 补丁规模与侵入性 | 小（纯扩展，无上游补丁） |
| 与上游最可能冲突的位置 | GNOME Shell 51+ 面板/菜单内部结构、扩展 API 变化；GTK 对 `org.gtk.Menus` / `org.gtk.Actions` 导出细节变化 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：无（GNOME 上游未计划全局菜单栏）。
- **可删除本改动的前提（满足任一）**：
  - 上游 GNOME Shell 原生提供全局菜单栏/应用菜单消费，并进入目标 Ubuntu 版本；
  - 目标 GTK/Portal 标准不再提供 `org.gtk.Menus`/`org.gtk.Actions`，或改用新接口使本扩展无法工作；
  - 触发源 FEAT-2026-12-18-007 被废弃。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-18）
- **提前触发复审的条件**：升级到 GNOME 51/52；GNOME Shell 面板/扩展 API 变更；GTK 菜单导出接口变更；出现安全或无障碍问题
- **移除时要同步回滚的测试 / 配置 / 文档**：移除扩展目录与 `99-macos-ui-shell.gschema.override` 中的 uuid、删除 `tests/` 下对应检查、在 FEAT-007 记录结论

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：无上游补丁 rebase；但每个 GNOME 大版本需重测扩展与面板结构（Ubuntu 26.10 / GNOME 51 需 `"51"` 构建）。
- **行为漂移 / 兼容风险**：绝大多数现代应用（libadwaita/Qt/Electron）不导出菜单，功能覆盖面天然有限；应用导出菜单若异步变化，需正确刷新；D-Bus 超时需降级不显示菜单。
- **性能 / 安全 / 无障碍影响**：扩展运行在 Shell 进程内，D-Bus 调用需设超时避免阻塞；菜单条/菜单项必须提供可访问角色与名称；不引入额外特权进程。
- **测试与维护成本**：需要候选测试应用（GTK3/GTK4 导出 menubar）与键盘/读屏用例；每次 GNOME 升级复测。
- **不做的代价**：无法在顶栏提供菜单栏齐整的 macOS 风格布局，FEAT-007 无法实现。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 上游原生 / 上游补丁 | GNOME 上游无此计划；打进 gnome-shell 包补丁成本高、SRU 需持续重基 | 上游合入全局菜单支持或明确接收下游补丁 |
| GNOME 扩展内 D-Bus 读取（本决策） | — | 若 Shell 进程内 D-Bus 代理被证实阻塞 UI 或 GJS API 不可用，改为独立伴侣进程（新 ADR 替代） |
| 独立伴侣守护进程 + 扩展 | 多一个常驻进程、打包与用户会话依赖更复杂；当前无必须证据 | 扩展内代理无法满足稳定性/超时要求时 |
| 合成假菜单（文件/编辑占位） | 误导用户，无法真实映射应用动作；明确列入 FEAT-007 非目标 | 不做 |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：能以低侵入方式为真实导出菜单的 GTK 应用提供顶栏菜单；边界清晰、可独立卸载。
- **负面结果 / 已接受的取舍**：覆盖应用有限；不导出菜单的应用没有全局菜单；行为受应用导出内容约束。
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归测试：`tests/system-shell-package/verify-install.sh`（包/启用检查）与 `tests/window-controls/` 下的菜单验证脚本
  - 功能验收：见 FEAT-2026-12-18-007 的 AC-1..AC-6

## 9. 版本与来源

- 首次进入基线：[v0.1 基线清单](./README.md)
- 替代旧 ADR：`无`
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
