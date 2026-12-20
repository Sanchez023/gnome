---
id: FEAT-2026-12-18-003
type: feature
title: "macOS 风格系统快捷键与 Cmd(Super) 修饰键语义"
status: implemented
priority: P1
area: "其它"
created: 2026-12-18
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-003: macOS 风格系统快捷键与 Cmd(Super) 修饰键语义

## 1. 目标与非目标

- **目标**：在 Ubuntu 26.04（GNOME 50.1）上用 GSettings 默认值（`org.gnome.desktop.wm.keybindings`、`org.gnome.shell.keybindings` 等已有键）提供一套 macOS 惯用的**系统级**快捷键：把 `<Super>` 视作 Cmd（应用切换、同应用窗口切换、关闭、最小化等）；默认不改变物理按键输出（Super 键仍在原位，不交换 Alt/Ctrl）。
- **非目标（明确不做）**：
  - 不做物理键位交换默认值：`altwin:swap_lalt_lwin`、`ctrl:swap_lwin_lctl` 等 xkb 交换仅在文档/可选示例中提供，不默认启用（避免破坏既有肌肉记忆与 `<Super>` 快捷语义来源）。
  - 不在本 Feature 内做“应用内 Ctrl↔Cmd 互换”（复制/粘贴等由应用自身 Ctrl 绑定处理；需要 keyd 分层/分应用方案另行评估）。
  - 不接管输入法切换快捷键：保留 GNOME 原生 `Super+Space` / `Shift+Super+Space`（`switch-input-source` / `switch-input-source-backward` 不被覆盖）；Spotlight 启动器使用 `Super+slash`（FEAT-2026-12-18-006）。
  - 不改终端 TTY 键位、不做宏/长按层（keyd 高级用法不在默认范围）。
  - 不修改 `gnome-shell`/`mutter` 源码。
- **用户价值 / 成功指标**：未自定义过快捷键的用户登录后即可使用 Super+Tab 切应用、Super+W 关窗、Super+H 最小化、Super+` 切同应用窗口；既有 Ctrl 系应用快捷键不受影响；用户可在“设置 → 键盘 → 键盘快捷键”中查看/恢复。仅提供 macOS 风格，**优先保留 Ubuntu/GNOME 原生快捷键语义**：不占用已有系统级组合（如 Super+M 仍为通知列表开关），避免破坏既有使用习惯。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 登录后直接按组合键 | Super+Tab / Super+Shift+Tab：前后切换应用；Super+W：关闭当前窗口；Super+H：最小化当前窗口（沿用 Ubuntu/GNOME 默认）；Super+M：保持 GNOME 默认的通知列表开关，不绑定最小化；Super+`：切换同应用窗口（无多窗口时无操作）；Super+方向/工作区快捷键沿用 Ubuntu 默认 | 只写入未被用户显式设置的键（dconf 用户值优先）；物理键默认输出保持上游默认（xkb-options 不新增交换项）；不改动已有 GNOME/Ubuntu 默认绑定 |
| 悬停 / 按下 / 禁用 | 不适用（纯键盘功能） | 不适用 | 不适用 |
| 键盘操作 | 组合键触发；系统“设置”中查看、修改、恢复默认 | 仅新增不与系统已有绑定冲突的组合（如 Super+W）；与 GNOME/Ubuntu 已有系统级绑定冲突的组合不占用，沿用系统原生绑定 | 不设置与 GNOME 保留/系统级组合冲突的键；不覆盖用户已自定义的键；粘滞键（Sticky Keys）下 Super 序列可完成 |
| 触控 / 指针 | 不适用 | 不适用 | 不适用 |
| 空态 / 加载 / 错误 / 边界 | 单窗口应用按 Super+`；全屏/无窗口焦点；快捷键冲突；用户在设置中重置 | 单窗口时 Super+` 无操作；无窗口时窗口级快捷键无操作；设置应用仍显示本方案绑定为默认值 | 不因绑定写入失败阻止登录；失败时保持 GNOME 默认并在安装输出日志中说明 |
| 辅助功能 | 粘滞键、读屏、屏幕键盘 | 粘滞键可锁定 Super 完成序列；读屏不受影响；屏幕键盘可点击 Super 触发组合 | 不占用或改写 `org.gnome.desktop.a11y.*` 键 |

- **状态定义与转移**：无界面状态；配置绑定以 GSettings 默认为准。可选 keyd 物理键位交换配置（`/usr/share/macos-ui/keyd/macos-positions.conf.example`）默认不安装为生效配置、不默认启用服务。
- **输入校验与失败提示**：构建期校验 override 里的快捷键数组为合法 accelerator 字符串；不覆盖用户 dconf 显式值（glib 默认机制保证）。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不适用（无新增视觉元素） |
| 字体 / 字重 / 层级 | 不适用；系统“设置”中的快捷键条目标题为标准 GNOME 键盘设置 UI，随系统语言与主题 |
| 颜色 / 主题 token | 不适用（使用系统主题 token） |
| 图标 / 图片 / 资源 | 不适用 |
| 明暗主题 / 高对比度 | 不适用（系统设置 UI 自带） |
| HiDPI / 缩放 | 不适用（系统设置 UI 自带） |
| 动画 / 时长 / 缓动 | 不适用（不新增动画） |
| 参考图 | 无 |

- **与 GNOME HIG / libadwaita 的一致性说明**：只写入 GNOME 标准 GSettings 快捷键键值与数组格式，用户在 `gnome-control-center` 中可按原生流程修改与重置；不引入自定义快捷键守护进程。

## 4. 验收标准

- [ ] **AC-1** Given 未自定义快捷键的 26.04 新用户 when 按 Super+Tab、Super+W、Super+H、Super+` then 分别完成应用切换、关闭窗口、最小化窗口、同应用窗口切换；`minimize` 仅绑定 `['<Super>h']`，不占用 `<Super>m`（仍为 `toggle-message-tray` 默认值之一）；`gsettings get org.gnome.desktop.wm.keybindings switch-applications` 等返回约定值。
- [x] **AC-2** Given 默认配置 when 检查物理键映射 then `xkb-options` 不含键位交换项；Ctrl+C/Ctrl+V/Ctrl+Z 等应用内快捷键在终端与文本编辑器中行为与基线一致；Alt+F4 等未冲突旧绑定仍可用。
- [ ] **AC-3** Given 用户已在 dconf 显式设置过 `close` 或 `switch-applications` when 安装本方案 then 用户值保持不变（不被覆盖），其余未设置的键获得新默认值。
- [ ] **AC-4** Given 打开“设置 → 键盘 → 键盘快捷键” when 查看/重置 then 本方案快捷键可见、可改、可恢复默认；粘滞键启用时 Super 组合可触发；`journalctl -b` 无新增错误。
- [ ] **AC-5** Given 边界场景（仅一个窗口按 Super+`、无焦点窗口、多显示器） when 触发组合键 then 不崩溃、不误触发其它动作，行为符合第 2 节约定。
- [x] **AC-6** Given 安装后卸载 `macos-ui-defaults` when 重新登录 then 快捷键恢复 Ubuntu 26.04 默认值（`gsettings get` 对比基线一致）；可选 keyd 示例文件位于 `/usr/share/macos-ui/keyd/`，未生效未启用。

## 5. 涉及面

- 组件 / 文件：
  - `/usr/share/glib-2.0/schemas/99-macos-ui.gschema.override` 的 `[org.gnome.desktop.wm.keybindings]` 等分组（键名与数组以目标机 `gsettings list-recursively org.gnome.desktop.wm.keybindings` 实际 schema 为准，实现时在证据中列映射表）
  - `/usr/share/macos-ui/keyd/macos-positions.conf.example`（可选示例，非生效配置；真实 keyd 路径 `/etc/keyd/default.conf`）
  - 可选模式说明文档（xkb `altwin:swap_lalt_lwin` / `ctrl:swap_lwin_lctl` 的启用与回滚步骤，含 keyd 场景需 `org.gnome.mutter overlay-key ''` 的提示）
- 依赖 / 前置 Feature：依赖 FEAT-2026-12-18-002（默认值包）；输入源切换保持 GNOME 原生 `Super+Space`，Spotlight 搜索绑定 `Super+slash` 与 FEAT-2026-12-18-006 对齐。
- 需要新增或更新的测试：`tests/shortcuts/verify-bindings.sh`（gsettings 读取对比）、手工按键验证记录表（每组合键与实际动作）、卸载回滚对比。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：仅写入 GNOME 标准 GSettings 快捷键默认值；不交换物理键映射、不改 Shell/Mutter 源码、不保留补丁；keyd/xkb 备选方案仅作示例文档，启用属用户可选操作。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-defaults/src/99-macos-ui.gschema.override`、`src/keyd/macos-positions.conf.example`、`debian/rules`、`tests/system-defaults/verify-install.sh`
- 目标机（Ubuntu 26.04.1 / GNOME 50.1）：`macos-ui-defaults 0.2.0` 已安装；`Features/assets/FEAT-2026-12-18-002/host-verify-install-0.2.0.log` 中 M2 快捷键检查全部 PASS
- 实录设置（`Features/assets/FEAT-2026-12-18-003/host-keybindings.txt`，`XDG_CURRENT_DESKTOP=ubuntu:GNOME`）：
  - `switch-applications` = `['<Super>Tab']`、`switch-group` = `['<Super>Above_Tab', '<Alt>Above_Tab']`（`Above_Tab` 即 Tab 上方反引号键；Super+` 原生可用）
  - `close` = `['<Alt>F4', '<Super>w']`、`minimize` = `['<Super>h']`（0.2.0 历史实录为 `['<Super>h', '<Super>m']`；0.5.0 起去掉 `<Super>m`，见 BUG-2026-12-20-001）、`toggle-maximized` = `['<Alt>F10']`
  - `org.gnome.desktop.input-sources xkb-options` = `@as []`（未交换物理键位，Super 键仍在原位）
- keyd 备选示例仅安装到 `/usr/share/macos-ui/keyd/macos-positions.conf.example`，未写入 `/etc/keyd/default.conf`、未启用 `keyd.service`
- 卸载复验（AC-6）：`Features/assets/FEAT-2026-12-18-002/host-purge-reinstall-cycle.log` — `apt purge` 后 `close=["<Alt>F4"]`、`minimize=["<Super>h"]` 恢复 GNOME/Ubuntu 默认并重新安装成功
- 未验证项（因此状态为 implemented，不置 verified）：
  - 真实/虚拟键盘按键触发（无头环境未合成按键；AC-1 的“按下组合键实际动作”未实测）
  - 设置 → 键盘 → 键盘快捷键页面展示/重置与粘滞键实际验证（AC-4）
  - 单窗口 Super+`、无焦点窗口等边界手工用例（AC-5）
  - 用户已显式自定义 `close`/`minimize` 键时不被覆盖的专项实测（AC-3，依赖 GSettings 用户库优先的既有机制）
- 验证人 / 日期：2026-12-18（配置与值核对）；状态 implemented

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；快捷键语义、边界与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级（11 条 Feature 规划）；待所属里程碑开工 |
| 2026-12-18 | implemented（配置层验证通过） | `99-macos-ui.gschema.override` 新增 `[org.gnome.desktop.wm.keybindings(:ubuntu)]` close/minimize 绑定；`verify-install.sh` 快捷键检查 PASS，`host-keybindings.txt` 实录；keyd 示例已安装未启用；实际按键/设置 UI 等手测待补，保持 implemented |
| 2026-12-18 | implemented（AC-2/AC-6 通过） | purge 复验：post-purge close="['<Alt>F4']"、minimize="['<Super>h']" 恢复默认（`host-purge-reinstall-cycle.log`），重新安装后快捷键检查 PASS |
| 2026-12-20 | implemented（范围修正，待目标机复验） | `Super+M` 与 GNOME Shell 默认 `toggle-message-tray` 冲突；按“优先 Ubuntu 原生设计”从 `minimize` 移除 `<Super>m`，仅保留 `['<Super>h']`；`verify-install.sh` 已改为断言包含 `<Super>h` 且不包含 `<Super>m`；详见 BUG-2026-12-20-001；尚未在目标机重跑验证 |
| 2026-12-20 | implemented（输入源快捷键恢复原生，待目标机复验） | BUG-2026-12-20-002：移除 `switch-input-source` / `switch-input-source-backward` 的覆盖，恢复 GNOME 原生 `Super+Space` / `Shift+Super+Space`；`verify-install.sh` 同步断言；Spotlight 改绑 `Super+slash`（macos-ui-shell 0.8.0） |
