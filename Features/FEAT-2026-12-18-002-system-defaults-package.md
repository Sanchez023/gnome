---
id: FEAT-2026-12-18-002
type: feature
title: "系统级默认值交付包 macos-ui-defaults 与全用户生效机制"
status: implemented
priority: P0
area: "其它"
created: 2026-12-18
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-002: 系统级默认值交付包 macos-ui-defaults 与全用户生效机制

## 1. 目标与非目标

- **目标**：以签名 apt 源（Launchpad PPA 优先，或 reprepro/aptly 自建源）交付纯数据配置包 `macos-ui-defaults`，让 Ubuntu 26.04 上**所有用户（新建用户 + 既有用户）**在登录后获得系统级默认值：GSettings 默认值、必要的 dconf 系统库、键盘映射默认、libadwaita 用户 CSS 的受管区块；安装幂等、卸载可逆、点版本更新后保持；为 26.10（GNOME 51）提供按系列重建的流程。
- **非目标（明确不做）**：
  - 不修改 gnome-shell / mutter / gtk / libadwaita 二进制，不含 `debian/patches`（补丁路线见 FEAT-2026-12-18-010 并需 ADR）。
  - 不修改包拥有的 `/usr/share/gnome-shell/modes/ubuntu.json`（升级会被覆盖），不改 `ubuntu-settings` 包文件，不打包 ISO/衍生版。
  - 不默认锁定用户偏好（dconf locks 仅在明确列为强制的键上启用，且单独评审）。
  - 不接管辅助功能相关键（`org.gnome.desktop.a11y.*`）。
- **用户价值 / 成功指标**：`apt install macos-ui-defaults` 一次安装后新登录的任意用户默认生效；卸载后系统回到 Ubuntu 默认且无残留；26.04 点版本更新后设置不丢失。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态（新用户） | `apt install macos-ui-defaults` 后新用户首次登录 | `/etc/skel` 与首次登录用户级 systemd 单元写入受管 CSS 区块；GSettings 返回 override 值 | 无需重启系统；仅需重新登录（扩展 reload 受 Shell 限制） |
| 悬停 / 按下 / 禁用 | 不适用（纯系统配置包，无界面控件） | 不适用 | 不适用 |
| 既有用户 | 已存在用户注销再登录 | 用户 dconf 未显式设置过的键获得新默认值；已显式设置的同键保持用户值（不悄悄覆盖）；受管 CSS 区块追加到现有 `gtk.css`，区块外内容逐字保留 | 用户可随时改回；冲突键在安装输出/文档中列出 |
| 重装 / 升级 | `apt install --reinstall` 或点版本包升级 | 受管区块幂等（不重复）、不覆盖区块外用户自定义；schema 由 glib dpkg trigger 重编；postinst 运行 `dconf update` | 包升级不要求重新登录即可对后续新进程生效的键尽量生效 |
| 空态 / 加载 / 错误 / 边界 | override 语法错误、dconf 无 profile、用户目录不可写、无 systemd 会话 | 构建期 `glib-compile-schemas --strict` 拦截语法错误；运行时失败记录到日志并回退 Ubuntu 默认，不阻止登录 | 不破坏 PAM/登录链；不写用户家目录外的不可预期位置 |
| 辅助功能 | 高对比度、减少动画、读屏用户 | 不改 `org.gnome.desktop.a11y.*` 与输入辅助设置；受管 CSS 不删除焦点可见性与高对比度样式 | 安装前后辅助功能键值对比一致 |

- **状态定义与转移**：包状态：未安装 → 已安装（默认生效）→ 升级（保持）→ 卸载/清除（回滚）。用户级受管区块：缺失 → 已写入 → 更新 → 移除。
- **输入校验与失败提示**：构建期校验所有 `.gschema.override` 与 XML schema；安装脚本 `set -e` 且对 `dconf update` 失败给出明确 stderr 并保留其它步骤可回滚；卸载脚本同样执行 `dconf update` 与受管区块清理。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不适用（无用户界面） |
| 字体 / 字重 / 层级 | 不适用（不改字体设置） |
| 颜色 / 主题 token | 不适用；仅透传 color-scheme / accent-color 默认值（具体取值在对应交互 Feature 中定义） |
| 图标 / 图片 / 资源 | 不适用 |
| 明暗主题 / 高对比度 | 不适用（不引入视觉元素；不改高对比度设置） |
| HiDPI / 缩放 | 不适用 |
| 动画 / 时长 / 缓动 | 不适用 |
| 参考图 | 无 |

- **与 GNOME HIG / libadwaita 的一致性说明**：沿用 Ubuntu 自身机制——`/usr/share/glib-2.0/schemas/*.gschema.override` 的 `[schema:ubuntu]` 分段（由 `XDG_CURRENT_DESKTOP=ubuntu:GNOME` 选中）、GLib 的 dpkg trigger 编译 schema、dconf 系统库 + `dconf update`；不自造配置格式。

## 4. 验收标准

- [x] **AC-1** Given 已安装 `macos-ui-defaults` 的 26.04 系统 when 新建用户首次登录 then `gsettings get org.gnome.desktop.wm.preferences button-layout` 返回 `'close,minimize,maximize:'`，其它 override 键返回约定值，且 `~/.config/gtk-4.0/gtk.css` 含且仅含一份受管区块。
- [x] **AC-2** Given 既有用户已显式设置 `org.gnome.shell enabled-extensions` when 安装并重新登录 then 该用户值保持不变；其它未显式设置的键获得新默认值；用户 `gtk.css` 区块外内容逐字不变（`diff` 证据）。
- [x] **AC-3** Given 重复安装与一次点版本升级 when 比较升级前后 then 受管区块仍只有一份、用户自定义仍保留、`gsettings get` 结果不退化；`glib-compile-schemas --strict /usr/share/glib-2.0/schemas` 通过。
- [x] **AC-4** Given 卸载或 `apt purge macos-ui-defaults` when 执行完成并重新登录 then `gsettings get org.gnome.desktop.wm.preferences button-layout` 恢复 `':minimize,maximize,close'`；`/usr/share/glib-2.0/schemas/`、`/etc/dconf/db/local.d/` 与 systemd 用户单元无本包残留；受管 CSS 区块被移除且区块外内容不变。
- [x] **AC-5** Given 安装前后 when 导出 `gsettings list-recursively org.gnome.desktop.a11y.interface` 与输入辅助相关键 then 值完全一致；登录过程 `journalctl -b` 无本包引入的新错误。
- [ ] **AC-6** Given 同一源码树 when 分别以 26.04（GNOME 50）与 26.10（GNOME 51）系列构建 then 产出可安装包且依赖范围正确（26.04 对应 `gnome-shell` 相关依赖按需声明）；文档记录 `do-release-upgrade` 会禁用第三方源后的重新启用步骤。

## 5. 涉及面

- 组件 / 文件：
  - `debian/control`、`debian/rules`、`debian/install`、`debian/conffiles`、`debian/postinst`、`debian/postrm`
  - `/usr/share/glib-2.0/schemas/99-macos-ui.gschema.override`
  - `/etc/dconf/profile/user`、`/etc/dconf/db/local.d/`（按需，含 postinst/postrm 的 `dconf update`）
  - `/usr/share/macos-ui/css/macos-ui-tokens.css`、`/etc/skel/.config/gtk-4.0/gtk.css`（受管区块）、用户级 systemd 单元（首登写入/更新/卸载清理受管区块）
  - `/etc/keyd/default.conf`（可选 conffile，依赖 `keyd`；配置内容见 FEAT-2026-12-18-003）
  - 发布配置：PPA 或 reprepro/aptly + 签名；`/etc/apt/sources.list.d/macos-ui.sources` 的 deb822 示例文档
- 依赖 / 前置 Feature：无（基础设施）；被 FEAT-2026-12-18-001/003/004/005/006 依赖。
- 需要新增或更新的测试：`tests/system-defaults/verify-install.sh`、`verify-existing-user.sh`、`verify-uninstall.sh`、构建期 `glib-compile-schemas --strict` 检查。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：纯数据/配置包，沿用 Ubuntu 的 gschema override 与 dconf 机制，不改 GNOME/Mutter/Shell 源码、不新增本地补丁；边界（不覆盖用户显式设置、不改 `ubuntu.json`）已在第 1 节非目标写明。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-defaults/`；测试 `tests/system-defaults/`（`verify-user-css.sh`、`verify-install.sh`、`verify-uninstall.sh`、`container-smoke.sh`）
- 本地：`sh tests/system-defaults/verify-user-css.sh` → `ALL PASS`（Git Bash 与服务器各一次）
- 构建：Ubuntu 26.04 容器（服务器 docker `ubuntu:26.04` 镜像）内 `dpkg-buildpackage -us -uc -b` 成功产出 `macos-ui-defaults_0.1.0_all.deb`（5692 B）；`dpkg-deb -I/-c` 文件树符合预期
- 宿主（`lyobin@cheapchik.top:7222`，Ubuntu 26.04.1 / GNOME 50.1）安装/卸载闭环：
  - `sudo apt install ./macos-ui-defaults_0.1.0_all.deb` 成功；`Features/assets/FEAT-2026-12-18-002/host-verify-install.log` → `INSTALL VERIFY: ALL PASS`；`host-post-install-state.txt`：dpkg `0.1.0`、用户级 unit enabled/active、Ubuntu 模式 `button-layout='close,minimize,maximize:'`、`lyobin` 的 `gtk.css` 受管区块 1 份
  - 既有用户（测试用户 `macosuitest`，验证后已删除）：预置 `org.gnome.shell enabled-extensions=['custom@example.com']` 与 `gtk.css` 的 `existing-user-line`；安装后运行 `macos-ui-user-css apply` → 用户值保持 `['custom@example.com']`、`marker=1`、`userline=1`
  - 新用户：`useradd -m` 复制 `/etc/skel` → `~/.config/gtk-4.0/gtk.css` 受管区块 1 份；Ubuntu 模式下 `gsettings get` 返回 `'close,minimize,maximize:'`
  - 辅助功能：安装前后 `gsettings list-recursively org.gnome.desktop.a11y.interface` 完全一致（`PASS: a11y interface keys identical before/after install`）；`verify-install.sh` 检查 override 不触碰 a11y schema；`journalctl --user -b` 无 macos-ui 相关错误
  - 卸载：`sudo apt purge macos-ui-defaults` → `host-verify-uninstall-script.log` → `UNINSTALL VERIFY: ALL PASS`；`host-post-purge-state.txt`：Ubuntu 模式恢复 `':minimize,maximize,close'`、全局恢复 `'appmenu:close'`、用户受管区块移除、user unit `not-found`
  - 最终服务器状态：验收后已重新安装 `macos-ui-defaults 0.1.0`，`macos-ui-user-css.service` enabled/active，`lyobin` 的 `gtk.css` 受管区块 1 份
- M2 升级与移除复验（0.2.0）：`Features/assets/FEAT-2026-12-18-002/host-purge-reinstall-cycle.log` — 0.2.0 覆盖升级安装成功、`apt purge` 后 `UNINSTALL VERIFY: ALL PASS`（button-layout/close/minimize/dock 均恢复默认、`/home/lyobin` 受管区块清除），随后重新安装 0.2.0 并通过 `INSTALL VERIFY: ALL PASS`
- 容器冒烟（`tests/system-defaults/container-smoke.sh`，docker `ubuntu:26.04`）：`INSTALL VERIFY: ALL PASS` / `UNINSTALL VERIFY: ALL PASS`（含既有用户内容保留、新用户 skel、purge 清理）
- 未验证（AC-6）：26.10（GNOME 51）系列构建与依赖范围未实测（本包为纯数据包、无 gnome-shell 依赖，仍需在 26.10 环境按系列重建验证）；`do-release-upgrade` 后重新启用第三方源步骤已写入 `packaging/macos-ui-defaults/README.md` 但未实际执行升级
- 验证人 / 日期：2026-12-18（服务器 + 容器）；状态保持 implemented（AC-1..AC-5 通过，AC-6 待 26.10 环境）

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；交付机制与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级；作为 M1 首个开工项 |
| 2026-12-18 | accepted → in_progress | 开始实现 deb 打包、gschema override、用户级 systemd 单元与受管 CSS 脚本 |
| 2026-12-18 | in_progress → implemented | 实现与测试脚本已加入 `packaging/macos-ui-defaults/`、`tests/system-defaults/`；本地脚本单测通过；等待目标机验收（服务器待用户提供） |
| 2026-12-18 | implemented（验证进行中） | 服务器容器内 `dpkg-buildpackage` 产出 `.deb`；容器冒烟 `INSTALL VERIFY: ALL PASS` / `UNINSTALL VERIFY: ALL PASS`（既有用户保留原有行、新用户 skel 生效、purge 清理受管区块并恢复 Ubuntu 默认）；宿主暂存 schema 编译与 gsettings 实测通过；待 sudo 在宿主真实安装/清除 |
| 2026-12-18 | implemented（验证推进，AC-1..AC-5 通过） | 宿主真实安装：`verify-install.sh` ALL PASS；新建/既有用户行为与 a11y 键一致；`apt purge` 后 `verify-uninstall.sh` ALL PASS 并已重新安装；AC-6 26.10 构建待环境。证据：`Features/assets/FEAT-2026-12-18-002/host-*.log|txt` |
| 2026-12-18 | implemented（0.2.0 升级/回滚复验通过） | 0.2.0 覆盖升级含 M2 默认值（快捷键/dock）且 `verify-install.sh` 全 PASS；`apt purge` 后 `verify-uninstall.sh` 全 PASS 并重装 0.2.0；证据 `host-purge-reinstall-cycle.log` |
| 2026-12-20 | implemented（0.6.0 GTK3 CSS 交付扩展） | `macos-ui-defaults 0.6.0`：`macos-ui-user-css` 支持 gtk-4.0 + gtk-3.0 双目标受管块（逐目标状态/清理/损坏标记保护），新增 `macos-ui-tokens-gtk3.css` payload、`/etc/skel/.config/gtk-3.0/gtk.css` 与 prerm 双目标清理；`verify-user-css.sh` ALL PASS、`verify-install.sh` ALL PASS；证据 `Features/assets/FEAT-2026-12-20-001/`（FEAT-2026-12-20-001） |
