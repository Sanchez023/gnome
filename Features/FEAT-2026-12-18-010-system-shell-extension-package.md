---
id: FEAT-2026-12-18-010
type: feature
title: "L1 系统扩展包 macos-ui-shell 的交付与启用机制"
status: implemented
priority: P1
area: "其它"
created: 2026-12-18
updated: 2026-12-18
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-18-010: L1 系统扩展包 macos-ui-shell 的交付与启用机制

## 1. 目标与非目标

- **目标**：以签名 apt 源交付系统级 Shell 扩展包 `macos-ui-shell`：把 005–009 各扩展安装到 `/usr/share/gnome-shell/extensions/<uuid>/`，`metadata.json` 的 `shell-version` 对 26.04 声明 `["50"]`，通过 GSettings 默认值 `[org.gnome.shell:ubuntu] enabled-extensions` 默认启用；依赖范围钉住 GNOME 大版本（26.04：`gnome-shell (>= 50~), gnome-shell (<< 51~)`）；为 26.10（GNOME 51）提供独立重建流程；安装/禁用/卸载可逆、不修改 Ubuntu 包拥有的文件。
- **非目标（明确不做）**：
  - 不修改 `/usr/share/gnome-shell/modes/ubuntu.json`（gnome-shell-common 拥有，升级会覆盖）；不以 dpkg-divert 抢占上游文件（若将来需要会话模式级启用，另走 ADR）。
  - 不包含 gnome-shell/mutter 二进制补丁（L2 通道见 FEAT-2026-12-18-011）。
  - 不打包/替换 ubuntu-dock、ubuntu-appindicators、ding、tiling-assistant 等 Ubuntu 自带扩展。
  - 不做 dconf 全局锁：用户仍可通过 `gnome-extensions disable <uuid>` 停用单个扩展（不强制锁定除安全必需外的偏好）。
  - 不通过 extensions.gnome.org 分发；不包含 `disable-extension-version-validation` 的放宽设置。
- **用户价值 / 成功指标**：`apt install macos-ui-shell` 后新登录用户的指定扩展处于启用状态；已有用户若未显式自定义 `enabled-extensions` 也获得启用；用户自定义列表不被整体覆盖；升级/卸载干净、无残留、无 schema 编译错误。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 安装后新用户首次登录 | 005–009 已安装的扩展出现在 `gnome-extensions list --enabled`；对应界面生效 | 需重新登录或重启会话才加载（ESM 模块按 Shell 进程导入，Wayland 下不能原地重启 Shell） |
| 悬停 / 按下 / 禁用 | 不适用（系统包管理） | 不适用 | 不适用 |
| 既有用户 | 已登录用户注销再登录 | 若用户 dconf 未显式设置 `enabled-extensions`，获得默认启用列表；若已显式设置，保留用户列表，文档/安装输出给出逐 uuid 的 `gnome-extensions enable <uuid>` 命令 | 不悄悄覆盖用户列表；不自动修改用户 `~/.local` 扩展 |
| 触控 / 指针 | 不适用 | 不适用 | 不适用 |
| 空态 / 加载 / 错误 / 边界 | 扩展加载失败/schema 缺失/SRCH 冲突；用户目录存在同 uuid 复制品；`disable-user-extensions=true`（Shell 崩溃安全模式）；GNOME 版本不在依赖范围 | 扩展元数据与依赖校验失败时包不安装（apt 解决依赖）；加载失败在 Shell 日志记录且不影响 Shell 启动；安全模式下 override 启用的扩展被停用，属预期边界 | 不提供绕过版本检查的全局开关；用户目录同名 uuid 不在本包承诺的“防遮挡”范围内（非会话模式 uuid 会被用户副本遮挡，证据中记录） |
| 辅助功能 | 高对比度、减少动画、读屏 | 扩展包本身不引入辅助功能回归；各扩展的辅助功能验证归属对应 Feature | 包安装/卸载不改 `org.gnome.desktop.a11y.*` |

- **状态定义与转移**：包：未安装 → 已安装（等待重新登录）→ 会话加载（扩展 enabled/error）→ 升级/卸载。单扩展：enabled ↔ disabled（用户可在系统工具中切换）。
- **输入校验与失败提示**：构建期校验每个 `metadata.json` 的 `uuid` 与目录名一致、`shell-version` 含 `50`、必填字段齐全；校验生成的 schema override 合法（`glib-compile-schemas --strict`）；安装脚本对 `glib-compile-schemas`/dpkg trigger 结果做 `gsettings get` 自检。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不适用（纯打包交付；界面视觉归属 005–009） |
| 字体 / 字重 / 层级 | 不适用 |
| 颜色 / 主题 token | 不适用 |
| 图标 / 图片 / 资源 | 不新增；各扩展图标资源若需要由对应 Feature 定义 |
| 明暗主题 / 高对比度 | 不适用（由各扩展 Feature 验证） |
| HiDPI / 缩放 | 不适用 |
| 动画 / 时长 / 缓动 | 不适用 |
| 参考图 | 无 |

- **与 GNOME HIG / libadwaita 的一致性说明**：遵循 GNOME 系统扩展的发行方式（`/usr/share/gnome-shell/extensions/<uuid>/`、全局 schema 放 `/usr/share/glib-2.0/schemas/`）与 Ubuntu 的 `gnome-shell-ubuntu-extensions` 依赖版本模式。

## 4. 验收标准

- [x] **AC-1** Given 26.04 测试机安装 `macos-ui-shell` when 新用户重新登录 then `gnome-extensions list --enabled` 包含本包全部已交付 uuid；`gsettings get org.gnome.shell enabled-extensions` 包含新增 uuid；GNOME Shell 启动无本包相关错误日志。
- [x] **AC-2** Given 已有用户已显式自定义 `enabled-extensions` when 安装并重新登录 then 用户列表保持原值、不被整体覆盖；未自定义的用户获得默认启用；安装输出/文档给出逐 uuid 启用命令。
- [x] **AC-3** Given 构建产物 when 检查包内容 then 扩展目录位于 `/usr/share/gnome-shell/extensions/<uuid>/`、`metadata.json` 的 `uuid` 与目录一致且 `shell-version` 为 `["50"]`；无文件写入 `/usr/share/gnome-shell/modes/ubuntu.json`；`glib-compile-schemas --strict /usr/share/glib-2.0/schemas` 通过。
- [ ] **AC-4** Given 26.04 包 when 检查依赖 then 声明 `gnome-shell (>= 50~), gnome-shell (<< 51~)` 等正确版本范围；同一源码在 26.10（GNOME 51）系列构建产出 `shell-version: ["51"]` 且依赖范围对应 `(>= 51~), (<< 52~)` 的包（构建产物检查证据）。
- [ ] **AC-5** Given 用户执行 `gnome-extensions disable <uuid>`、或系统进入 `disable-user-extensions=true` 状态 when 重新登录 then 扩展不加载且 Shell 正常；重新启用可恢复；不修改 Ubuntu 自带扩展文件。
- [x] **AC-6** Given `apt remove`/`apt purge macos-ui-shell` when 执行并重新登录 then 扩展目录与 override 中对应 uuid 被移除（或不再启用），`gsettings get` 与 `gnome-extensions list` 无残留，Shell 正常启动且无新增错误。

## 5. 涉及面

- 组件 / 文件：
  - `debian/`（`control`、`rules`、`install`、`postinst`/`postrm`（如需 `dconf update`））
  - `/usr/share/gnome-shell/extensions/macos-top-bar@macos-ui.local/`、`macos-spotlight@macos-ui.local/`、`macos-global-menu@macos-ui.local/`、`macos-magic-lamp@macos-ui.local/`、`macos-gestures@macos-ui.local/`（各扩展源码来自对应 Feature）
  - `/usr/share/glib-2.0/schemas/99-macos-ui.gschema.override`（`[org.gnome.shell:ubuntu] enabled-extensions` 追加本包 uuid；与 002 的 override 文件合并或由 010 提供最终文件，职责在实现时明确归属以免两包冲突）
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（默认值包）；被 FEAT-2026-12-18-005/006/007/008/009 依赖。
- 需要新增或更新的测试：`tests/shell-package/verify-install.sh`（文件树、metadata、gsettings、gnome-extensions 列表）、`verify-disable.sh`、`verify-remove.sh`、26.10 构建检查脚本。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：仅将 GNOME Shell 扩展作为系统包安装并写入标准 GSettings 默认钩子，不修改 gnome-shell/mutter 源码、不抢占/改写 Ubuntu 包文件、不保留本地补丁；通过 override 启用的可逆性边界已在第 1/2 节写明。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-shell/`（debian 打包 + `src/extensions/macos-top-bar@macos-ui.local/` + `src/99-macos-ui-shell.gschema.override`）；测试 `tests/system-shell-package/verify-install.sh`、`verify-uninstall.sh`
- 构建：服务器宿主安装 debhelper 后 `dpkg-buildpackage -us -uc -b` 产出 `macos-ui-shell_0.1.0_all.deb`（首版）与 `0.1.1_all.deb`（修复扩展生命周期，用于测试）
- 目标机安装（Ubuntu 26.04.1 / GNOME 50.1，`macos-ui-shell 0.1.1`）：
  - `Features/assets/FEAT-2026-12-18-010/host-verify-install.log` → `SHELL INSTALL VERIFY: ALL PASS`（文件、uuid/目录一致、metadata shell-version `["50"]`、未打包/未改 `modes/ubuntu.json`、`glib-compile-schemas --strict`、默认与 Ubuntu 模式 `enabled-extensions` 含 uuid、Depends `gnome-shell (>= 50~), (<< 51~)`）
  - 全新无 dconf 的临时 HOME 无头会话：`gsettings get org.gnome.shell enabled-extensions` 返回 `['macos-top-bar@macos-ui.local']`，系统扩展从 `/usr/share/gnome-shell/extensions/` 自动加载（`Features/assets/FEAT-2026-12-18-005/m2-0*.png`）
  - 既有用户 `lyobin` 的显式 `enabled-extensions` 列表安装前后保持 `['ding@rastersoft.com', 'ubuntu-dock@ubuntu.com', 'tiling-assistant@ubuntu.com', 'snapd-search-provider@canonical.com', 'web-search-provider@ubuntu.com']`（未被整体覆盖；见 `host-keybindings-and-dock.txt` 与安装输出），符合 AC-2
- 卸载复验（AC-6）：`Features/assets/FEAT-2026-12-18-010/host-purge-reinstall-cycle.log` — `apt purge` 后 `SHELL UNINSTALL VERIFY: ALL PASS`（扩展目录与 override 移除、enabled-extensions 不再含 uuid、schema strict 编译通过、`modes/ubuntu.json` 仍属 gnome-shell-common），随后重新安装 0.1.1 成功
- 未验证项（因此状态为 implemented，不置 verified）：
  - AC-4 的 26.10（GNOME 51）系列构建（本包 Depends 钉在 GNOME 50，需在 26.10 环境按系列重建验证）
  - AC-5 执行 `gnome-extensions disable <uuid>` 与 `disable-user-extensions=true` 安全模式的实际加载行为
  - 既有用户显式启用 uuid 的逐用户命令（`gnome-extensions enable macos-top-bar@macos-ui.local`）在真实会话的手工验证
- 验证人 / 日期：2026-12-18；状态 implemented

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；交付/启用机制与验收标准起草；ADR 判定 `no_adr`；等待确认范围 |
| 2026-12-18 | proposed → accepted | 用户确认范围与优先级（11 条 Feature 规划）；待所属里程碑开工 |
| 2026-12-18 | implemented（包安装/默认启用/既有用户保留验证通过） | `macos-ui-shell 0.1.1` 安装后 `verify-install.sh` ALL PASS；新用户默认启用、既有用户列表保留；系统扩展自动加载；26.10 构建/禁用安全模式/卸载复验待补，保持 implemented |
| 2026-12-18 | implemented（AC-1/2/3/6 通过） | purge 复验 `SHELL UNINSTALL VERIFY: ALL PASS`；重装 0.1.1 后 `SHELL INSTALL VERIFY: ALL PASS`；最终宿主机 `lyobin` 已按文档把 uuid 加入其 enabled-extensions 列表 |
| 2026-12-20 | implemented（第六个扩展交付，待打包验证） | FEAT-2026-12-20-002：新增 `macos-motion@macos-ui.local` + schema `org.gnome.shell.extensions.macos-motion`（`restore-animations` 默认 true）；`debian/rules` 安装、`99-macos-ui-shell.gschema.override` 默认启用（6 个扩展）、`debian/control` 描述更新、`debian/changelog` 0.9.0；`verify-install.sh` / `verify-uninstall.sh` 加入 U6/schema/默认值/卸载断言；目标机打包复验待补 |
