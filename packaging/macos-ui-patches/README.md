# macos-ui-patches（L2 下游补丁通道，FEAT-2026-12-18-011 / ADR-0004）

条件性通道：**当前没有任何已批准的补丁**，因此不发布任何包。只有当一个必须修改 `gnome-shell` / `mutter` 内部的行为先拥有自己的 Feature 且通过 ADR 闸门后，才在此添加补丁集并发布。

## 硬规则（ADR-0004）

- **禁止 epoch**：版本号不得包含 `:`；脚本会拒绝。
- **无 epoch + SRU 自动让位**：补丁版本形如 `<upstream-base>+macos<N>~ubuntu<SERIES_M>`（例如 `50.1-0ubuntu1.5+macos1~ubuntu26.04.1`）。
  - `<N>` 必须为正整数且无前导零（`1`、`2`、`10` 可，`0`/`01` 拒绝）；
  - `<SERIES_M>` 为 2–3 段点分数字（如 `26.04` / `26.04.1`），默认由 `baseline.env` 的 `CHANNEL_UBUNTU_RELEASE` 派生为 `${CHANNEL_UBUNTU_RELEASE}.1`，也可用 `SERIES_M` 覆盖；
  - 它高于同一 upstream base（`50.1-0ubuntu1.5`），从而在归档基线之上被选为候选；
  - 它低于任何后续 Ubuntu 上传（如 `50.1-0ubuntu1.6` / `50.1-0ubuntu2`），因此**安全/更新上传永远优先**，补丁会自动让位（不会被阻塞），同时由 `check-sru.sh` 监测并触发重建任务/告警。
- **空通道不发布**：`approved.list` 为空时 `publish-repo.sh` 拒绝发布（退出码 11）。
- **每个补丁**：在 `patches/<feature-id>/` 下提供 `.patch` 文件与 `META`（触发 Feature、已接受 ADR、上游链接或"none"、`revisit_after`、GNOME 51/52 重做检查项：`FEATURE=`、`ADR=`、`UPSTREAM=`、`REVISIT_AFTER=`、`GNOME_NEXT_CHECK=`），并在 `approved.list` 登记。
  - `approved.list` 有非注释条目时，`rebuild.sh` 要求 patch-set 目录名（feature-id）已登记；为空时仍可本地重建，但 `publish-repo.sh` 会拒绝发布。
- 支持两类发布：Launchpad PPA（`dput`，要求目录内至少有一个 `.changes`）或自建签名源（`reprepro`/`aptly` + GPG，deb822 `.sources` 示例见下）。

## 脚本

| 脚本 | 作用 |
|---|---|
| `patch-version.sh BASE MACOS_N SERIES_M` | 计算并校验无 epoch 的补丁版本，如 `50.1-0ubuntu1.5 1 26.04.1` → `50.1-0ubuntu1.5+macos1~ubuntu26.04.1`；拒绝 epoch、空 base、已含 `+macos` 的 base、无效 `MACOS_N`/`SERIES_M` |
| `check-sru.sh [--dry-run]` | 以 `LC_ALL=C` 比较 `apt-cache policy` 的候选版本与 `baseline.env`；若候选是通道自身版本（含 `+macos...`），先剥离该后缀再比较；有更新的官方版本时输出 `REBUILD_NEEDED`、退出码 10，并写告警文件（`--dry-run` 不写）；查不到候选时输出 `SKIP` |
| `rebuild.sh <gnome-shell\|mutter> <patch-set-dir> [--dry-run]` | 固定基线版本 `apt-get source <pkg>=<base>`（解包到全新空 `WORKDIR`）并校验 `debian/changelog` 版本；校验 `META` 字段与 `approved.list`，检查补丁/`series` 冲突，`dch -D <CHANNEL_SERIES>` 后构建（需启用 `deb-src` 与构建依赖）；`--dry-run` 只打印计划步骤，不做网络/源码操作 |
| `publish-repo.sh <deb-dir> [--dry-run]` 或 `publish-repo.sh --check-version <VER>` | 发布前校验：严格匹配 `<valid-base>+macos<N>~ubuntu<SERIES_M>`（无 epoch、base 不含 `+macos`、`N` 为无前导零正整数、`SERIES_M` 规范）、包须来自 `gnome-shell`/`mutter` 源码包（允许其同源伴生二进制包）、通道非空；`PUBLISH_MODE=ppa` 用 `dput` 发布 `*.changes`（缺失即失败）；`PUBLISH_MODE=reprepro` 用 `reprepro -b <basedir> -C main includedeb` 发布每个已校验的 `.deb` |

## 标准流程

```sh
# 1) 定期检查 Ubuntu 是否发布了比 baseline 更新的 SRU（建议每日 cron；有新版本退出 10）
packaging/macos-ui-patches/check-sru.sh

# 2) 有新版本（或新补丁）时重建（先把 baseline.env 的 *_SOURCE_BASE 更新为目标 upstream base）
#    真实构建需要 deb-src 与依赖；WORKDIR 必须是全新空目录（默认 mktemp -d）
packaging/macos-ui-patches/rebuild.sh gnome-shell packaging/macos-ui-patches/patches/<feature-id>

# 3) 校验并发布（空通道会被拒绝）
#    自建 reprepro 源：REPREPO_CONF 指向 basedir（含 conf/distributions）、basedir/conf，
#    或 basedir/conf/distributions 文件；REPREPO_DIST 默认取 baseline.env 的 CHANNEL_SERIES。
REPREPO_CONF=/srv/macos-ui-patches \
PUBLISH_MODE=reprepro \
packaging/macos-ui-patches/publish-repo.sh dist/

#    或 Launchpad PPA（目录内必须至少有一个 .changes 文件）
PPA_TARGET=ppa:user/name \
PUBLISH_MODE=ppa \
packaging/macos-ui-patches/publish-repo.sh dist/
```

`reprepro` 的仓库目录需包含 `conf/distributions`（例如 `/srv/macos-ui-patches/conf/distributions`），脚本会规范化到 basedir 后执行 `reprepro -b <basedir> -C main includedeb <dist> <deb>`。`REPREPO_CONF` 缺失或路径无效时以退出码 2 报错。`--dry-run` 只做校验，不调用 `dput`/`reprepro`。

## 目标机源配置示例（deb822，自建签名源）

```sh
cat >/etc/apt/sources.list.d/macos-ui-patches.sources <<'EOF'
Types: deb
URIs: https://repo.example.invalid/macos-ui-patches
Suites: resolute
Components: main
Signed-By: /usr/share/keyrings/macos-ui-patches.gpg
EOF
sudo apt update
apt-cache policy gnome-shell   # 有补丁发布时，候选应为 50.1-0ubuntu1.x+macosN~ubuntu26.04.1
```

## 回滚（回到官方归档版本）

`+macos...` 版本高于同基线官方版本，因此仅删除源并 `apt install` 不会自动降级（apt 默认保留已安装的较新版本）。正确步骤：

```sh
# 1) 移除/注释通道源（若配置了 pin 优先级也一并移除）
sudo rm -f /etc/apt/sources.list.d/macos-ui-patches.sources
sudo apt update

# 2) 查看官方候选版本（应低于已安装的 +macos... 版本）
apt-cache policy gnome-shell mutter

# 3) 显式降级到官方版本（apt 默认拒绝降级，需 --allow-downgrades + 显式版本号）
sudo apt-get install --allow-downgrades \
  gnome-shell=<官方版本> mutter=<官方版本>
# 或使用 apt：
# sudo apt install --allow-downgrades gnome-shell=<官方版本> mutter=<官方版本>
```

## 当前状态

- `approved.list`：空（无已批准补丁）。
- `patches/`：尚未添加补丁目录（见 `patches/README.md`）。
- 26.10（GNOME 51）需要按新系列重新建立 `baseline.env` 并重新评估每个补丁（`review_when`）。
