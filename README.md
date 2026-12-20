<div align="center">

# macOS-style GNOME

<sub><strong>English</strong> · <a href="README.zh-CN.md">简体中文</a></sub>

**Bringing macOS's sense of order to native Ubuntu GNOME 50.**

No desktop swap · no hacking upstream archive packages · no faking platform capabilities  
Every change—from the top bar, Spotlight and traffic lights to minimize effects and touchpad gestures—ships with design tokens, ADR decision records and re-runnable verification evidence.

[![Ubuntu](https://img.shields.io/badge/Ubuntu-26.04%20LTS%20(resolute)-E95420?style=flat-square&logo=ubuntu&logoColor=white)](#)
[![GNOME Shell](https://img.shields.io/badge/GNOME%20Shell-50.1-4A86CF?style=flat-square&logo=gnome&logoColor=white)](#)
[![Wayland](https://img.shields.io/badge/Session-Wayland%20only-1F1F1F?style=flat-square&logo=wayland&logoColor=white)](#)
[![GTK](https://img.shields.io/badge/GTK-4.22%20%C2%B7%20libadwaita%201.9-7E57C2?style=flat-square&logo=gtk&logoColor=white)](#)

[![Layers](https://img.shields.io/badge/Layers-L0%20%C2%B7%20L1%20%C2%B7%20L2-0B7285?style=flat-square)](#architecture)
[![Features](https://img.shields.io/badge/Features-16%20%C2%B7%201%20verified-2ea44f?style=flat-square)](#verification--tests)
[![ADR](https://img.shields.io/badge/ADR-7%20decisions%20%C2%B7%20baseline%20v2.0-6f42c1?style=flat-square)](#docs-map)
[![Tests](https://img.shields.io/badge/Tests-9%20suites-blue?style=flat-square)](#verification--tests)
[![Status](https://img.shields.io/badge/Status-active%20research-2ea44f?style=flat-square)](#verification--tests)
[![Packaging](https://img.shields.io/badge/Packaging-MIT-yellow?style=flat-square)](#license)

[Features](#features-and-screenshots) · [Architecture](#architecture) · [Quick Start](#quick-start) · [Docs Map](#docs-map) · [Contributing](#contributing)

</div>

![Desktop overview: top bar, centered clock, right status area and Spotlight launcher at 1920×1080](Features/assets/FEAT-2026-12-20-004/display-1920x1080.png)

> **Design point of view** ([`DESIGN.md`](DESIGN.md) §1): we are after "the order of macOS", not "painting GNOME to look like macOS". We keep GNOME / Yaru / libadwaita capabilities and system settings, and layer macOS's design grammar on top—proportions, type hierarchy, surface/material relationships, spacing rhythm and motion rhythm.

---

## Features and Screenshots

### App-name menu and global menu bar

The left side of the top bar shows the focused application's name. Clicking it opens a **real actions menu** derived from public `Shell.App` / `Meta.Window` APIs (new window, window list, minimize, maximize/restore, close window, quit). For GTK apps that export `org.gtk.Menus`, the top bar renders their **global menu bar** directly—reading only real exports and never synthesizing fake `File / Edit` menus. Full keyboard navigation and AT-SPI accessibility are supported.

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-light.png" width="49%" alt="App-name menu (light)" />
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-dark.png" width="49%" alt="App-name menu (dark)" />
</p>

<p align="center">
  <img src="Features/assets/DESIGN-v1.3/v13-04-global-menu-open.png" width="49%" alt="Global menu bar: menu exported by a GTK app" />
  <img src="Features/assets/FEAT-2026-12-18-007/m3-21-global-menu-file.png" width="49%" alt="Global menu bar: File menu open" />
</p>

### Spotlight-style launcher

Press <kbd>Super</kbd>+<kbd>/</kbd> to open a floating search overlay centered in the upper part of the screen. It reuses GNOME Shell's native search providers (apps, settings, calculator, files…): type to search, arrow keys to select, <kbd>Enter</kbd> to launch, <kbd>Esc</kbd> to close and return focus. GNOME's native <kbd>Super</kbd>+<kbd>Space</kbd> input-source switch is preserved. UI strings follow the system language through gettext (currently with a `zh_CN` catalog).

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-005/localization-zh-spotlight.png" width="49%" alt="Spotlight (Chinese, light)" />
  <img src="Features/assets/DESIGN-v1.3/v13-07-spotlight-results-dark.png" width="49%" alt="Spotlight results (dark)" />
</p>

### Traffic lights and window chrome

Classic 12 px red/yellow/green circular traffic lights, placed on the left (`close,minimize,maximize:`):
- **GTK4 / libadwaita**: user CSS managed by `macos-ui-user-css` overrides window control styling (deeper hues on hover/press, glyph visibility, 0.55 dimming on backdrop windows);
- **GTK3 CSD**: the same tool manages a block in `~/.config/gtk-3.0/gtk.css` (`GtkHeaderBar` / `Handy.HeaderBar` / custom `.titlebar`).

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-001/gtk3-01-light-rest.png" width="49%" alt="GTK3 CSD traffic lights (light)" />
  <img src="Features/assets/FEAT-2026-12-20-001/gtk3-05-dark-rest.png" width="49%" alt="GTK3 CSD traffic lights (dark)" />
</p>

<p align="center">
  <img src="Features/assets/FEAT-2026-12-18-001/toolkit-chrome.png" width="49%" alt="Chrome window decoration" />
  <img src="Features/assets/FEAT-2026-12-18-001/headless-04-nautilus-light.png" width="49%" alt="Files (GTK4/libadwaita)" />
</p>

### Minimize / restore effects: Genie · Scale · Suck

Three minimize/restore modes built on `Clutter.ShaderEffect` fragment shaders and frame-synchronised timelines, selected through the `gsettings` key `org.gnome.shell.extensions.macos-magic-lamp minimize-effect` (default `genie`), respecting the system reduced-motion setting. In remote-desktop or software-rendered sessions, the `macos-motion` extension restores transitions that GNOME Shell would otherwise suppress.

<p align="center">
  <img src="Features/assets/FEAT-2026-12-18-008/contact-minimize-effects.png" width="92%" alt="Genie / Scale / Suck minimize keyframes" />
</p>

### Floating bottom Dock and touchpad gestures

The Dock is configured through Ubuntu Dock's own GSettings: bottom-centered, intellihide, 48 px icons, dot running indicators, dark shrink background—no Dock replacement. The gestures extension distinguishes 3-finger and 4-finger input: native 3-finger overview/workspace swipes stay intact, 4-finger pinch opens the app grid, and unmapped 4-finger swipes are swallowed to avoid double-triggering.

<p align="center">
  <img src="Features/assets/FEAT-2026-12-18-004/m2-03-ubuntu-desktop.png" width="70%" alt="Floating bottom Dock" />
</p>

### System-wide shortcuts

GSettings defaults provide macOS-style Cmd(Super) semantics: <kbd>Super</kbd>+<kbd>Tab</kbd> switches apps, <kbd>Super</kbd>+<kbd>W</kbd> closes the window, <kbd>Super</kbd>+<kbd>H</kbd> minimizes, <kbd>Super</kbd>+<kbd>`</kbd> switches windows of the same app. It does not claim <kbd>Super</kbd>+<kbd>M</kbd> (still the notification list) or <kbd>Super</kbd>+<kbd>Space</kbd> (still input-source switching), does not swap physical keys, and never overrides values the user has explicitly set in dconf.

### Responsive layout, system language and accessibility

The top-bar app name shrinks responsively (`min(240px, max(96px, 16vw))`) and Spotlight clamps to the work area; 15 common logical resolutions from 960×540 to 3840×2160 are covered. All self-drawn strings follow the system language, and visual evidence is captured for high contrast, dark theme and 2× text scaling.

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-004/display-960x540.png" width="49%" alt="960×540 responsive layout" />
  <img src="Features/assets/FEAT-2026-12-20-004/display-3440x1440.png" width="49%" alt="3440×1440 ultrawide layout" />
</p>

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-005/localization-en-spotlight.png" width="49%" alt="English UI" />
  <img src="Features/assets/FEAT-2026-12-20-005/localization-zh-spotlight.png" width="49%" alt="Chinese UI" />
</p>

<p align="center">
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-high-contrast.png" width="49%" alt="High contrast" />
  <img src="Features/assets/FEAT-2026-12-20-003/app-menu-open-2x.png" width="49%" alt="2× text scaling" />
</p>

---

## Architecture

Every change is assigned to one of three layers by how far it moves from upstream—the further right, the more restraint and the higher the bar:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/architecture-en-dark.svg">
    <img src="docs/assets/architecture-en-light.svg" alt="Layered architecture: L0 macos-ui-defaults, L1 macos-ui-shell (6 Shell extensions) and L2 macos-ui-patches on top of Ubuntu 26.04 LTS / GNOME Shell 50.1" width="100%">
  </picture>
</p>

| Package | Layer | Role | Key constraints |
|---|---|---|---|
| `macos-ui-defaults` `0.6.0` | L0 | GSettings defaults, managed GTK4/GTK3 traffic-light user CSS, `macos-ui-user-css` tool and user systemd unit | Touches no system binaries or theme files; explicit user settings win |
| `macos-ui-shell` `0.13.0` | L1 | 6 Shell extensions + GSettings schemas + default-enabled override + `zh_CN` gettext catalogs | Requires GNOME Shell 50 only (`>= 50, < 51`); ships no `modes/ubuntu.json` |
| `macos-ui-patches` | L2 | Conditional patch channel (`rebuild.sh` / `check-sru.sh` / `publish-repo.sh`) | `approved.list` is empty, nothing is published; no epoch allowed; every patch must hang off a Feature + ADR |

---

## Quick Start

**Target baseline**: Ubuntu 26.04 LTS (resolute) · GNOME Shell 50.1 · Wayland-only · GTK 4.22 · libadwaita 1.9 · GTK 3.24 with Yaru 26.04.

```sh
# Build dependencies (on the Ubuntu 26.04 target machine)
sudo apt install build-essential devscripts debhelper dconf-cli libglib2.0-bin gettext

# 1) Build and install the L0 system defaults package
(cd packaging/macos-ui-defaults && dpkg-buildpackage -us -uc -b)
sudo apt install ./packaging/macos-ui-defaults_0.6.0_all.deb

# Existing sessions can apply the managed CSS immediately (new users get it automatically via the systemd user unit)
/usr/bin/macos-ui-user-css apply
/usr/bin/macos-ui-user-css status   # expect: gtk-4.0: present and gtk-3.0: present

# 2) Build and install the L1 Shell extension package
(cd packaging/macos-ui-shell && dpkg-buildpackage -us -uc -b)
sudo apt install ./packaging/macos-ui-shell_0.13.0_all.deb

# 3) Log out and log back in (restarting Shell on Wayland requires a fresh session)
```

> [!IMPORTANT]
> GTK3 apps read `~/.config/gtk-3.0/gtk.css` at startup, so **already-running apps must be restarted** before the new traffic lights appear.

**Verification** (run on the target machine; logs and screenshots land in the matching `Features/assets/` folder):

```sh
sudo sh tests/system-defaults/verify-install.sh          # L0 install and defaults
sh      tests/system-defaults/verify-user-css.sh         # managed CSS block semantics
sudo sh tests/system-shell-package/verify-install.sh     # L1 install and schemas
bash    tests/window-controls/capture-gtk3-states.sh     # GTK3 traffic-light pixel assertions (needs Pillow)
```

**Uninstall / rollback**:

```sh
sudo apt purge macos-ui-shell macos-ui-defaults
# prerm removes the managed blocks from each user's gtk-4.0 / gtk-3.0 gtk.css; content outside the blocks is preserved
```

---

## Verification & Tests

| Category | Count | Current status |
|---|---|---|
| ADR (architecture decisions) | 7 across baselines v0.1 → v2.0 | 5 `accepted` · 2 `superseded`; current baseline [`ADR/v2.0`](ADR/v2.0/README.md) |
| Features | 16 | 15 `implemented` · 1 `verified` (`implemented` means implemented and awaiting acceptance, not done) |
| Bugs | 2 | 2 `fixed` |
| Design spec | [`DESIGN.md`](DESIGN.md) v1.8 | design tokens, component geometry, states, motion, degradation boundaries |
| Test scripts | 9 suites (`tests/`) | target-machine / headless verification, including pixel assertions and AT-SPI checks |

Per-feature acceptance evidence (screenshots, logs, JSON assertion results) lives under `Features/assets/<FEAT-ID>/`, e.g.
[`FEAT-2026-12-20-001`](Features/assets/FEAT-2026-12-20-001/) · [`FEAT-2026-12-20-003`](Features/assets/FEAT-2026-12-20-003/) · [`FEAT-2026-12-20-004`](Features/assets/FEAT-2026-12-20-004/) · [`FEAT-2026-12-20-005`](Features/assets/FEAT-2026-12-20-005/).

---

## Known Boundaries

Following the "degradation register" of [`DESIGN.md`](DESIGN.md) §10, unreachable platform capabilities are degraded explicitly and documented—never faked:

- **St has no backdrop blur**: menus, Spotlight and the Dock substitute high-opacity material + 1 px hairline border + soft shadow for frosted glass.
- **Traffic lights**: GTK4 dot size/spacing/header-bar internals are dictated by libadwaita 1.9; GTK3 CSS has no group-hover (only the hovered button shows its glyph), does not read `gtk-dark.css`, and non-Yaru / high-contrast GTK3 themes are not separately adapted.
- **Self-drawn title bars**: Qt6 Adwaita, Firefox, Chromium / Electron / Steam, XWayland/SSD windows and strict Flatpak/Snap sandboxes at most inherit button position/order; appearance is controlled by their own toolkit.
- **Not yet verified on hardware**: real 200% Wayland UI scale (substituted by `text-scaling-factor=2.0` + 2560×1600), actual Orca speech, real touchpad hardware gestures, animation frame times under RDP/llvmpipe, GNOME 51/52 compatibility.
- **The L2 patch channel is currently empty**: it is only enabled when a behavior must change `gnome-shell` / `mutter` internals and has both a Feature and an accepted ADR.

---

## Docs Map

The detailed design, ADR, Feature, Bug and workflow documents are currently written in Chinese; English contributions are welcome.

| Path | What it answers |
|---|---|
| [`WORKFLOW.md`](WORKFLOW.md) | Documentation workflow: Bug / Feature / ADR roles, naming, state machines, ADR gate, agent start-to-finish process (original root README; read before working) |
| [`DESIGN.md`](DESIGN.md) | Global design language: color/type/spacing/radius/shadow/motion tokens, exact component geometry, states and degradation boundaries |
| [`ADR/`](ADR/README.md) | Why GNOME / Mutter / Shell is changed this way: context, decision, modification boundary, cost and review dates; current index in [`ADR/v2.0/README.md`](ADR/v2.0/README.md) |
| [`Features/`](Features/README.md) | What to build and how to accept it: interaction spec, visual spec, verifiable acceptance criteria and evidence |
| [`Bugs/`](Bugs/README.md) | What broke, how to reproduce it and how to prove the fix |
| [`packaging/`](packaging/) | Real sources of the three deliverable packages: `macos-ui-defaults`, `macos-ui-shell`, `macos-ui-patches` |
| [`tests/`](tests/) | Target-machine / headless verification scripts (install checks, visual capture, pixel assertions, accessibility checks) |
| [`note/`](note/desktop-ui-interaction-architecture.md) | Desktop UI interaction architecture notes |
| [`_templates/`](_templates/) | Bug / Feature / ADR / ADR baseline templates |

---

## Contributing

This project follows a **trigger-source-first**, documentation-driven workflow (full rules in [`WORKFLOW.md`](WORKFLOW.md)):

1. **File the trigger source first**: unexpected behavior goes into a [`Bug`](Bugs/README.md); new or changed expected behavior goes into a [`Feature`](Features/README.md) (copy from [`_templates/`](_templates/)).
2. **Pass the ADR gate**: anything that exceeds native upstream capabilities, modifies Shell/Mutter internals, keeps a local patch or carries a long-term trade-off must add or supersede an ADR under `ADR/vX.Y/`, cross-linked with its trigger source.
3. **Implement and verify**: add tests/checks, actually run them and record evidence. **A test that has not run cannot be written as pass; unverified work cannot be marked `verified`.**
4. **Close the loop**: run the Definition of Done checklist in `WORKFLOW.md` §7 before opening a PR.

> Changes that only "work on my machine" without evidence will not be merged. UI changes should include light/dark, focus, scaling and high-contrast screenshots.

---

## License

Each Debian package under `packaging/` declares the **MIT License** in its `debian/copyright` (Copyright © 2026 macOS-style GNOME UI Maintainers). The documentation and design spec do not yet carry a separate license; please credit the source when reusing them.

<div align="center">

**If this project helps you, please give it a ⭐ Star, or open an Issue / PR.**

</div>
