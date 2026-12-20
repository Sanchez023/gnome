---
id: ADR-0004
type: adr
title: "L2 下游补丁通道独立版本源、无 epoch、SRU 自动让位与重建"
status: accepted
version: v0.2
date: 2026-12-18
updated: 2026-12-18
triggers: [FEAT-2026-12-18-011]
supersedes: []
superseded_by: null
revisit_after: 2027-06-18
review_when:
  - "Ubuntu 26.04 停止支持或升级到 28.04 LTS 时"
  - "需要合入第一条具体 gnome-shell/mutter 补丁时"
  - "出现必须用 epoch 才能解决的问题时（先重审本 ADR）"
---

# ADR-0004: L2 下游补丁通道独立版本源、无 epoch、SRU 自动让位与重建

> **一句话结论**：为了给 FEAT-2026-12-18-011 提供可审计、不阻塞安全更新的下游补丁通道，我们选择建立独立的签名 apt 源（Launchpad PPA 或自建 reprepro/aptly），只承载 `debian/patches` quilt 补丁重建的 gnome-shell/mutter 源码包，版本采用无 epoch 的 `+macosN~ubuntu26.04.M` 后缀，使 Ubuntu 的 SECURITY/updates 上传永远按版本排序胜出（补丁自动让位，同时触发监测与重建任务）；代价是补丁可能在新 SRU 到来后到重建发布前暂时失效，且每个补丁都需要自己的 Feature+ADR；当通道不再有补丁需求或流程被替代时移除。

## 1. 触发源（Trigger）

- [FEAT-2026-12-18-011](../../Features/FEAT-2026-12-18-011-shell-patch-channel.md)：要求建立条件性 L2 通道，承载已批准的下游 gnome-shell/mutter 补丁并保证不阻塞安全更新、可回滚、SRU 后可观测重建。

## 2. 背景与约束（Context）

- 目标基线：Ubuntu 26.04 LTS（resolute，GNOME 50.1；gnome-shell 50.1-0ubuntu1.x / mutter 50.1-0ubuntu2.x），Wayland-only。
- 上游/发行版限制：Ubuntu 每个 SRU 会更新 gnome-shell/mutter 包；PPA 中带 `+macos1` 的版本排序高于归档基线但低于后续安全更新；若加 epoch `1:` 会反过来压过所有安全更新，直到手动重建，风险不可接受。
- 为什么现有通道不足：L0 配置与 L1 扩展无法满足需要改 Shell/Mutter 内部的需求；目前没有已批准的必须补丁，本通道先建能力后按需承载。
- 约束：不修改 Ubuntu 归档；不使用 epoch/pinning 阻塞安全更新；不发布半成品或未签名索引；每个具体补丁必须有独立 Feature+ADR；空通道不发布任何包。

## 3. 决策（Decision）

- **决定做什么**：在独立仓库/目录建立 `macos-ui-patches` 通道：
  - 以 Ubuntu 源码包为基线，在 `debian/patches/series` 应用已批准 quilt 补丁，按 26.04（resolute）系列构建；
  - 版本格式 `50.1-0ubuntu1+macosN~ubuntu26.04.M`（或对应上游基线 + 后缀），**禁止使用 epoch**；
  - 发布到独立签名 apt 源（Launchpad PPA 或自建 reprepro/aptly + GPG，deb822 `.sources` 配置示例）；
  - 提供 `scripts/check-sru.sh`、`scripts/rebuild.sh`、`scripts/publish-repo.sh` 与版本排序断言脚本：检查 Ubuntu 新版本、发现后触发重建任务/告警、构建/签名/发布校验；
  - 补丁元数据文档记录触发 Feature、已接受 ADR、上游 issue/MR、`revisit_after` 与升级到 GNOME 51/52 的重做检查项。
- **落点层级**：`其它`（下游源码包打包与 apt 发布通道；具体补丁改动 gnome-shell/mutter）
- **对外可观察行为**：当通道有构建时，安装补丁源的目标机 `apt-cache policy gnome-shell` 显示补丁版本为候选且高于归档基线；Ubuntu 发布新 SECURITY 版本时 apt 选择官方更新（不阻塞安全更新）并触发重建告警；移除源后可干净回到官方包。

## 4. 修改边界（Boundary）

| 项 | 内容 |
|---|---|
| 允许修改的组件 / 文件 | `packaging/macos-ui-patches/`（脚本、版本策略、发布配置、文档）与未来具体补丁对应的源包工作树；`tests/` 下版本排序与通道演练脚本；本 ADR 与 FEAT-011 |
| 明确不修改、不承诺的部分 | 不修改 Ubuntu 归档本身；不使用 epoch 或 apt pin 压过安全更新；不在空通道发布占位包；不在本 ADR 定义任何具体补丁内容（具体补丁须各自 Feature+ADR）；不承诺 26.10/28.04 行为（需按系列重建与复审） |
| 触碰的接口（公开 API / 私有 API / 内部信号 / 调试接口） | Launchpad PPA 或自建 apt 源签名协议；Debian 版本排序规则；Ubuntu 源码包 `debian/patches` quilt；`apt-cache policy`/`dpkg --compare-versions` 行为 |
| 补丁规模与侵入性 | 通道本身小；具体补丁规模按各自 ADR 评估（当前无补丁） |
| 与上游最可能冲突的位置 | 每次 Ubuntu gnome-shell/mutter SRU 更新会改动源包上下文导致 quilt 补丁冲突；大版本升级（GNOME 51/52）导致补丁全面重基 |

## 5. 上游关系与退出条件（Upstream & Exit）

- **上游 issue / MR / 设计讨论**：当前无具体补丁，无上游 issue/MR；未来每个补丁必须在文档列出对应上游链接或说明“无”。
- **可删除本改动的前提（满足任一）**：
  - 不再有任何已批准的下游补丁 Feature（通道为空且规划不再需要）；
  - 所有补丁已被上游吸收或上游修复使补丁不再必要；
  - Ubuntu 停止支持 26.04 或升级到下一 LTS 后通道按新系列重建/废弃。
- **最晚复审日期**：以 frontmatter 的 `revisit_after` 为准（2027-06-18）
- **提前触发复审的条件**：合入第一条具体补丁前；出现必须使用 epoch 才能解决的问题前；Ubuntu 更改 PPA/签名策略时；26.04 生命周期结束前
- **移除时要同步回滚的测试 / 配置 / 文档**：删除或清空补丁源发布索引与补丁源配置示例文档、移除 `tests/` 版本策略断言中不再适用的部分、在 FEAT-011/相关补丁 Feature 记录移除结论

## 6. 代价与风险（Cost）

- **升级 / rebase 成本**：每次 gnome-shell/mutter SRU 需检查/重基补丁并重建上传；GNOME 大版本升级通常需要重写补丁。
- **行为漂移 / 兼容风险**：无 epoch 策略下 Ubuntu 官方更新会先于重建发布接管（补丁暂时消失），因此必须监控“补丁被官方版顶替”并尽快重发；若重建过慢，用户期间使用官方无补丁行为——这是为了安全更新优先而接受的取舍。
- **性能 / 安全 / 无障碍影响**：优先保证安全更新不被阻塞；补丁代码正确性/无障碍由具体补丁 Feature+ADR 验证。
- **测试与维护成本**：需要版本排序断言、quilt rebase 演练、签名/发布校验、SRU 监测干跑与每周维护；通道本身在没有补丁时零构建成本。
- **不做的代价**：需要改 Shell/Mutter 内部的 Feature 永远无法交付，或者只能以“带 epoch 阻塞安全更新”的高风险方式交付。

## 7. 备选方案（Alternatives）

| 方案 | 不选的原因 | 什么条件下改选 |
|---|---|---|
| 不建通道，只用 L0/L1 | 无法承载必须修改 Shell/Mutter 内部的已批准需求 | 若所有需求都能以配置/扩展满足 |
| 带 epoch 的同源包 | 会静默压过 Ubuntu 安全更新，安全风险不可接受 | 无（除非安全团队重新评估并新 ADR 替代） |
| 自维护整套衍生发行版 | 基础设施成本极高，超出当前项目范围 | 项目升级为独立发行版/remix 时 |
| 独立 PPA + 无 epoch + SRU 重建（本决策） | 补丁会短暂让位、需要监控 | — |

## 8. 后果与验证（Consequences & Verification）

- **正面结果**：安全更新永远优先；补丁生命周期、版本策略和发布校验可审计；空通道不产生发布物。
- **负面结果 / 已接受的取舍**：Ubuntu SRU 后到重建发布前补丁不生效，需要监测告警。
- **验证要求与位置**（结果明细以触发源为准，ADR 不随实现进度改写）：
  - 回归测试：`tests/patch-channel/` 的 `dpkg --compare-versions` 排序断言、`check-sru.sh` 干跑、`publish-repo.sh` 签名校验
  - 功能验收：见 FEAT-2026-12-18-011 的 AC-1..AC-6

## 9. 版本与来源

- 首次进入基线：[v0.2 基线清单](./README.md)
- 替代旧 ADR：`无`
- 后续变化（被替代、复审、废弃）只更新 frontmatter 与各版基线清单，**不修改本 ADR 正文**。
