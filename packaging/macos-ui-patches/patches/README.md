# patches/

当前**没有已批准的补丁**（空通道，不发布任何包）。

添加补丁前必须满足：

1. 存在触发源 Feature（`Features/FEAT-*.md`）且已通过 ADR 闸门（在 `ADR/vX.Y/` 中）。
2. 在此目录创建 `patches/<feature-id>/`，包含：
   - `*.patch`（quilt 兼容的 `-p1` 补丁，文件名以序号开头，保证应用顺序稳定）；
   - `META`：`FEATURE=`、`ADR=`、`UPSTREAM=`（无则写 `none`）、`REVISIT_AFTER=`、`GNOME_NEXT_CHECK=`。
3. 在 `../approved.list` 中逐行登记 `<feature-id>`（`#` 开头为注释；空文件/仅注释表示空通道）。
4. 更新 `../baseline.env` 的 `*_SOURCE_BASE` 为当前 Ubuntu 源包版本，然后按 `../README.md` 构建与发布。
