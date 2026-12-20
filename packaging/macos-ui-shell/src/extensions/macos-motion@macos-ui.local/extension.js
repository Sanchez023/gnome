// macos-motion@macos-ui.local — FEAT-2026-12-20-002 / ADR-0006
//
// GNOME Shell 50 inhibits every St.Settings-gated transition when a remote
// desktop session asks for "disable-animations" (gnome-remote-desktop sends
// disable-animations=true on its ScreenCast session for RDP), when rendering
// is not hardware accelerated (llvmpipe/VM), or under X11 VNC. Shell's
// AnimationsSettings calls St.Settings.inhibit_animations(), which makes
// adjustAnimationTime() return 0: every actor.ease()/ease_property() and
// St.Adjustment.ease() transition (maximize, unmaximize, tile, fullscreen,
// map/destroy, workspace switch, overview, menus, Dock intellihide,
// Spotlight) snaps instantly. Only manual-tick animations such as
// macos-magic-lamp are unaffected.
//
// The user's own preference is still the contract:
//   - org.gnome.desktop.interface enable-animations must be true
//   - org.gnome.desktop.a11y.interface reduced-motion must not be 'reduce'
// When both allow motion, this extension:
//   1. raises Shell's public global.force_animations switch (the same switch
//      behind `gnome-shell --force-animation`) so AnimationsSettings lifts the
//      St.Settings inhibit — restoring St CSS transitions (panel, menus,
//      buttons, switches, Ubuntu Dock hover), wiggle, Introspect, screenShield
//      timing and the Dock icon animator as well; and
//   2. passes animationRequired: true through Shell's existing easing plumbing
//      so JS transitions keep their native durations even if St.Settings is
//      inhibited directly (e.g. a third party calling inhibit_animations()).
// When either pref asks for less motion (or restore-animations is false), both
// levers are released and GNOME's baseline (0ms) behaviour is left untouched.
//
// No Shell package patch and no private WindowManager fields: global.force_animations
// is a public Shell.Global property, and the Clutter/St easing entry points
// installed by Shell's environment.js are wrapped and restored exactly on
// disable.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import St from 'gi://St';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

export default class extends Extension {
    enable() {
        if (this._enabled)
            return;
        this._enabled = true;
        this._disposed = false;
        this._active = false;
        this._wrappers = [];
        this._signals = [];
        this._settings = null;
        this._interfaceSettings = null;
        this._a11ySettings = null;
        this._savedForceAnimations = null;
        this._ownsForceAnimations = false;
        this._forceSignalId = 0;

        try {
            this._interfaceSettings =
                new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
            this._connect(this._interfaceSettings, 'changed::enable-animations');
        } catch (e) {
            this._interfaceSettings = null;
            console.debug(`macos-motion: interface settings unavailable: ${e}`);
        }

        try {
            this._a11ySettings =
                new Gio.Settings({schema_id: 'org.gnome.desktop.a11y.interface'});
            this._connect(this._a11ySettings, 'changed::reduced-motion');
        } catch (e) {
            this._a11ySettings = null;
        }

        try {
            this._settings = this.getSettings();
            this._connect(this._settings, 'changed::restore-animations');
        } catch (e) {
            this._settings = null;
            console.debug(`macos-motion: extension schema unavailable, motion left disabled: ${e}`);
        }

        try {
            this._forceSignalId = global.connect('notify::force-animations',
                () => this._onForceAnimationsChanged());
        } catch (e) {
            this._forceSignalId = 0;
            console.debug(`macos-motion: force-animations signal unavailable: ${e}`);
        }

        this._installWrappers();
        this._syncActive();
    }

    disable() {
        if (!this._enabled)
            return;
        this._disposed = true;
        this._active = false;

        try {
            for (const {owner, id} of this._signals) {
                try {
                    owner.disconnect(id);
                } catch (e) {
                    // Already gone.
                }
            }
            this._signals = [];

            if (this._forceSignalId) {
                try {
                    global.disconnect(this._forceSignalId);
                } catch (e) {
                    // Already gone.
                }
                this._forceSignalId = 0;
            }
        } finally {
            try {
                this._releaseForceAnimations();
            } catch (e) {
                console.debug(`macos-motion: failed to release force-animations: ${e}`);
            }
            try {
                this._restoreWrappers();
            } catch (e) {
                console.debug(`macos-motion: failed to restore wrappers: ${e}`);
            }
            this._settings = null;
            this._interfaceSettings = null;
            this._a11ySettings = null;
            this._enabled = false;
        }
    }

    _connect(owner, detailedSignal) {
        const id = owner.connect(detailedSignal, () => this._syncActive());
        this._signals.push({owner, id});
    }

    _patch(proto, name, makeWrapper) {
        if (!proto || typeof proto[name] !== 'function') {
            console.debug(`macos-motion: easing hook ${name} unavailable; skipped`);
            return;
        }
        try {
            const original = proto[name];
            const wrapper = makeWrapper(original);
            proto[name] = wrapper;
            this._wrappers.push({proto, name, original, wrapper});
        } catch (e) {
            console.debug(`macos-motion: cannot wrap ${name}: ${e}`);
        }
    }

    _restoreWrappers() {
        for (const entry of this._wrappers) {
            try {
                if (entry.proto[entry.name] === entry.wrapper)
                    entry.proto[entry.name] = entry.original;
            } catch (e) {
                // Extremely unlikely; ignore teardown errors.
            }
        }
        this._wrappers = [];
    }

    _installWrappers() {
        const actorProto = Clutter.Actor?.prototype;
        const adjustmentProto = St.Adjustment?.prototype;
        try {
            this._installWrapperSet(actorProto, adjustmentProto);
        } catch (e) {
            console.debug(`macos-motion: wrapper install failed, rolling back: ${e}`);
            this._restoreWrappers();
        }
    }

    _installWrapperSet(actorProto, adjustmentProto) {
        const self = this;
        // set_easing_duration(msecs, params?)
        // GJS _easeActor() always passes {animationRequired:false} here from
        // its default params even when the caller did not request it, so this
        // low-level setter must always force animationRequired while active.
        this._patch(actorProto, 'set_easing_duration', original =>
            function (msecs, params) {
                if (!self._active)
                    return original.call(this, msecs, params);
                return original.call(this, msecs,
                    {...(params ?? {}), animationRequired: true});
            });

        // set_easing_delay(msecs, params?)
        this._patch(actorProto, 'set_easing_delay', original =>
            function (msecs, params) {
                if (!self._active)
                    return original.call(this, msecs, params);
                return original.call(this, msecs,
                    {...(params ?? {}), animationRequired: true});
            });

        // ease_property(propName, target, params?)
        this._patch(actorProto, 'ease_property', original =>
            function (propName, target, params) {
                if (!self._active || params?.animationRequired === false)
                    return original.call(this, propName, target, params);
                return original.call(this, propName, target,
                    {...(params ?? {}), animationRequired: true});
            });

        // ease_property_async(propName, target, params?)
        this._patch(actorProto, 'ease_property_async', original =>
            function (propName, target, params) {
                if (!self._active || params?.animationRequired === false)
                    return original.call(this, propName, target, params);
                return original.call(this, propName, target,
                    {...(params ?? {}), animationRequired: true});
            });

        // St.Adjustment.ease(target, params?)
        this._patch(adjustmentProto, 'ease', original =>
            function (target, params) {
                if (!self._active || params?.animationRequired === false)
                    return original.call(this, target, params);
                return original.call(this, target,
                    {...(params ?? {}), animationRequired: true});
            });

        // St.Adjustment.easeAsync(target, params?)
        this._patch(adjustmentProto, 'easeAsync', original =>
            function (target, params) {
                if (!self._active || params?.animationRequired === false)
                    return original.call(this, target, params);
                return original.call(this, target,
                    {...(params ?? {}), animationRequired: true});
            });
    }

    // Fail-closed: every read must succeed and explicitly allow motion;
    // any missing schema / throwing read leaves GNOME's baseline untouched.
    _computeActive() {
        if (this._disposed)
            return false;

        let restore;
        try {
            if (!this._settings)
                return false;
            restore = this._settings.get_boolean('restore-animations');
        } catch (e) {
            return false;
        }
        if (restore !== true)
            return false;

        let animations;
        try {
            if (!this._interfaceSettings)
                return false;
            animations = this._interfaceSettings.get_boolean('enable-animations');
        } catch (e) {
            return false;
        }
        if (animations !== true)
            return false;

        let reduced;
        try {
            if (!this._a11ySettings)
                return false;
            reduced = this._a11ySettings.get_string('reduced-motion');
        } catch (e) {
            return false;
        }
        return reduced !== 'reduce';
    }

    _syncActive() {
        this._active = this._computeActive();
        if (this._active)
            this._acquireForceAnimations();
        else
            this._releaseForceAnimations();
    }

    // global.force_animations is the public Shell.Global property behind
    // `gnome-shell --force-animation`. Setting it makes Main.AnimationsSettings
    // treat animations as enabled, so the St.Settings inhibit from remote
    // desktop / software rendering is lifted while the user's own
    // enable-animations preference is still honoured by St.Settings itself.
    _acquireForceAnimations() {
        if (this._savedForceAnimations !== null)
            return;
        try {
            const current = Boolean(global.force_animations);
            this._savedForceAnimations = current;
            if (!current) {
                this._ownsForceAnimations = true;
                global.force_animations = true;
            }
        } catch (e) {
            this._savedForceAnimations = null;
            this._ownsForceAnimations = false;
            console.debug(`macos-motion: cannot set force-animations: ${e}`);
        }
    }

    _releaseForceAnimations() {
        if (this._savedForceAnimations === null)
            return;
        const owned = this._ownsForceAnimations;
        const saved = this._savedForceAnimations;
        this._savedForceAnimations = null;
        this._ownsForceAnimations = false;
        if (!owned)
            return;
        try {
            if (Boolean(global.force_animations))
                global.force_animations = saved;
        } catch (e) {
            // Shell is shutting down or the property is gone.
        }
    }

    _onForceAnimationsChanged() {
        // If another writer turned the switch off while we owned it, respect
        // that decision and stop claiming restoration on release.
        if (this._ownsForceAnimations && !global.force_animations) {
            this._ownsForceAnimations = false;
            this._savedForceAnimations = null;
        }
    }
}
