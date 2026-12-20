// macos-spotlight@macos-ui.local — FEAT-2026-12-18-006
// Spotlight-style launcher for Ubuntu 26.04 / GNOME Shell 50.
//   - Super+slash toggles a floating search overlay (GNOME's native Super+Space
//     input-source switching is left untouched; see BUG-2026-12-20-002).
//   - Reuses GNOME Shell's own search providers: AppSearchProvider (applications
//     and system actions) plus remote D-Bus providers (Settings, Calculator, ...).
//   - No provider is rewritten; the overlay orchestrates the same provider API
//     the Overview search uses (getInitialResultSet / getResultMetas /
//     activateResult) and renders its own compact list.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import Pango from 'gi://Pango';
import Shell from 'gi://Shell';
import St from 'gi://St';

import * as AppDisplay from 'resource:///org/gnome/shell/ui/appDisplay.js';
import * as AppFavorites from 'resource:///org/gnome/shell/ui/appFavorites.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as ParentalControlsManager from 'resource:///org/gnome/shell/misc/parentalControlsManager.js';
import * as RemoteSearch from 'resource:///org/gnome/shell/ui/remoteSearch.js';
import * as SystemActions from 'resource:///org/gnome/shell/misc/systemActions.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const MAX_ROWS = 7;
const DEBOUNCE_MS = 150;
const LOADING_DELAY_MS = 300;
const PROVIDER_TIMEOUT_MS = 1000;
const SEARCH_PROVIDERS_SCHEMA = 'org.gnome.desktop.search-providers';

export default class extends Extension {
    enable() {
        this._isOpen = false;
        this._entries = [];
        this._rows = [];
        this._selectedIndex = -1;
        this._terms = [];
        this._debounceId = 0;
        this._loadingId = 0;
        this._cancellable = null;
        this._grab = null;
        this._suppressTextChanged = false;
        this._monitorsChangedId = 0;
        this._workareasChangedId = 0;
        this._systemModalOpenedId = 0;
        this._installedChangedId = 0;
        this._parentalControlsFilterId = 0;
        this._searchSettingsChangedIds = [];
        this._parentalControlsManager = null;

        this._settings = this.getSettings();
        this._appProvider = new AppDisplay.AppSearchProvider();
        this._interfaceSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        this._schemeId = this._interfaceSettings.connect('changed::color-scheme',
            () => this._applyScheme());
        try {
            this._a11ySettings =
                new Gio.Settings({schema_id: 'org.gnome.desktop.a11y.interface'});
        } catch (e) {
            this._a11ySettings = null;
        }
        try {
            this._parentalControlsManager = ParentalControlsManager.getDefault();
        } catch (e) {
            console.debug(`macos-spotlight: parental controls unavailable: ${e}`);
            this._parentalControlsManager = null;
        }
        this._searchSettings = new Gio.Settings({schema_id: SEARCH_PROVIDERS_SCHEMA});
        this._loadRemoteProviders();
        this._connectSearchSettings();

        this.initTranslations();
        this._buildUI();
        this._applyScheme();

        this._monitorsChangedId = this._connectSignal(Main.layoutManager,
            'monitors-changed', () => {
                if (this._isOpen)
                    this._layout();
            });
        try {
            this._workareasChangedId = global.display.connect('workareas-changed', () => {
                if (this._isOpen)
                    this._layout();
            });
        } catch (e) {
            console.debug(`macos-spotlight: workareas-changed unavailable: ${e}`);
        }
        this._systemModalOpenedId = this._connectSignal(Main.layoutManager,
            'system-modal-opened', () => {
                if (this._isOpen)
                    this.close();
            });
        try {
            const appSystem = Shell.AppSystem.get_default();
            if (appSystem) {
                this._installedChangedId = appSystem.connect('installed-changed',
                    () => this._reloadRemoteProviders());
            }
        } catch (e) {
            console.debug(`macos-spotlight: installed-changed unavailable: ${e}`);
        }
        try {
            if (this._parentalControlsManager &&
                typeof this._parentalControlsManager.connect === 'function') {
                this._parentalControlsFilterId =
                    this._parentalControlsManager.connect('app-filter-changed',
                        () => this._reloadRemoteProviders());
            }
        } catch (e) {
            console.debug(`macos-spotlight: app-filter-changed unavailable: ${e}`);
        }

        Main.wm.addKeybinding('toggle-spotlight', this._settings,
            Meta.KeyBindingFlags.NONE,
            Shell.ActionMode.NORMAL | Shell.ActionMode.OVERVIEW |
                Shell.ActionMode.SYSTEM_MODAL,
            () => this._toggle());
    }

    disable() {
        try {
            Main.wm.removeKeybinding('toggle-spotlight');
        } catch (e) {
            // ignore
        }
        if (this._isOpen)
            this.close();
        this._clearPending();

        if (this._monitorsChangedId) {
            this._disconnectSignal(Main.layoutManager, this._monitorsChangedId);
            this._monitorsChangedId = 0;
        }
        if (this._workareasChangedId) {
            this._disconnectSignal(global.display, this._workareasChangedId);
            this._workareasChangedId = 0;
        }
        if (this._systemModalOpenedId) {
            this._disconnectSignal(Main.layoutManager, this._systemModalOpenedId);
            this._systemModalOpenedId = 0;
        }
        if (this._installedChangedId) {
            try {
                this._disconnectSignal(Shell.AppSystem.get_default(),
                    this._installedChangedId);
            } catch (e) {
                // ignore
            }
            this._installedChangedId = 0;
        }
        if (this._parentalControlsFilterId) {
            this._disconnectSignal(this._parentalControlsManager,
                this._parentalControlsFilterId);
            this._parentalControlsFilterId = 0;
        }
        if (this._searchSettings && this._searchSettingsChangedIds.length) {
            for (const id of this._searchSettingsChangedIds)
                this._disconnectSignal(this._searchSettings, id);
        }
        this._searchSettingsChangedIds = [];
        if (this._interfaceSettings && this._schemeId) {
            this._disconnectSignal(this._interfaceSettings, this._schemeId);
            this._schemeId = 0;
        }
        if (this._overlay) {
            this._overlay.destroy();
            this._overlay = null;
        }
        this._container = null;
        this._entry = null;
        this._text = null;
        this._rowsBox = null;
        this._statusLabel = null;
        this._sectionLabel = null;
        this._rows = [];
        this._entries = [];
        this._remoteProviders = [];
        this._appProvider = null;
        this._parentalControlsManager = null;
        this._searchSettings = null;
        this._settings = null;
        this._interfaceSettings = null;
        this._a11ySettings = null;
    }

    _connectSignal(object, signal, callback) {
        if (!object || typeof object.connect !== 'function')
            return 0;
        try {
            return object.connect(signal, callback);
        } catch (e) {
            console.debug(`macos-spotlight: connect ${signal} failed: ${e}`);
            return 0;
        }
    }

    _disconnectSignal(object, id) {
        if (!object || !id)
            return;
        try {
            object.disconnect(id);
        } catch (e) {
            console.debug(`macos-spotlight: disconnect failed: ${e}`);
        }
    }

    _connectSearchSettings() {
        if (!this._searchSettings)
            return;
        for (const key of ['disabled', 'enabled', 'disable-external', 'sort-order']) {
            const id = this._connectSignal(this._searchSettings, `changed::${key}`,
                () => this._reloadRemoteProviders());
            if (id)
                this._searchSettingsChangedIds.push(id);
        }
    }

    _loadRemoteProviders() {
        let providers = [];
        if (this._searchSettings) {
            try {
                providers =
                    RemoteSearch.loadRemoteSearchProviders(this._searchSettings) ?? [];
            } catch (e) {
                console.debug(`macos-spotlight: failed to load remote providers: ${e}`);
                providers = [];
            }
        }
        this._remoteProviders = this._filterRemoteProviders(providers);
    }

    _filterRemoteProviders(providers) {
        const list = Array.isArray(providers) ? providers : [];
        const manager = this._parentalControlsManager;
        return list.filter(provider => {
            if (!provider)
                return false;
            if (provider.appInfo && manager &&
                typeof manager.shouldShowApp === 'function') {
                try {
                    if (!manager.shouldShowApp(provider.appInfo))
                        return false;
                } catch (e) {
                    console.debug(`macos-spotlight: parental provider filter failed: ${e}`);
                }
            }
            return true;
        });
    }

    _reloadRemoteProviders() {
        this._loadRemoteProviders();
        if (this._isOpen && this._text)
            this._onTextChanged();
    }

    _isAppAllowed(app) {
        const manager = this._parentalControlsManager;
        if (!manager || typeof manager.shouldShowApp !== 'function')
            return true;
        try {
            let appInfo = app?.app_info ?? null;
            if (!appInfo && typeof app?.get_app_info === 'function')
                appInfo = app.get_app_info();
            if (!appInfo && app && typeof app.get_id === 'function')
                appInfo = app;
            if (!appInfo)
                return true;
            return manager.shouldShowApp(appInfo) !== false;
        } catch (e) {
            console.debug(`macos-spotlight: parental app filter failed: ${e}`);
            return true;
        }
    }

    _applyScheme() {
        if (!this._overlay)
            return;
        let scheme = 'default';
        try {
            scheme = this._interfaceSettings?.get_string('color-scheme') ?? 'default';
        } catch (e) {
            scheme = 'default';
        }
        const dark = scheme.includes('dark');
        this._overlay.remove_style_class_name('macos-spotlight-light');
        this._overlay.remove_style_class_name('macos-spotlight-dark');
        this._overlay.add_style_class_name(dark ? 'macos-spotlight-dark' : 'macos-spotlight-light');
    }

    _buildUI() {
        this._overlay = new St.Widget({
            style_class: 'macos-spotlight-overlay',
            reactive: true,
            visible: false,
        });
        this._overlay.connect('button-press-event', (actor, event) => {
            if (!this._container)
                return Clutter.EVENT_PROPAGATE;
            let inside = false;
            try {
                // event.get_coords() and get_transformed_extents() are both in
                // stage coordinates, so padding/header/non-reactive regions of
                // the card still count as inside even when the event target is
                // the overlay itself.
                const [x, y] = event.get_coords();
                const extents = this._container.get_transformed_extents();
                const ex = extents.get_x();
                const ey = extents.get_y();
                const ew = extents.get_width();
                const eh = extents.get_height();
                inside = x >= ex && x <= ex + ew && y >= ey && y <= ey + eh;
            } catch (e) {
                const target = global.stage.get_event_actor(event);
                inside = !!(target &&
                    (target === this._container || this._container.contains(target)));
            }
            if (!inside) {
                this.close();
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        });

        this._container = new St.BoxLayout({
            style_class: 'macos-spotlight-container',
            orientation: Clutter.Orientation.VERTICAL,
        });
        this._overlay.add_child(this._container);

        this._entry = new St.Entry({
            style_class: 'macos-spotlight-entry',
            can_focus: true,
            track_hover: true,
            x_expand: true,
            hint_text: this.gettext('Search apps, settings and calculator…'),
        });
        this._text = this._entry.clutter_text;
        this._text.set_single_line_mode(true);
        this._text.connect('text-changed', () => {
            if (!this._suppressTextChanged)
                this._onTextChanged();
        });
        this._text.connect('key-press-event', (actor, event) => this._onKeyPress(event));
        this._container.add_child(this._entry);

        this._sectionLabel = new St.Label({
            text: this.gettext('Suggestions'),
            style_class: 'macos-spotlight-section-title',
            x_align: Clutter.ActorAlign.START,
            visible: false,
        });
        this._container.add_child(this._sectionLabel);

        this._rowsBox = new St.BoxLayout({
            style_class: 'macos-spotlight-results',
            orientation: Clutter.Orientation.VERTICAL,
            x_expand: true,
        });
        this._container.add_child(this._rowsBox);

        this._statusLabel = new St.Label({
            style_class: 'macos-spotlight-status',
            x_align: Clutter.ActorAlign.CENTER,
            visible: false,
        });
        this._container.add_child(this._statusLabel);

        Main.layoutManager.uiGroup.add_child(this._overlay);
        try {
            const {uiGroup, modalDialogGroup} = Main.layoutManager;
            if (modalDialogGroup && modalDialogGroup.get_parent() === uiGroup &&
                typeof uiGroup.set_child_below_sibling === 'function') {
                // Keep Spotlight below Shell modal dialogs (logout, polkit, ...)
                // so it can never cover a system modal.
                uiGroup.set_child_below_sibling(this._overlay, modalDialogGroup);
            }
        } catch (e) {
            console.debug(`macos-spotlight: failed to stack below modalDialogGroup: ${e}`);
        }
    }

    _toggle() {
        if (this._isOpen)
            this.close();
        else
            this.open();
    }

    open() {
        if (this._isOpen || !this._overlay)
            return;
        // Never open on top of another system modal (polkit/logout/RunDialog).
        try {
            if ((Main.modalCount ?? 0) > 0)
                return;
        } catch (e) {
            // modalCount unavailable; continue
        }
        this._isOpen = true;

        this._clearPending();
        this._terms = [];
        this._clearResults();
        this._layout();
        this._overlay.remove_all_transitions();
        this._container.remove_all_transitions();
        this._overlay.reactive = true;
        this._overlay.show();
        this._overlay.opacity = 0;
        this._container.set_pivot_point(0.5, 0);
        this._container.translation_y = -6;
        this._container.scale_x = 0.985;
        this._container.scale_y = 0.985;

        let grab = null;
        try {
            grab = Main.pushModal(this._overlay, {
                actionMode: Shell.ActionMode.SYSTEM_MODAL,
            });
        } catch (e) {
            console.debug(`macos-spotlight: pushModal failed: ${e}`);
            grab = null;
        }
        if (!grab) {
            // Do not leave a half-open overlay or stale state behind when the
            // compositor refuses the grab.
            this._isOpen = false;
            this._clearPending();
            this._terms = [];
            this._clearResults();
            this._resetOverlayVisualState();
            this._overlay.hide();
            return;
        }
        this._grab = grab;

        if (this._animationsEnabled()) {
            this._overlay.ease({
                opacity: 255,
                duration: 160,
                mode: Clutter.AnimationMode.EASE_OUT_CUBIC,
            });
            this._container.ease({
                translation_y: 0,
                scale_x: 1,
                scale_y: 1,
                duration: 160,
                mode: Clutter.AnimationMode.EASE_OUT_CUBIC,
            });
        } else {
            this._overlay.opacity = 255;
            this._container.translation_y = 0;
            this._container.scale_x = 1;
            this._container.scale_y = 1;
        }

        this._setTextSilently('');
        this._entry.grab_key_focus();
        this._onTextChanged();
    }

    close() {
        if (!this._isOpen)
            return;
        this._isOpen = false;
        this._clearPending();
        if (this._grab) {
            Main.popModal(this._grab);
            this._grab = null;
        }
        if (!this._overlay)
            return;
        this._overlay.remove_all_transitions();
        this._container.remove_all_transitions();
        const finish = () => {
            if (!this._overlay || this._isOpen)
                return;
            this._overlay.hide();
            this._resetOverlayVisualState();
        };
        if (this._animationsEnabled()) {
            this._overlay.reactive = false;
            this._overlay.ease({
                opacity: 0,
                duration: 100,
                mode: Clutter.AnimationMode.EASE_IN_QUAD,
                onComplete: finish,
            });
        } else {
            finish();
        }
    }

    _resetOverlayVisualState() {
        if (!this._overlay || !this._container)
            return;
        this._overlay.remove_all_transitions();
        this._container.remove_all_transitions();
        this._overlay.opacity = 255;
        this._overlay.reactive = true;
        this._container.translation_y = 0;
        this._container.scale_x = 1;
        this._container.scale_y = 1;
    }

    _setTextSilently(text) {
        this._suppressTextChanged = true;
        try {
            this._text.set_text(text);
        } finally {
            this._suppressTextChanged = false;
        }
    }

    _animationsEnabled() {
        // Read the user's own preferences rather than St.Settings.enable_animations:
        // GNOME Shell 50 inhibits St.Settings for remote-desktop/software-rendered
        // sessions (disable-animations), which macos-motion lifts for the Shell's
        // ease() transitions. Reduced motion must still disable Spotlight motion.
        try {
            if (this._interfaceSettings &&
                !this._interfaceSettings.get_boolean('enable-animations'))
                return false;
        } catch (e) {
            // fall through
        }
        try {
            if (this._a11ySettings &&
                this._a11ySettings.get_string('reduced-motion') === 'reduce')
                return false;
        } catch (e) {
            // fall through
        }
        return true;
    }

    _clearPending() {
        if (this._debounceId) {
            GLib.source_remove(this._debounceId);
            this._debounceId = 0;
        }
        if (this._loadingId) {
            GLib.source_remove(this._loadingId);
            this._loadingId = 0;
        }
        if (this._cancellable) {
            this._cancellable.cancel();
            this._cancellable = null;
        }
    }

    _onTextChanged() {
        if (!this._isOpen || !this._text)
            return;
        const text = this._text.get_text().trim();
        this._clearPending();

        if (text === '') {
            this._terms = [];
            this._showSuggestions();
            return;
        }

        const terms = text.split(/\s+/);
        this._terms = [];
        // Drop stale rows immediately: they must not be clickable or
        // activatable until a fresh result set arrives for this query.
        this._clearResults();
        this._loadingId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, LOADING_DELAY_MS, () => {
            this._loadingId = 0;
            if (this._isOpen && this._entries.length === 0)
                this._setStatus(this.gettext('Searching…'));
            return GLib.SOURCE_REMOVE;
        });
        this._debounceId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, DEBOUNCE_MS, () => {
            this._debounceId = 0;
            this._performSearch(terms);
            return GLib.SOURCE_REMOVE;
        });
    }

    _selectProviderIds(provider, ids, max) {
        let filtered;
        try {
            if (typeof provider.filterResults === 'function')
                filtered = provider.filterResults(ids, max);
            else
                filtered = ids;
        } catch (e) {
            console.debug(`macos-spotlight: filterResults failed: ${e}`);
            filtered = ids;
        }
        if (!Array.isArray(filtered))
            filtered = [];
        if (filtered.length <= max)
            return filtered.slice(0, max);

        // Remote providers (and Shell's own filterResults) keep special:
        // results in addition to regular ones. Decide the final ID set before
        // fetching metas so special results are neither dropped by a later
        // slice nor allowed past the provider cap.
        const special = [];
        const regular = [];
        for (const id of filtered) {
            if (typeof id === 'string' && id.startsWith('special:'))
                special.push(id);
            else
                regular.push(id);
        }
        const specialSelected = special.slice(0, max);
        const regularSelected =
            regular.slice(0, Math.max(0, max - specialSelected.length));
        return [...regularSelected, ...specialSelected];
    }

    async _searchProvider(provider, max, terms, cancellable) {
        let providerId = 'unknown';
        try {
            providerId = provider?.id ?? provider?.appInfo?.get_id?.() ?? 'unknown';
        } catch (e) {
            providerId = 'unknown';
        }

        let timedOut = false;
        let timeoutId = 0;
        const timeoutPromise = new Promise(resolve => {
            timeoutId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, PROVIDER_TIMEOUT_MS, () => {
                timeoutId = 0;
                timedOut = true;
                console.debug(`macos-spotlight: provider ${providerId} timed out after ${PROVIDER_TIMEOUT_MS}ms`);
                resolve([]);
                return GLib.SOURCE_REMOVE;
            });
        });

        const workPromise = (async () => {
            try {
                if (!provider || typeof provider.getInitialResultSet !== 'function')
                    return [];
                let ids = await provider.getInitialResultSet(terms, cancellable);
                if (timedOut || cancellable.is_cancelled() ||
                    !Array.isArray(ids) || ids.length === 0)
                    return [];
                ids = this._selectProviderIds(provider, ids, max);
                if (ids.length === 0)
                    return [];
                const metas = await provider.getResultMetas(ids, cancellable);
                if (timedOut || cancellable.is_cancelled() || !Array.isArray(metas))
                    return [];
                const result = [];
                for (let i = 0; i < ids.length && i < metas.length; i++) {
                    if (metas[i])
                        result.push({provider, meta: metas[i]});
                }
                return result.slice(0, max);
            } catch (e) {
                if (!cancellable.is_cancelled() && !timedOut)
                    console.debug(`macos-spotlight: provider ${providerId} failed: ${e}`);
                return [];
            }
        })();
        // A late rejection after the timeout must not become unhandled.
        workPromise.catch(e => {
            if (!cancellable.is_cancelled() && !timedOut)
                console.debug(`macos-spotlight: provider ${providerId} rejected late: ${e}`);
        });

        try {
            return await Promise.race([workPromise, timeoutPromise]);
        } finally {
            if (timeoutId) {
                GLib.source_remove(timeoutId);
                timeoutId = 0;
            }
        }
    }

    async _performSearch(terms) {
        const cancellable = new Gio.Cancellable();
        this._cancellable = cancellable;

        const providers = [
            {provider: this._appProvider, max: 6},
            ...(this._remoteProviders ?? []).map(provider => ({provider, max: 4})),
        ].filter(({provider}) => !!provider);

        const groups = await Promise.all(providers.map(({provider, max}) =>
            this._searchProvider(provider, max, terms, cancellable)));

        if (cancellable.is_cancelled() || this._cancellable !== cancellable || !this._isOpen)
            return;
        this._cancellable = null;
        if (this._loadingId) {
            GLib.source_remove(this._loadingId);
            this._loadingId = 0;
        }

        // Interleave provider groups so the applications provider cannot fill
        // all MAX_ROWS slots and starve remote providers.
        const entries = [];
        const maxLength = groups.reduce((length, group) => Math.max(length, group.length), 0);
        for (let i = 0; i < maxLength && entries.length < MAX_ROWS; i++) {
            for (const group of groups) {
                if (i >= group.length)
                    continue;
                const entry = group[i];
                if (entry)
                    entries.push(entry);
                if (entries.length >= MAX_ROWS)
                    break;
            }
        }

        this._terms = terms;
        this._setEntries(entries, entries.length ? '' : this.gettext('No results'));
    }

    _appEntry(app) {
        return {
            kind: 'app',
            app,
            meta: {
                id: app.get_id(),
                name: app.get_name(),
                createIcon: size => app.create_icon_texture(size),
            },
        };
    }

    _appInfoEntry(appInfo) {
        const makeIcon = size => {
            try {
                if (typeof appInfo.create_icon_texture === 'function')
                    return appInfo.create_icon_texture(size);
                const gicon = appInfo.get_icon();
                if (gicon)
                    return new St.Icon({gicon, icon_size: size});
            } catch (e) {
                console.debug(`macos-spotlight: icon failed: ${e}`);
            }
            return null;
        };
        const isShellApp = typeof appInfo.create_icon_texture === 'function';
        return {
            kind: isShellApp ? 'app' : 'appinfo',
            app: isShellApp ? appInfo : null,
            appInfo: isShellApp ? null : appInfo,
            meta: {
                id: appInfo.get_id(),
                name: appInfo.get_name(),
                createIcon: makeIcon,
            },
        };
    }

    _showSuggestions() {
        const entries = [];
        const seen = new Set();
        const appSys = Shell.AppSystem.get_default();
        const addApp = app => {
            if (!app)
                return;
            const id = app.get_id();
            if (!id || seen.has(id) || entries.length >= MAX_ROWS)
                return;
            if (!this._isAppAllowed(app))
                return;
            seen.add(id);
            entries.push(this._appEntry(app));
        };
        // GNOME 50 usage/favorites may return desktop-id strings, Shell.App
        // objects or Gio.AppInfo objects depending on provider; accept all.
        const addItem = item => {
            if (!item || entries.length >= MAX_ROWS)
                return;
            try {
                if (typeof item === 'string') {
                    addApp(appSys.lookup_app(item));
                } else if (typeof item.get_id === 'function') {
                    if (typeof item.create_icon_texture === 'function')
                        addApp(item);
                    else
                        addApp(appSys.lookup_app(item.get_id()));
                }
            } catch (e) {
                console.debug(`macos-spotlight: bad suggestion item: ${e}`);
            }
        };

        // 1) most-used apps first (matches macOS "recent/frequent" suggestions)
        try {
            const usage = Shell.AppUsage.get_default();
            const mostUsed = typeof usage.get_most_used === 'function'
                ? usage.get_most_used()
                : [];
            for (const item of mostUsed ?? []) {
                if (entries.length >= MAX_ROWS)
                    break;
                addItem(item);
            }
        } catch (e) {
            console.debug(`macos-spotlight: usage suggestions failed: ${e}`);
        }

        // 2) favorites fill remaining slots; never fall back to an alphabetical
        //    list of every installed app.
        if (entries.length < MAX_ROWS) {
            try {
                const favorites = AppFavorites.getAppFavorites().getFavorites();
                for (const item of favorites) {
                    if (entries.length >= MAX_ROWS)
                        break;
                    addItem(item);
                }
            } catch (e) {
                console.debug(`macos-spotlight: favorites suggestions failed: ${e}`);
            }
        }

        this._setEntries(entries.slice(0, MAX_ROWS),
            entries.length ? '' : this.gettext('No suggestions'),
            entries.length ? this.gettext('Suggestions') : '');
    }

    _clearResults() {
        this._entries = [];
        this._rows = [];
        this._selectedIndex = -1;
        if (this._rowsBox)
            this._rowsBox.remove_all_children();
        if (this._rowsBox)
            this._rowsBox.hide();
        if (this._sectionLabel)
            this._sectionLabel.hide();
        if (this._statusLabel) {
            this._statusLabel.text = '';
            this._statusLabel.hide();
        }
        this._layout();
    }

    _setStatus(text) {
        this._clearResults();
        if (!this._statusLabel)
            return;
        this._statusLabel.text = text;
        this._statusLabel.show();
        this._layout();
    }

    _setEntries(entries, statusText = '', heading = '') {
        if (!this._rowsBox)
            return;
        entries = entries ?? [];
        this._entries = entries;
        this._rows = [];
        this._rowsBox.remove_all_children();
        this._selectedIndex = entries.length ? 0 : -1;
        entries.forEach((entry, index) => {
            const row = this._createRow(entry, index);
            this._rows.push(row);
            this._rowsBox.add_child(row);
        });
        if (heading) {
            this._sectionLabel.text = heading;
            this._sectionLabel.show();
        } else {
            this._sectionLabel.hide();
        }
        if (entries.length === 0) {
            this._rowsBox.hide();
            this._statusLabel.text = statusText || this.gettext('No results');
            this._statusLabel.show();
        } else {
            this._statusLabel.hide();
            this._rowsBox.show();
        }
        this._updateSelection();
        this._layout();
    }

    _createRow(entry, index) {
        const row = new St.Button({
            style_class: 'macos-spotlight-row',
            reactive: true,
            can_focus: false,
            track_hover: true,
            x_expand: true,
            accessible_name: entry.meta?.name ?? '',
        });
        const content = new St.BoxLayout({
            style_class: 'macos-spotlight-row-content',
            orientation: Clutter.Orientation.HORIZONTAL,
            x_expand: true,
        });
        row.set_child(content);

        let icon = null;
        try {
            icon = entry.meta.createIcon(24);
        } catch (e) {
            icon = null;
        }
        if (!icon) {
            icon = new St.Icon({
                icon_name: 'application-x-executable-symbolic',
                icon_size: 24,
            });
        }
        icon.y_align = Clutter.ActorAlign.CENTER;
        content.add_child(icon);

        const title = new St.Label({
            style_class: 'macos-spotlight-row-title',
            text: entry.meta.name ?? '',
            y_align: Clutter.ActorAlign.CENTER,
            x_expand: true,
        });
        title.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        content.add_child(title);

        if (entry.meta.description) {
            const desc = new St.Label({
                style_class: 'macos-spotlight-row-description',
                text: entry.meta.description.split('\n')[0],
                y_align: Clutter.ActorAlign.CENTER,
            });
            desc.clutter_text.ellipsize = Pango.EllipsizeMode.END;
            content.add_child(desc);
        }

        row.connect('clicked', () => {
            if (!this._entries.includes(entry))
                return;
            this._activateEntry(entry);
        });
        row.connect('notify::hover', () => {
            if (row.hover)
                this._selectRow(index);
        });
        return row;
    }

    _selectRow(index) {
        if (index < 0 || index >= this._entries.length)
            return;
        this._selectedIndex = index;
        this._updateSelection();
    }

    _moveSelection(delta) {
        if (this._entries.length === 0)
            return;
        let index = this._selectedIndex + delta;
        if (index < 0)
            index = this._entries.length - 1;
        else if (index >= this._entries.length)
            index = 0;
        this._selectRow(index);
    }

    _updateSelection() {
        this._rows.forEach((row, index) => {
            if (index === this._selectedIndex)
                row.add_style_pseudo_class('selected');
            else
                row.remove_style_pseudo_class('selected');
        });
    }

    _onKeyPress(event) {
        const symbol = event.get_key_symbol();
        const hasPreedit = typeof this._text.has_preedit === 'function'
            ? this._text.has_preedit()
            : false;

        if (symbol === Clutter.KEY_Escape) {
            if (hasPreedit)
                return Clutter.EVENT_PROPAGATE;
            this.close();
            return Clutter.EVENT_STOP;
        }
        if (hasPreedit)
            return Clutter.EVENT_PROPAGATE;

        if (symbol === Clutter.KEY_Down) {
            this._moveSelection(1);
            return Clutter.EVENT_STOP;
        }
        if (symbol === Clutter.KEY_Up) {
            this._moveSelection(-1);
            return Clutter.EVENT_STOP;
        }
        if (symbol === Clutter.KEY_Return || symbol === Clutter.KEY_KP_Enter ||
            symbol === Clutter.KEY_ISO_Enter) {
            if (this._selectedIndex >= 0 && this._entries.length > 0) {
                this._activateEntry(this._entries[this._selectedIndex]);
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        }
        if (symbol === Clutter.KEY_Tab || symbol === Clutter.KEY_ISO_Left_Tab)
            return Clutter.EVENT_STOP;

        return Clutter.EVENT_PROPAGATE;
    }

    _activateEntry(entry) {
        if (!entry || !this._isOpen || !this._entries.includes(entry))
            return;
        try {
            if (entry.kind === 'app' && entry.app) {
                entry.app.open_new_window(-1);
            } else if (entry.kind === 'appinfo' && entry.appInfo) {
                entry.appInfo.launch([], global.create_app_launch_context(0, -1));
            } else if (entry.provider) {
                const id = entry.meta?.id;
                if (entry.provider.id === 'applications') {
                    if (id && String(id).endsWith('.desktop')) {
                        const app = Shell.AppSystem.get_default().lookup_app(id);
                        if (app)
                            app.open_new_window(-1);
                    } else if (id) {
                        SystemActions.getDefault().activateAction(id);
                    }
                } else if (typeof entry.provider.activateResult === 'function') {
                    entry.provider.activateResult(id, this._terms);
                }
            }
        } catch (e) {
            log(`macos-spotlight: failed to activate result: ${e}`);
        }
        this.close();
    }

    _findMonitor() {
        const layoutManager = Main.layoutManager;
        if (!layoutManager)
            return null;
        const monitors = Array.isArray(layoutManager.monitors) ? layoutManager.monitors : [];
        const isValid = monitor =>
            !!monitor &&
            Number.isFinite(monitor.x) && Number.isFinite(monitor.y) &&
            Number.isFinite(monitor.width) && Number.isFinite(monitor.height) &&
            monitor.width > 0 && monitor.height > 0;
        const byIndex = index =>
            Number.isInteger(index) && index >= 0 && index < monitors.length &&
            isValid(monitors[index]) ? monitors[index] : null;

        // Prefer the monitor that currently has the focused window.
        try {
            const focusWindow = global.display?.focus_window ?? null;
            if (focusWindow && typeof focusWindow.get_monitor === 'function') {
                const monitor = byIndex(focusWindow.get_monitor());
                if (monitor)
                    return monitor;
            }
        } catch (e) {
            // fall through
        }
        try {
            const monitor = layoutManager.currentMonitor;
            if (isValid(monitor))
                return monitor;
        } catch (e) {
            // fall through
        }
        try {
            const monitor = layoutManager.primaryMonitor;
            if (isValid(monitor))
                return monitor;
        } catch (e) {
            // fall through
        }
        return monitors.find(isValid) ?? null;
    }

    _layout() {
        if (!this._overlay || !this._container)
            return;
        const monitor = this._findMonitor();
        if (!monitor)
            return;

        const monitorX = monitor.x;
        const monitorY = monitor.y;
        const monitorWidth = monitor.width;
        const monitorHeight = monitor.height;

        // Overlay dim spans the whole monitor; the card below is positioned in
        // overlay-local coordinates so negative/secondary monitor origins are
        // never added twice.
        this._overlay.set_position(monitorX, monitorY);
        this._overlay.set_size(monitorWidth, monitorHeight);

        const monitors = Main.layoutManager.monitors ?? [];
        const monitorIndex = Number.isInteger(monitor.index)
            ? monitor.index
            : monitors.indexOf(monitor);
        let workArea = monitor;
        try {
            if (monitorIndex >= 0) {
                const candidate =
                    Main.layoutManager.getWorkAreaForMonitor(monitorIndex);
                if (candidate && Number.isFinite(candidate.x) &&
                    Number.isFinite(candidate.y) &&
                    Number.isFinite(candidate.width) &&
                    Number.isFinite(candidate.height) &&
                    candidate.width > 0 && candidate.height > 0) {
                    workArea = candidate;
                }
            }
        } catch (e) {
            workArea = monitor;
        }
        if (!workArea || !workArea.width || !workArea.height)
            workArea = monitor;

        let areaX = Number.isFinite(workArea.x) ? workArea.x : monitorX;
        let areaY = Number.isFinite(workArea.y) ? workArea.y : monitorY;
        let areaWidth = workArea.width;
        let areaHeight = workArea.height;

        // Clamp the work area to the monitor rectangle (defensive against
        // stale struts or unusual layouts).
        const intersectX = Math.max(monitorX, areaX);
        const intersectY = Math.max(monitorY, areaY);
        const intersectRight = Math.min(monitorX + monitorWidth, areaX + areaWidth);
        const intersectBottom = Math.min(monitorY + monitorHeight, areaY + areaHeight);
        if (intersectRight > intersectX && intersectBottom > intersectY) {
            areaX = intersectX;
            areaY = intersectY;
            areaWidth = intersectRight - intersectX;
            areaHeight = intersectBottom - intersectY;
        } else {
            areaX = monitorX;
            areaY = monitorY;
            areaWidth = monitorWidth;
            areaHeight = monitorHeight;
        }

        // Work area in overlay-local (monitor-relative) coordinates.
        const localAreaX = areaX - monitorX;
        const localAreaY = areaY - monitorY;

        // Responsive width: 680px cap, 90% of work area on narrow viewports,
        // centered within the work area.
        const width = Math.max(1, Math.min(680, Math.floor(areaWidth * 0.9)));
        const x = localAreaX + Math.floor((areaWidth - width) / 2);

        // Natural height: St.BoxLayout owns CSS padding 12, spacing 8 and
        // border 1, so all four card insets stay identical in every state.
        this._container.set_width(width);
        this._container.set_height(-1);

        // Preferred top = 20% of work-area height snapped to the 4px grid.
        // If the card would cross the bottom safety margin on a short viewport,
        // move it up just enough; common logical viewports (>= 960x540 or
        // 1024x600) keep the preferred 20% anchor.
        const preferredTop = localAreaY +
            Math.floor((areaHeight * 0.2) / 4) * 4;
        let cardHeight = areaHeight;
        try {
            const [, naturalHeight] = this._container.get_preferred_height(-1);
            if (Number.isFinite(naturalHeight) && naturalHeight > 0)
                cardHeight = naturalHeight;
        } catch (e) {
            // Keep work-area height fallback; clamp below then yields min top.
        }
        const bottomMargin = 12; // --space-3: card stays >=12px above work area bottom
        const maxTop = localAreaY + areaHeight - cardHeight - bottomMargin;
        const y = Math.max(localAreaY,
            Math.min(preferredTop, Math.floor(maxTop / 4) * 4));
        this._container.set_position(x, y);
    }
}
