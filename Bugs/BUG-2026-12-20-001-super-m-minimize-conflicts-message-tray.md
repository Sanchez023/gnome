---
id: BUG-2026-12-20-001
type: bug
title: "<Super>m 同时绑定最小化窗口与通知列表开关"
status: fixed
severity: S3
area: "其它"
created: 2026-12-20
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
environment: "Ubuntu 26.04 LTS / GNOME Shell 50.1；macos-ui-defaults 0.2.0–0.4.0"
related_tests: ["tests/system-defaults/verify-install.sh"]
commits: []
regression_of: null
duplicate_of: null
---

# BUG-2026-12-20-001: `<Super>m` 同时绑定最小化窗口与通知列表开关

## 1. 失败场景

- **前置条件**：目标机安装 `macos-ui-defaults 0.2.0` 及以上版本（含 0.4.0），系统使用 GNOME Shell 50.1 默认 `org.gnome.shell.keybindings`。
- **触发步骤**：
  1. 安装 `macos-ui-defaults`。
  2. 按 `<Super>m`。
- **预期结果**：`<Super>m` 只触发一个动作；按“macOS 风格但优先 Ubuntu 原生设计”原则，`<Super>m` 应保持 GNOME 默认的通知列表开关，最小化沿用 Ubuntu 默认 `<Super>h`。
- **实际结果**：`org.gnome.desktop.wm.keybindings minimize` 被覆写为 `['<Super>h', '<Super>m']`，与 GNOME Shell 默认 `org.gnome.shell.keybindings toggle-message-tray` = `['<Super>v', '<Super>m']` 共用 `<Super>m`；同一组合键对应两个不同功能（最小化窗口、开关通知列表），存在抢占/双触发风险且破坏 Ubuntu 既有使用习惯。
- **复现频率 / 影响范围**：`总是`；所有安装 `macos-ui-defaults` 且未显式自定义快捷键的用户。
- **严重度理由**：`S3`：局部影响且有绕过（`<Super>h` 仍可最小化，`<Super>v` 可开关通知列表），但违反 FEAT-2026-12-18-003 “不设置与 GNOME 保留/系统级组合冲突的键”的约束。

## 2. 环境

| 项 | 值 |
|---|---|
| GNOME / Shell / Mutter 版本 | GNOME Shell 50.1 / Mutter 50 |
| 发行版 / 内核 | Ubuntu 26.04.1 LTS（resolute） |
| 会话类型 | `Wayland`（Ubuntu 26.04 Wayland-only） |
| 显示 / 缩放 / GPU | 无头验证会话（配置层核对） |
| 扩展或本地补丁 | `macos-ui-defaults`（GSettings 默认值包，无补丁） |

## 3. 最小复现

1. 确认两个 schema 对 `<Super>m` 的声明：

```sh
gsettings get org.gnome.desktop.wm.keybindings minimize
gsettings get org.gnome.shell.keybindings toggle-message-tray
```

- 失败日志/值关键行（来自打包 schema 与目标机历史实录）：

```text
org.gnome.desktop.wm.keybindings minimize (0.2.0 覆盖值): ['<Super>h', '<Super>m']
org.gnome.shell.keybindings toggle-message-tray (GNOME Shell 50 默认): ["<Super>v", "<Super>m"]
```

## 4. 定位与范围

- 失败位置（组件 / 文件 / 符号）：`packaging/macos-ui-defaults/src/99-macos-ui.gschema.override` 的 `[org.gnome.desktop.wm.keybindings]` 与 `[org.gnome.desktop.wm.keybindings:ubuntu]` 分组 `minimize` 键；对照 `.research/debs/gsc_x/usr/share/glib-2.0/schemas/org.gnome.shell.gschema.xml` 中 `toggle-message-tray` 默认值。
- 相关上游 issue / MR（如有）：无；`org.gnome.shell.keybindings toggle-message-tray` 默认包含 `<Super>v` 与 `<Super>m`。
- 根因摘要：为本 Feature 新增 macOS 风格 `Super+M` 最小化时，未核对 GNOME Shell 已有 `<Super>m` 系统级绑定。

## 5. 关联测试

| 测试 | 位置 | 覆盖的失败点 | 结果 |
|---|---|---|---|
| 回归测试 | `tests/system-defaults/verify-install.sh`（M2 快捷键节） | 断言 `minimize` 包含 `<Super>h` 且不包含 `<Super>m`（全局段与 `:ubuntu` 段） | `待运行`（开发环境无目标机 gsettings；需在目标机安装 0.5.0 后运行） |

- 若无法自动化：快捷键实际按键触发仍需真机手工验证，但默认值冲突已由 gsettings 断言覆盖。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR（仅 `linked` 时保留）：无
- 若 `no_adr`，一句话理由（为什么不需要长期决策记录）：仅删除 `99-macos-ui.gschema.override` 中一个冲突的 GSettings 默认绑定，不改 Shell/Mutter 源码、不引入补丁或新的长期边界。

## 7. 修复与验证

- 修复摘要：`minimize` 从 `['<Super>h', '<Super>m']` 改为 `['<Super>h']`（全局段与 `:ubuntu` 段）；`verify-install.sh` 增加“包含 `<Super>h`、不得包含 `<Super>m`”断言；`macos-ui-defaults` 版本升至 `0.5.0`；FEAT-2026-12-18-003 规范同步为优先 Ubuntu 原生设计。
- 验证命令与结果：

```text
# 目标机安装 0.5.0 后执行（尚未运行；本工作区为 Windows 文档/源码环境，无 gsettings）
sudo sh tests/system-defaults/verify-install.sh
期望：minimize includes <Super>h (['<Super>h']) / minimize does not claim <Super>m
```

- 修复前 / 修复后对比（日志、行为或截图路径）：修复前见 `Features/assets/FEAT-2026-12-18-003/host-keybindings.txt`（`minimize ['<Super>h', '<Super>m']`）；修复后目标机日志待补充到 `Features/assets/`。
- 验证人 / 日期：2026-12-20 源码与测试已改；目标机安装 0.5.0 后的 `verify-install.sh` 运行结果待补，状态保持 `fixed` 不置 `verified`。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → open | 创建；由 `org.gnome.shell.gschema.xml:207-208` 与 `99-macos-ui.gschema.override:20` 确认 `<Super>m` 双绑定 |
| 2026-12-20 | open → fixed | 移除 `minimize` 中的 `<Super>m`（仅保留 `<Super>h`），更新 `verify-install.sh` 与 FEAT-2026-12-18-003、changelog 0.5.0；目标机复验待运行 |
