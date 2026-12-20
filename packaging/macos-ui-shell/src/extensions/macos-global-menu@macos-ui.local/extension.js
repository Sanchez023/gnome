// macos-global-menu@macos-ui.local — FEAT-2026-12-18-007 / ADR-0001
// Reads the focused GTK application's exported menubar via the public
// org.gtk.Menus / org.gtk.Actions D-Bus protocols and shows the real top-level
// menu titles in the GNOME Shell top bar (next to the app name from
// macos-top-bar). Applications that do not export a menubar get no synthetic
// menus — they only keep the app name placeholder.
//
// No companion daemon, no gnome-shell/GTK patches. All D-Bus calls use short
// timeouts and are made asynchronously so a slow/unresponsive app never blocks
// the Shell UI.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import Shell from 'gi://Shell';
import St from 'gi://St';

import * as BoxPointer from 'resource:///org/gnome/shell/ui/boxpointer.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const DBUS_TIMEOUT_MS = 500;
const HOVER_SWITCH_DELAY_MS = 80;
const FOCUS_REFRESH_DELAY_MS = 40;
const CHANGED_DEBOUNCE_MS = 120;
const START_INTERFACE = 'org.gtk.Menus';
const ACTIONS_INTERFACE = 'org.gtk.Actions';

function unpackVariant(variant) {
    if (variant === undefined || variant === null)
        return undefined;
    try {
        if (typeof variant.deepUnpack === 'function')
            return variant.deepUnpack();
    } catch (e) {
        // fall through to unpack()
    }
    try {
        if (typeof variant.unpack === 'function')
            return variant.unpack();
    } catch (e) {
        // ignore
    }
    return undefined;
}

// Decodes an org.gtk.Menus Start reply, type (a(uuaa{sv})), into a Map of
// menuId -> item entries. Walks the raw GVariant children so a menu item's
// `target` keeps its original GLib.Variant type (the `v` wrapper is opened
// with get_variant()) instead of being guessed from a deep-unpacked value.
function parseMenuGroups(reply) {
    const groups = new Map();
    if (!reply)
        return groups;

    try {
        const groupsVariant = reply.get_child_value(0); // a(uuaa{sv})
        const nGroups = groupsVariant.n_children();
        for (let i = 0; i < nGroups; i++) {
            const group = groupsVariant.get_child_value(i); // (uuaa{sv})
            const menuId = group.get_child_value(1).get_uint32();
            const itemsArray = group.get_child_value(2); // aa{sv}
            const items = [];
            const nItems = itemsArray.n_children();
            for (let j = 0; j < nItems; j++) {
                const dict = itemsArray.get_child_value(j); // a{sv}
                const entry = {};
                const nEntries = dict.n_children();
                for (let k = 0; k < nEntries; k++) {
                    const kv = dict.get_child_value(k); // {sv}
                    let key = unpackVariant(kv.get_child_value(0));
                    if (Array.isArray(key))
                        key = key[0];
                    if (typeof key !== 'string')
                        continue;

                    let raw = null;
                    try {
                        raw = kv.get_child_value(1).get_variant();
                    } catch (e) {
                        raw = null;
                    }
                    if (key === 'target') {
                        if (raw && typeof raw.get_type_string === 'function')
                            entry.target = raw;
                        continue;
                    }
                    entry[key] = unpackVariant(raw);
                }
                items.push(entry);
            }
            groups.set(menuId, items);
        }
        return groups;
    } catch (e) {
        console.debug(`macos-global-menu: raw menu reply parse failed (${e}); falling back to deepUnpack`);
    }

    // Fallback for unexpected reply shapes: deep-unpack the whole reply. Raw
    // target variants cannot be recovered here, so targets are dropped rather
    // than passing a wrongly-typed parameter.
    try {
        const decoded = reply.deepUnpack();
        const triples = decoded?.[0] ?? [];
        for (const triple of triples) {
            const [, menuId, rawItems] = triple ?? [];
            const items = [];
            for (const raw of rawItems ?? []) {
                if (!raw || typeof raw !== 'object')
                    continue;
                const entry = {};
                for (const [key, value] of Object.entries(raw)) {
                    if (key === 'target') {
                        console.debug('macos-global-menu: target dropped after fallback parse');
                        continue;
                    }
                    entry[key] = value && typeof value.deepUnpack === 'function'
                        ? unpackVariant(value) : value;
                }
                items.push(entry);
            }
            groups.set(Number(menuId), items);
        }
    } catch (e2) {
        console.debug(`macos-global-menu: fallback menu reply parse failed: ${e2}`);
    }
    return groups;
}

const MenuTitleIndicator = GObject.registerClass(
class MenuTitleIndicator extends PanelMenu.Button {
    _init(title) {
        super._init(0.0, title, false);
        this._label = new St.Label({
            text: title,
            y_align: Clutter.ActorAlign.CENTER,
            style_class: 'macos-global-menu-title',
        });
        this._label.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        this.add_child(this._label);
        this.accessible_name = title;
    }
});

export default class extends Extension {
    enable() {
        this._disposed = false;
        this._indicators = [];
        this._openIndicator = null;
        this._hoverSwitchId = 0;
        this._hoverSwitchIndicator = null;
        this._token = 0;
        this._cancellable = null;
        this._reloadId = 0;
        this._signalId = 0;
        this._focusReloadId = 0;
        this._changedFlushId = 0;
        this._pendingChangedReload = false;
        this._subscriptions = null; // {busName, menuPath, gids:Set}
        this._currentAction = null; // {busName, appPath, windowPath}
        this._pendingContext = null; // {busName, appPath, windowPath, menuPath, token}
        this._menuKey = null;
        this._warnedSubmenuSensitive = false;

        this._tracker = Shell.WindowTracker.get_default();
        this._focusAppId = this._tracker.connect('notify::focus-app',
            () => this._scheduleFocusRefresh());
        this._focusWindowId = global.display.connect('notify::focus-window',
            () => this._scheduleFocusRefresh());
        this._onFocusAppChanged(false);
    }

    disable() {
        this._disposed = true;
        this._token += 1;
        this._cancelHoverSwitch();
        this._cancelFocusRefresh();
        this._clearPending();
        if (this._focusAppId) {
            this._tracker.disconnect(this._focusAppId);
            this._focusAppId = 0;
        }
        if (this._focusWindowId) {
            global.display.disconnect(this._focusWindowId);
            this._focusWindowId = 0;
        }
        this._tracker = null;
        this._clearIndicators();
        this._releaseSubscriptions();
        this._disconnectChangedSignal();
        this._menuKey = null;
        this._pendingContext = null;
        this._currentAction = null;
    }

    _cancelFocusRefresh() {
        if (this._focusReloadId) {
            GLib.source_remove(this._focusReloadId);
            this._focusReloadId = 0;
        }
    }

    _scheduleFocusRefresh() {
        if (this._disposed)
            return;
        if (this._focusReloadId)
            return;
        // Coalesce notify::focus-app + notify::focus-window bursts.
        this._focusReloadId = GLib.timeout_add(
            GLib.PRIORITY_DEFAULT, FOCUS_REFRESH_DELAY_MS, () => {
                this._focusReloadId = 0;
                if (!this._disposed)
                    this._onFocusAppChanged(false);
                return GLib.SOURCE_REMOVE;
            });
    }

    _clearPending() {
        if (this._reloadId) {
            GLib.source_remove(this._reloadId);
            this._reloadId = 0;
        }
        if (this._changedFlushId) {
            GLib.source_remove(this._changedFlushId);
            this._changedFlushId = 0;
        }
        this._pendingChangedReload = false;
        if (this._cancellable) {
            this._cancellable.cancel();
            this._cancellable = null;
        }
    }

    _disconnectChangedSignal() {
        if (this._signalId) {
            Gio.DBus.session.signal_unsubscribe(this._signalId);
            this._signalId = 0;
        }
    }

    _releaseSubscriptions() {
        const subs = this._subscriptions;
        this._subscriptions = null;
        this._endSubscriptions(subs);
    }

    _endSubscriptions(subs) {
        if (!subs?.gids)
            return;
        // Clear before sending so repeated/overlapping cleanup never sends
        // End twice for the same group id.
        const gids = Array.from(subs.gids);
        subs.gids.clear();
        for (const gid of gids) {
            try {
                Gio.DBus.session.call(
                    subs.busName, subs.menuPath, START_INTERFACE, 'End',
                    new GLib.Variant('(au)', [[gid]]), null,
                    Gio.DBusCallFlags.NONE, DBUS_TIMEOUT_MS, null, () => {
                        // best-effort cleanup
                    });
            } catch (e) {
                // ignore
            }
        }
    }

    _clearIndicators() {
        this._cancelHoverSwitch();
        this._openIndicator = null;
        const indicators = this._indicators;
        this._indicators = [];
        for (const indicator of indicators) {
            try {
                if (!indicator)
                    continue;
                indicator.destroy();
            } catch (e) {
                // already gone
            }
        }
    }

    _resolveFocusContext() {
        // Mutter exposes the focused window's GTK application D-Bus metadata
        // (populated from the app's GTK shell integration). Use it first; it
        // works even when Shell.WindowTracker has no .desktop entry (appId
        // like "window:1" for ad-hoc apps).
        const window = global.display.focus_window;
        let busName = null;
        let appPath = null;
        let windowPath = null;
        let menuPath = null;
        try {
            busName = window?.get_gtk_unique_bus_name?.() ?? null;
            appPath = window?.get_gtk_application_object_path?.() ?? null;
            windowPath = window?.get_gtk_window_object_path?.() ?? null;
            menuPath = window?.get_gtk_menubar_object_path?.() ?? null;
        } catch (e) {
            return null;
        }
        if (!busName) {
            // Fallback: derive the well-known bus name from the app id.
            const app = this._tracker?.focus_app;
            let appId = null;
            try {
                appId = app?.get_id?.() ?? null;
            } catch (e) {
                appId = null;
            }
            if (appId) {
                if (appId.endsWith('.desktop'))
                    appId = appId.slice(0, -'.desktop'.length);
                busName = appId;
                appPath = appPath ?? `/${appId.replace(/\./g, '/')}`;
                menuPath = menuPath ?? `${appPath}/menus/menubar`;
                // windowPath cannot be derived from appId; it stays whatever
                // the window getter reported (normally null).
            }
        }
        if (!busName || !appPath || !menuPath)
            return null;
        return {busName, appPath, windowPath, menuPath};
    }

    _teardownMenus() {
        this._token += 1;
        this._menuKey = null;
        this._pendingContext = null;
        this._clearPending();
        this._clearIndicators();
        this._releaseSubscriptions();
        this._disconnectChangedSignal();
        this._currentAction = null;
    }

    _onFocusAppChanged(forceReload = false) {
        if (this._disposed)
            return;
        this._cancelFocusRefresh();

        const context = this._resolveFocusContext();
        if (!context) {
            this._teardownMenus();
            return;
        }

        const menuKey = `${context.busName}\n${context.appPath}\n${context.menuPath}`;
        if (!forceReload && this._menuKey === menuKey) {
            // Same exported menu: keep indicators/subscriptions and only
            // refresh the window object path used by win.* actions.
            if (this._pendingContext && this._pendingContext.token === this._token)
                this._pendingContext.windowPath = context.windowPath;
            if (this._currentAction &&
                this._currentAction.busName === context.busName &&
                this._currentAction.appPath === context.appPath)
                this._currentAction.windowPath = context.windowPath;
            return;
        }

        this._token += 1;
        const token = this._token;
        this._menuKey = menuKey;
        this._pendingContext = {...context, token};
        this._clearPending();
        this._clearIndicators();
        this._releaseSubscriptions();
        this._disconnectChangedSignal();
        this._currentAction = null;

        this._loadMenus(context.busName, context.appPath, context.windowPath,
            context.menuPath, token);
    }

    async _startGroup(busName, menuPath, gid, cancellable, subs) {
        if (subs?.gids && this._subscriptions === subs &&
            !cancellable?.is_cancelled?.())
            subs.gids.add(Number(gid));
        const reply = await new Promise((resolve, reject) => {
            try {
                Gio.DBus.session.call(
                    busName, menuPath, START_INTERFACE, 'Start',
                    new GLib.Variant('(au)', [[gid]]),
                    new GLib.VariantType('(a(uuaa{sv}))'),
                    Gio.DBusCallFlags.NONE, DBUS_TIMEOUT_MS, cancellable,
                    (conn, res) => {
                        try {
                            resolve(conn.call_finish(res));
                        } catch (e) {
                            reject(e);
                        }
                    });
            } catch (e) {
                reject(e);
            }
        });
        return reply;
    }

    async _loadMenus(busName, appPath, windowPath, menuPath, token) {
        this._releaseSubscriptions();

        const cancellable = new Gio.Cancellable();
        this._cancellable = cancellable;
        const subs = {busName, menuPath, gids: new Set()};
        // Publish the in-flight subscription record immediately so every exit
        // path (cancel/supersede/error/disable) can End the groups it started.
        this._subscriptions = subs;

        const groupCache = new Map();
        const visited = new Set();
        const isStale = () => this._disposed || token !== this._token ||
            cancellable.is_cancelled() || this._subscriptions !== subs;

        const fetchGroup = gid => {
            const id = Number(gid);
            let promise = groupCache.get(id);
            if (!promise) {
                if (isStale()) {
                    promise = Promise.reject(new Error('menu load cancelled'));
                } else {
                    promise = this._startGroup(busName, menuPath, id, cancellable, subs)
                        .then(reply => {
                            if (isStale())
                                throw new Error('menu load cancelled');
                            return parseMenuGroups(reply);
                        });
                }
                groupCache.set(id, promise);
            }
            return promise;
        };

        const resolveMenu = async (gid, mid) => {
            const key = `${gid}:${mid}`;
            if (visited.has(key))
                return [];
            visited.add(key);
            const group = await fetchGroup(gid);
            const rawItems = group.get(Number(mid)) ?? [];
            const nodes = [];
            for (const raw of rawItems) {
                if (!raw || typeof raw !== 'object')
                    continue;
                const section = raw[':section'] ?? raw.section;
                const submenu = raw[':submenu'] ?? raw.submenu;
                const label = raw.label;
                const action = raw.action;
                const target = raw.target ?? null;
                const enabled = raw.enabled;
                if (Array.isArray(section) && section.length === 2) {
                    const children = await resolveMenu(
                        Number(section[0]), Number(section[1]));
                    if (nodes.length > 0 && children.length > 0)
                        nodes.push({type: 'separator'});
                    nodes.push(...children);
                } else if (Array.isArray(submenu) && submenu.length === 2) {
                    if (typeof label !== 'string' || !label)
                        continue;
                    const children = await resolveMenu(
                        Number(submenu[0]), Number(submenu[1]));
                    nodes.push({
                        type: 'submenu',
                        label,
                        children,
                        enabled: enabled !== false && enabled !== 0,
                    });
                } else if (typeof label === 'string' && label) {
                    nodes.push({
                        type: 'item',
                        label,
                        action: typeof action === 'string' ? action : null,
                        target,
                        enabled: enabled !== false && enabled !== 0,
                    });
                }
            }
            return nodes;
        };

        try {
            const rootNodes = await resolveMenu(0, 0);
            if (isStale()) {
                if (this._cancellable === cancellable)
                    this._cancellable = null;
                if (this._subscriptions === subs)
                    this._releaseSubscriptions();
                else
                    this._endSubscriptions(subs);
                return;
            }

            if (this._cancellable === cancellable)
                this._cancellable = null;
            const pending = this._pendingContext;
            const activeWindowPath = pending && pending.token === token
                ? pending.windowPath : windowPath;
            this._currentAction = {busName, appPath, windowPath: activeWindowPath};
            this._pendingContext = null;

            const topMenus = rootNodes.filter(node =>
                node.type === 'submenu' || node.type === 'item');
            this._buildIndicators(topMenus);

            // Refresh on org.gtk.Menus Changed signals (debounced).
            this._disconnectChangedSignal();
            this._signalId = Gio.DBus.session.signal_subscribe(
                busName, START_INTERFACE, 'Changed', menuPath, null,
                Gio.DBusSignalFlags.NONE, () => {
                    if (this._disposed)
                        return;
                    if (this._reloadId)
                        GLib.source_remove(this._reloadId);
                    this._reloadId = GLib.timeout_add(
                        GLib.PRIORITY_DEFAULT, CHANGED_DEBOUNCE_MS, () => {
                            this._reloadId = 0;
                            if (this._disposed)
                                return GLib.SOURCE_REMOVE;
                            this._handleChangedSignal();
                            return GLib.SOURCE_REMOVE;
                        });
                });
        } catch (e) {
            if (this._cancellable === cancellable)
                this._cancellable = null;
            const current = !this._disposed && token === this._token &&
                !cancellable.is_cancelled();
            if (this._subscriptions === subs)
                this._releaseSubscriptions();
            else
                this._endSubscriptions(subs);
            if (this._pendingContext && this._pendingContext.token === token)
                this._pendingContext = null;
            if (current)
                console.debug(`macos-global-menu: no exported menubar for ${busName}: ${e}`);
        }
    }

    _anyMenuOpen() {
        if (this._openIndicator)
            return true;
        for (const indicator of this._indicators) {
            try {
                if (indicator?.menu?.isOpen)
                    return true;
            } catch (e) {
                // ignore
            }
        }
        return false;
    }

    _handleChangedSignal() {
        if (this._disposed)
            return;
        if (this._anyMenuOpen()) {
            // Do not destroy indicators/open menus mid-interaction; defer the
            // forced reload until every menu has closed.
            this._pendingChangedReload = true;
            return;
        }
        this._pendingChangedReload = false;
        this._onFocusAppChanged(true);
    }

    _schedulePendingChangedFlush() {
        if (this._disposed || !this._pendingChangedReload || this._changedFlushId)
            return;
        this._changedFlushId = GLib.idle_add(GLib.PRIORITY_DEFAULT_IDLE, () => {
            this._changedFlushId = 0;
            if (this._disposed || !this._pendingChangedReload)
                return GLib.SOURCE_REMOVE;
            if (this._anyMenuOpen())
                return GLib.SOURCE_REMOVE;
            this._pendingChangedReload = false;
            this._onFocusAppChanged(true);
            return GLib.SOURCE_REMOVE;
        });
    }

    _addMenuStyleClass(menu) {
        try {
            menu?.actor?.add_style_class_name?.('macos-global-menu-content');
        } catch (e) {
            // ignore
        }
    }

    _buildIndicators(topMenus) {
        this._clearIndicators();
        let index = 0;
        for (const node of topMenus) {
            const title = node.label;
            if (!title)
                continue;
            const indicator = new MenuTitleIndicator(title);
            this._addMenuStyleClass(indicator.menu);
            indicator.menu.connect('open-state-changed', (menu, open) => {
                if (open)
                    this._openIndicator = indicator;
                else if (this._openIndicator === indicator)
                    this._openIndicator = null;
                if (!open && this._pendingChangedReload && !this._anyMenuOpen())
                    this._schedulePendingChangedFlush();
            });
            indicator.connect('notify::hover', () => {
                if (!indicator.hover) {
                    if (this._hoverSwitchIndicator === indicator)
                        this._cancelHoverSwitch();
                    return;
                }
                this._queueHoverSwitch(indicator);
            });

            if (node.type === 'submenu') {
                this._populateMenu(indicator.menu, node.children ?? []);
            } else {
                const item = this._makeMenuItem(node);
                indicator.menu.addMenuItem(item);
            }

            indicator.connect('destroy', () => {
                this._indicators = this._indicators.filter(i => i !== indicator);
                if (this._openIndicator === indicator)
                    this._openIndicator = null;
            });

            // App name (FEAT-005) is at index 0; place menu titles right after.
            Main.panel.addToStatusArea(
                `macos-global-menu-${index}`, indicator, 1 + index, 'left');
            this._indicators.push(indicator);
            index += 1;
        }
    }

    _cancelHoverSwitch() {
        if (this._hoverSwitchId) {
            GLib.source_remove(this._hoverSwitchId);
            this._hoverSwitchId = 0;
        }
        this._hoverSwitchIndicator = null;
    }

    // DESIGN.md §4: while one menu is open, hovering another top-level title
    // switches within 80ms (debounced so quick pointer sweeps don't flicker)
    // and both popups use the native FULL open/close animation instead of
    // snapping (FEAT-2026-12-20-002).
    _queueHoverSwitch(indicator) {
        if (this._disposed || !indicator.hover || !this._openIndicator ||
            this._openIndicator === indicator)
            return;
        if (this._hoverSwitchIndicator === indicator && this._hoverSwitchId)
            return;
        this._cancelHoverSwitch();
        this._hoverSwitchIndicator = indicator;
        this._hoverSwitchId = GLib.timeout_add(
            GLib.PRIORITY_DEFAULT, HOVER_SWITCH_DELAY_MS, () => {
                this._hoverSwitchId = 0;
                const target = this._hoverSwitchIndicator;
                this._hoverSwitchIndicator = null;
                if (this._disposed || target !== indicator || !indicator.hover)
                    return GLib.SOURCE_REMOVE;
                const previous = this._openIndicator;
                if (!previous || previous === indicator)
                    return GLib.SOURCE_REMOVE;
                previous.menu.close(BoxPointer.PopupAnimation.FULL);
                indicator.menu.open(BoxPointer.PopupAnimation.FULL);
                return GLib.SOURCE_REMOVE;
            });
    }

    _applyItemSensitivity(item, interactive, enabled) {
        let setSensitiveUsed = false;
        try {
            if (typeof item.setSensitive === 'function') {
                item.setSensitive(enabled);
                setSensitiveUsed = true;
            }
        } catch (e) {
            setSensitiveUsed = false;
        }
        try {
            item.reactive = interactive;
        } catch (e) {
            // ignore
        }
        try {
            item.can_focus = interactive;
        } catch (e) {
            // ignore
        }
        if (!enabled && !setSensitiveUsed) {
            try {
                item.add_style_pseudo_class?.('insensitive');
            } catch (e) {
                // ignore
            }
        }
    }

    _makeMenuItem(node) {
        const enabled = node.enabled !== false;
        const hasAction = typeof node.action === 'string' && node.action.length > 0;
        const interactive = enabled && hasAction;
        const item = new PopupMenu.PopupMenuItem(node.label, {
            reactive: interactive,
        });
        this._applyItemSensitivity(item, interactive, enabled);
        if (interactive)
            item.connect('activate', () => this._activateAction(node.action, node.target));
        return item;
    }

    _populateMenu(menu, nodes) {
        for (const node of nodes) {
            if (node.type === 'separator') {
                menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
            } else if (node.type === 'submenu') {
                const enabled = node.enabled !== false;
                const sub = new PopupMenu.PopupSubMenuMenuItem(node.label);
                // Apply the same geometry language to submenus (DESIGN.md v1.3).
                this._addMenuStyleClass(sub.menu);
                this._populateMenu(sub.menu, node.children ?? []);
                if (!enabled) {
                    if (typeof sub.setSensitive !== 'function' &&
                        !this._warnedSubmenuSensitive) {
                        this._warnedSubmenuSensitive = true;
                        console.debug('macos-global-menu: PopupSubMenuMenuItem.setSensitive unavailable; using reactive/can_focus fallback');
                    }
                    this._applyItemSensitivity(sub, false, false);
                }
                menu.addMenuItem(sub);
            } else if (node.type === 'item') {
                menu.addMenuItem(this._makeMenuItem(node));
            }
        }
    }

    _activateAction(action, target) {
        if (!this._currentAction || !action)
            return;
        const actionInfo = this._currentAction;
        let name = action;
        let objectPath = actionInfo.appPath;
        if (name.startsWith('app.')) {
            name = name.slice('app.'.length);
            objectPath = actionInfo.appPath;
        } else if (name.startsWith('win.')) {
            name = name.slice('win.'.length);
            objectPath = actionInfo.windowPath;
            if (!objectPath) {
                console.debug(`macos-global-menu: no window object path for action ${action}`);
                return;
            }
        }
        if (!objectPath) {
            console.debug(`macos-global-menu: no object path for action ${action}`);
            return;
        }

        const params = [];
        if (target !== undefined && target !== null) {
            let validTarget = false;
            try {
                validTarget = typeof target.get_type_string === 'function' &&
                    (target.get_type_string() ?? '') !== '';
            } catch (e) {
                validTarget = false;
            }
            if (validTarget) {
                // Raw GLib.Variant from the org.gtk.Menus reply: pass through
                // unchanged so arrays/tuples/int64/etc. keep their real type.
                params.push(target);
            } else {
                console.debug(`macos-global-menu: dropping invalid target for action ${action}`);
            }
        }

        try {
            Gio.DBus.session.call(
                actionInfo.busName,
                objectPath,
                ACTIONS_INTERFACE,
                'Activate',
                new GLib.Variant('(sava{sv})', [name, params, {}]),
                null,
                Gio.DBusCallFlags.NONE,
                DBUS_TIMEOUT_MS,
                null,
                (conn, res) => {
                    try {
                        conn.call_finish(res);
                    } catch (e) {
                        console.debug(`macos-global-menu: action ${name} failed: ${e}`);
                    }
                });
        } catch (e) {
            console.debug(`macos-global-menu: failed to call action ${name}: ${e}`);
        }
    }
}
