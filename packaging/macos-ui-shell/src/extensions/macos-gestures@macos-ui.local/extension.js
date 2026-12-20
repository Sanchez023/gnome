// macos-gestures@macos-ui.local — FEAT-2026-12-18-009 / ADR-0003
// Touchpad gestures for Ubuntu 26.04 / GNOME Shell 50.1:
//   - 3-finger swipes: left untouched so GNOME's native SwipeTracker handles
//     Overview (vertical) and workspace switching (horizontal).
//   - 4-finger pinch in  (scale < 1): open the app grid (Launchpad analogue).
//   - 4-finger pinch out (scale > 1): leave the app grid / Overview.
//   - 4-finger swipes are swallowed in the capture phase: GNOME's
//     SwipeTracker treats >=3 fingers as its 3-finger gesture, so without this
//     an unmapped 4-finger swipe would trigger the 3-finger action (double /
//     unintended trigger). 2-finger and lower events always propagate.
//
// Only raw Clutter touchpad events on global.stage are consumed; no
// gnome-shell/mutter package patch, no GSettings touchpad keys are changed.

import Clutter from 'gi://Clutter';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as OverviewControls from 'resource:///org/gnome/shell/ui/overviewControls.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const SYSTEM_FINGER_COUNT = 3;
const PINCH_IN_SCALE = 0.9;
const PINCH_OUT_SCALE = 1.1;

export default class extends Extension {
    enable() {
        this._disposed = false;
        this._resetPinch();
        // Detailed signal: only touchpad events reach this handler, so the
        // capture hook costs nothing for pointer/keyboard input. It still runs
        // in the capture phase, before GNOME's own gesture handling.
        this._captureId = global.stage.connect('captured-event::touchpad',
            (actor, event) => this._onCapturedEvent(event));
    }

    disable() {
        this._disposed = true;
        if (this._captureId) {
            global.stage.disconnect(this._captureId);
            this._captureId = 0;
        }
        this._resetPinch();
    }

    _resetPinch() {
        this._pinchActive = false;
        this._pinchScale = 1;
        this._pinchMinScale = 1;
        this._pinchMaxScale = 1;
    }

    _trackPinchScale(scale) {
        this._pinchScale = scale;
        this._pinchMinScale = Math.min(this._pinchMinScale, scale);
        this._pinchMaxScale = Math.max(this._pinchMaxScale, scale);
    }

    _onCapturedEvent(event) {
        if (this._disposed)
            return Clutter.EVENT_PROPAGATE;
        let type;
        try {
            type = event.type();
        } catch (e) {
            return Clutter.EVENT_PROPAGATE;
        }

        if (type === Clutter.EventType.TOUCHPAD_SWIPE) {
            let fingers = 0;
            try {
                fingers = event.get_touchpad_gesture_finger_count?.() ?? 0;
            } catch (e) {
                fingers = 0;
            }
            if (fingers >= SYSTEM_FINGER_COUNT + 1) {
                // Swallow 4+ finger swipes so GNOME's >=3-finger SwipeTracker
                // does not treat them as a 3-finger overview/workspace swipe.
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        }

        if (type === Clutter.EventType.TOUCHPAD_PINCH) {
            let fingers = 0;
            try {
                fingers = event.get_touchpad_gesture_finger_count?.() ?? 0;
            } catch (e) {
                fingers = 0;
            }
            if (fingers !== SYSTEM_FINGER_COUNT + 1)
                return Clutter.EVENT_PROPAGATE;

            try {
                const phase = event.get_gesture_phase();
                if (phase === Clutter.TouchpadGesturePhase.BEGIN) {
                    // Mutter 50.1 reports scale=0 on BEGIN/END; only a finite
                    // positive scale is meaningful, defaulting to 1 here.
                    this._resetPinch();
                    this._pinchActive = true;
                    const scale = this._readPinchScale(event) ?? 1;
                    this._trackPinchScale(scale);
                } else if (phase === Clutter.TouchpadGesturePhase.UPDATE) {
                    if (this._pinchActive) {
                        const scale = this._readPinchScale(event);
                        if (scale !== null)
                            this._trackPinchScale(scale);
                    }
                } else if (phase === Clutter.TouchpadGesturePhase.END) {
                    if (this._pinchActive) {
                        const scale = this._readPinchScale(event);
                        if (scale !== null)
                            this._trackPinchScale(scale);
                        const direction = this._classifyPinch();
                        this._resetPinch();
                        this._handlePinchEnd(direction);
                    }
                } else if (phase === Clutter.TouchpadGesturePhase.CANCEL) {
                    this._resetPinch();
                }
            } catch (e) {
                console.debug(`macos-gestures: pinch handling failed: ${e}`);
                this._resetPinch();
            }
            return Clutter.EVENT_STOP;
        }

        return Clutter.EVENT_PROPAGATE;
    }

    // Only finite, strictly positive scales are valid; Mutter 50.1 emits 0 on
    // PINCH BEGIN/END, which must not be treated as a real scale.
    _readPinchScale(event) {
        try {
            if (typeof event.get_gesture_pinch_scale === 'function') {
                const scale = event.get_gesture_pinch_scale();
                if (typeof scale === 'number' && Number.isFinite(scale) &&
                    scale > 0)
                    return scale;
            }
        } catch (e) {
            // getter unavailable on this Shell build
        }
        return null;
    }

    // Classify from the cumulative extremes over the whole gesture (rather
    // than the final scale, which is 0 on Mutter 50.1 END). If both thresholds
    // were crossed, pick the direction with the larger relative deviation.
    _classifyPinch() {
        const pinchedIn = this._pinchMinScale <= PINCH_IN_SCALE;
        const pinchedOut = this._pinchMaxScale >= PINCH_OUT_SCALE;
        if (pinchedIn && pinchedOut) {
            const inOffset = 1 - this._pinchMinScale;
            const outOffset = this._pinchMaxScale - 1;
            return inOffset >= outOffset ? 'in' : 'out';
        }
        if (pinchedIn)
            return 'in';
        if (pinchedOut)
            return 'out';
        return null;
    }

    _isOverviewAllowed() {
        try {
            if ((Main.modalCount ?? 0) > 0)
                return false;
        } catch (e) {
            console.debug(`macos-gestures: cannot read modal count: ${e}`);
            return false;
        }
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
            console.debug(`macos-gestures: cannot read session mode: ${e}`);
            return false;
        }
    }

    _handlePinchEnd(direction) {
        if (!direction)
            return;
        if (!this._isOverviewAllowed())
            return;
        if (direction === 'in') {
            this._openAppGrid();
        } else if (direction === 'out') {
            // Fingers spread apart: leave the app grid / Overview.
            try {
                if (Main.overview.visible)
                    Main.overview.hide();
            } catch (e) {
                console.debug(`macos-gestures: failed to close overview: ${e}`);
            }
        }
    }

    _openAppGrid() {
        try {
            if (Main.overview.visible) {
                // Overview.show(APP_GRID) returns early while already shown;
                // check the Dash's Apps button directly (idempotent).
                const showAppsButton = Main.overview.dash?.showAppsButton;
                if (showAppsButton) {
                    if (showAppsButton.checked !== true)
                        showAppsButton.checked = true;
                    return;
                }
            }
            Main.overview.show(OverviewControls.ControlsState.APP_GRID);
        } catch (e) {
            console.debug(`macos-gestures: failed to open app grid: ${e}`);
        }
    }
}
