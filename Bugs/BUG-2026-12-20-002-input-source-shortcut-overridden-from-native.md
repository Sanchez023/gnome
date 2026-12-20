---
id: BUG-2026-12-20-002
type: bug
title: "输入源切换默认快捷键被改为 Ctrl+Space，破坏 GNOME/Ubuntu 原生 Super+Space"
status: fixed
severity: S3
area: "其它"
created: 2026-12-20
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
environment: "Ubuntu 26.04 LTS / GNOME Shell 50.1；macos-ui-defaults 0.3.0–0.4.0"
related_tests: ["tests/system-defaults/verify-install.sh", "tests/system-shell-package/verify-install.sh"]
commits: []
regression_of: null
duplicate_of: null
---

# BUG-2026-12-20-002: 输入源切换默认快捷键被改为 Ctrl+Space

## 1. 失败场景

- **前置条件**：目标机安装 `macos-ui-defaults 0.3.0`–`0.4.0` 与 `macos-ui-shell`（Spotlight 扩展）。
- **触发步骤**：
  1. 安装 `macos-ui-defaults` 后登录 Ubuntu 会话。
  2. 按 GNOME/Ubuntu 用户原有的输入源切换快捷键 `<Super>Space`（或 `<Shift><Super>Space`）。
- **预期结果**：按项目原则“只提供 macOS 风格，但优先 Ubuntu 原生设计”，输入源切换应保持 GNOME/Ubuntu 原生 `Super+Space` / `Shift+Super+Space`，不改变既有使用习惯。
- **实际结果**：`99-macos-ui.gschema.override` 把 `switch-input-source` 覆盖为 `['<Ctrl>space', 'XF86Keyboard']`、`switch-input-source-backward` 覆盖为 `['<Shift><Ctrl>space', '<Shift>XF86Keyboard']`，`Super+Space` 被 Spotlight 启动器占用；习惯原生快捷键的用户按 `Super+Space` 不再切换输入源。
- **复现频率 / 影响范围**：`总是`；所有安装 `macos-ui-defaults 0.3.0+` 并使用输入源切换的用户。
- **严重度理由**：`S3`：局部影响且有绕过（可用 `Ctrl+Space` 或设置中改回），但改变了 Ubuntu/GNOME 原生默认交互。

## 2. 环境

| 项 | 值 |
|---|---|
| GNOME / Shell / Mutter 版本 | GNOME Shell 50.1 / Mutter 50 |
| 发行版 / 内核 | Ubuntu 26.04.1 LTS（resolute） |
| 会话类型 | `Wayland`（Ubuntu 26.04 Wayland-only） |
| 显示 / 缩放 / GPU | 无头验证会话（配置层核对） |
| 扩展或本地补丁 | `macos-ui-defaults`（GSettings 默认值包）、`macos-ui-shell`（`macos-spotlight@macos-ui.local`） |

## 3. 最小复现

1. 对比默认值与覆盖值：

```sh
gsettings get org.gnome.desktop.wm.keybindings switch-input-source
gsettings get org.gnome.desktop.wm.keybindings switch-input-source-backward
```

- 失败值关键行（macos-ui-defaults 0.3.0–0.4.0）：

```text
switch-input-source          ['<Ctrl>space', 'XF86Keyboard']     # GNOME/Ubuntu 原生: ['<Super>space', 'XF86Keyboard']
switch-input-source-backward ['<Shift><Ctrl>space', ...]        # GNOME/Ubuntu 原生: ['<Shift><Super>space', ...]
toggle-spotlight             ['<Super>space']                   # 占用原生输入源切换组合
```

## 4. 定位与范围

- 失败位置（组件 / 文件 / 符号）：`packaging/macos-ui-defaults/src/99-macos-ui.gschema.override` 的 `[org.gnome.desktop.wm.keybindings]` / `:ubuntu` 分组 `switch-input-source`、`switch-input-source-backward`；`packaging/macos-ui-shell/src/schemas/org.gnome.shell.extensions.macos-spotlight.gschema.xml` 的 `toggle-spotlight` 默认值。
- 相关上游 issue / MR（如有）：无；GNOME 原生由 `org.gnome.desktop.wm.keybindings` 提供。
- 根因摘要：为让 Spotlight 使用 `Super+Space`，覆盖了 GNOME 原生输入源切换绑定，违背“优先 Ubuntu 原生设计”的原则。

## 5. 关联测试

| 测试 | 位置 | 覆盖的失败点 | 结果 |
|---|---|---|---|
| 回归测试 | `tests/system-defaults/verify-install.sh`（M3 节） | 断言 `switch-input-source` 含原生 `<Super>space` 与 `XF86Keyboard`、不含 `<Ctrl>space`；`switch-input-source-backward` 含原生 `Super+space`/`<Shift>`、不含 `<Ctrl>space` | `待运行`（目标机复验待补） |
| 回归测试 | `tests/system-shell-package/verify-install.sh`（schema / defaults 节） | 断言 `toggle-spotlight` 默认 `'<Super>slash'` 且不占用 `Super+space` | `待运行`（目标机复验待补） |

- 若无法自动化：真实按键触发输入源切换/呼出 Spotlight 需目标机键盘手工验证；默认值已由 gsettings 断言覆盖。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR（仅 `linked` 时保留）：无
- 若 `no_adr`，一句话理由（为什么不需要长期决策记录）：仅移除 GSettings 默认覆盖并调整扩展 schema 默认快捷键，不修改 Shell/Mutter 源码、不引入补丁或长期边界。

## 7. 修复与验证

- 修复摘要：`99-macos-ui.gschema.override` 删除 `switch-input-source` / `switch-input-source-backward` 覆盖（恢复 GNOME 原生 `Super+Space` / `Shift+Super+Space`）；`org.gnome.shell.extensions.macos-spotlight` 的 `toggle-spotlight` 默认值改为 `['<Super>slash']`；两个 verify 脚本断言更新；`macos-ui-defaults` 升至 `0.5.0`、`macos-ui-shell` 升至 `0.8.0`。
- 验证命令与结果：

```text
# 目标机安装 macos-ui-defaults 0.5.0 + macos-ui-shell 0.8.0 后执行（尚未运行）
sudo sh tests/system-defaults/verify-install.sh
sudo sh tests/system-shell-package/verify-install.sh
期望：switch-input-source uses native <Super>space / spotlight toggle keybinding default <Super>slash
```

- 修复前 / 修复后对比（日志、行为或截图路径）：修复前见 `Features/assets/FEAT-2026-12-18-006/host-m3-verify.log`（`input-source=['<Ctrl>space', 'XF86Keyboard']`、`spotlight-key=['<Super>space']`）；修复后目标机日志待补充到 `Features/assets/`。
- 验证人 / 日期：2026-12-20 源码、schema 与测试已改；目标机复验待补，状态保持 `fixed` 不置 `verified`。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → open | 创建；确认 0.3.0 起 `switch-input-source` 覆盖与 `toggle-spotlight=['<Super>space']` 占用 GNOME 原生输入源切换键 |
| 2026-12-20 | open → fixed | 移除输入源覆盖、Spotlight 改为 `Super+slash`，更新两处 verify 脚本与 FEAT-2026-12-18-003/006、changelog（defaults 0.5.0 / shell 0.8.0）；目标机复验待运行 |
