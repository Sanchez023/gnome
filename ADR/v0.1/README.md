# ADR 决策基线 v0.1

| 项 | 值 |
|---|---|
| 版本 | `v0.1` |
| 上一基线 | `无` |
| 冻结日期 | 2026-12-18 |
| 变更级别 | `minor` |
| 本版触发源（可选） | `FEAT-2026-12-18-007`、`FEAT-2026-12-18-008` |

## 1. 生效决策

| ADR | 主题 | 状态 | 触发源 | 记录位置 |
|---|---|---|---|---|
| ADR-0001 | 全局菜单栏采用 Shell 扩展读取 org.gtk.Menus，不合成假菜单 | `accepted` | FEAT-2026-12-18-007 | [`v0.1/ADR-0001-global-menu-via-extension-org-gtk-menus.md`](./ADR-0001-global-menu-via-extension-org-gtk-menus.md) |
| ADR-0002 | 魔术灯最小化以 Shell 扩展 monkeypatch 实现，不打 Shell 包补丁 | `accepted` | FEAT-2026-12-18-008 | [`v0.1/ADR-0002-magic-lamp-minimize-extension-monkeypatch.md`](./ADR-0002-magic-lamp-minimize-extension-monkeypatch.md) |

## 2. 本版变更

- **新增**：ADR-0001 — 全局菜单栏读取 org.gtk.Menus 的扩展边界与不合成假菜单承诺；ADR-0002 — 魔术灯最小化的扩展 monkeypatch 边界与退出条件
- **替代 / 废弃**：无
- **修改边界（major 必填，minor 写“无”）**：无
- **升版原因**：首次接受 ADR，建立首个决策基线 `v0.1`（首批 2 条 ADR 同批接受）

## 3. 已退出基线

| ADR | 主题 | 原状态 | 退出原因 | 后续 / 替代者 |
|---|---|---|---|---|
| 无 | — | — | — | — |

## 4. 复审提醒

- `2027-06-18`：复审 ADR-0001 — 全局菜单边界与对上游变化的适配
- `2027-06-18`：复审 ADR-0002 — 魔术灯上游关系、降级/退出条件与私有 API 稳定性
- 条件触发：升级 GNOME 51/52；GNOME Shell 面板/菜单/WindowManager 内部重构；GTK org.gtk.Menus/org.gtk.Actions 导出方式变化；上游原生提供全局菜单或 genie 效果

## 5. 本版说明

- 与上一版相比的口径变化（若没有就写“无”）：无（首批基线）
- 已知风险或待观察项：
  - ADR-0001：现代应用（libadwaita/Qt/Electron 等）多数不导出菜单，覆盖有限；D-Bus 代理需设超时并在应用切换时正确清理
  - ADR-0002：monkeypatch 依赖 `Main.wm._shouldAnimateActor` 与 `_shellwm` 完成信号；GNOME 51 起内建 reduced-motion；`Clutter.DeformEffect` 在软件渲染/NVIDIA 上的开销需实测
