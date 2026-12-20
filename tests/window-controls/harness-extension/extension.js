// Test-only GNOME Shell extension used by tests/window-controls evidence capture.
// Exposes org.macosui.Harness on the session bus to inject virtual pointer
// motion/button and virtual keyboard key events in a disposable/headless Shell
// session. Not installed by any package.
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Shell from 'gi://Shell';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const IFACE = `<node>
<interface name="org.macosui.Harness">
  <method name="MovePointer">
    <arg type="i" direction="in" name="x"/>
    <arg type="i" direction="in" name="y"/>
  </method>
  <method name="Press">
    <arg type="u" direction="in" name="button"/>
  </method>
  <method name="Release">
    <arg type="u" direction="in" name="button"/>
  </method>
  <method name="TapKey">
    <arg type="i" direction="in" name="keyval"/>
  </method>
  <method name="KeyCombo">
    <arg type="i" direction="in" name="keyval"/>
  </method>
  <method name="KeyDown">
    <arg type="i" direction="in" name="keyval"/>
  </method>
  <method name="KeyUp">
    <arg type="i" direction="in" name="keyval"/>
  </method>
  <method name="CloseFocus"/>
  <method name="TypeText">
    <arg type="s" direction="in" name="text"/>
  </method>
  <method name="MinimizeFocus"/>
  <method name="UnminimizeLast"/>
  <method name="MaximizeFocus"/>
  <method name="UnmaximizeFocus"/>
  <method name="InhibitAnimations"/>
  <method name="UninhibitAnimations"/>
  <method name="EaseProbeStart"/>
  <method name="EasePropertyProbeStart"/>
  <method name="AdjustmentProbeStart"/>
  <method name="EaseProbeReset"/>
  <method name="EaseProbeState">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="StartMotionCapture"/>
  <method name="ReadMotionCapture">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="AnimationPrefs">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="DisableExtension">
    <arg type="s" direction="in" name="uuid"/>
    <arg type="b" direction="out" name="ok"/>
  </method>
  <method name="EnableExtension">
    <arg type="s" direction="in" name="uuid"/>
    <arg type="b" direction="out" name="ok"/>
  </method>
  <method name="FocusInfo">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="WindowState">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="DumpUi">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="FocusActor">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="PanelInfo">
    <arg type="s" direction="out" name="info"/>
  </method>
  <method name="LayoutInfo">
    <arg type="s" direction="out" name="info"/>
  </method>
</interface>
</node>`;

const KEY_SUPER_L = 0xffeb;

export default class extends Extension {
    enable() {
        const seat = Clutter.get_default_backend().get_default_seat();
        this._device = seat.create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
        this._keyDevice = seat.create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
        this._impl = Gio.DBusExportedObject.wrapJSObject(IFACE, this);
        this._impl.export(Gio.DBus.session, '/org/macosui/Harness');
        this._nameId = Gio.bus_own_name_on_connection(
            Gio.DBus.session, 'org.macosui.Harness',
            Gio.BusNameOwnerFlags.NONE, null, null);
    }

    disable() {
        if (this._nameId)
            Gio.bus_unown_name(this._nameId);
        this._nameId = 0;
        this._impl.unexport();
        this._impl = null;
        this._device = null;
        this._keyDevice = null;
    }

    _sendKey(keyval, state) {
        this._keyDevice?.notify_keyval(
            Clutter.get_current_event_time() * 1000, keyval, state);
    }

    MovePointerAsync(params, invocation) {
        const [x, y] = params;
        this._device.notify_absolute_motion(Clutter.get_current_event_time(), x, y);
        invocation.return_value(null);
    }

    PressAsync(params, invocation) {
        const [button] = params;
        this._device.notify_button(Clutter.get_current_event_time(), button,
            Clutter.ButtonState.PRESSED);
        invocation.return_value(null);
    }

    ReleaseAsync(params, invocation) {
        const [button] = params;
        this._device.notify_button(Clutter.get_current_event_time(), button,
            Clutter.ButtonState.RELEASED);
        invocation.return_value(null);
    }

    TapKeyAsync(params, invocation) {
        const [keyval] = params;
        this._sendKey(keyval, Clutter.KeyState.PRESSED);
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, 40, () => {
            this._sendKey(keyval, Clutter.KeyState.RELEASED);
            return GLib.SOURCE_REMOVE;
        });
        invocation.return_value(null);
    }

    KeyComboAsync(params, invocation) {
        const [keyval] = params;
        this._sendKey(KEY_SUPER_L, Clutter.KeyState.PRESSED);
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, 60, () => {
            this._sendKey(keyval, Clutter.KeyState.PRESSED);
            return GLib.SOURCE_REMOVE;
        });
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, 120, () => {
            this._sendKey(keyval, Clutter.KeyState.RELEASED);
            return GLib.SOURCE_REMOVE;
        });
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, 180, () => {
            this._sendKey(KEY_SUPER_L, Clutter.KeyState.RELEASED);
            return GLib.SOURCE_REMOVE;
        });
        invocation.return_value(null);
    }

    KeyDownAsync(params, invocation) {
        this._sendKey(params[0], Clutter.KeyState.PRESSED);
        invocation.return_value(null);
    }

    KeyUpAsync(params, invocation) {
        this._sendKey(params[0], Clutter.KeyState.RELEASED);
        invocation.return_value(null);
    }

    CloseFocusAsync(params, invocation) {
        try {
            global.display.focus_window?.delete(global.get_current_time());
        } catch (e) {
            log(`harness: close focus failed: ${e}`);
        }
        invocation.return_value(null);
    }

    TypeTextAsync(params, invocation) {
        const [text] = params;
        let delay = 20;
        for (const ch of text) {
            const keyval = ch.codePointAt(0);
            GLib.timeout_add(GLib.PRIORITY_DEFAULT, delay, () => {
                this._sendKey(keyval, Clutter.KeyState.PRESSED);
                return GLib.SOURCE_REMOVE;
            });
            GLib.timeout_add(GLib.PRIORITY_DEFAULT, delay + 20, () => {
                this._sendKey(keyval, Clutter.KeyState.RELEASED);
                return GLib.SOURCE_REMOVE;
            });
            delay += 60;
        }
        invocation.return_value(null);
    }

    MinimizeFocusAsync(params, invocation) {
        const win = global.display.focus_window;
        this._lastWindow = win;
        try {
            win?.minimize();
        } catch (e) {
            log(`harness: minimize failed: ${e}`);
        }
        invocation.return_value(null);
    }

    UnminimizeLastAsync(params, invocation) {
        const win = this._lastWindow;
        try {
            win?.unminimize();
            win?.activate(global.get_current_time());
        } catch (e) {
            log(`harness: unminimize failed: ${e}`);
        }
        invocation.return_value(null);
    }

    MaximizeFocusAsync(params, invocation) {
        const win = global.display.focus_window ?? this._lastWindow;
        this._lastWindow = win;
        try {
            win?.maximize?.();
        } catch (e) {
            log(`harness: maximize failed: ${e}`);
        }
        invocation.return_value(null);
    }

    UnmaximizeFocusAsync(params, invocation) {
        const win = this._lastWindow ?? global.display.focus_window;
        try {
            win?.unmaximize?.();
        } catch (e) {
            log(`harness: unmaximize failed: ${e}`);
        }
        invocation.return_value(null);
    }

    InhibitAnimationsAsync(params, invocation) {
        try {
            St.Settings.get().inhibit_animations();
        } catch (e) {
            log(`harness: inhibit failed: ${e}`);
        }
        invocation.return_value(null);
    }

    UninhibitAnimationsAsync(params, invocation) {
        try {
            St.Settings.get().uninhibit_animations();
        } catch (e) {
            log(`harness: uninhibit failed: ${e}`);
        }
        invocation.return_value(null);
    }

    AnimationPrefsAsync(params, invocation) {
        let info = '{}';
        try {
            const st = St.Settings.get();
            const iface = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
            const a11y = new Gio.Settings({schema_id: 'org.gnome.desktop.a11y.interface'});
            let hw = null;
            try {
                hw = global.backend.is_rendering_hardware_accelerated?.() ?? null;
            } catch (e) {
                hw = null;
            }
            info = JSON.stringify({
                stEnableAnimations: st.enable_animations ?? st.enableAnimations ?? null,
                gsEnableAnimations: iface.get_boolean('enable-animations'),
                reducedMotion: a11y.get_string('reduced-motion'),
                hardwareAccelerated: hw,
                forceAnimations: global.force_animations ?? null,
            });
        } catch (e) {
            info = JSON.stringify({error: String(e)});
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }

    _makeProbe() {
        this._probe?.destroy?.();
        this._adjustment = null;
        const probe = new St.Widget({
            width: 8,
            height: 8,
            opacity: 255,
            reactive: false,
        });
        Main.layoutManager.uiGroup.add_child(probe);
        this._probe = probe;
        this._probeStart = GLib.get_monotonic_time();
        this._probeError = null;
        return probe;
    }

    EaseProbeStartAsync(params, invocation) {
        try {
            const probe = this._makeProbe();
            probe.ease({
                opacity: 0,
                duration: 400,
                mode: Clutter.AnimationMode.EASE_OUT_QUAD,
            });
        } catch (e) {
            this._probeError = String(e);
        }
        invocation.return_value(null);
    }

    EasePropertyProbeStartAsync(params, invocation) {
        try {
            const probe = this._makeProbe();
            probe.ease_property('opacity', 0, {
                duration: 400,
                mode: Clutter.AnimationMode.EASE_OUT_QUAD,
            });
        } catch (e) {
            this._probeError = String(e);
        }
        invocation.return_value(null);
    }

    AdjustmentProbeStartAsync(params, invocation) {
        try {
            const probe = this._makeProbe();
            const adjustment = new St.Adjustment({
                actor: probe,
                lower: 0,
                upper: 100,
                value: 100,
            });
            this._adjustment = adjustment;
            adjustment.ease(0, {
                duration: 400,
                mode: Clutter.AnimationMode.EASE_OUT_QUAD,
            });
        } catch (e) {
            this._probeError = String(e);
        }
        invocation.return_value(null);
    }

    EaseProbeStateAsync(params, invocation) {
        let info = '{}';
        try {
            info = JSON.stringify({
                opacity: this._probe?.opacity ?? null,
                adjustmentValue: this._adjustment?.value ?? null,
                ageMs: this._probeStart
                    ? Math.round((GLib.get_monotonic_time() - this._probeStart) / 1000)
                    : null,
                hasTransition: Boolean(this._probe?.get_transition?.('opacity')),
                visible: this._probe?.visible ?? null,
                error: this._probeError ?? null,
            });
        } catch (e) {
            info = JSON.stringify({error: String(e)});
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }

    EaseProbeResetAsync(params, invocation) {
        try {
            this._probe?.destroy?.();
        } catch (e) {
            // already gone
        }
        this._probe = null;
        this._adjustment = null;
        this._probeStart = 0;
        this._probeError = null;
        invocation.return_value(null);
    }

    StartMotionCaptureAsync(params, invocation) {
        try {
            if (this._motionTimer) {
                GLib.source_remove(this._motionTimer);
                this._motionTimer = 0;
            }
            const win = this._lastWindow ?? global.display.focus_window;
            const actor = win?.get_compositor_private?.() ?? null;
            const state = {
                start: GLib.get_monotonic_time(),
                samples: [],
                actor,
                windowId: win?.get_id?.() ?? null,
            };
            this._motion = state;
            this._motionTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 16, () => {
                const now = GLib.get_monotonic_time();
                const a = state.actor;
                const s = {tMs: Math.round((now - state.start) / 1000)};
                try {
                    s.scaleX = a?.scale_x ?? null;
                    s.scaleY = a?.scale_y ?? null;
                    s.tx = a?.translation_x ?? null;
                    s.ty = a?.translation_y ?? null;
                    s.resizing = Boolean(Main.wm?._resizing?.has?.(a));
                    s.resizePending = Boolean(Main.wm?._resizePending?.has?.(a));
                    s.hasAnimationInfo = Boolean(a?.__animationInfo);
                    s.maximized = a?.meta_window?.is_maximized?.() ??
                        a?.meta_window?.get_maximized?.() ?? null;
                } catch (e) {
                    s.error = String(e);
                }
                state.samples.push(s);
                if (now - state.start >= 700000) {
                    this._motionTimer = 0;
                    return GLib.SOURCE_REMOVE;
                }
                return GLib.SOURCE_CONTINUE;
            });
        } catch (e) {
            this._motion = {error: String(e), samples: []};
        }
        invocation.return_value(null);
    }

    ReadMotionCaptureAsync(params, invocation) {
        try {
            if (this._motionTimer) {
                GLib.source_remove(this._motionTimer);
                this._motionTimer = 0;
            }
        } catch (e) {
            // ignore
        }
        let info = '{"samples":[]}';
        try {
            info = JSON.stringify({samples: this._motion?.samples ?? []});
        } catch (e) {
            info = JSON.stringify({samples: [], error: String(e)});
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }

    DisableExtensionAsync(params, invocation) {
        const [uuid] = params;
        let ok = false;
        try {
            ok = Boolean(Main.extensionManager?.disableExtension?.(uuid));
        } catch (e) {
            log(`harness: disableExtension failed: ${e}`);
        }
        invocation.return_value(new GLib.Variant('(b)', [ok]));
    }

    EnableExtensionAsync(params, invocation) {
        const [uuid] = params;
        let ok = false;
        try {
            ok = Boolean(Main.extensionManager?.enableExtension?.(uuid));
        } catch (e) {
            log(`harness: enableExtension failed: ${e}`);
        }
        invocation.return_value(new GLib.Variant('(b)', [ok]));
    }

    WindowStateAsync(params, invocation) {
        let info = '{}';
        try {
            const win = this._lastWindow ?? global.display.focus_window;
            const actor = win?.get_compositor_private?.();
            let effect = null;
            try {
                effect = actor?.get_effect?.('macos-magic-lamp') ?? null;
            } catch (e) {
                effect = null;
            }
            const scaleX = actor?.scale_x ?? null;
            const scaleY = actor?.scale_y ?? null;
            info = JSON.stringify({
                windowId: win?.get_id?.() ?? null,
                minimized: win?.minimized ?? null,
                maximized: win?.is_maximized?.() ?? null,
                visible: actor?.visible ?? null,
                scaleX,
                scaleY,
                x: actor?.x ?? null,
                y: actor?.y ?? null,
                width: actor?.width ?? null,
                height: actor?.height ?? null,
                quadWidth: actor?.width != null && scaleX != null
                    ? Math.round(actor.width * scaleX) : null,
                quadHeight: actor?.height != null && scaleY != null
                    ? Math.round(actor.height * scaleY) : null,
                opacity: actor?.opacity ?? null,
                hasEffect: Boolean(effect),
                effectKind: effect?.kind ?? null,
                effectClass: effect?.constructor?.name ?? null,
                progress: effect?.progress ?? null,
            });
        } catch (e) {
            info = JSON.stringify({error: String(e)});
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }


    LayoutInfoAsync(params, invocation) {
        let info = '{}';
        try {
            const mon = Main.layoutManager.currentMonitor ??
                Main.layoutManager.primaryMonitor;
            const idx = Main.layoutManager.monitors.indexOf(mon);
            let wa = null;
            try {
                wa = Main.layoutManager.getWorkAreaForMonitor(idx);
            } catch (e) {
                wa = null;
            }
            const prim = Main.layoutManager.primaryMonitor;
            info = JSON.stringify({
                monitor: mon ? {x: mon.x, y: mon.y, width: mon.width, height: mon.height, index: idx} : null,
                workArea: wa ? {x: wa.x, y: wa.y, width: wa.width, height: wa.height} : null,
                primary: prim ? {x: prim.x, y: prim.y, width: prim.width, height: prim.height} : null,
                monitorsCount: Main.layoutManager.monitors.length,
            });
        } catch (e) {
            info = JSON.stringify({error: String(e)});
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }

    PanelInfoAsync(params, invocation) {
        let info = '{}';
        try {
            const activities = Main.panel.statusArea?.activities?.container ?? null;
            const appName = Main.panel.statusArea?.['macos-top-bar-app-name'] ?? null;
            let appNameOnScreen = false;
            try {
                appNameOnScreen = !!appName?.container?.get_stage?.();
            } catch (e) {
                appNameOnScreen = false;
            }
            info = JSON.stringify({
                activitiesPresent: !!activities,
                activitiesVisible: !!activities?.visible,
                appNameIndicatorPresent: !!appName,
                appNameIndicatorOnScreen: appNameOnScreen,
                appNameIndicatorVisible: !!appName?.container?.visible,
            });
        } catch (e) {
            info = JSON.stringify({error: String(e)});
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }

    FocusActorAsync(params, invocation) {
        let info = 'none';
        try {
            const a = global.stage.key_focus;
            if (a) {
                let text = null;
                if (a instanceof St.Label && typeof a.text === 'string')
                    text = a.text;
                let label = null;
                try {
                    if (a.label_actor && typeof a.label_actor.text === 'string')
                        label = a.label_actor.text;
                } catch (e) {
                    label = null;
                }
                info = JSON.stringify({
                    cls: a.get_style_class_name?.() ?? '',
                    name: a.name ?? '',
                    text,
                    label,
                    role: a.accessible_role ?? null,
                    aname: a.accessible_name ?? null,
                });
            }
        } catch (e) {
            info = 'error: ' + e;
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }

    DumpUiAsync(params, invocation) {
        const lines = [];
        const walk = (a, d) => {
            if (!a || d > 7)
                return;
            let s = '';
            try {
                const cls = a.get_style_class_name?.() || '';
                const [tx, ty] = a.get_transformed_position ? a.get_transformed_position() : [a.x, a.y];
                s = `${' '.repeat(d * 2)}${a.constructor?.name || '?'} cls='${cls}' name='${a.name || ''}' x=${Math.round(a.x)} y=${Math.round(a.y)} tx=${Math.round(tx)} ty=${Math.round(ty)} w=${Math.round(a.width)} h=${Math.round(a.height)} vis=${a.visible}`;
                if (a instanceof St.Label && typeof a.text === 'string')
                    s += ` text='${a.text}'`;
                if (typeof a.hint_text === 'string' && a.hint_text)
                    s += ` hint='${a.hint_text}'`;
            } catch (e) {
                s = 'ERR ' + e;
            }
            lines.push(s);
            try {
                for (const c of a.get_children?.() || [])
                    walk(c, d + 1);
            } catch (e) {
                // ignore
            }
        };
        walk(Main.layoutManager.uiGroup, 0);
        invocation.return_value(new GLib.Variant('(s)', [lines.join('\n')]));
    }

    FocusInfoAsync(params, invocation) {
        const w = global.display.focus_window;
        let info = 'no-window';
        try {
            const app = Shell.WindowTracker.get_default().focus_app;
            info = JSON.stringify({
                appId: app?.get_id?.() ?? null,
                appName: app?.get_name?.() ?? null,
                gtkAppId: w?.get_gtk_application_id?.() ?? null,
                uniqueBus: w?.get_gtk_unique_bus_name?.() ?? null,
                appPath: w?.get_gtk_application_object_path?.() ?? null,
                menuPath: w?.get_gtk_menubar_object_path?.() ?? null,
                wmClass: w?.get_wm_class?.() ?? null,
            });
        } catch (e) {
            info = 'error: ' + e;
        }
        invocation.return_value(new GLib.Variant('(s)', [info]));
    }
}
