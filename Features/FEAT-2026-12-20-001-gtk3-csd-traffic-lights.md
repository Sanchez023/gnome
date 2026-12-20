---
id: FEAT-2026-12-20-001
type: feature
title: "GTK3 CSD 标题栏交通灯用户 CSS"
status: implemented
priority: P1
area: "其它"
created: 2026-12-20
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-20-001: GTK3 CSD 标题栏交通灯用户 CSS

## 1. 目标与非目标

- **目标**：扩展现有 `macos-ui-defaults` 的受管用户 CSS 部署，为 **GTK3 CSD（客户端装饰）窗口的 HeaderBar 标题栏按钮**（`GtkHeaderBar` / `Handy.HeaderBar` / 自定义 `.titlebar`）提供 macOS 风格红黄绿圆形交通灯：
  - 默认态：关闭 `#FF5F57`、最小化 `#FEBC2E`、最大化 `#28C840`，约 12px 圆点 + 1px 内描边，字形隐藏；
  - 悬停/按下：仅悬停/按下的那枚圆点使用 `#F2524A/#F0AA1B/#22B337`（hover）与 `#D94138/#D49210/#1B9A2E`（active），并显示原生 × / − / □（最大化后为还原）符号；
  - 失焦（backdrop）：圆点组 opacity 0.55，悬停/按下恢复 1.0；禁用按钮不显示圆点/字形；
  - 不改变 GTK3 按钮的分配尺寸、边距、命中区、标题栏高度与动作语义；用户自行写入 `~/.config/gtk-3.0/gtk.css` 的区块外内容保留。
- **非目标（明确不做）**：
  - 不修改 gtk3 / Yaru 主题 / libhandy / gnome-shell / mutter 源码或系统主题文件；不打包替换主题；
  - 不覆盖 Qt6、Firefox、Chromium/Electron/Steam、自绘标题栏、XWayland/SSD 窗口、Flatpak/Snap 严格沙盒应用（仍属 DESIGN.md §10/D5 边界）；
  - 不改变 GTK3 布局顺序/标题栏结构；不追求在设计像素上重排按钮（保持 Yaru 现有 30×30 按钮盒与间距）；
  - 不在 GTK3 中伪造“组悬停三枚同时显字形”（GTK3 CSS 无可悬停容器节点、`:has()`/`@media`/变量等均不可用；以逐按钮悬停字形为降级）；
  - 不添加全局 GUI 开关/首选项窗口；通过用户级受管 CSS 与既有 `macos-ui-user-css apply|remove|status` 管理。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 部署 / 生效 | 安装 `macos-ui-defaults` 后新用户登录（`macos-ui-user-css.service`）或运行 `macos-ui-user-css apply`；GTK3 应用启动时读取 `~/.config/gtk-3.0/gtk.css` | 该用户 GTK3 CSD 窗口标题栏按钮呈现 macOS 红黄绿圆点，位置/顺序遵循系统 `button-layout`（左置时关闭→最小化→最大化） | 已在运行的 GTK3 应用需重启或重新登录后读取新 CSS；`/etc/skel` 新用户同时获得 gtk-4.0 与 gtk-3.0 受管块 |
| 默认态 | 打开 GTK3 CSD 应用 | 标题栏按钮显示 12px 红/黄/绿圆点，无字形；最大化按钮保持 `.maximize` 类，最大化后原生图标切为还原符号 | 仅匹配 `button.titlebutton:not(.appmenu)` 的 `.close/.minimize/.maximize`；不修改按钮 padding/min-width/margin/border-width |
| 悬停（hover） | 指针悬停某枚圆点 | 被悬停圆点变 hover 色并显示深色字形（× / − / □ 或还原图标）；其余两枚保持默认色且不显字形 | GTK3 无组悬停；只对被悬停按钮生效 |
| 按下（active） | 指针按住圆点 | 被按住圆点变 active 色并显示字形；释放后执行原有窗口动作（关闭/最小化/最大化↔还原） | 动作语义、焦点、Alt+F4/F10 等保持系统/应用原生行为 |
| 失焦（backdrop） | 打开另一窗口使本窗口失焦（如 820×520 窗口后方、300×160 窗口聚焦） | 失焦窗口三枚圆点整体降至 55% 不透明度；悬停/按下时恢复 1.0 并显示交互状态 | 不靠颜色变化单独传达窗口状态；聚焦窗口保持全色 |
| 禁用（disabled） | 窗口按钮处于 insensitive（如最大化不可用） | 不显示圆点与字形（沿用 Yaru/GTK3 禁用语义） | 不改变按钮敏感状态或可访问名称 |
| 键盘 / 辅助功能 | Tab/键盘/读屏 | 不改变 GtkHeaderBar 按钮的可访问名称（Close/Minimize/Maximize/本地化）、角色与焦点顺序；不依赖颜色单独传递语义（悬停/按下字形 + 原生读屏名） | GTK3 不支持 `-gtk-icon-size`；不新增加速度/动画（状态色即时切换） |
| 边界 / 错误 | 非 GTK3 CSD、无 `button.titlebutton` 类的自绘标题栏、严格沙盒应用、受管块损坏/缺失 | 不匹配的控件保持原样；沙盒/自绘应用保持各自外观；受管块异常时 `macos-ui-user-css` 报错并不破坏用户文件 | 严格沙盒/自绘类别属 DESIGN.md §10 已接受边界 |

- **状态定义与转移**：按钮视觉态 `rest → hover → active → rest`（指针）及 `focused ↔ backdrop`（窗口失焦/聚焦）、`sensitive ↔ disabled`；不新增持久状态。最大化/还原由 GTK3 自己切换 `.maximize` 内的图标（`window-maximize-symbolic` ↔ `window-restore-symbolic`）。
- **输入校验与失败提示**：`macos-ui-user-css` 校验受管区块标记必须为 0 或恰好一对有序 START/END；未闭合/重复/错位/游离 END 时保持文件字节不变并在 stderr 报错、状态命令输出 `malformed`；payload 缺失/不可读/为空时仅清理对应目标的受管块；非法目标/命令退出码 2。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 保持 Yaru/GTK3 现有标题栏与按钮分配：GtkHeaderBar 按钮 border-box 约 30×30、外侧分配 34×30、间距 6px（中心距约 40px）；圆点直径 **12px**，在按钮现有盒子内居中；不改变 padding/margin/min-size/标题栏高度/命中区 |
| 字体 / 字重 / 层级 | 不新增文字；沿用 GTK3 原生 symbolic 图标 `window-close-symbolic` / `window-minimize-symbolic` / `window-maximize-symbolic`（最大化后 `window-restore-symbolic`） |
| 颜色 / 主题 token | 引用 DESIGN.md §2.1 traffic token：rest `#FF5F57/#FEBC2E/#28C840`；hover `#F2524A/#F0AA1B/#22B337`；active `#D94138/#D49210/#1B9A2E`；1px 内描边 `rgba(0,0,0,0.14)`；失焦透明 0.55；字形 hover `rgba(0,0,0,0.62)` / active `rgba(0,0,0,0.70)` |
| 图标 / 图片 / 资源 | 不新增图片资源；使用 GTK3 自带 symbolic 图标 |
| 明暗主题 / 高对比度 | 圆点使用语义色，在亮/暗 Yaru 标题栏上均保持相同色相（`GTK_THEME=Yaru:dark` 截图验证）；单份静态 GTK3 CSS 无法按 `prefers-color-scheme` 切换描边透明度，暗色仍用 `rgba(0,0,0,0.14)`（登记 D7）；高对比度优先系统/主题可读性，未单独适配（AC-8 待复核） |
| HiDPI / 缩放 | 圆点由 12px 逻辑像素 `radial-gradient` + `background-size: 12px 12px` 绘制，圆角/直径随缩放等比；本次未单独跑 200% 截图（AC-8） |
| 动画 / 时长 / 缓动 | 不新增动画；GTK3 背景切换沿用样式/主题原生行为；状态色变化即时或跟随主题既有过渡 |
| 参考图 | `Features/assets/FEAT-2026-12-20-001/gtk3-01-light-rest.png`、`gtk3-02-light-hover-close.png`、`gtk3-03-light-active-maximize.png`、`gtk3-04-light-backdrop.png`、`gtk3-05-dark-rest.png` |

**验证到的关键实现**

- 圆点绘制在 `GtkButton` 的背景层：`radial-gradient(circle closest-side, color 0%, color 80%, rgba(0,0,0,0.14) 84%, rgba(0,0,0,0.14) 98%, transparent 100%)` + `background-size: 12px 12px; background-position: center; background-repeat: no-repeat`；`transparent 100%` 终止色必需，否则绘制成 12×12 方块；不采用 `image { background-color; border-radius }`（会增大 GtkImage/按钮布局）。
- 字形通过子 `GtkImage` 的 `color` 显隐（rest `transparent`；hover `rgba(0,0,0,0.62)`；active `rgba(0,0,0,0.70)`），不设置 GTK4 专有属性。
- 选择器直接匹配 `.titlebutton` + `.close/.minimize/.maximize`（`button.titlebutton:not(.appmenu)...`），兼容 `GtkHeaderBar`、`Handy.HeaderBar`（libhandy `headerbar.titlebar.windowhandle`）与自定义 `.titlebar`；禁用 `:not(:disabled)` 规则确保禁用态不画圆点；`:active` 规则位于 `:hover` 之后。
- GTK3 只读取 `~/.config/gtk-3.0/gtk.css`；同目录 `gtk-dark.css` 不会被加载（已实测）。

## 4. 验收标准

- [x] **AC-1** Given GTK3 CSD 测试窗口 + 受管 GTK3 CSS when 亮色默认态截图 then 三枚圆点按左→右关闭/最小化/最大化显示且像素颜色匹配 `#FF5F57/#FEBC2E/#28C840`（±容差）、外观约 12px 圆形、默认无字形；暗色 `GTK_THEME=Yaru:dark` 下同样显示三枚正确颜色圆点且无字形。
- [x] **AC-2** Given 同上 when 指针悬停关闭圆点并按住最大化圆点 then 关闭圆点变为 `#F2524A` 且出现深色 × 字形（暗像素 ≥4），其他两枚保持默认色；最大化按住态达到 `#1B9A2E` 并显示字形；位置不变。
- [x] **AC-3** Given 两个 GTK3 CSD 窗口（大窗 820×520 在后、小窗 300×160 聚焦在前）when 截图 then 失焦大窗三枚圆点整体约 55% 混合（实测与 `0.55*fill+0.45*#EBEBEB` 匹配），聚焦小窗保持全色。
- [ ] **AC-4** Given 亮/暗/高对比度/200% 缩放 when 检查布局、命中区、字形对比与无重叠 then 所有状态保持由 GTK3 控件原生提供；本次未跑高对比度与真实 200% 缩放截图，保持 implemented。
- [x] **AC-5** Given 已有用户 `~/.config/gtk-3.0/gtk.css` 含自定义规则 when 运行 `macos-ui-user-css apply / apply / remove / status` then Gtk4+Gtk3 双目标各恰一个受管块、二次 apply 字节一致、区块外内容保留、状态输出 `gtk-4.0: present / gtk-3.0: present`、remove 恢复用户内容并删除仅含受管块的文件、损坏标记被拒绝且文件不变、缺失 payload 仅清理对应目标、旧 `MACOS_UI_CSS_SRC` 别名兼容（`verify-user-css.sh` ALL PASS）。
- [ ] **AC-6** Given 完整 apt purge → verify-uninstall → 重装循环 when 在真实多用户宿主机执行 then 两个目标受管块全部清除且恢复 Yaru 原样；本次已更新 `verify-install.sh`/`verify-uninstall.sh` 并跑通安装验证，未在在线用户会话期间执行 purge 循环（避免中断当前远程桌面应用）。
- [x] **AC-7** Given 仅 GTK3 CSD 标题栏按钮 when 观察普通内容区与无 `titlebutton` 类控件 then 选择器不泄漏到非标题栏控件；受管 CSS 不修改 GTK3 按钮盒/命中区参数（仅背景绘制与图标前景色）。
- [ ] **AC-8** Given 高对比度主题、200% UI 缩放、真实第三方 GTK3 应用（libhandy/Flatpak/Snap）when 验收 then 圆点可辨、无截断且不影响应用的既有标题栏功能；本次仅以 GTK3 CSD 测试窗口与亮/暗主题验证，真实第三方/高对比度/200% 缩放待补。

## 5. 涉及面

- 组件 / 文件：
  - `packaging/macos-ui-defaults/src/macos-ui-tokens-gtk3.css`（新增 GTK3 payload；独立于 GTK4 payload）
  - `packaging/macos-ui-defaults/src/macos-ui-user-css`（扩展为 gtk-4.0 + gtk-3.0 双目标：`apply|remove|status [gtk-4.0|gtk-3.0]`、逐目标缺失 payload 清理、标记校验、状态输出）
  - `packaging/macos-ui-defaults/src/macos-ui-user-css.service`（Description 更新；unit 名/路径不变）
  - `packaging/macos-ui-defaults/debian/rules`（安装 GTK3 payload + `/etc/skel/.config/gtk-3.0/gtk.css`）
  - `packaging/macos-ui-defaults/debian/prerm`（任一目标存在即对该用户执行 remove 两端）
  - `packaging/macos-ui-defaults/debian/{changelog,control}`（0.6.0）
  - `packaging/macos-ui-defaults/README.md`（双目标部署/边界说明）
  - `tests/system-defaults/verify-user-css.sh`（双目标/异常标记/缺失 payload/旧别名测试）
  - `tests/system-defaults/verify-install.sh` / `verify-uninstall.sh`（payload/skel/用户清理双目标检查）
  - `tests/window-controls/{gtk3-csd-app.py,verify-gtk3-traffic.py,capture-gtk3-states.sh}`（无头 GTK3 状态采集与 21 项断言）
  - `DESIGN.md` v1.5 §10/§11.1 D5/D7/§11.5/§12.3；`Features/FEAT-2026-12-18-001` 跨链接
- 依赖 / 前置 Feature：FEAT-2026-12-18-002（系统默认值/用户 CSS 交付包）、FEAT-2026-12-18-001（交通灯设计基线）。
- 需要新增或更新的测试：上述 `tests/system-defaults/` 与 `tests/window-controls/` 脚本；`tests/system-defaults/verify-install.sh` 新增 skel/ payload 检查。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：纯用户级 GTK3 CSS 与数据包脚本/配置变更，不触碰 gnome-shell/mutter/gtk/libhandy 源码或系统主题文件，也不依赖私有 Shell 接口；既有 ADR 边界不变，因此无需新 ADR。

## 7. 验证证据

- 实现版本：`macos-ui-defaults 0.6.0`（目标机 Ubuntu 26.04.1 / GNOME Shell 50.1 / GTK 3.24.52 / Yaru 26.04.5.1）。
- 受管 CSS 单测：`tests/system-defaults/verify-user-css.sh` — **ALL PASS**（源文件模式 `verify-user-css-src.log`；安装验证脚本内部也调用并通过）。
  - 覆盖：fresh apply 双文件、状态输出、二次 apply 字节一致、用户内容保留、remove 双端、仅含受管块删除、单目标 apply/remove、缺失 GTK3 payload 仅清理 gtk-3.0、未闭合/游离 END/重复块拒绝且文件不变、旧 `MACOS_UI_CSS_SRC` 别名、非法目标/命令退出 2。
- 安装包验证：`tests/system-defaults/verify-install.sh` — **INSTALL VERIFY: ALL PASS**（日志 `verify-install-0.6.0.log`）；包含 GTK3 payload、`/etc/skel/.config/gtk-3.0/gtk.css` 受管块与颜色检查。
- 无头视觉/像素验证：`tests/window-controls/capture-gtk3-states.sh`（隔离 `XDG_RUNTIME_DIR` + 私有 D-Bus，测试-only harness 注入指针）— **GTK3 TRAFFIC VERIFY: 21 passed, 0 failed**（安装版日志 `gtk3-verify-installed.log`，明细 `gtk3-verify.json`）：
  - light rest：三圆点 `#FF5F57/#FEBC2E/#28C840`，bbox 10×10 核心 + 抗锯齿环（约 12px），中心 x=452.5/492.5/532.5、同一行、左→右 close→minimize→maximize；rest 字形暗像素 0；
  - hover close：圆点 `#F2524A`，位置不变，深色 × 字形 16 像素；其余两枚保持 rest 色；
  - active maximize：按住时 `#1B9A2E`，字形 28 像素；
  - backdrop：失焦大窗三枚圆点匹配 55% 混合色（`backdrop_close/backdrop_minimize/backdrop_maximize`），聚焦小窗三枚全色；
  - dark `GTK_THEME=Yaru:dark`：三枚 rest 圆点颜色正确、无 glyph（暗像素 0）。
  - 截图：`Features/assets/FEAT-2026-12-20-001/gtk3-01-light-rest.png`、`gtk3-02-light-hover-close.png`、`gtk3-03-light-active-maximize.png`、`gtk3-04-light-backdrop.png`、`gtk3-05-dark-rest.png`。
- 真实用户部署：`/usr/bin/macos-ui-user-css apply` 后 `status` 输出 `gtk-4.0: present`、`gtk-3.0: present`（`gtk3-user-css-status.log`）；实际 `~/.config/gtk-3.0/gtk.css` 含受管 GTK3 块。已在运行中的 GTK3 应用需重启后生效。
- 未验证项（状态保持 `implemented`，不置 `verified`）：
  - AC-4/AC-8 的高对比度主题、真实 200% UI 缩放、其他 GTK3 主题（非 Yaru）、真实第三方 GTK3 应用（含 libhandy 应用）截图；
  - AC-6 在真实多用户宿主上的完整 purge→verify-uninstall→reinstall 循环；
  - GTK3 组悬停三枚同时显字形不可实现（逐按钮悬停已实现并登记 D7）；暗色圆点内描边仍为 `rgba(0,0,0,0.14)`（D7）；Yaru 按钮中心距 40px/圆点 12px 与 DESIGN 目标 24px 间距的偏差已登记；
  - Flatpak/Snap/Snap Firefox/Steam/Qt6/自绘标题栏仍不读取宿主 GTK3 CSS（DESIGN.md §10/D5 边界）。
- 验证人 / 日期：2026-12-20（目标机无头会话 + 像素断言 + 受管 CSS 单测 + 安装验证）；状态 implemented。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → proposed | 用户要求将 GTK3 交通灯 CSS 作为下一项 Feature 补上；目标、边界、验收标准与测试计划起草；ADR 判定 `no_adr` |
| 2026-12-20 | proposed → accepted | 用户确认补齐 GTK3 CSD 交通灯样式；范围为受管 GTK3 用户 CSS、双目标部署与测试，不改系统主题/自绘工具包 |
| 2026-12-20 | accepted → in_progress | 新增 `macos-ui-tokens-gtk3.css` 与双目标 `macos-ui-user-css`；扩展 `/etc/skel`、prerm、service、verify-install/uninstall/user-css；编写无头 GTK3 像素断言 |
| 2026-12-20 | → implemented | `macos-ui-defaults 0.6.0` 构建安装；`verify-user-css.sh` ALL PASS；`verify-install.sh` ALL PASS；`capture-gtk3-states.sh` 21/21 PASS 并保存 5 张截图与日志；真实用户双目标 `present`；高对比度/200%/真实第三方/purge 循环待补，保持 implemented |
