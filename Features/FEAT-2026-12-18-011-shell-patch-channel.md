---
id: FEAT-2026-12-18-011
type: feature
title: "L2 下游补丁通道（gnome-shell/mutter 补丁源与 SRU 重基流程）"
status: implemented
priority: P3
area: "其它"
created: 2026-12-18
updated: 2026-12-18
adr_decision: linked
adr_refs: [ADR-0004]
commits: []
verified_at: null
---

# FEAT-2026-12-18-011: L2 下游补丁通道（gnome-shell/mutter 补丁源与 SRU 重基流程）

## 1. 目标与非目标

- **目标**：建立一个**条件性**的 L2 通道（独立 `macos-ui-patches` 源/PPA），用于承载必须修改 `gnome-shell` / `mutter` 内部的已批准 Feature：以 Ubuntu 源码包（`debian/patches` quilt 系列）应用本地补丁、按 26.04（GNOME 50.1）系列构建、在任何 Ubuntu 安全/更新上传（SRU）后自动检测并重建；版本策略保证**永不阻塞 Ubuntu 安全更新**（不用 epoch 压过归档版本），补丁被新版本顶掉时可观测、可告警、可重放。
- **非目标（明确不做）**：
  - 本 Feature 不定义任何具体补丁内容；每个需要补丁的行为必须先有自己的 Feature 且通过 ADR 闸门（例如 007/008/009 若从扩展方案升级为补丁方案）。
  - 不做整套 Ubuntu 衍生版/ISO（L3 不在当前规划）；不打包 `libadwaita`/`gtk`/Qt 修改（若未来需要，另立 Feature 与 ADR）。
  - 不使用 epoch 版本号或 apt pin 强制压住 Ubuntu 安全更新；不修改 Ubuntu 归档本身。
- **用户价值 / 成功指标**：当某个已批准补丁合入通道后，能在 26.04 目标机通过签名源安装带补丁的 gnome-shell/mutter；Ubuntu 发布新 SRU 时，apt 优先升级到 Ubuntu 官方版本（补丁自动让位而非阻塞安全更新），同时流水线在 N 天内产出重基后的补丁构建；`apt-cache policy` 可复现验证排序规则。

## 2. 入口与交互规范

| 场景 | 触发方式 | 系统反馈 | 约束 |
|---|---|---|---|
| 默认态 | 向补丁源添加首个已批准补丁并发布 | 目标机 `apt install gnome-shell` 从补丁源取得带补丁构建（版本形如 `50.1-0ubuntu1+macos1~ubuntu26.04.1`） | 版本必须高于当前归档基线且低于可预见的下一 Ubuntu 上传；**不得使用 `1:` epoch** |
| 悬停 / 按下 / 禁用 | 不适用（包管理流程） | 不适用 | 不适用 |
| 键盘操作 | 不适用 | 不适用 | 不适用 |
| 触控 / 指针 | 不适用 | 不适用 | 不适用 |
| 空态 / 加载 / 错误 / 边界 | 源为空（无补丁）；Ubuntu 上传新版本（如 `50.1-0ubuntu1.5`/`50.1-0ubuntu2`）；构建失败；补丁无法 rebase；用户卸载补丁源 | 空通道不发布包、不影响任何用户；新 SRU 到来时 apt 默认升级到官方包（补丁消失）并触发重建任务与告警；构建/rebase 失败时通道保留上一个可用构建并在监控中标记失败；移除源并 `apt install gnome-shell resolute-updates` 可回到官方包 | 安全更新路径优先于本地补丁；本地补丁不能静默丢失（必须有告警与工单） |
| 辅助功能 | 补丁涉及动画/手势时 | 各补丁对应 Feature 必须验证减少动画/键盘替代；本通道验收检查其证据存在 | 不引入仅靠动画/手势的交互 |

- **状态定义与转移**：通道状态：`未启用（空）→ 已启用（1 个以上补丁构建）→ SRU 触发重建（pending-rebase）→ 新构建发布 / 官方版顶替（patch-inactive 告警）`。
- **输入校验与失败提示**：构建脚本校验源版本基线、quilt 系列 `debian/patches/series` 可干净应用、`debian/changelog` 版本符合策略（无 epoch、含 `+macosN~ubuntu26.04.M` 后缀）、生成 `dists/resolute` 签名 Release；失效补丁/构建失败写日志并发出告警，不发布半成品。

## 3. 视觉规范

| 项 | 规范 |
|---|---|
| 布局 / 尺寸 / 间距 | 不适用（无用户界面） |
| 字体 / 字重 / 层级 | 不适用 |
| 颜色 / 主题 token | 不适用 |
| 图标 / 图片 / 资源 | 不适用 |
| 明暗主题 / 高对比度 | 不适用（补丁视觉由对应 Feature 定义验收） |
| HiDPI / 缩放 | 不适用 |
| 动画 / 时长 / 缓动 | 不适用 |
| 参考图 | 无 |

- **与 GNOME HIG / libadwaita 的一致性说明**：不适用；补丁内容须遵守对应 ADR 的边界，不在此重复。

## 4. 验收标准

- [ ] **AC-1** Given 26.04 源码基线 `gnome-shell 50.1-0ubuntu1` 与一个已批准的测试补丁 when 运行通道构建 then 产出签名源中可安装的带补丁包，`debian/patches/series` 干净应用，`apt-cache policy gnome-shell` 显示候选版本为补丁版本且高于归档基线。
- [x] **AC-2** Given 补丁源版本 `50.1-0ubuntu1+macos1~ubuntu26.04.1` when 与模拟的下一次 Ubuntu 上传版本（如 `50.1-0ubuntu1.5`）比较 then apt 排序选择 Ubuntu 官方版本（`dpkg --compare-versions` 与 `apt-cache policy` 证据），证明不阻塞安全更新；确认未使用 epoch。
- [x] **AC-3** Given Ubuntu 发布新 SECURITY/updates 版本 when 运行版本监测任务 then 在约定时限（≤ 2 个工作日）内生成重建任务/工单并发出“补丁已被官方版顶替”告警；重建成功后新补丁版本重新成为候选（演示脚本或干跑日志作为证据）。
- [ ] **AC-4** Given 补丁构建失败或 rebase 冲突 when 运行通道 then 不发布损坏包，保留上一可用构建并标记失败状态/告警；`reprepro`/发布目录不出现半成品或未签名索引。
- [ ] **AC-5** Given 用户移除补丁源 when 执行 `apt update && apt install gnome-shell` then 回到官方 resolute 版本；`dpkg -l gnome-shell` 显示官方版本号；系统可正常登录 Wayland 会话；补丁相关文件不残留。
- [ ] **AC-6** Given 通道发布的每个补丁包 when 检查文档 then 对应 Feature 与已接受 ADR 中的边界/复审条件/上游关系链接齐全；`revisit_after` 与升级到 GNOME 51/52 的重做检查项已记录。

## 5. 涉及面

- 组件 / 文件：
  - 通道仓库结构（建议独立目录/仓库）：`debian/patches/series`、补丁文件、`debian/changelog` 脚本、`scripts/check-sru.sh`、`scripts/rebuild.sh`、`scripts/publish-repo.sh`（reprepro/aptly + GPG）
  - 目标机源配置示例：`/etc/apt/sources.list.d/macos-ui-patches.sources`（deb822，`Signed-By` 指向本地 keyring，不用 `apt-key`）
  - 构建依赖：`dpkg-dev`/`debhelper`/`devscripts`/`quilt`、Launchpad PPA 或自建源工具（`reprepro`/`aptly`）
- 依赖 / 前置 Feature：作为通道本身依赖已通过的触发 Feature 与 ADR（当前尚无；首个具体补丁 Feature 需先经 ADR 闸门）；不依赖 001–010 的实现，但共用 002/010 的构建与发布基础设施约定。
- 需要新增或更新的测试：版本排序断言脚本（`dpkg --compare-versions` 用例表）、SRU 监测干跑、rebase 演练（在临时目录用真实源码包与 `quilt push -a`）、发布签名验证（`apt-get update` 无 NO_PUBKEY）。

## 6. ADR 判定

- 判定：`linked`
- 关联 ADR：[ADR-0004](../ADR/v0.2/ADR-0004-patch-channel-versioning-sru-policy.md)
- 需要 ADR 的原因：该通道涉及长期保留本地补丁、版本策略与安全更新取舍（禁止 epoch / SRU 自动让位 / 重建 SLA）、每次 Ubuntu 点版本升级的 rebase 成本与退出条件，属于典型的“半年后还敢不敢留、为什么留”决策；且具体补丁还需各自 ADR。

## 7. 验证证据

- 实现位置：`packaging/macos-ui-patches/`：`baseline.env`（gnome-shell `50.1-0ubuntu1.5`、mutter `50.1-0ubuntu2.6`、policy `no-epoch-sru-yields`）、`patch-version.sh`、`check-sru.sh`、`rebuild.sh`、`publish-repo.sh`、`approved.list`（空）、`patches/README.md`、`README.md`；测试 `tests/patch-channel/test-version-policy.sh`
- 目标机（Ubuntu 26.04.1）实际运行（`Features/assets/FEAT-2026-12-18-011/host-patch-channel-test.log`）：
  - `patch-version.sh 50.1-0ubuntu1.5 1 26.04.1` → `50.1-0ubuntu1.5+macos1~ubuntu26.04.1`；带 epoch base（`1:...`）被拒绝（非零退出）
  - `dpkg --compare-versions` 断言全部 PASS：`patched > base`；`50.1-0ubuntu1.6 > patched`（下一次 Ubuntu 上传/SECURITY 自动胜出，不阻塞安全更新）；`50.1-0ubuntu2 > patched`；无 epoch
  - `publish-repo.sh --check-version` 接受策略版本、拒绝 epoch 版本、拒绝缺 `~ubuntu26.04.1` 后缀版本；`approved.list` 为空时对空目录发布尝试返回退出码 11（空通道拒绝发布）
  - `check-sru.sh` 真实归档对照：`OK: gnome-shell archive=50.1-0ubuntu1.5 base=50.1-0ubuntu1.5`、`OK: mutter archive=50.1-0ubuntu2.6 base=50.1-0ubuntu2.6`（退出 0）；用 `OVERRIDE_GNOME_SHELL=50.1-0ubuntu1.6` 模拟新 SRU：输出 `REBUILD_NEEDED gnome-shell base=50.1-0ubuntu1.5 archive=50.1-0ubuntu1.6`、退出 10；`--dry-run` 不写告警文件；非 dry-run 写入 `ALERT_FILE` 告警日志
  - `rebuild.sh gnome-shell <demo-patchset> --dry-run`：正确计算策略版本并打印计划步骤，`DRY-RUN: no source fetched; no build performed`（不抓源码/不构建）
  - 全部测试脚本：`PATCH CHANNEL TESTS: ALL PASS`
- 未验证项（状态保持 implemented，不置 verified）：
  - AC-1 真实获取 Ubuntu 源码包、应用测试补丁、`dpkg-buildpackage` 构建带补丁 gnome-shell/mutter 并发布到真实签名 PPA/自建源（需要 deb-src、构建依赖与发布凭据；当前通道为空）
  - AC-2 的 `apt-cache policy` 实测证据（排序规则已用 `dpkg --compare-versions` 验证；未在真实签名源上安装比较）
  - AC-3 的真实定时任务/工单系统集成（脚本输出/告警文件与退出码已实测；未接 cron 或 issue tracker）
  - AC-4 真实 rebase 冲突/构建失败演练（脚本有缺失 META/缺 patch/版本非法校验，但未在真实 gnome-shell 源码上演练 quilt rebase）
  - AC-5 在目标机添加/移除补丁源后 `apt install gnome-shell` 回到官方版本（通道尚未发布任何包，无实际版本可切换）
  - AC-6 具体补丁的 Feature/ADR/上游链接/`revisit_after` 文档（通道模板与 `patches/README.md` 已就绪；尚无具体补丁条目）
- 验证人 / 日期：2026-12-18（版本策略、脚本干跑与告警逻辑在 Ubuntu 26.04 目标机实测）；状态 implemented

## 8. 生命周期记录

| 日期 | 状态变更 | 说明 / 证据 |
|---|---|---|
| 2026-12-18 | → proposed | 创建规划草案；通道职责、版本策略与验收标准起草；ADR 闸门判定为需要 ADR（`pending`）；等待范围确认后建 ADR |
| 2026-12-18 | proposed → accepted | ADR 草案获接受并落入 `ADR/v0.2/ADR-0004-patch-channel-versioning-sru-policy.md`；`adr_decision: linked`、`adr_refs: [ADR-0004]`；开始实现通道脚本 |
| 2026-12-18 | accepted → implemented（策略/脚本验证通过，无具体补丁） | 新增 `packaging/macos-ui-patches/` 全套通道脚本与空通道策略；Ubuntu 26.04 目标机 `test-version-policy.sh` ALL PASS（无 epoch、SRU 排序胜出、空通道拒绝发布、SRU 监测退出 10 并写告警）；真实源码构建/签名源发布/真实 rebase 演练与具体补丁待后续 Feature+ADR 触发 |
