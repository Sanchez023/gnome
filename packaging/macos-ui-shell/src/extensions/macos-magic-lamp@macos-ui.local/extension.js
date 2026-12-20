// macos-magic-lamp@macos-ui.local — FEAT-2026-12-18-008
// ADR-0002/ADR-0005: Genie / Scale / Suck minimize & unminimize via an
// extension monkeypatch of GNOME Shell's private WindowManager paths. No
// gnome-shell/mutter package patch is used.
//
// How it hooks GNOME Shell 50.1's WindowManager:
//   - The WindowManager constructor connects its `_minimizeWindow` /
//     `_unminimizeWindow` handlers to global.window_manager with .bind(), so
//     replacing those methods later has no effect. Instead we make
//     `_shouldAnimateActor()` report false for eligible ordinary windows so
//     the built-in handler immediately calls `shellwm.completed_minimize()`
//     / `completed_unminimize()`.
//   - We replace those two completion methods on the ShellWM instance: the
//     replacement runs our animation and only then forwards to the original
//     completion (letting Mutter finish minimizing/unminimizing).
//   - Any other window (dialogs/transients, monitor-sized windows, overview
//     open, reduced-motion/animations disabled) is passed through to the
//     native Shell animation/completion untouched.
//
// Minimize effect modes (DESIGN.md §2.7 / §11.4 / §11.6; schema
// org.gnome.shell.extensions.macos-magic-lamp key `minimize-effect`):
//   - genie (default): funnel/pinch + vertical tuck into the Dock icon target
//   - scale: uniform shrink/fade around the window center toward the icon
//   - suck: swirl/vortex suction into the icon target (twist concentrated
//     near the icon, radial stretch, accelerating suction and a tail fade)

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Meta from 'gi://Meta';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const MODE_GENIE = 'genie';
const MODE_SCALE = 'scale';
const MODE_SUCK = 'suck';
const EFFECT_NAME = 'macos-magic-lamp';

// Minimize / unminimize durations in ms (DESIGN.md v1.4/v1.6 motion tokens).
const EFFECT_CONFIG = {
    [MODE_GENIE]: {minimizeMs: 380, unminimizeMs: 300},
    [MODE_SCALE]: {minimizeMs: 300, unminimizeMs: 220},
    [MODE_SUCK]: {minimizeMs: 400, unminimizeMs: 320},
};

// Clutter 18 (GNOME Shell 50) does not paint Clutter.DeformEffect meshes on
// window actors in this environment (the window disappears while the effect
// is attached).  Use Clutter.ShaderEffect fragment shaders instead: they run
// on the window actor's texture and can draw a warped silhouette anywhere
// inside the temporarily enlarged actor quad.
//
// Shader coordinate contract (uniforms in logical pixels / normalized window
// coordinates):
//   q = cogl_tex_coord0_in.xy  -> quad-local normalized coordinates
//   p = q * qScale + qOffset   -> original window coordinates (0..1 = rect)
//   targetCx/Cy, targetW       -> Dock icon rect relative to window origin
//                                 (Suck also uses targetR = max icon-corner
//                                  distance)
const GENIE_SHADER = `
uniform sampler2D tex;
uniform float progress;
uniform float winW;
uniform float winH;
uniform float qSx;
uniform float qSy;
uniform float qOx;
uniform float qOy;
uniform float targetCx;
uniform float targetCy;
uniform float targetW;

void main() {
    vec2 q = cogl_tex_coord0_in.xy;
    vec2 p = vec2(q.x * qSx + qOx, q.y * qSy + qOy);
    float e = clamp(progress, 0.0, 1.0);
    vec2 winSize = vec2(winW, winH);
    vec2 tCenter = vec2(targetCx, targetCy) / winSize;
    float tHalfW = (targetW * 0.5) / winW;

    // Funnel: the top edge lingers near the window top while both edges
    // converge to the Dock icon; width pinches progressively toward the tail.
    float eTop = e * e;
    float topY = tCenter.y * eTop;
    float botY = mix(1.0, tCenter.y, e);
    float denom = max(botY - topY, 1e-4);
    float t = (p.y - topY) / denom;
    if (t < 0.0 || t > 1.0) {
        cogl_color_out = vec4(0.0);
        return;
    }

    float cx = mix(0.5, tCenter.x, e);
    float baseHalf = mix(0.5, tHalfW, e);
    float funnelHalf = max(tHalfW, baseHalf * (1.0 - e * 0.60 * pow(t, 1.6)));
    // Keep the full window width at progress 0 even for windows narrower
    // than the icon target, so progress=0 is an exact identity.
    float halfW = mix(0.5, funnelHalf, smoothstep(0.0, 0.02, e));
    float dx = p.x - cx;
    float feather = 1.25 / max(halfW * winW, 1.0);
    float softMask = 1.0 - smoothstep(halfW - feather, halfW + feather, abs(dx));
    // Hard mask at e=0 (no border fade) blends into the feathered edge.
    float hardMask = 1.0 - step(halfW, abs(dx));
    float mask = mix(hardMask, softMask, smoothstep(0.0, 0.06, e));
    if (mask <= 0.001) {
        cogl_color_out = vec4(0.0);
        return;
    }

    float u = 0.5 + dx / max(halfW * 2.0, 1e-4);
    vec4 color = texture2D(tex, vec2(u, t));
    cogl_color_out = color * mask;
}
`;

// Suck (v1.6): vortex suction centred on the Dock icon.
//   - Twist is concentrated on the side near the icon (falloff over the
//     inner 0.55 of the icon-to-corner radius) and nearly zero at the far
//     window corner, so the window curls into the target instead of
//     rotating as one rigid card.
//   - Radial stretch elongates content along the pull direction; the
//     accelerating suction (e^2) keeps the window readable early and
//     collapses it late.  Suction is divided by (1 + 0.45 e) so the radial
//     stretch never pushes the silhouette outside the original window box.
//   - A vertical squash (ky -> 0.4, plus an extra 0.5x below the icon
//     centre) folds the lower swirl back above the Dock target, keeping the
//     warped window on-screen instead of swinging its lower corners past
//     the bottom screen edge.
//   - A tail fade (alpha -> 0 over e 0.82..1) hides the final compressed
//     frame and prevents a hard pop when the actor is hidden.
//   - The source-edge feather is compensated by the current compression
//     ratio so the on-screen edge stays ~1.5px at any progress.
//   - Vector rotation replaces atan(): only cos/sin of the radius-dependent
//     twist angle are needed.
//
// The JS _suckQuad() helper mirrors the forward mapping below to compute
// the tight actor quad; keep both formulas in sync.
const SUCK_SHADER = `
uniform sampler2D tex;
uniform float progress;
uniform float winW;
uniform float winH;
uniform float qSx;
uniform float qSy;
uniform float qOx;
uniform float qOy;
uniform float targetCx;
uniform float targetCy;
uniform float targetR;

void main() {
    vec2 q = cogl_tex_coord0_in.xy;
    vec2 p = vec2(q.x * qSx + qOx, q.y * qSy + qOy);
    float e = clamp(progress, 0.0, 1.0);
    vec2 winSize = vec2(winW, winH);
    vec2 px = p * winSize;
    vec2 target = vec2(targetCx, targetCy);

    // Vertical squash in destination space (inverse: un-squash d.y).
    // Downward offsets (below the icon centre) are squashed an extra 0.5x
    // once the animation has started, so the lower swirl stays on-screen for
    // larger windows while e=0 remains an exact identity.
    float ky = 1.0 - 0.6 * smoothstep(0.15, 0.7, e);
    float kyBelow = ky * mix(1.0, 0.5, smoothstep(0.0, 0.15, e));
    float dyRaw = px.y - target.y;
    float kyUse = dyRaw > 0.0 ? kyBelow : ky;
    vec2 d = vec2(px.x - target.x, dyRaw / kyUse);
    float r = length(d);
    float x = clamp(r / max(targetR, 1.0), 0.0, 1.5);

    // Twist: strongest near the icon, vanishing beyond 0.55 * targetR.
    float falloff = 1.0 - smoothstep(0.0, 0.55, x);
    float swirl = e * 2.0 * falloff * falloff;
    float cs = cos(swirl);
    float sn = sin(swirl);
    vec2 rd = vec2(d.x * cs - d.y * sn, d.x * sn + d.y * cs);

    // Accelerating suction + radial stretch; the /(1 + 0.45 e) factor
    // compensates the stretch so the silhouette never exceeds the source
    // window radius.
    float suction = mix(1.0, 0.06, e * e) / (1.0 + 0.45 * e);
    float stretch = 1.0 + 0.45 * e * x;
    vec2 srcPx = target + rd / (suction * stretch);
    vec2 uv = srcPx / winSize;

    // Feather scaled to stay ~1.5px on screen at any compression ratio;
    // the vertical component also compensates the ky squash.
    float feather = 1.5 / (suction * stretch);
    vec2 f = vec2(feather / winW, feather / (max(ky, 0.2) * winH));
    float softMask = smoothstep(0.0, f.x, uv.x) *
        (1.0 - smoothstep(1.0 - f.x, 1.0, uv.x)) *
        smoothstep(0.0, f.y, uv.y) *
        (1.0 - smoothstep(1.0 - f.y, 1.0, uv.y));
    // Exact opaque interior at e=0; feather blends in over the first frames.
    float inside = step(0.0, uv.x) * step(uv.x, 1.0) *
        step(0.0, uv.y) * step(uv.y, 1.0);
    float mask = mix(inside, softMask, smoothstep(0.0, 0.06, e));
    // Fade out into the icon during the last part of the suction.
    mask *= 1.0 - smoothstep(0.82, 1.0, e);
    if (mask <= 0.001) {
        cogl_color_out = vec4(0.0);
        return;
    }
    vec4 color = texture2D(tex, uv);
    cogl_color_out = color * mask;
}
`;

export default class extends Extension {
    enable() {
        // Guard against a second enable() capturing our own bound wrappers
        // as the "original" methods.
        if (this._enabled)
            return;
        this._wm = Main.wm;
        this._shellwm = Main.wm._shellwm ?? global.window_manager;
        this._animations = new Map();
        this._finishing = new Set();
        this._queuedStarts = new Map();
        // Actors for which Shell's native _shouldAnimateActor() returned
        // false (skipNextEffect, workspace gesture, overview, settings...):
        // honor that skip instead of playing our effect.
        this._nativeSkip = new WeakSet();
        this._killEffectsId = 0;
        this._disposed = false;

        this._origShouldAnimateActor = this._wm._shouldAnimateActor;
        this._origCompletedMinimize = this._shellwm.completed_minimize;
        this._origCompletedUnminimize = this._shellwm.completed_unminimize;

        // Reused for every set_uniform_value() call to avoid allocating a
        // new GObject.Value every frame.
        this._floatValue = new GObject.Value();
        this._floatValue.init(GObject.TYPE_FLOAT);

        this._interfaceSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        try {
            this._a11ySettings =
                new Gio.Settings({schema_id: 'org.gnome.desktop.a11y.interface'});
        } catch (e) {
            this._a11ySettings = null;
        }

        this._settings = null;
        this._modeChangedId = 0;
        this._effectMode = MODE_GENIE;
        try {
            this._settings = this.getSettings();
            this._effectMode = this._readEffectMode();
            this._modeChangedId = this._settings.connect(
                'changed::minimize-effect', () => {
                    this._effectMode = this._readEffectMode();
                });
        } catch (e) {
            this._settings = null;
            this._effectMode = MODE_GENIE;
            console.debug(`macos-magic-lamp: settings unavailable, using genie: ${e}`);
        }

        this._wm._shouldAnimateActor =
            this._patchedShouldAnimateActor.bind(this);
        this._shellwm.completed_minimize =
            this._patchedCompletedMinimize.bind(this);
        this._shellwm.completed_unminimize =
            this._patchedCompletedUnminimize.bind(this);
        // If Mutter starts another window effect (destroy / size change...)
        // while ours is running, release the actor before the native effect
        // touches it.
        try {
            this._killEffectsId = this._shellwm.connect(
                'kill-window-effects', (_shellwm, actor) => {
                    if (this._animations.has(actor))
                        this._finishAnimation(actor);
                });
        } catch (e) {
            this._killEffectsId = 0;
            console.debug(`macos-magic-lamp: kill-window-effects hook failed: ${e}`);
        }
        this._enabled = true;
    }

    disable() {
        this._disposed = true;
        try {
            const actors = this._animations ? [...this._animations.keys()] : [];
            for (const actor of actors) {
                try {
                    this._finishAnimation(actor);
                } catch (e) {
                    console.debug(`macos-magic-lamp: failed to finish animation during disable: ${e}`);
                }
            }
            this._queuedStarts?.clear();
            this._finishing?.clear();
            this._nativeSkip = null;
        } finally {
            // Restore every hook and disconnect every signal even if an
            // earlier teardown step throws, so no monkeypatch is left behind.
            try {
                if (this._shellwm && this._killEffectsId) {
                    try {
                        this._shellwm.disconnect(this._killEffectsId);
                    } catch (e) {
                        // shellwm already gone
                    }
                }
            } catch (e) {
                console.debug(`macos-magic-lamp: failed to disconnect kill-window-effects: ${e}`);
            } finally {
                this._killEffectsId = 0;
            }
            try {
                if (this._wm && this._origShouldAnimateActor)
                    this._wm._shouldAnimateActor = this._origShouldAnimateActor;
            } catch (e) {
                console.debug(`macos-magic-lamp: failed to restore _shouldAnimateActor: ${e}`);
            }
            try {
                if (this._shellwm && this._origCompletedMinimize) {
                    this._shellwm.completed_minimize = this._origCompletedMinimize;
                    this._shellwm.completed_unminimize = this._origCompletedUnminimize;
                }
            } catch (e) {
                console.debug(`macos-magic-lamp: failed to restore completion hooks: ${e}`);
            }
            try {
                if (this._settings && this._modeChangedId)
                    this._settings.disconnect(this._modeChangedId);
            } catch (e) {
                console.debug(`macos-magic-lamp: failed to disconnect settings signal: ${e}`);
            }
            this._modeChangedId = 0;
            this._wm = null;
            this._shellwm = null;
            this._settings = null;
            this._floatValue = null;
            this._origShouldAnimateActor = null;
            this._origCompletedMinimize = null;
            this._origCompletedUnminimize = null;
            this._interfaceSettings = null;
            this._a11ySettings = null;
            this._enabled = false;
        }
    }

    _readEffectMode() {
        let mode = MODE_GENIE;
        try {
            mode = this._settings?.get_string('minimize-effect') ?? MODE_GENIE;
        } catch (e) {
            mode = MODE_GENIE;
        }
        return Object.prototype.hasOwnProperty.call(EFFECT_CONFIG, mode)
            ? mode : MODE_GENIE;
    }

    _effectsEnabled() {
        try {
            const animations = this._interfaceSettings?.get_boolean('enable-animations') ?? true;
            const reduced = this._a11ySettings?.get_string('reduced-motion') === 'reduce';
            return animations && !reduced;
        } catch (e) {
            return false;
        }
    }

    _eligibleActor(actor) {
        try {
            const window = actor?.meta_window;
            if (!window)
                return false;
            if (window.get_window_type() !== Meta.WindowType.NORMAL)
                return false;
            if (window.get_transient_for() != null)
                return false;
            if (window.is_monitor_sized())
                return false;
            if (!actor.get_texture())
                return false;
        } catch (e) {
            return false;
        }
        return true;
    }

    // True while the Shell WindowManager is running one of its own mapping
    // or resize transitions for the actor.  Starting our effect then would
    // be clobbered when the native mapping completion resets scale/pivot.
    _inNativeTransition(actor) {
        try {
            const wm = this._wm;
            if (!wm)
                return false;
            const window = actor?.meta_window ?? null;
            const mapping = wm._mapping;
            if (typeof mapping?.has === 'function' &&
                (mapping.has(actor) || (window && mapping.has(window))))
                return true;
            const resizing = wm._resizing;
            if (typeof resizing?.has === 'function' &&
                (resizing.has(actor) || (window && resizing.has(window))))
                return true;
            const resizePending = wm._resizePending;
            if (typeof resizePending?.has === 'function' &&
                (resizePending.has(actor) ||
                    (window && resizePending.has(window))))
                return true;
        } catch (e) {
            // private WindowManager fields unavailable
        }
        return false;
    }

    _canHandle(actor) {
        if (this._disposed || !this._effectsEnabled())
            return false;
        if (!this._eligibleActor(actor))
            return false;
        try {
            if (Main.overview.visible && !Main.overview.closing)
                return false;
            if (this._wm?._workspaceAnimation?.gestureActive)
                return false;
        } catch (e) {
            return false;
        }
        if (this._inNativeTransition(actor))
            return false;
        return true;
    }

    _patchedShouldAnimateActor(actor, types) {
        let native = true;
        try {
            native = this._origShouldAnimateActor.call(this._wm, actor, types);
        } catch (e) {
            console.debug(`macos-magic-lamp: native shouldAnimate failed: ${e}`);
        }
        if (this._disposed)
            return native;
        try {
            const stack = new Error().stack ?? '';
            const fromMinimize = stack.includes('_minimizeWindow');
            const fromUnminimize = stack.includes('_unminimizeWindow');
            if ((fromMinimize || fromUnminimize) && this._eligibleActor(actor)) {
                if (!native) {
                    // Preserve native skip conditions (skipNextEffect, a
                    // workspace gesture, overview, reduced motion, ...):
                    // consume the native call's side effects and forward the
                    // original completion without playing our effect.
                    this._nativeSkip?.add(actor);
                }
                // Let the built-in handler call completed_* right away. Our
                // completed_* replacement either plays the selected effect
                // first (effects enabled) or forwards to the original
                // completion immediately (reduced-motion / animations disabled /
                // overview open / native skip).
                return false;
            }
        } catch (e) {
            console.debug(`macos-magic-lamp: shouldAnimate check failed: ${e}`);
        }
        return native;
    }

    _patchedCompletedMinimize(actor) {
        this._handleCompletion(actor, 'minimize');
    }

    _patchedCompletedUnminimize(actor) {
        this._handleCompletion(actor, 'unminimize');
    }

    _handleCompletion(actor, kind) {
        // One-shot forwarding for this completion request: every path
        // (normal, skip, or exception) must reach the original completed_*
        // exactly once, or the window stays stuck minimizing/unminimizing.
        let forwarded = false;
        const forward = (forwardKind = kind) => {
            if (forwarded)
                return;
            forwarded = true;
            this._forwardOriginalCompletion(actor, forwardKind);
        };

        try {
            // A completion forwarded while restarting can re-enter synchronously;
            // queue the latest request for the outer call.
            if (this._finishing.has(actor)) {
                this._queuedStarts.set(actor, kind);
                return;
            }

            // If this actor already has an effect running (e.g. the window was
            // restored before the minimize effect finished), finish it first so
            // its completion is forwarded exactly once and its timeline/effect
            // are removed before handling the new completion.
            if (this._animations.has(actor)) {
                this._finishing.add(actor);
                try {
                    this._finishAnimation(actor);
                } finally {
                    this._finishing.delete(actor);
                }
                const queuedKind = this._queuedStarts.get(actor);
                if (queuedKind !== undefined) {
                    this._queuedStarts.delete(actor);
                    kind = queuedKind;
                }
                if (this._disposed)
                    return;
            }

            const skipped = this._nativeSkip?.has(actor) ?? false;
            this._nativeSkip?.delete(actor);
            if (skipped || !this._canHandle(actor)) {
                forward();
                return;
            }
            this._startAnimation(actor, kind, forward);
        } catch (e) {
            console.debug(`macos-magic-lamp: completion handling failed: ${e}`);
            // Release any animation/queue state we may hold, then forward
            // once.  _finishAnimation shares the same one-shot callback so
            // this cannot double-forward.
            try {
                if (this._animations.has(actor)) {
                    const alreadyFinishing = this._finishing.has(actor);
                    if (!alreadyFinishing)
                        this._finishing.add(actor);
                    try {
                        this._finishAnimation(actor);
                    } finally {
                        if (!alreadyFinishing)
                            this._finishing.delete(actor);
                    }
                }
            } catch (e2) {
                console.debug(`macos-magic-lamp: completion cleanup failed: ${e2}`);
                try {
                    this._cancelAnimation(actor);
                } catch (e3) {
                    // ignore
                }
            }
            try {
                this._queuedStarts.delete(actor);
            } catch (e4) {
                // ignore
            }
            forward();
        }
    }

    _iconTarget(actor, window) {
        const actorWidth = Math.max(1, actor.width || 1);
        const actorHeight = Math.max(1, actor.height || 1);
        try {
            const [success, geom] = window.get_icon_geometry();
            if (success && geom && geom.width > 0 && geom.height > 0) {
                return {
                    x: geom.x,
                    y: geom.y,
                    width: geom.width,
                    height: geom.height,
                    sx: geom.width / actorWidth,
                    sy: geom.height / actorHeight,
                };
            }
        } catch (e) {
            // fall through to the dock-like fallback
        }
        const monitor = Main.layoutManager.monitors[window.get_monitor()] ??
            Main.layoutManager.primaryMonitor;
        if (!monitor)
            return null;
        // No Dock icon geometry (e.g. headless or Dock disabled): a 48px icon
        // slot centered at the bottom of the monitor, matching Dock metrics.
        const iconSize = 48;
        const x = monitor.x + Math.floor((monitor.width - iconSize) / 2);
        const y = monitor.y + monitor.height - 64;
        return {
            x,
            y,
            width: iconSize,
            height: iconSize,
            sx: iconSize / actorWidth,
            sy: iconSize / actorHeight,
        };
    }

    _setUniform(effect, name, value) {
        let gv = this._floatValue;
        if (!gv) {
            gv = new GObject.Value();
            gv.init(GObject.TYPE_FLOAT);
        }
        gv.set_float(value);
        effect.set_uniform_value(name, gv);
    }

    _smoothstep(edge0, edge1, x) {
        const t = Math.max(0, Math.min(1, (x - edge0) / (edge1 - edge0)));
        return t * t * (3 - 2 * t);
    }

    // Tight bounding box covering the original window rect and the Dock icon
    // target (plus anti-aliasing / feather padding).  Genie draws its funnel
    // inside the convex hull of these two rects plus its horizontal edge
    // feather, so the quad never needs to cover the whole monitor (saves
    // fragment work and damage on every frame).
    _quadFor(baseX, baseY, baseW, baseH, target, padX = 2, padY = 2) {
        const x = Math.min(baseX, target.x) - padX;
        const y = Math.min(baseY, target.y) - padY;
        const right = Math.max(baseX + baseW, target.x + target.width) + padX;
        const bottom = Math.max(baseY + baseH, target.y + target.height) + padY;
        return {x, y, width: Math.max(1, right - x), height: Math.max(1, bottom - y)};
    }

    // Mirrors the forward mapping of SUCK_SHADER over e in [0, 1] and
    // samples a dense grid across the window to bound the warped silhouette.
    // Used instead of a full-monitor quad so Suck stays tight; the 48
    // progress steps and 8px pad keep the silhouette inside the quad even
    // for off-centre / multi-monitor icon targets.
    _suckQuad(baseX, baseY, baseW, baseH, targetCx, targetCy, targetW, targetH, maxR) {
        const pad = 8;
        let minX = Math.min(0, targetCx - targetW / 2);
        let minY = Math.min(0, targetCy - targetH / 2);
        let maxX = Math.max(baseW, targetCx + targetW / 2);
        let maxY = Math.max(baseH, targetCy + targetH / 2);
        const steps = 12;
        const eSteps = 48;
        for (let ei = 0; ei <= eSteps; ei++) {
            const e = ei / eSteps;
            const b = 0.45 * e;
            const s0 = 1 + (0.06 - 1) * e * e;
            const suction = s0 / (1 + b);
            const ky = 1 - 0.6 * this._smoothstep(0.15, 0.7, e);
            const kyBelow = ky * (1 - 0.5 * this._smoothstep(0.0, 0.15, e));
            for (let i = 0; i <= steps; i++) {
                for (let j = 0; j <= steps; j++) {
                    const dx = baseW * i / steps - targetCx;
                    const dy = baseH * j / steps - targetCy;
                    const R = Math.hypot(dx, dy);
                    const denom = Math.max(1e-6, 1 - R * suction * b / maxR);
                    const r = R * suction / denom;
                    const x = Math.min(1.5, r / maxR);
                    const falloff = 1 - this._smoothstep(0, 0.55, x);
                    const swirl = e * 2.0 * falloff * falloff;
                    const ang = Math.atan2(dy, dx) - swirl;
                    const px = targetCx + r * Math.cos(ang);
                    const preY = r * Math.sin(ang);
                    const py = targetCy + (preY > 0 ? kyBelow * preY : ky * preY);
                    if (px < minX)
                        minX = px;
                    if (px > maxX)
                        maxX = px;
                    if (py < minY)
                        minY = py;
                    if (py > maxY)
                        maxY = py;
                }
            }
        }
        return {
            x: baseX + minX - pad,
            y: baseY + minY - pad,
            width: Math.max(1, maxX - minX + pad * 2),
            height: Math.max(1, maxY - minY + pad * 2),
        };
    }

    _resetActor(actor, restX, restY) {
        try {
            actor.set_pivot_point(0, 0);
            actor.set_scale(1, 1);
            actor.set_opacity(255);
            if (restX !== undefined && restY !== undefined) {
                actor.set_position(restX, restY);
                actor.queue_relayout();
            }
            try {
                actor.set_translation(0, 0, 0);
            } catch (e2) {
                // translation not supported / actor already gone
            }
        } catch (e) {
            // actor already gone
        }
    }

    _buildShaderAnimation(actor, rect, target, kind, durationMs, mode, timeline) {
        const baseW = Math.max(1, actor.width || rect.width || 1);
        const baseH = Math.max(1, actor.height || rect.height || 1);
        // Use the same resting window rectangle for minimize and unminimize
        // (previously unminimize used the buffer rect while minimize used the
        // actor box; on paper they can differ by shadow/fractional-scale
        // rounding, causing a start/end jump).
        const baseX = rect.x;
        const baseY = rect.y;
        const targetCx = target.x + target.width / 2 - baseX;
        const targetCy = target.y + target.height / 2 - baseY;

        const progressFrom = kind === 'minimize' ? 0 : 1;
        const progressTo = kind === 'minimize' ? 1 : 0;
        const isSuck = mode === MODE_SUCK;

        // Max distance from the icon centre to a window corner: normalizes
        // the Suck twist/radial falloff so the far corner stays untouched.
        let maxR = 1;
        if (isSuck) {
            for (const [cx, cy] of [[0, 0], [baseW, 0], [0, baseH], [baseW, baseH]])
                maxR = Math.max(maxR, Math.hypot(cx - targetCx, cy - targetCy));
        }

        // Tight bounding box: Genie stays inside the window ∪ icon hull plus
        // its horizontal feather (max 2.5 * winW / targetW px per side at
        // e→1); Suck bounds its rotated/squashed forward silhouette.
        const geniePadX = Math.ceil(2.5 * baseW / Math.max(1, target.width)) + 2;
        const quad = isSuck
            ? this._suckQuad(baseX, baseY, baseW, baseH, targetCx, targetCy,
                target.width, target.height, maxR)
            : this._quadFor(baseX, baseY, baseW, baseH, target, geniePadX, 2);

        let effect = null;
        try {
            effect = new Clutter.ShaderEffect({shader_type: 1});
            effect.kind = mode;
            effect.progress = progressFrom;
            effect.set_shader_source(isSuck ? SUCK_SHADER : GENIE_SHADER);
            const uniforms = {
                winW: baseW,
                winH: baseH,
                qSx: quad.width / baseW,
                qSy: quad.height / baseH,
                qOx: (quad.x - baseX) / baseW,
                qOy: (quad.y - baseY) / baseH,
                targetCx,
                targetCy,
                progress: progressFrom,
            };
            if (isSuck)
                uniforms.targetR = maxR;
            else
                uniforms.targetW = target.width;
            for (const [name, value] of Object.entries(uniforms))
                this._setUniform(effect, name, value);
            actor.add_effect_with_name(EFFECT_NAME, effect);
        } catch (e) {
            console.debug(`macos-magic-lamp: failed to add ${mode} shader: ${e}`);
            return this._buildScaleAnimation(
                actor, rect, target, kind, durationMs, timeline);
        }

        // Enlarge the actor quad to cover the window and Dock target; the
        // shader maps the original window rect and warped silhouette inside
        // it, so nothing is clipped while the texture stretches only
        // virtually.
        try {
            actor.show();
            actor.set_pivot_point(0, 0);
            actor.set_opacity(255);
            actor.set_scale(quad.width / baseW, quad.height / baseH);
            actor.set_position(quad.x, quad.y);
        } catch (e) {
            console.debug(`macos-magic-lamp: failed to size shader quad: ${e}`);
            try {
                actor.remove_effect(effect);
            } catch (e2) {
                // actor already gone
            }
            this._resetActor(actor, baseX, baseY);
            return this._buildScaleAnimation(
                actor, rect, target, kind, durationMs, timeline);
        }

        return {
            mode,
            effect,
            kind,
            durationUs: durationMs * 1000,
            startTime: GLib.get_monotonic_time(),
            timeline,
            frameId: 0,
            stoppedId: 0,
            destroyId: 0,
            progressFrom,
            progressTo,
            restX: rect.x,
            restY: rect.y,
        };
    }

    _forwardOriginalCompletion(actor, kind) {
        try {
            if (kind === 'minimize')
                this._origCompletedMinimize?.call(this._shellwm, actor);
            else
                this._origCompletedUnminimize?.call(this._shellwm, actor);
        } catch (e) {
            console.debug(`macos-magic-lamp: original completion failed: ${e}`);
        }
    }

    _startAnimation(actor, kind, forwardCompletion) {
        const forward = () => forwardCompletion
            ? forwardCompletion(kind)
            : this._forwardOriginalCompletion(actor, kind);
        let timeline = null;
        let rect = null;
        let animation = null;
        try {
            // Defensive: _handleCompletion already finishes an active
            // animation, but keep direct calls re-entrancy safe.
            if (this._finishing.has(actor)) {
                this._queuedStarts.set(actor, kind);
                return;
            }
            if (this._animations.has(actor)) {
                this._finishing.add(actor);
                try {
                    this._finishAnimation(actor);
                } finally {
                    this._finishing.delete(actor);
                }
                const queuedKind = this._queuedStarts.get(actor);
                if (queuedKind !== undefined) {
                    this._queuedStarts.delete(actor);
                    kind = queuedKind;
                }
                if (this._disposed)
                    return;
            }

            const mode = Object.prototype.hasOwnProperty.call(
                EFFECT_CONFIG, this._effectMode)
                ? this._effectMode : MODE_GENIE;
            const config = EFFECT_CONFIG[mode];
            const window = actor.meta_window;
            rect = window.get_buffer_rect();
            const target = this._iconTarget(actor, window);
            if (!target) {
                forward();
                return;
            }

            const durationMs = kind === 'minimize'
                ? config.minimizeMs : config.unminimizeMs;
            // Frame-synced timer: Clutter.Timeline is driven by the
            // compositor's frame clock instead of a free-running 16ms GLib
            // timeout. Easing is still computed in _tickAnimation
            // (ease-out cubic) so the curve matches DESIGN.md exactly.
            timeline = new Clutter.Timeline({
                actor,
                duration: Math.max(1, Math.round(durationMs)),
            });
            animation = mode === MODE_SCALE
                ? this._buildScaleAnimation(actor, rect, target, kind, durationMs, timeline)
                : this._buildShaderAnimation(
                    actor, rect, target, kind, durationMs, mode, timeline);
            if (!animation)
                throw new Error('animation builder returned null');
        } catch (e) {
            console.debug(`macos-magic-lamp: failed to start animation: ${e}`);
            if (timeline) {
                try {
                    timeline.stop();
                } catch (e2) {
                    // ignore
                }
            }
            if (rect)
                this._resetActor(actor, rect.x, rect.y);
            else
                this._resetActor(actor);
            forward();
            return;
        }

        // Let _finishAnimation (including async ticks/disable) share this
        // request's one-shot forward so the original completion runs once.
        animation.forwardCompletion = forward;
        this._animations.set(actor, animation);
        try {
            animation.frameId = timeline.connect(
                'new-frame', () => this._tickAnimation(actor));
            // Safety net: if the timeline stops at its duration before our
            // elapsed-time check saw p >= 1, still finish and release the
            // window.
            animation.stoppedId = 0;
            try {
                animation.stoppedId = timeline.connect('stopped', () => {
                    if (this._animations.has(actor))
                        this._finishAnimation(actor);
                });
            } catch (e) {
                console.debug(`macos-magic-lamp: timeline stopped signal unavailable: ${e}`);
            }
            animation.destroyId = actor.connect('destroy', () => {
                this._cancelAnimation(actor);
            });
            timeline.start();
        } catch (e) {
            console.debug(`macos-magic-lamp: failed to start timeline: ${e}`);
            this._finishAnimation(actor);
        }
    }

    _buildScaleAnimation(actor, rect, target, kind, durationMs, timeline) {
        const actorWidth = Math.max(1, actor.width || 1);
        const actorHeight = Math.max(1, actor.height || 1);
        const targetCx = target.x + target.width / 2;
        const targetCy = target.y + target.height / 2;
        const endScale = Math.max(0.04,
            Math.min(1, target.sx, target.sy));

        const animation = {
            mode: MODE_SCALE,
            effect: null,
            kind,
            durationUs: durationMs * 1000,
            startTime: GLib.get_monotonic_time(),
            timeline,
            frameId: 0,
            stoppedId: 0,
            destroyId: 0,
            targetCx,
            targetCy,
            startScaleX: 1,
            startScaleY: 1,
            endScaleX: 1,
            endScaleY: 1,
            restX: rect.x,
            restY: rect.y,
        };

        if (kind === 'minimize') {
            // Scale about the top-left so the transformed rect keeps its
            // origin at (actor.x, actor.y); read both axes so a residual
            // non-uniform scale or non-zero pivot cannot cause a jump.
            actor.set_pivot_point(0, 0);
            const startScaleX = actor.scale_x ?? 1;
            const startScaleY = actor.scale_y ?? 1;
            animation.startScaleX = startScaleX;
            animation.startScaleY = startScaleY;
            animation.endScaleX = endScale;
            animation.endScaleY = endScale;
            animation.startCx = actor.x + actorWidth * startScaleX / 2;
            animation.startCy = actor.y + actorHeight * startScaleY / 2;
            animation.startOpacity = actor.opacity ?? 255;
            animation.endCx = targetCx;
            animation.endCy = targetCy;
            animation.endOpacity = 0;
        } else {
            actor.show();
            actor.set_pivot_point(0, 0);
            actor.set_scale(endScale, endScale);
            actor.set_opacity(0);
            actor.set_position(
                targetCx - actorWidth * endScale / 2,
                targetCy - actorHeight * endScale / 2);
            animation.startScaleX = endScale;
            animation.startScaleY = endScale;
            animation.endScaleX = 1;
            animation.endScaleY = 1;
            animation.startCx = targetCx;
            animation.startCy = targetCy;
            animation.startOpacity = 0;
            animation.endCx = rect.x + actorWidth / 2;
            animation.endCy = rect.y + actorHeight / 2;
            animation.endOpacity = 255;
        }
        return animation;
    }

    _tickAnimation(actor) {
        const anim = this._animations.get(actor);
        if (!anim || this._disposed)
            return;

        const elapsed = GLib.get_monotonic_time() - anim.startTime;
        const p = Math.min(1, Math.max(0, elapsed / anim.durationUs));
        const eased = 1 - Math.pow(1 - p, 3); // ease-out cubic

        try {
            if (anim.mode === MODE_SCALE) {
                const scaleX = anim.startScaleX +
                    (anim.endScaleX - anim.startScaleX) * eased;
                const scaleY = anim.startScaleY +
                    (anim.endScaleY - anim.startScaleY) * eased;
                const cx = anim.startCx + (anim.endCx - anim.startCx) * eased;
                const cy = anim.startCy + (anim.endCy - anim.startCy) * eased;
                // Pivot is (0, 0): the transformed rect is
                // [actor.x, actor.x + width * scaleX] x
                // [actor.y, actor.y + height * scaleY].
                actor.set_position(
                    cx - actor.width * scaleX / 2,
                    cy - actor.height * scaleY / 2);
                actor.set_scale(scaleX, scaleY);
                actor.set_opacity(Math.round(anim.startOpacity +
                    (anim.endOpacity - anim.startOpacity) * eased));
            } else if (anim.effect) {
                const progress = anim.progressFrom +
                    (anim.progressTo - anim.progressFrom) * eased;
                anim.effect.progress = progress;
                this._setUniform(anim.effect, 'progress', progress);
                actor.queue_redraw();
            }
        } catch (e) {
            console.debug(`macos-magic-lamp: animation tick failed: ${e}`);
            try {
                this._finishAnimation(actor);
            } catch (e2) {
                this._cancelAnimation(actor);
            }
            return;
        }

        if (p >= 1)
            this._finishAnimation(actor);
    }

    _finishAnimation(actor) {
        const anim = this._animations.get(actor);
        if (!anim)
            return;
        this._animations.delete(actor);

        try {
            if (anim.timeline) {
                if (anim.frameId) {
                    try {
                        anim.timeline.disconnect(anim.frameId);
                    } catch (e) {
                        // timeline already gone
                    }
                    anim.frameId = 0;
                }
                if (anim.stoppedId) {
                    try {
                        anim.timeline.disconnect(anim.stoppedId);
                    } catch (e) {
                        // timeline already gone
                    }
                    anim.stoppedId = 0;
                }
                try {
                    anim.timeline.stop();
                } catch (e) {
                    // timeline already stopped
                }
                anim.timeline = null;
            }
            if (anim.destroyId) {
                try {
                    actor.disconnect(anim.destroyId);
                } catch (e) {
                    // actor already gone
                }
                anim.destroyId = 0;
            }
            try {
                if (anim.effect) {
                    actor.remove_effect(anim.effect);
                    anim.effect = null;
                }
            } catch (e) {
                // actor already gone
            }
            this._resetActor(actor, anim.restX, anim.restY);
        } finally {
            // Still complete the window state even while disabling so nothing
            // gets stuck.  Prefer this request's one-shot forward so an
            // earlier forward in the same completion cycle cannot run twice.
            if (anim.forwardCompletion)
                anim.forwardCompletion();
            else
                this._forwardOriginalCompletion(actor, anim.kind);
        }
    }

    _cancelAnimation(actor) {
        const anim = this._animations.get(actor);
        if (!anim)
            return;
        this._animations.delete(actor);
        this._queuedStarts.delete(actor);
        if (anim.timeline) {
            if (anim.frameId) {
                try {
                    anim.timeline.disconnect(anim.frameId);
                } catch (e) {
                    // timeline already gone
                }
                anim.frameId = 0;
            }
            if (anim.stoppedId) {
                try {
                    anim.timeline.disconnect(anim.stoppedId);
                } catch (e) {
                    // timeline already gone
                }
                anim.stoppedId = 0;
            }
            try {
                anim.timeline.stop();
            } catch (e) {
                // timeline already stopped
            }
            anim.timeline = null;
        }
        anim.destroyId = 0;
        // Actor is being destroyed: do not touch it further and do not call
        // completed_* on a disposed actor.
    }
}
