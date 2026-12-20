# tests/window-controls — 目标机视觉/工具包证据采集

这些脚本用于在 Ubuntu 26.04（GNOME Shell 50.1，Wayland-only）上采集 FEAT-2026-12-18-001 的视觉与结构证据，均为测试工具，不会被任何包安装。

| 文件 | 用途 |
|---|---|
| `shell-screenshot.py` | 在无头/测试 GNOME 会话中通过 `org.gnome.Shell.Screenshot` 截图（临时占用私有总线上无真实的 `org.gnome.SettingsDaemon.MediaKeys` 名称以通过 Shell 50 的调用者检查；仅测试用） |
| `harness-extension/` | 仅测试用的 Shell 扩展：在私有会话总线上提供 `org.macosui.Harness`，用于注入虚拟指针移动（悬停态截图） |
| `capture-hover.sh` | 无头会话中启动 Text Editor，截图默认/悬停关闭/悬停最小化三态（需系统已安装 `macos-ui-defaults`、`python3`、`gnome-text-editor`） |
| `capture-states.sh` | 采集高对比度（亮/暗）与 2x 文字缩放（2560×1600 虚拟显示器 + `text-scaling-factor=2.0`；Wayland GTK 忽略 `GDK_SCALE`，属替代验证）截图 |
| `capture-toolkits.sh` | 采集 GTK3 CSD、Qt6（Wayland Adwaita 装饰插件）、Chrome（Wayland）窗口截图；需 `python3-gi`、`python3-pyqt6`、`google-chrome` |
| `gtk3-csd-app.py` / `qt6-app.py` | 最小测试窗口（GTK3 HeaderBar CSD，支持 `--width/--height/--title` / PyQt6 QMainWindow）；用于工具包/GTK3 交通灯证据 |
| `capture-gtk3-states.sh` | 隔离运行环境（独立 `XDG_RUNTIME_DIR`/HOME/私有 D-Bus）下采集 GTK3 CSD 亮色 rest/hover/active、双窗 backdrop、暗色 rest 截图并运行像素断言（FEAT-2026-12-20-001；需 Pillow） |
| `verify-gtk3-traffic.py` | `capture-gtk3-states.sh` 的 D-Bus/截图/像素校验器：断言 12px 红黄绿圆点、hover/active 色与字形、backdrop 55% 混合、暗色 rest、左右顺序；输出 `gtk3-verify.json` |
| `gtk4-controls-a11y-check.py` | 在无头会话中创建 GTK4 HeaderBar 窗口并打印 widget 树：`WindowControls` 按钮 `can_focus: False`、`role: button`、symbolic 图标名 |
| `verify-app-menu.sh` | 无头会话验证 FEAT-2026-12-20-003 / ADR-0007 应用名菜单：聚焦不导出菜单的 `gnome-text-editor`，经 harness 点击/键盘（Ctrl+Alt+Tab→Top Bar→Enter）操作顶栏应用名，断言菜单项与无伪造 `File/Edit`、`最大化`→`还原`、`新建窗口`、`窗口` 子菜单切换、`最小化`、`退出`、无窗口空态、键盘 ↓/↑/→/←/Enter/Esc 与焦点高亮，并回归 `menubar-test-app.py` 的全局菜单，同时保存菜单截图（需 `python3-gi`、`gdbus`、`gnome-text-editor`） |
| `verify-app-menu-states.sh` + `app-menu-states.py` | 无头多阶段验证 FEAT-2026-12-20-003 的 AC-4/5/6：AT-SPI 菜单项角色/名称、菜单打开期间关窗后的重建、禁用/启用 `macos-top-bar` 回滚、暗色/高对比度/2x 文本缩放/子菜单/禁用空态截图与弹层几何（需 `python3-gi` + Atspi GI、`gdbus`、`gnome-text-editor`、at-spi2-core） |

## 已知环境限制（影响验收项）

- `gnome-shell --headless --wayland --no-x11` 可稳定启动并截图；启用 XWayland 时 `org.gnome.Shell.Screenshot` 调用超时，未能取得 XWayland/SSD 窗口截图。
- 严格 Snap/Flatpak 应用：服务器未安装 Flatpak；Snap Firefox 在 SSH/无头（无图形 seat）环境下 `dbus-run-session` 内被 snapd 拒绝（`cmd_run.go: user cannot run snap applications`），真实用户总线上以测试 profile 启动时出现 “Profile Missing” 对话框，未取得有效窗口截图；请在有真实桌面会话的环境复核 Firefox 位置。
- 真实 200% UI scale、Orca 实际朗读与 Alt+F4/Alt+F10 行为未在无头环境实测。
- GTK3 测试使用 Yaru 3.24.52 主题；高对比度/非 Yaru 主题与 libhandy 实机应用未在无头环境实测；GTK3 CSS 无法表达组悬停（仅被悬停按钮显示字形），且不读取 `gtk-3.0/gtk-dark.css`。
- 产生的证据图片位于 `Features/assets/FEAT-2026-12-18-001/`。
