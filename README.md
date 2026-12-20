<div align="center">

# macOS-style GNOME

**把 macOS 的秩序感，移植到原生 Ubuntu GNOME 50。**

不换桌面环境 · 不魔改上游归档包 · 不伪造系统能力  
从顶栏、Spotlight、交通灯到最小化动效与触控板手势，每一项改动都有设计 token、ADR 决策记录与可复跑的验证证据。

[![Ubuntu](https://img.shields.io/badge/Ubuntu-26.04%20LTS%20(resolute)-E95420?style=flat-square&logo=ubuntu&logoColor=white)](#)
[![GNOME Shell](https://img.shields.io/badge/GNOME%20Shell-50.1-4A86CF?style=flat-square&logo=gnome&logoColor=white)](#)
[![Wayland](https://img.shields.io/badge/Session-Wayland%20only-1F1F1F?style=flat-square&logo=wayland&logoColor=white)](#)
[![GTK](https://img.shields.io/badge/GTK-4.22%20%C2%B7%20libadwaita%201.9-7E57C2?style=flat-square&logo=gtk&logoColor=white)](#)

[![Layers](https://img.shields.io/badge/Layers-L0%20%C2%B7%20L1%20%C2%B7%20L2-0B7285?style=flat-square)](#分层架构)
[![Features](https://img.shields.io/badge/Features-16%20%C2%B7%201%20verified-2ea44f?style=flat-square)](#验证与测试)
[![ADR](https://img.shields.io/badge/ADR-7%20decisions%20%C2%B7%20baseline%20v2.0-6f42c1?style=flat-square)](#文档地图)
[![Tests](https://img.shields.io/badge/Tests-9%20suites-blue?style=flat-square)](#验证与测试)
[![Status](https://img.shields.io/badge/Status-active%20research-2ea44f?style=flat-square)](#验证与测试)
[![Packaging](https://img.shields.io/badge/Packaging-MIT-yellow?style=flat-square)](#许可)

[特性一览](#特性与截图) · [分层架构](#分层架构) · [快速开始](#快速开始) · [文档地图](#文档地图) · [参与贡献](#参与贡献)

</div>

![桌面总览：1920×1080 下的顶栏、居中时钟、右侧状态区与 Spotlight 启动器](Features/assets/FEAT-2026-12-20-004/display-1920x1080.png)

> **设计观点**（[`DESIGN.md`](DESIGN.md) §1）：我们做的是“Mac 的秩序”，不是“把 GNOME 涂成 macOS”。保留 GNOME / Yaru / libadwaita 的底层能力与系统设置，在其上移植 macOS 的设计语法——几何比例、字体层级、表面与材质关系、留白节奏和运动节奏。

---

## 特性与截图

### 应用名菜单与全局菜单栏

顶栏左侧是聚焦应用名，点击后在当前位置展开由 `Shell.App` / `Meta.Window` 公开 API 派生的**真实动作菜单**（新建窗口、窗口列表、最小化、最大化/还原、关闭窗口、退出应用）；对导出了 `org.gtk.Menus` 的 GTK 应用，顶栏直接渲染其**全局菜单栏**（只读真实导出，从不合成假的 `File / Edit`）。支持完整键盘导航与 AT-SPI 无障碍。

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-light.png" width="49%" alt="应用名菜单（亮色）" />
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-dark.png" width="49%" alt="应用名菜单（暗色）" />
</p>

<p align="center">
  <img src="Features/assets/DESIGN-v1.3/v13-04-global-menu-open.png" width="49%" alt="全局菜单栏：GTK 应用导出菜单" />
  <img src="Features/assets/FEAT-2026-12-18-007/m3-21-global-menu-file.png" width="49%" alt="全局菜单栏：File 菜单展开" />
</p>

### Spotlight 风格启动器

按 <kbd>Super</kbd>+<kbd>/</kbd> 在屏幕中上方呼出居中浮动搜索浮层：复用 GNOME Shell 原生搜索 provider（应用、设置、计算器、文件……），输入即搜、方向键选择、<kbd>Enter</kbd> 启动、<kbd>Esc</kbd> 关闭并归还焦点。保留 GNOME 原生 <kbd>Super</kbd>+<kbd>Space</kbd> 输入源切换。界面文案通过 gettext 跟随系统语言（当前含 `zh_CN` 目录）。

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-005/localization-zh-spotlight.png" width="49%" alt="Spotlight（中文/亮色）" />
  <img src="Features/assets/DESIGN-v1.3/v13-07-spotlight-results-dark.png" width="49%" alt="Spotlight 结果列表（暗色）" />
</p>

### 窗口交通灯与窗口装饰

经典的 12px 红黄绿圆形交通灯，按钮左置（`close,minimize,maximize:`）：
- **GTK4 / libadwaita**：通过 `macos-ui-user-css` 管理的用户 CSS 覆盖窗口控制样式（悬停/按下加深色、字形显隐、失焦窗口 0.55 降调）；
- **GTK3 CSD**：同一工具同时管理 `~/.config/gtk-3.0/gtk.css` 的受管块（`GtkHeaderBar` / `Handy.HeaderBar` / 自定义 `.titlebar`）。

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-001/gtk3-01-light-rest.png" width="49%" alt="GTK3 CSD 交通灯（亮色）" />
  <img src="Features/assets/FEAT-2026-12-20-001/gtk3-05-dark-rest.png" width="49%" alt="GTK3 CSD 交通灯（暗色）" />
</p>

<p align="center">
  <img src="Features/assets/FEAT-2026-12-18-001/toolkit-chrome.png" width="49%" alt="Chrome 窗口装饰" />
  <img src="Features/assets/FEAT-2026-12-18-001/headless-04-nautilus-light.png" width="49%" alt="Files（GTK4/libadwaita）" />
</p>

### 最小化 / 还原动效：Genie · Scale · Suck

基于 `Clutter.ShaderEffect` 片段着色器与帧同步时间线实现的三种最小化/还原模式，由 `gsettings` 键 `org.gnome.shell.extensions.macos-magic-lamp minimize-effect` 切换（默认 `genie`），尊重系统 reduced-motion 设置。远程桌面或软件渲染会话中，`macos-motion` 扩展还会恢复被 GNOME Shell 抑制的过渡动效。

<p align="center">
  <img src="Features/assets/FEAT-2026-12-18-008/contact-minimize-effects.png" width="92%" alt="Genie / Scale / Suck 最小化动效关键帧" />
</p>

### 底部浮动 Dock 与触控板手势

Dock 使用 Ubuntu Dock 的配置层定制：底部居中、智能隐藏（`intellihide`）、48px 图标、圆点运行指示、暗色收缩背景——全部是原生 GSettings 默认值，不替换 Dock 实现。触控板手势扩展区分 3 指与 4 指：保留原生 3 指 Overview/工作区滑动，新增 4 指捏合打开应用网格，并吞掉未映射的 4 指滑动以避免双触发。

<p align="center">
  <img src="Features/assets/FEAT-2026-12-18-004/m2-03-ubuntu-desktop.png" width="70%" alt="底部浮动 Dock" />
</p>

### 系统级快捷键

用 GSettings 默认值提供 macOS 惯用的 Cmd(Super) 语义：<kbd>Super</kbd>+<kbd>Tab</kbd> 切换应用、<kbd>Super</kbd>+<kbd>W</kbd> 关闭窗口、<kbd>Super</kbd>+<kbd>H</kbd> 最小化、<kbd>Super</kbd>+<kbd>`</kbd> 切换同应用窗口；不占用 <kbd>Super</kbd>+<kbd>M</kbd>（仍是通知列表）与 <kbd>Super</kbd>+<kbd>Space</kbd>（仍是输入源切换），不交换物理按键，不覆盖用户已显式设置的 dconf 值。

### 响应式、系统语言与可访问性

顶栏应用名宽度响应式收缩（`min(240px, max(96px, 16vw))`），Spotlight 按工作区 clamp；已覆盖 960×540 到 3840×2160 的 15 种常见逻辑分辨率。全部自绘文案跟随系统语言；同时提供高对比度、暗色主题与 2× 文字缩放的视觉验证证据。

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-004/display-960x540.png" width="49%" alt="960×540 响应式布局" />
  <img src="Features/assets/FEAT-2026-12-20-004/display-3440x1440.png" width="49%" alt="3440×1440 超宽屏布局" />
</p>

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-005/localization-en-spotlight.png" width="49%" alt="英文界面" />
  <img src="Features/assets/FEAT-2026-12-20-005/localization-zh-spotlight.png" width="49%" alt="中文界面" />
</p>

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-high-contrast.png" width="49%" alt="高对比度" />
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-2x.png" width="49%" alt="2x 文字缩放" />
</p>

---

## 分层架构

所有改动按“离上游有多远”分为三层，越往下越克制、门槛越高：

```mermaid
flowchart TB
    subgraph L2["L2 · 下游补丁通道 · macos-ui-patches（按需，当前为空）"]
        P["gnome-shell / mutter 补丁集<br/>无 epoch 版本 · SRU 更新自动让位 · 需先有 Feature + 已接受 ADR"]
    end

    subgraph L1["L1 · Shell 扩展包 · macos-ui-shell 0.13.0"]
        E1["macos-top-bar"]
        E2["macos-global-menu"]
        E3["macos-spotlight"]
        E4["macos-magic-lamp"]
        E5["macos-motion"]
        E6["macos-gestures"]
    end

    subgraph L0["L0 · 系统默认值包 · macos-ui-defaults 0.6.0"]
        D1["GSettings 默认值<br/>button-layout · 快捷键 · Dock"]
        D2["受管用户 CSS<br/>GTK4 / GTK3 交通灯"]
        D3["keyd 示例 · 文档"]
    end

    L0 --> BASE["Ubuntu 26.04 LTS (resolute)<br/>GNOME Shell 50.1 · Wayland-only · GTK 4.22 · libadwaita 1.9"]
    L1 --> BASE
    L2 -.-> BASE
```

| 包 | 层 | 作用 | 关键约束 |
|---|---|---|---|
| `macos-ui-defaults` `0.6.0` | L0 | GSettings 默认值、GTK4/GTK3 交通灯受管用户 CSS、`macos-ui-user-css` 工具与用户级 systemd unit | 不改任何系统二进制或主题文件；用户显式设置优先 |
| `macos-ui-shell` `0.13.0` | L1 | 6 个 Shell 扩展 + GSettings schema + 默认启用 override + `zh_CN` gettext 目录 | 只依赖 GNOME Shell 50（`>= 50, < 51`）；不打包 `modes/ubuntu.json` |
| `macos-ui-patches` | L2 | 条件性补丁通道（`rebuild.sh` / `check-sru.sh` / `publish-repo.sh`） | 当前 `approved.list` 为空，不发布任何包；禁止 epoch；每个补丁必须挂在 Feature + ADR 下 |

---

## 快速开始

**适用基线**：Ubuntu 26.04 LTS（resolute）· GNOME Shell 50.1 · Wayland-only · GTK 4.22 · libadwaita 1.9。GTK 3.24 + Yaru 26.04。

```sh
# 构建依赖（在 Ubuntu 26.04 目标机上）
sudo apt install build-essential devscripts debhelper dconf-cli libglib2.0-bin gettext

# 1) 构建并安装 L0 系统默认值包
(cd packaging/macos-ui-defaults && dpkg-buildpackage -us -uc -b)
sudo apt install ./packaging/macos-ui-defaults_0.6.0_all.deb

# 已有登录会话可立即应用受管 CSS（新用户登录时由 systemd user unit 自动执行）
/usr/bin/macos-ui-user-css apply
/usr/bin/macos-ui-user-css status   # 期望输出 gtk-4.0: present 与 gtk-3.0: present

# 2) 构建并安装 L1 Shell 扩展包
(cd packaging/macos-ui-shell && dpkg-buildpackage -us -uc -b)
sudo apt install ./packaging/macos-ui-shell_0.13.0_all.deb

# 3) 注销并重新登录（Wayland 下重启 Shell 需要重新登录）
```

> [!IMPORTANT]
> GTK3 应用在启动时读取 `~/.config/gtk-3.0/gtk.css`，**已在运行的应用需重启**才能看到新交通灯。

**验证**（在目标机上运行，日志与截图会写入 `Features/assets/` 对应目录）：

```sh
sudo sh tests/system-defaults/verify-install.sh          # L0 安装与默认值
sh      tests/system-defaults/verify-user-css.sh         # 受管 CSS 区块语义
sudo sh tests/system-shell-package/verify-install.sh     # L1 安装与 schema
bash    tests/window-controls/capture-gtk3-states.sh     # GTK3 交通灯像素断言（需 Pillow）
```

**卸载 / 回滚**：

```sh
sudo apt purge macos-ui-shell macos-ui-defaults
# prerm 会清理各用户 gtk-4.0 / gtk-3.0 gtk.css 中的受管块，块外内容原样保留
```

---

## 验证与测试

| 类别 | 数量 | 当前状态 |
|---|---|---|
| ADR（架构决策记录） | 7 条（跨基线 v0.1 → v2.0） | 5 `accepted` · 2 `superseded`；当前基线 [`ADR/v2.0`](ADR/v2.0/README.md) |
| Feature（特性/验收） | 16 条 | 15 `implemented` · 1 `verified`（`implemented` 表示已实现待验收，不等于完成） |
| Bug | 2 条 | 2 `fixed` |
| 设计规范 | [`DESIGN.md`](DESIGN.md) v1.8 | 设计 token、组件尺寸、状态、动效、降级边界 |
| 测试脚本 | 9 组（`tests/`） | 目标机/无头会话验证脚本，含像素断言与 AT-SPI 检查 |

每组 Feature 的验收证据（截图、日志、JSON 断言结果）保存在 `Features/assets/<FEAT-ID>/` 下，例如：
[`FEAT-2026-12-20-001`](Features/assets/FEAT-2026-12-20-001/) · [`FEAT-2026-12-20-003`](Features/assets/FEAT-2026-12-20-003/) · [`FEAT-2026-12-20-004`](Features/assets/FEAT-2026-12-20-004/) · [`FEAT-2026-12-20-005`](Features/assets/FEAT-2026-12-20-005/)。

---

## 已知边界

按 [`DESIGN.md`](DESIGN.md) §10 的“降级登记”原则，能力不可达时显式降级并留证，不假装实现：

- **St 没有背景模糊**：菜单、Spotlight、Dock 等浮层以高不透明度材质 + 1px 发丝边框 + 低透明阴影替代毛玻璃。
- **交通灯**：GTK4 圆点尺寸/间距/libadwaita 标题栏内部结构由 libadwaita 1.9 决定；GTK3 CSS 无组悬停（仅被悬停按钮显示字形）、不读 `gtk-dark.css`、非 Yaru / 高对比度 GTK3 主题未单独适配。
- **自绘标题栏应用**：Qt6 Adwaita、Firefox、Chromium / Electron / Steam、XWayland/SSD 窗口、Flatpak/Snap 严格沙盒应用最多继承按钮位置与顺序，外观由各自工具包决定。
- **尚未真机验证**：真实 200% Wayland UI scale（以 `text-scaling-factor=2.0` + 2560×1600 替代验证）、Orca 实际朗读、真实触控板硬件手势、RDP/llvmpipe 下动效帧时间、GNOME 51/52 兼容性。
- **L2 补丁通道当前为空**：只有当一个行为必须先改 `gnome-shell` / `mutter` 内部并同时拥有 Feature 与已接受 ADR 时才会启用。

---

## 文档地图

| 路径 | 回答什么问题 |
|---|---|
| [`WORKFLOW.md`](WORKFLOW.md) | 文档工作流规范：Bug / Feature / ADR 分工、命名、状态机、ADR 闸门、Agent 开工收工流程（原根 README，Agent 开工前先读） |
| [`DESIGN.md`](DESIGN.md) | 全局设计语言：颜色/字体/间距/圆角/阴影/动效 token、每个组件的精确尺寸、状态与降级边界 |
| [`ADR/`](ADR/README.md) | 为什么这样改 GNOME / Mutter / Shell：背景、决策、修改边界、代价与复审时间；当前清单见 [`ADR/v2.0/README.md`](ADR/v2.0/README.md) |
| [`Features/`](Features/README.md) | 要做成什么样、如何验收：交互规范、视觉规范、可判定的验收标准与证据 |
| [`Bugs/`](Bugs/README.md) | 哪里坏了、怎么复现、怎么证明修好了 |
| [`packaging/`](packaging/) | 三个可交付包的真实源码：`macos-ui-defaults`、`macos-ui-shell`、`macos-ui-patches` |
| [`tests/`](tests/) | 目标机 / 无头会话验证脚本（安装校验、视觉采集、像素断言、无障碍检查） |
| [`note/`](note/desktop-ui-interaction-architecture.md) | 桌面 UI 交互架构分析笔记 |
| [`_templates/`](_templates/) | Bug / Feature / ADR / ADR 基线清单模板 |

---

## 参与贡献

本项目使用**触发源优先**的文档驱动流程（完整规则见 [`WORKFLOW.md`](WORKFLOW.md)）：

1. **先落触发源**：行为不符合预期写 [`Bug`](Bugs/README.md)，要改变或新增预期行为写 [`Feature`](Features/README.md)（从 [`_templates/`](_templates/) 复制）。
2. **过 ADR 闸门**：凡越出上游原生能力、修改 Shell/Mutter 内部、保留本地补丁或存在长期取舍，必须在 `ADR/vX.Y/` 新增或替代一条 ADR，并与触发源双向链接。
3. **实现与验证**：添加测试/检查，实际运行并记录证据；**没跑过的测试不能写 pass，没验证的不能标 `verified`**。
4. **闭环自检**：按 `WORKFLOW.md` 第 7 节完成定义（DoD）检查，再提交 PR。

> 只在本地跑通、没有证据的改动，不会合并。UI 相关改动请附亮/暗主题、焦点、缩放与高对比度截图。

---

## 许可

`packaging/` 下各 Debian 包的 `debian/copyright` 声明为 **MIT License**（Copyright © 2026 macOS-style GNOME UI Maintainers）。文档与设计规范的许可尚未单独声明，转载请注明来源。

<div align="center">

**如果这个项目对你有帮助，欢迎点一个 ⭐ Star，或提交 Issue / PR。**

</div>
