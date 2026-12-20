---
id: FEAT-2026-12-20-005
type: feature
title: "界面文案跟随系统语言（gettext 本地化）"
status: implemented
priority: P1
area: "gnome-shell"
created: 2026-12-20
updated: 2026-12-20
adr_decision: no_adr
adr_refs: []
commits: []
verified_at: null
---

# FEAT-2026-12-20-005: 界面文案跟随系统语言（gettext 本地化）

## 1. 目标与非目标

- **目标**：消除扩展中写死的中文 UI 文案，让所有本体系自绘/弹出文案**跟随系统语言**：
  - `macos-top-bar@macos-ui.local`：无聚焦窗口标签（Desktop / 桌面）、应用名菜单全部动作（New Window / 新建窗口、Windows / 窗口、Minimize / 最小化、Maximize / 最大化、Restore / 还原、Close Window / 关闭窗口、Quit %s / 退出 %s、No active window / 没有活动窗口）。
  - `macos-spotlight@macos-ui.local`：搜索框占位提示（Search apps, settings and calculator… / 搜索应用、设置和计算器…）、空查询分组标题（Suggestions / 建议）、搜索中（Searching… / 搜索中…）、无结果（No results / 无匹配结果）、无建议（No suggestions / 无可用建议）。
  - 使用 GNOME Shell 公开扩展 API `this.initTranslations()` + `this.gettext()`（`GLib.dgettext`）；源 msgid 为英文（默认/回退语言），随包安装 `zh_CN` gettext 编译目录 `locale/zh_CN/LC_MESSAGES/<uuid>.mo`；其他未提供目录的系统语言自动回退英文。
  - 系统语言由用户会话环境 `LANG`/`LANGUAGE`（GNOME 登录会话）决定；更改系统语言并重新登录后生效；不在扩展内自建语言切换设置或硬编码语言判断。
- **非目标（明确不做）**：
  - 不翻译 GNOME Shell/Yaru/第三方应用自身文案（例如应用名、窗口标题、原生系统菜单文案由系统/应用本地化提供）；
  - 本轮仅提供源语言英文 + `zh_CN` 简体中文目录；不做其他语言完整翻译（后续可向 `.po` 添加，由 gettext 自动选择）；
  - 不把扩展 `metadata.json` 的英文 name/description 做运行时翻译（系统扩展管理器元数据保持源文；如后续需要可增加 `gettext-domain`/locale metadata）；
  - 不改变快捷键、菜单结构、几何布局或文案语义；不引入外部翻译服务/运行时网络访问。
- **用户价值 / 成功指标**：在 `LANG=en_US.UTF-8` 的英文桌面上不再出现“桌面/建议/没…”硬编码中文；在 `LANG=zh_CN.UTF-8` 的中文桌面上显示简体中文；顶栏应用菜单在两种语言下 33 项交互断言全部通过；其余语言回退英文且不崩溃。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 系统语言 = en_US（默认源语言） | 登录英文会话；查看顶栏无窗口标签、点击应用名打开应用菜单、打开 Spotlight | 顶栏显示 `Desktop`；应用菜单显示 `New Window / Windows / Minimize / Maximize / Restore / Close Window / Quit <app> / No active window`；Spotlight 占位 `Search apps, settings and calculator…`，分组 `Suggestions`，搜索中 `Searching…`，无结果 `No results`，无建议 `No suggestions` | 不出现任何硬编码中文；长英文文案仍受既有截断/工作区规则约束 |
| 系统语言 = zh_CN | `LANG=zh_CN.UTF-8 LANGUAGE=zh_CN` 登录中文会话；同上 | 显示 `桌面`、`新建窗口/窗口/最小化/最大化/还原/关闭窗口/退出 <app>/没有活动窗口`、`搜索应用、设置和计算器…`、`建议`、`搜索中…`、`无匹配结果`、`无可用建议` | 中文字符串保持原有含义；不改变菜单顺序/快捷键/动作 |
| 其他系统语言（无对应 `.mo`） | 任意未翻译 locale（例如 en_GB、fr_FR 等） | gettext 找不到目录时回退英文源 msgid；应用不崩溃、不显示空白项 | 不强制显示中文；后续仅需补 `<lang>.po`/`.mo` 即可扩展 |
| 切换系统语言 | 在系统设置/`localectl`/账户环境改变语言并重新登录 | 新会话加载对应 locale，菜单/Spotlight 文案随系统切换；正在运行会话不动态切换 | 扩展不自行写语言设置/不要求重启系统；文档说明重登生效 |
| 本地化与动态数据 | 应用名、窗口标题、搜索 provider 返回的应用/文档名称 | 保持 `app.get_name()` / provider meta 原生本地化（Shell/desktop 文件按系统语言本地化），不二次翻译；动作标签用 gettext | 动作模板 `Quit %s` 保留 `%s` 占位供翻译调整语序 |
| 空态/加载/错误/禁用 | 无聚焦窗口、无匹配结果、无建议、搜索中 | 对应空态/加载标签按系统语言显示；禁用项 `No active window` 保持禁用语义 | 读屏/可访问名称与显示文本一致；不靠颜色 |
| 辅助功能 | 读屏、高对比度、200% 缩放、长中文/英文文案 | 可访问名称读取本地化后的应用/菜单文本；布局截断规则不变 | 本次未做读屏实机、RTL、200% 文字缩放专项矩阵（见 §7 待补） |

- **状态定义与转移**：语言为进程级会话状态，扩展初始化顺序：`Extension.enable()` 先 `this.initTranslations()`（绑定 `extensionsdir/<uuid>/locale` 或系统 `LOCALEDIR`）→ 读取 `gettext` → 构建 UI；无运行时语言切换状态。禁用/重启用复用同一进程 locale。
- **输入校验与失败提示**：`initTranslations()` 失败或 `.mo` 缺失时 gettext 返回源 msgid（英文），不得抛异常阻塞扩展；`gettext` 只翻译 UI 常量，动态 `%s` 替换后再显示。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不改变布局与间距；本地化后的菜单项/提示/标题沿用现有 28px 菜单项、44px 搜索框、12px 卡片内边距与 680px 响应式宽度；文本超长使用既有省略号截断/响应式宽度规则 |
| 字体 / 字重 / 层级 | 不按语言切换字体栈；沿用系统中西文回退（Ubuntu Sans/Adwaita Sans → Noto Sans CJK）；顶栏 13/500-600、Spotlight 18px 输入与 11/12/14px 层级保持 |
| 颜色 / 主题 token | 不改变；所有语言使用相同亮/暗/高对比度颜色 token |
| 图标 / 图片 / 资源 | 不新增图片；新增 `.po/.mo` 文本资源；gettext 目录由打包安装 |
| 明暗主题 / 高对比度 | 文字语言不影响对比度/颜色；高对比度沿用系统主题 |
| HiDPI / 缩放 | 不改变；逻辑 px 与系统缩放策略保持 |
| 动画 / 时长 / 缓动 | 不改变；菜单/Spotlight 打开关闭动效与原设计一致 |
| 参考图 | `Features/assets/FEAT-2026-12-20-005/localization-en-spotlight.png`（英文 Spotlight）、`localization-zh-spotlight.png`（中文 Spotlight）；应用菜单文字证据 `app-menu-verify-en.log` / `app-menu-verify-zh.log` |

**字符串与目录约定**

- 源 msgid（`extension.js` 内）必须为英文：`Desktop`, `No active window`, `New Window`, `Windows`, `Minimize`, `Maximize`, `Restore`, `Close Window`, `Quit %s`, `Search apps, settings and calculator…`, `Suggestions`, `Searching…`, `No results`, `No suggestions`。
- 翻译文件位置：`packaging/macos-ui-shell/src/locale/<lang>/LC_MESSAGES/<uuid>.po`，构建时 `msgfmt --check` 编译到扩展目录 `locale/<lang>/LC_MESSAGES/<uuid>.mo`（当前 `zh_CN` 覆盖 `macos-top-bar@macos-ui.local` 与 `macos-spotlight@macos-ui.local`）。
- GTK4/GTK3 用户 CSS、Shell 主题与第三方应用字符串不在本约定内；`metadata.json` 保持英文源文。

## 4. 验收标准

- [x] **AC-1** Given `LANG=en_US.UTF-8`（系统当前默认）when 无头 Shell 加载已安装 `macos-ui-shell 0.12.0` 并检查顶栏无窗口标签与 Spotlight then 顶栏显示 `Desktop`、Spotlight 占位 `Search apps, settings and calculator…`、分组 `Suggestions`、无结果 `No results`；整个 UI dump 无中文字符；`tests/localization/verify-localization.sh` en 7/7 PASS。
- [x] **AC-2** Given `LANG=zh_CN.UTF-8 LANGUAGE=zh_CN` when 同上 then 显示 `桌面`、`搜索应用、设置和计算器…`、`建议`、`无匹配结果`；zh 7/7 PASS。
- [x] **AC-3** Given 两种系统语言 when 打开应用名菜单并执行新建窗口/最大化还原/窗口切换/最小化/退出/无窗口空态 then 所有动作文案使用对应语言（en：`New Window...Quit <app>`；zh：`新建窗口...退出 <app>`），菜单行为回归全部通过：`verify-app-menu.sh` en_US **33 passed / 0 failed**、zh_CN **33 passed / 0 failed**。
- [x] **AC-4** Given `packaging/macos-ui-shell` 构建安装 when 检查扩展源码与安装目录 then 源码 `extension.js/json/css` 不再含硬编码中文字符串；`msgfmt --check` 无错误；安装包包含 `locale/zh_CN/LC_MESSAGES/<uuid>.mo`（`verify-install.sh` PASS）。
- [ ] **AC-5** Given 未提供翻译的其他系统语言（如 fr_FR/en_GB）when 启动会话 then 回退英文且无异常；理论由 gettext 源 msgid 保证，本轮未在无头环境穷举其他 locale。
- [ ] **AC-6** Given 读屏、高对比度、200% 文字缩放、RTL、超长中文/英文翻译 when 操作 then 无截断/重叠/可访问名称缺失；当前仅验证 en_US/zh_CN 常规无头 UI，待补。
- [ ] **AC-7** Given 真实 RDP/物理会话 from existing user `lyobin`（显式 enabled-extensions 列表）when 升级 `macos-ui-shell 0.12.0` 后重新登录 then 当前活动会话重启后新代码与本地化生效、无错误；本次安装包已更新系统文件，但活动 RDP Shell 仍运行旧 0.10.0 进程，待重新登录复验。
- [x] **AC-8** Given 安装/卸载测试脚本 when `verify-install.sh` 运行 then locale catalog 存在性检查与既有扩展/默认值检查 ALL PASS（`shell-package-verify-0.12.0.log`）；`verify-uninstall.sh` 随扩展目录删除清理 `.mo`（未在活动会话执行 purge）。

## 5. 涉及面

- 组件 / 文件：
  - `packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/extension.js`（`initTranslations()`、`gettext` 包装、全部菜单/空态标签；`_truncateLabel` 保留完整 accessible name）
  - `packaging/macos-ui-shell/src/extensions/macos-spotlight@macos-ui.local/extension.js`（`initTranslations()`；hint/heading/status 全部 gettext）
  - `packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/macos-top-bar@macos-ui.local.po`、`macos-spotlight@macos-ui.local.po`
  - `packaging/macos-ui-shell/debian/rules`（`msgfmt --check` 编译并安装到各扩展 `locale/zh_CN/LC_MESSAGES/<uuid>.mo`）
  - `packaging/macos-ui-shell/debian/control`（Build-Depends 增加 `gettext`）
  - `packaging/macos-ui-shell/src/extensions/*/metadata.json`（version 2→3）
  - `packaging/macos-ui-shell/debian/changelog`（0.12.0）
  - `tests/localization/verify-localization.sh` / `verify-localization.py`
  - `tests/window-controls/verify-app-menu.sh`（locale-aware 期望与窗口列表过滤；编译 zh_CN 目录）
  - `tests/window-controls/harness-extension/extension.js`（DumpUi 输出 `hint` 供本地化断言）
  - `tests/system-shell-package/verify-install.sh`（locale `.mo` 存在性检查）
- 依赖 / 前置 Feature：FEAT-2026-12-20-003（应用名菜单，文案来源）、FEAT-2026-12-18-005（顶栏）、FEAT-2026-12-18-006（Spotlight）、FEAT-2026-12-18-010（扩展包）。
- 需要新增或更新的测试：`tests/localization/`（新增双语言无头断言）；`tests/window-controls/verify-app-menu.sh`（更新为系统语言驱动；需 `msgfmt`）。

## 6. ADR 判定

- 判定：`no_adr`
- 关联 ADR：无
- 理由：使用 GNOME Shell 扩展公开 API `Extension.initTranslations()/gettext()` 与标准 gettext `.mo` 数据文件，仅调整扩展内 UI 字符串资源与打包安装路径；不触碰 Shell/Mutter 私有接口或系统包边界，无需新 ADR。

## 7. 验证证据

- 实现版本：`macos-ui-shell 0.12.0`（目标机 Ubuntu 26.04.1 / GNOME Shell 50.1 / 系统 `LANG=en_US.UTF-8`，同时 `zh_CN.utf8` locale 可用）。
- 构建/安装：
  - `message` 编译：`msgfmt --check` 对两个 `zh_CN.po` 校验无错误；rules 安装到
    `/usr/share/gnome-shell/extensions/macos-top-bar@macos-ui.local/locale/zh_CN/LC_MESSAGES/macos-top-bar@macos-ui.local.mo`（799B）与
    `/usr/share/gnome-shell/extensions/macos-spotlight@macos-ui.local/locale/zh_CN/LC_MESSAGES/macos-spotlight@macos-ui.local.mo`（720B）。
  - `tests/system-shell-package/verify-install.sh`：**ALL PASS**（包含 locale catalog 存在性断言；日志 `Features/assets/FEAT-2026-12-20-004/shell-package-verify-0.12.0.log`）。
- 双语言无头验证：`tests/localization/verify-localization.sh`（安装版，独立测试 HOME/XDG_RUNTIME_DIR + 私有 D-Bus + 虚拟显示器；日志 `localization-verify.log`）：
  - **en**（`LANG=en_US.UTF-8 LANGUAGE=en`）：顶栏 `Desktop`；Spotlight hint `Search apps, settings and calculator…`；分组 `Suggestions`；无结果 `No results`；UI dump 无任何中文字符 — 7/7 PASS。
  - **zh**（`LANG=zh_CN.UTF-8 LANGUAGE=zh_CN`）：顶栏 `桌面`；hint `搜索应用、设置和计算器…`；分组 `建议`；无结果 `无匹配结果` — 7/7 PASS。
  - 证据截图：`Features/assets/FEAT-2026-12-20-005/localization-en-spotlight.png`、`localization-zh-spotlight.png`；UI dump：`ui-localization-en*.txt`、`ui-localization-zh*.txt`。
- 应用名菜单双语言交互验证（源码模式 + 编译 zh_CN `.mo`）：`tests/window-controls/verify-app-menu.sh`
  - en_US：**33 passed / 0 failed**（`Features/assets/FEAT-2026-12-20-005/app-menu-verify-en.log`）；
  - zh_CN：**33 passed / 0 failed**（`app-menu-verify-zh.log`）；同时修正测试中按英文窗口标题过滤窗口列表的问题（改为按本地化 `app_name`）。
- 源码清查：扩展 `extension.js` / `metadata.json` / `stylesheet.css` 中不再存在中文硬编码 UI 字符串；仅 `.po` 翻译目录包含中文。
- 未验证/待补：AC-5 其他系统语言回退实测、AC-6 读屏/高对比度/200% 文字缩放/RTL/超长翻译、AC-7 真实 RDP 活动会话重登后的本地化视觉（当前会话仍在旧 0.10.0 进程，安装包已更新）；`metadata.json` 名称/描述仍为英文源文。状态保持 `implemented`，不置 `verified`。
- 验证人 / 日期：2026-12-20（无头双 locale 会话 + 应用菜单交互测试 + 安装验证）。

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-20 | → proposed | 用户指出语言统一性问题：“跟随系统语言”；发现系统 `en_US.UTF-8` 下顶栏/Spotlight/应用菜单仍显示硬编码中文；起草 gettext 本地化方案与验收标准；ADR 判定 `no_adr` |
| 2026-12-20 | proposed → accepted | 确认采用 GNOME 扩展公开 gettext API：英文源 msgid + zh_CN `.po/.mo`，其他语言回退英文；系统语言切换重登生效 |
| 2026-12-20 | accepted → in_progress | 替换 `macos-top-bar` 与 `macos-spotlight` 全部硬编码字符串；新增 PO 目录、rules/control gettext 构建；更新 app-menu 测试与新增 localization 测试 |
| 2026-12-20 | → implemented | `macos-ui-shell 0.12.0` 安装；localization en/zh 7+7 PASS；app-menu en/zh 33+33 PASS；`verify-install.sh` ALL PASS；证据与截图归档；其他 locale/无障碍/RDP 重登待补，状态 implemented |
