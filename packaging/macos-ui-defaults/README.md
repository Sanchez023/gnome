# macos-ui-defaults（L0 系统级默认值包）

实现范围：FEAT-2026-12-18-002（系统级默认值交付包）、FEAT-2026-12-18-001（窗口控制按钮左置与交通灯配色）以及 FEAT-2026-12-20-001（GTK3 CSD 交通灯用户 CSS）。

## 内容

| 路径 | 说明 |
|---|---|
| `src/99-macos-ui.gschema.override` | GSettings 默认值：`org.gnome.desktop.wm.preferences button-layout='close,minimize,maximize:'`（全局段 + `:ubuntu` 段）及现有快捷键/Dock 默认值 |
| `src/macos-ui-tokens.css` | GTK4/libadwaita 窗口控制交通灯 CSS（`windowcontrols > button > image`，用户级受管块 payload） |
| `src/macos-ui-tokens-gtk3.css` | GTK3 CSD HeaderBar 交通灯 CSS（`button.titlebutton:not(.appmenu).close/.minimize/.maximize`、`radial-gradient` 12px 圆点、hover/active/backdrop/字形显隐；独立 payload，不使用 GTK4 属性） |
| `src/macos-ui-user-css` | 管理受管 CSS 块：`~/.config/gtk-4.0/gtk.css` 与 `~/.config/gtk-3.0/gtk.css`（`apply` / `remove` / `status [gtk-4.0\|gtk-3.0]`） |
| `src/macos-ui-user-css.service` | 用户级 systemd unit（登录时执行 `apply`，使既有用户获得/更新两个受管块） |
| `debian/` | debhelper 13 打包（当前 `0.6.0`，`resolute`） |

### 受管区块语义

- 两个目标各自使用相同的 v1 标记：`/* >>> macos-ui-managed-block v1:start >>> */` 与 `/* <<< macos-ui-managed-block v1:end <<< */`；文件内区块外内容原样保留。
- 无目标参数时 `apply|remove|status` 处理 `gtk-4.0` 与 `gtk-3.0` 两者；`status` 每行输出 `gtk-4.0: present|absent|malformed` / `gtk-3.0: ...`，全部 present 才退出 0；非法命令/目标退出 2。
- 区块标记未闭合/重复/错位/游离 END 时，文件保持不变、报错并返回非零；payload 缺失/不可读/为空时仅清理对应目标的受管块（不会影响另一目标）。
- `MACOS_UI_CSS_SRC_GTK4` / `MACOS_UI_CSS_SRC_GTK3` 可覆盖 payload（测试用）；旧 `MACOS_UI_CSS_SRC` 仍作为 GTK4 别名兼容。
- `/etc/skel/.config/gtk-4.0/gtk.css` 与 `/etc/skel/.config/gtk-3.0/gtk.css` 预置新用户的两个受管块；`prerm remove` 会清理所有非 root 用户的两个目标（只清理受管块），处理默认 `~/.config` 以及通过 `runuser` 探测或 `~/.config/environment.d/*.conf` 得到的自定义 `XDG_CONFIG_HOME`（仅在交互式 shell rc 中导出的自定义路径无法探测，默认 `~/.config` 仍会清理）。
- 受管块采用原地替换，块后用户 CSS 保持在其后且级联顺序不变；用户 `gtk.css` 为符号链接时保留链接并更新实际目标文件；已有文件权限保持不变（新文件默认 `0644`）。说明文档安装于 `/usr/share/doc/macos-ui-defaults/README.md`。
- 已登录且 `macos-ui-user-css.service` 处于 active（`RemainAfterExit=yes`）的用户在升级后需重新登录，或手动执行 `systemctl --user restart macos-ui-user-css.service` / `macos-ui-user-css apply`。**GTK3 应用在启动时读取 `~/.config/gtk-3.0/gtk.css`，已在运行的 GTK3 应用需重启后生效。**

## 目标机（Ubuntu 26.04 LTS，GNOME 50.1）构建

```sh
sudo apt install devscripts debhelper dconf-cli libglib2.0-bin
cd packaging/macos-ui-defaults
dpkg-buildpackage -us -uc -b
ls ../macos-ui-defaults_0.6.0_all.deb
```

## 安装与验证

```sh
sudo apt install ./macos-ui-defaults_0.6.0_all.deb
# 新用户登录时自动执行；已有用户可立即手动应用：
/usr/bin/macos-ui-user-css apply
/usr/bin/macos-ui-user-css status
# 应输出 gtk-4.0: present 与 gtk-3.0: present
sudo sh tests/system-defaults/verify-install.sh
sh tests/system-defaults/verify-user-css.sh
# 可选：无头隔离验证 GTK3 交通灯 21 项像素断言（需 Pillow + python3-gi）
bash tests/window-controls/capture-gtk3-states.sh
```

卸载（回滚）：

```sh
sudo apt purge macos-ui-defaults
# prerm 会移除各用户 ~/.config/gtk-4.0/gtk.css 与 ~/.config/gtk-3.0/gtk.css 中的受管块（区块外内容保留）
sudo sh tests/system-defaults/verify-uninstall.sh
```

## 发布系列与发行版升级（do-release-upgrade）

- 本源码树按发行系列构建：26.04（resolute，GNOME 50）当前 `debian/changelog` 目标为 `resolute`；为 26.10（stonking，GNOME 51）构建时把 changelog 的 distribution 改为 `stonking`、递增版本号后在同一源码树执行 `dpkg-buildpackage -us -uc -b`，并重新跑 `tests/system-defaults/verify-install.sh`。本包为纯数据包（无 `gnome-shell` 依赖、无编译产物），系列差异仅在 changelog 与仓库元数据。
- `sudo do-release-upgrade` 会禁用第三方 apt 源（`/etc/apt/sources.list.d/macos-ui.sources` 等会被注释/移除）。升级到新系列后需要：
  1. 在源站发布对应系列（如 `stonking`）的构建；
  2. 重新启用/添加该系列的源；
  3. `sudo apt update && sudo apt install --reinstall macos-ui-defaults`；
  4. 重新登录以触发用户级 `macos-ui-user-css.service` 更新两个受管块。
- PPA / 自建源上传前将 `debian/changelog` distribution 改为目标系列并使用对应版本后缀（例如 `0.6.0~ubuntu26.10.1` 视发布方式而定）。

## 已知边界（与 Feature 规范一致）

- 仅修改 GSettings **默认值**与用户级 CSS，不改 gnome-shell/mutter/gtk/libadwaita/libhandy/Yaru 主题二进制或系统主题文件；不写 `/etc/gtk-4.0/gtk.css`（GTK4 不读该路径）。
- 用户显式在 dconf 设置过的值（如 `button-layout`）优先于本包默认值。
- **GTK4/libadwaita**：不依赖 `GTK_THEME`；用户 CSS 优先级 800 覆盖其内建样式（200）。
- **GTK3 CSD**（FEAT-2026-12-20-001）：覆盖 `GtkHeaderBar`、`Handy.HeaderBar` 与自定义 `.titlebar` 中带 `button.titlebutton` 的 close/minimize/maximize 按钮；保持 Yaru 按钮盒/间距（中心距约 40px，12px 圆点居中，非 24px 间距目标）。GTK3 CSS 限制：无组悬停（仅被悬停按钮显示 ×/−/□）、无 CSS 变量/`:is/:where/:has/@media/!important`/`-gtk-icon-size`；只读 `~/.config/gtk-3.0/gtk.css`（不读 `gtk-dark.css`），暗色内描边仍为 `rgba(0,0,0,0.14)`；高对比度/非 Yaru GTK3 主题样式未单独适配。**GTK3 应用需重启读取新 CSS。**
- **仍不覆盖**：Qt6 Adwaita 装饰插件、Firefox、Chromium/Electron/Steam 自绘标题栏、XWayland/SSD 服务器端装饰、Flatpak/Snap 严格沙盒应用（不读宿主 CSS），以及不带 `button.titlebutton` 类的自绘标题栏；这些应用最多继承系统按钮位置/顺序（`button-layout`），外观按各自工具包。
