// macos-top-bar@macos-ui.local — FEAT-2026-12-18-005 / FEAT-2026-12-20-003 / ADR-0007
// macOS-style top bar layout for Ubuntu 26.04 / GNOME Shell 50:
//   left   : focused application name; clicking it opens the application
//            menu with real app/window actions built from public Shell/Mutter
//            APIs (new window, window list, minimize, maximize/restore, close
//            window, quit app). No synthetic File/Edit menus.
//   center : native clock (GNOME 50 already allocates dateMenu in the center box)
//   right  : native status area (Quick Settings, input source, etc.)
// Only public extension entry points, actor properties and CSS are used.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import Shell from 'gi://Shell';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const APP_MENU_CLASS = 'macos-top-bar-appmenu';

const AppNameIndicator = GObject.registerClass(
class AppNameIndicator extends PanelMenu.Button {
    _init(gettext) {
        super._init(0.0, 'macos-top-bar-app-name', false);
        this._gettext = gettext ?? (s => s);
        // Same menu geometry surface as the global menu (DESIGN.md v1.3 §5).
        this.menu.actor.add_style_class_name(APP_MENU_CLASS);

        this._label = new St.Label({
            text: this._gettext('Desktop'),
            y_align: Clutter.ActorAlign.CENTER,
            style_class: 'macos-top-bar-appname',
        });
        this._label.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        this._label.clutter_text.set_single_line_mode(true);
        this.add_child(this._label);

        this._disposed = false;
        this._lastApp = null;
        this._lastWindow = null;
        this._tracker = Shell.WindowTracker.get_default();
        this._focusAppId = this._tracker.connect('notify::focus-app',
            () => this._onFocusChanged());
        this._focusWindowId = global.display.connect('notify::focus-window',
            () => this._onFocusChanged());
        this._refreshId = 0;
        this._contextClearId = 0;
        this._menuApp = null;
        this._menuAppWindowsId = 0;
        // Keyboard navigation (e.g. Ctrl+Alt+Tab -> Top Bar) unsets the window
        // input focus, which makes WindowTracker.focus_app null while the user
        // is still navigating the panel. Track key focus changes so the app
        // name / app menu keep the last real app context in that case.
        this._keyFocusId = global.stage.connect('notify::key-focus',
            () => this._onKeyFocusChanged());
        this._menuOpenStateId = this.menu.connect('open-state-changed',
            (menu, open) => {
                if (this._disposed)
                    return;
                if (open) {
                    // Rebuild on every open so window list and capabilities are fresh.
                    this._rebuildMenu();
                } else {
                    this._clearMenuAppWatch();
                    if (this._refreshId) {
                        GLib.source_remove(this._refreshId);
                        this._refreshId = 0;
                    }
                }
            });

        this._truncateId = 0;
        this._monitorsChangedId = 0;
        try {
            this._monitorsChangedId = Main.layoutManager?.connect?.(
                'monitors-changed', () => {
                    if (!this._disposed)
                        this._scheduleTruncate();
                }) ?? 0;
        } catch (e) {
            this._monitorsChangedId = 0;
            console.debug(`macos-top-bar: monitors-changed unavailable: ${e}`);
        }
        this.connect('notify::mapped', () => {
            if (this.mapped)
                this._scheduleTruncate();
        });
        this.connect('destroy', () => {
            this._disposed = true;
            this._clearMenuAppWatch();
            if (this._truncateId) {
                GLib.source_remove(this._truncateId);
                this._truncateId = 0;
            }
            if (this._monitorsChangedId) {
                try {
                    Main.layoutManager?.disconnect(this._monitorsChangedId);
                } catch (e) {
                    // layout manager already gone
                }
                this._monitorsChangedId = 0;
            }
            if (this._focusAppId) {
                this._tracker?.disconnect(this._focusAppId);
                this._focusAppId = 0;
            }
            if (this._focusWindowId) {
                global.display.disconnect(this._focusWindowId);
                this._focusWindowId = 0;
            }
            if (this._keyFocusId) {
                global.stage.disconnect(this._keyFocusId);
                this._keyFocusId = 0;
            }
            if (this._refreshId) {
                GLib.source_remove(this._refreshId);
                this._refreshId = 0;
            }
            if (this._contextClearId) {
                GLib.source_remove(this._contextClearId);
                this._contextClearId = 0;
            }
            if (this._menuOpenStateId) {
                try {
                    this.menu?.disconnect(this._menuOpenStateId);
                } catch (e) {
                    // menu already gone
                }
                this._menuOpenStateId = 0;
            }
            this._tracker = null;
        });

        this._updateAppName();
        this._rebuildMenu();
    }

    _safe(fn, fallback = undefined) {
        try {
            return fn();
        } catch (e) {
            console.debug(`macos-top-bar: ${e}`);
            return fallback;
        }
    }

    _cancelContextClear() {
        if (this._contextClearId) {
            GLib.source_remove(this._contextClearId);
            this._contextClearId = 0;
        }
    }

    _syncLastContext() {
        const app = this._tracker?.focus_app ?? null;
        const window = global.display.focus_window ?? null;
        if (app && window) {
            this._cancelContextClear();
            this._lastApp = app;
            this._lastWindow = window;
        } else if (!app && !window && !this._panelHasKeyFocus()) {
            // Focus loss is also transient during Ctrl+Alt+Tab (the panel gets
            // key focus shortly after the window input focus is unset), so do
            // not drop the remembered app immediately. Clear it only after a
            // grace period if focus is still on the desktop/empty workspace.
            if (!this._contextClearId) {
                this._contextClearId = GLib.timeout_add(
                    GLib.PRIORITY_DEFAULT, 2500, () => {
                        this._contextClearId = 0;
                        if (this._disposed)
                            return GLib.SOURCE_REMOVE;
                        const curApp = this._tracker?.focus_app ?? null;
                        const curWindow = global.display.focus_window ?? null;
                        if (!curApp && !curWindow && !this._panelHasKeyFocus()) {
                            this._lastApp = null;
                            this._lastWindow = null;
                            this._updateAppName();
                            if (this.menu.isOpen)
                                this._rebuildMenu();
                        }
                        return GLib.SOURCE_REMOVE;
                    });
            }
        } else {
            this._cancelContextClear();
        }
    }

    _onFocusChanged() {
        if (this._disposed)
            return;
        this._syncLastContext();
        this._updateAppName();
        if (this.menu.isOpen) {
            this._rebuildMenu();
            this._scheduleMenuRefresh();
        }
    }

    // Watch the currently shown app's window list while the menu is open so
    // entries added/removed mid-menu (window closed, app quit) rebuild safely.
    _watchMenuApp(app) {
        const next = app ?? null;
        if (this._menuApp === next && (this._menuAppWindowsId || !next))
            return;
        this._clearMenuAppWatch();
        if (!next)
            return;
        try {
            if (typeof next.connect !== 'function')
                return;
            this._menuAppWindowsId = next.connect('windows-changed',
                () => {
                    if (!this._disposed)
                        this._scheduleMenuRefresh();
                });
            this._menuApp = next;
        } catch (e) {
            this._menuAppWindowsId = 0;
            this._menuApp = null;
        }
    }

    _clearMenuAppWatch() {
        if (this._menuAppWindowsId) {
            try {
                this._menuApp?.disconnect(this._menuAppWindowsId);
            } catch (e) {
                // app already gone
            }
            this._menuAppWindowsId = 0;
        }
        this._menuApp = null;
    }

    // App window lists are updated slightly after the focus change (e.g. the
    // closing window is still listed right when focus-window turns null), so
    // rebuild once more shortly after to drop stale entries.
    _scheduleMenuRefresh() {
        if (this._refreshId)
            return;
        this._refreshId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 100, () => {
            this._refreshId = 0;
            if (!this._disposed && this.menu.isOpen)
                this._rebuildMenu();
            return GLib.SOURCE_REMOVE;
        });
    }

    _onKeyFocusChanged() {
        if (this._disposed || this.menu.isOpen)
            return;
        // Only the label needs to follow key focus entering/leaving the panel;
        // rebuilding the open menu on every item focus change would destroy
        // the item under the pointer / the focused item. Still refresh the
        // remembered context so leaving the panel for the desktop clears it.
        this._syncLastContext();
        this._updateAppName();
    }

    _panelHasKeyFocus() {
        const keyFocus = global.stage.key_focus;
        if (!keyFocus)
            return false;
        return keyFocus === this || keyFocus === this.menu.actor ||
            Main.panel.contains(keyFocus) || this.menu.actor.contains(keyFocus);
    }

    // Resolve the app/window the menu should act on. Normally this is the
    // real focused app/window; while keyboard focus is in the panel/menu
    // (window input focus unset) fall back to the last real app that still
    // has windows. When no such app exists (desktop), return null.
    _context() {
        let app = this._tracker?.focus_app ?? null;
        let window = global.display.focus_window ?? null;
        if ((!app || !window) && this._panelHasKeyFocus()) {
            const remembered = this._lastApp;
            const windows = remembered
                ? this._safe(() => remembered.get_windows?.() ?? [], [])
                : [];
            if (windows.length > 0) {
                app = app ?? remembered;
                if (!window || !windows.includes(window))
                    window = windows.includes(this._lastWindow) ? this._lastWindow : windows[0];
            }
        }
        return {app, window};
    }

    _updateAppName() {
        if (this._disposed)
            return;
        const {app} = this._context();
        const name = app ? app.get_name() : this._gettext('Desktop');

        this._label.text = name;
        this.accessible_name = name;

        // Pango may not expose the new text's natural width until the next
        // idle/relayout turn. Truncate on idle so a long app name is always
        // capped on narrow/small logical monitors (DESIGN.md v1.8).
        if (this._label.get_stage())
            this._scheduleTruncate();
    }

    _scheduleTruncate() {
        if (this._disposed || this._truncateId)
            return;
        this._truncateId = GLib.idle_add(GLib.PRIORITY_DEFAULT_IDLE, () => {
            this._truncateId = 0;
            if (!this._disposed)
                this._truncateLabel();
            return GLib.SOURCE_REMOVE;
        });
    }

    // Builds the application menu for the focused app/window from real
    // Shell/Mutter state. Each item is only shown when the underlying
    // capability exists, and every action calls a public API.
    _rebuildMenu() {
        if (this._disposed)
            return;
        this.menu.removeAll();

        const {app, window} = this._context();
        if (this.menu.isOpen)
            this._watchMenuApp(app);
        if (!app || !window) {
            const emptyLabel = this._gettext('No active window');
            const emptyItem = new PopupMenu.PopupMenuItem(emptyLabel, {reactive: false});
            emptyItem.accessible_name = emptyLabel;
            this.menu.addMenuItem(emptyItem);
            return;
        }

        const appName = app.get_name();
        let pending = 0;

        const makeItem = label => {
            const item = new PopupMenu.PopupMenuItem(label);
            item.accessible_name = label;
            return item;
        };
        const addItem = (label, onActivate) => {
            const item = makeItem(label);
            item.connect('activate', () => this._safe(onActivate));
            this.menu.addMenuItem(item);
            pending += 1;
            return item;
        };
        const addSeparator = () => {
            if (pending === 0)
                return;
            this.menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
            pending = 0;
        };

        // App-level: open another window, only if the app advertises it can.
        if (this._safe(() => app.can_open_new_window?.() === true, false))
            addItem(this._gettext('New Window'), () => app.open_new_window(-1));

        // Window switcher: only meaningful with more than one task window.
        const windows = this._safe(() =>
            (app.get_windows?.() ?? []).filter(w => w && !w.skip_taskbar), []);
        if (windows.length > 1) {
            const submenuLabel = this._gettext('Windows');
            const submenu = new PopupMenu.PopupSubMenuMenuItem(submenuLabel);
            submenu.accessible_name = submenuLabel;
            submenu.menu.actor.add_style_class_name(APP_MENU_CLASS);
            for (const win of windows) {
                const title = this._safe(() => win.get_title?.(), '') || appName;
                const item = makeItem(title);
                if (win === window)
                    item.setOrnament(PopupMenu.Ornament.DOT);
                item.connect('activate', () => {
                    const current = this._safe(() =>
                        (app.get_windows?.() ?? []).filter(w =>
                            w && !w.skip_taskbar), []);
                    if (!current.includes(win)) {
                        // Window closed while the menu was open: stale entry,
                        // rebuild instead of activating a dead window object.
                        this._safe(() => this._rebuildMenu());
                        return;
                    }
                    this._safe(() => Main.activateWindow(win));
                });
                submenu.menu.addMenuItem(item);
            }
            this.menu.addMenuItem(submenu);
            pending += 1;
        }

        addSeparator();

        // Focused-window actions, filtered by what the window allows.
        if (this._safe(() =>
            window.can_minimize?.() === true && !window.is_minimized?.(), false))
            addItem(this._gettext('Minimize'), () => window.minimize());
        if (this._safe(() => window.can_maximize?.() === true, false)) {
            const maximized = this._safe(() => window.is_maximized?.() === true, false);
            addItem(maximized ? this._gettext('Restore') : this._gettext('Maximize'),
                () => maximized ? window.unmaximize() : window.maximize());
        }
        if (this._safe(() => window.can_close?.() === true, false))
            addItem(this._gettext('Close Window'), () => window.delete(global.get_current_time()));

        addSeparator();

        if (this._safe(() => typeof app.request_quit === 'function', false))
            addItem(this._gettext('Quit %s').replace('%s', appName), () => app.request_quit());

        if (this.menu.numMenuItems === 0) {
            const fallback = new PopupMenu.PopupMenuItem(appName, {
                reactive: false,
            });
            fallback.accessible_name = appName;
            this.menu.addMenuItem(fallback);
        }
    }

    _truncateLabel() {
        if (this._disposed || !this._label.get_stage())
            return;
        // Responsive name cap (DESIGN.md v1.8): 240px max on wide displays,
        // 16vw on narrow logical viewports, 96px floor so the centered clock
        // and global menu titles keep clear space on 1366/1920@150-200% and
        // 4:3 / ultrawide logical viewports.
        const monitor = Main.layoutManager.primaryMonitor;
        const monitorWidth = monitor?.width ?? 1280;
        const maxWidth = Math.min(240,
            Math.max(96, Math.floor(monitorWidth * 0.16)));
        // Release any previously fixed width before measuring, otherwise the
        // constrained width from the previous pass contaminates the natural
        // preferred width and long app names alternate between overflow/cap.
        this._label.set_width(-1);
        this._label.queue_relayout?.();
        const [, naturalWidth] = this._label.get_preferred_width(-1);
        if (naturalWidth > maxWidth)
            this._label.set_width(maxWidth);
        else
            this._label.set_width(-1);
    }
});

export default class extends Extension {
    enable() {
        this.initTranslations();
        this._indicator = new AppNameIndicator(this.gettext.bind(this));
        // Insert at the very start of the left box so it is the leftmost item.
        Main.panel.addToStatusArea('macos-top-bar-app-name', this._indicator, 0, 'left');

        this._hiddenActivities = [];
        this._hideActivities();
        this._sessionId = Main.sessionMode.connect('updated',
            () => this._hideActivities());
    }

    disable() {
        if (this._sessionId) {
            Main.sessionMode.disconnect(this._sessionId);
            this._sessionId = 0;
        }
        const canRestore = this._activitiesVisibleAllowed();
        for (const entry of this._hiddenActivities ?? []) {
            const container = entry?.container;
            if (!container || !entry.wasVisible || !canRestore)
                continue;
            try {
                container.show();
            } catch (e) {
                console.debug(`macos-top-bar: failed to restore Activities: ${e}`);
            }
        }
        this._hiddenActivities = [];
        if (this._indicator) {
            this._indicator.destroy();
            this._indicator = null;
        }
    }

    _activitiesVisibleAllowed() {
        try {
            const mode = Main.sessionMode;
            if (!mode)
                return true;
            if (mode.isGreeter === true || mode.isLocked === true)
                return false;
            if (typeof mode.hasOverview === 'boolean')
                return mode.hasOverview;
            const current = mode.currentMode;
            return typeof current !== 'string' || current === 'user' ||
                current === 'ubuntu' || mode.parentMode === 'user';
        } catch (e) {
            return false;
        }
    }

    _hideActivities() {
        const container = Main.panel.statusArea?.activities?.container;
        if (!container)
            return;
        // Do not fight session modes that disallow Activities/overview
        // (lock screen, greeter, initial setup).
        if (!this._activitiesVisibleAllowed())
            return;
        let entry = this._hiddenActivities.find(e => e?.container === container);
        if (!entry) {
            let wasVisible = false;
            try {
                wasVisible = container.visible !== false;
            } catch (e) {
                wasVisible = false;
            }
            entry = {container, wasVisible};
            this._hiddenActivities.push(entry);
        }
        container.hide();
    }
}
