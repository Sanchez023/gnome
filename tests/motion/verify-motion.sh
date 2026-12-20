#!/bin/bash
# Headless GNOME Shell 50.1 verification for macos-motion (FEAT-2026-12-20-002).
#
# Simulates GNOME's remote-desktop / software-render animation inhibit with
# St.Settings.inhibit_animations() — the exact call Shell's AnimationsSettings
# makes for gnome-remote-desktop's disable-animations handle — and checks that
# native Shell transitions keep their duration only when the user's own
# enable-animations / reduced-motion preferences allow motion.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
TESTHOME="${TESTHOME:-$WORK/motionhome}"
CONF="$TESTHOME/.config"
HARNESS_DIR="$TESTHOME/.local/share/gnome-shell/extensions/macos-ui-pointer@harness.local"
MOTION_DIR="$TESTHOME/.local/share/gnome-shell/extensions/macos-motion@macos-ui.local"
SCHEMAS="$TESTHOME/.local/share/glib-2.0/schemas"
RUNTIME="$TESTHOME/run"
OUT="${OUT:-$WORK/out-host}"
mkdir -p "$OUT" "$HARNESS_DIR" "$MOTION_DIR" "$SCHEMAS" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache" "$RUNTIME"
chmod 700 "$RUNTIME"
cp "$WORK/tests/window-controls/harness-extension/"* "$HARNESS_DIR/"
cp "$WORK/packaging/macos-ui-shell/src/extensions/macos-motion@macos-ui.local/"* "$MOTION_DIR/"
cp "$WORK/packaging/macos-ui-shell/src/schemas/org.gnome.shell.extensions.macos-motion.gschema.xml" "$SCHEMAS/"
glib-compile-schemas "$SCHEMAS"
export WORK OUT TESTHOME
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF"
export XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
# Private runtime dir: never unlink the live desktop's wayland-0 in /run/user/$(id -u).
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
rm -f "$XDG_RUNTIME_DIR/wayland-0" "$XDG_RUNTIME_DIR/wayland-0.lock" \
  "$XDG_RUNTIME_DIR/gnome-shell-disable-extensions"

timeout 180 dbus-run-session -- bash -s <<'INNER' > "$OUT/motion-verify.log" 2>&1
set -u
gsettings set org.gnome.shell enabled-extensions "['macos-ui-pointer@harness.local']"
gsettings set org.gnome.shell disabled-extensions "[]"
gsettings set org.gnome.desktop.interface color-scheme default
gsettings set org.gnome.desktop.interface enable-animations true
gsettings set org.gnome.desktop.a11y.interface reduced-motion 'no-preference'
gsettings set org.gnome.shell.extensions.macos-motion restore-animations true
gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$TESTHOME/gs-motion.log" 2>&1 &
GSPID=$!
for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.5; done
export WAYLAND_DISPLAY=wayland-0
sleep 5
for i in $(seq 1 40); do
  gdbus introspect --session --dest org.macosui.Harness --object-path /org/macosui/Harness >/dev/null 2>&1 && break
  sleep 0.5
done
gnome-text-editor "$HOME/hello.txt" >"$HOME/editor-motion.log" 2>&1 &
APP=$!
sleep 7

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); echo "PASS: $*"; }
flunk() { FAIL=$((FAIL + 1)); echo "FAIL: $*"; }
call() {
  gdbus call --session --dest org.macosui.Harness --object-path /org/macosui/Harness \
    --method "org.macosui.Harness.$1" ${2:-} >/dev/null 2>&1
}
harness_json() {
  gdbus call --session --dest org.macosui.Harness --object-path /org/macosui/Harness \
    --method "org.macosui.Harness.$1" 2>/dev/null | sed "s/^('//; s/',)\$//; s/\\\\\"/\"/g"
}
pcheck() { # pcheck JSON LABEL PYTHON_EXPR (dict = d)
  local out rc
  out=$(python3 - "$1" "$2" "$3" <<'PY'
import json, sys
raw, label, expr = sys.argv[1:4]
try:
    d = json.loads(raw)
except Exception as e:
    print("FAIL: " + label + " invalid json: " + raw)
    sys.exit(1)
keys = ("opacity", "adjustmentValue", "ageMs", "hasTransition",
        "stEnableAnimations", "gsEnableAnimations", "reducedMotion",
        "hardwareAccelerated", "forceAnimations")
summary = ", ".join(f"{k}={d.get(k)!r}" for k in keys if k in d)
if not summary and "samples" in d:
    samples = d["samples"]
    summary = (f"samples={len(samples)}, "
               f"maxScaleDev={max((abs((s.get('scaleX') or 1) - 1) for s in samples), default=0):.3f}, "
               f"maxTrans={max((max(abs(s.get('tx') or 0), abs(s.get('ty') or 0)) for s in samples), default=0):.2f}, "
               f"everResizing={any(bool(s.get('resizing') or s.get('resizePending') or s.get('hasAnimationInfo')) for s in samples)}")
try:
    ok = bool(eval(expr, {"d": d, "len": len, "any": any, "all": all,
                          "min": min, "max": max, "abs": abs}))
except Exception as e:
    print("FAIL: " + label + " bad expression: " + str(e))
    sys.exit(2)
print(("PASS: " if ok else "FAIL: ") + label + " (" + summary + ")")
sys.exit(0 if ok else 1)
PY
  )
  rc=$?
  echo "$out"
  if [ $rc -eq 0 ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); fi
}
probe_mid() { # probe_mid LABEL  -> expects 0 < opacity < 255 at ~120ms
  call EaseProbeStart
  sleep 0.12
  pcheck "$(harness_json EaseProbeState)" "$1" '0 < d["opacity"] < 255'
  sleep 0.5
  call EaseProbeReset
}
probe_instant() { # probe_instant LABEL -> expects opacity == 0 immediately
  call EaseProbeStart
  sleep 0.12
  pcheck "$(harness_json EaseProbeState)" "$1" 'd["opacity"] == 0'
  call EaseProbeReset
}
inhibit() { call InhibitAnimations; sleep 0.15; }
check_force() { # check_force LABEL EXPECTED_PY_LITERAL
  local prefs
  prefs=$(harness_json AnimationPrefs)
  pcheck "$prefs" "$1" "d[\"forceAnimations\"] is $2"
}

echo "== environment =="
PREFS=$(harness_json AnimationPrefs)
echo "prefs-before=$PREFS"
pcheck "$PREFS" "user settings allow animation before inhibit" \
  'd["gsEnableAnimations"] is True and d["reducedMotion"] == "no-preference"'
pcheck "$PREFS" "force_animations is untouched while macos-motion is disabled" \
  'd["forceAnimations"] is False'

echo "== baseline: GNOME inhibited + macos-motion disabled =="
call DisableExtension "'macos-motion@macos-ui.local'" >/dev/null 2>&1
sleep 0.6
inhibit
PREFS=$(harness_json AnimationPrefs)
echo "prefs-inhibited=$PREFS"
pcheck "$PREFS" "inhibit suppresses St.Settings while user setting stays true" \
  'd["stEnableAnimations"] is False and d["gsEnableAnimations"] is True'
probe_instant "baseline ease() is instant under inhibit"
sleep 0.2

call StartMotionCapture
sleep 0.05
call MaximizeFocus
sleep 0.85
MOTION=$(harness_json ReadMotionCapture)
pcheck "$MOTION" "baseline maximize snaps (no motion samples)" \
  'len(d["samples"]) > 5 and d["samples"][-1].get("maximized") is True and not any(abs((s.get("scaleX") or 1) - 1) > 0.01 or abs((s.get("scaleY") or 1) - 1) > 0.01 or abs(s.get("tx") or 0) > 0.5 or abs(s.get("ty") or 0) > 0.5 or s.get("resizing") for s in d["samples"])'
call UnmaximizeFocus
sleep 0.5

echo "== macos-motion enabled while Shell is still inhibited =="
call EnableExtension "'macos-motion@macos-ui.local'" >/dev/null 2>&1
sleep 0.7
PREFS=$(harness_json AnimationPrefs)
echo "prefs-motion=$PREFS"
pcheck "$PREFS" "St.Settings stays inhibited when inhibit was called directly (wrappers cover JS eases)" \
  'd["stEnableAnimations"] is False and d["gsEnableAnimations"] is True'
pcheck "$PREFS" "motion raises global.force_animations while policy is active" \
  'd["forceAnimations"] is True'

probe_mid "ease() animates while inhibit is active"
probe_mid "ease() still animates on a second probe"

call EasePropertyProbeStart
sleep 0.12
pcheck "$(harness_json EaseProbeState)" "ease_property() animates while inhibit is active" \
  '0 < d["opacity"] < 255'
sleep 0.5
call EaseProbeReset

call AdjustmentProbeStart
sleep 0.12
pcheck "$(harness_json EaseProbeState)" "St.Adjustment.ease() animates while inhibit is active" \
  '0 < d["adjustmentValue"] < 100'
sleep 0.5
call EaseProbeReset

call StartMotionCapture
sleep 0.05
call MaximizeFocus
sleep 0.85
MOTION=$(harness_json ReadMotionCapture)
pcheck "$MOTION" "maximize animates (native 250ms size-change transition)" \
  'len(d["samples"]) > 5 and d["samples"][-1].get("maximized") is True and any(abs((s.get("scaleX") or 1) - 1) > 0.01 or abs((s.get("scaleY") or 1) - 1) > 0.01 or abs(s.get("tx") or 0) > 0.5 or abs(s.get("ty") or 0) > 0.5 or s.get("resizing") for s in d["samples"])'
# Window is maximized now; capture the unmaximize transition directly.
call StartMotionCapture
sleep 0.05
call UnmaximizeFocus
sleep 0.85
MOTION=$(harness_json ReadMotionCapture)
pcheck "$MOTION" "unmaximize animates (native 250ms size-change transition)" \
  'len(d["samples"]) > 5 and d["samples"][-1].get("maximized") is False and any(abs((s.get("scaleX") or 1) - 1) > 0.01 or abs((s.get("scaleY") or 1) - 1) > 0.01 or abs(s.get("tx") or 0) > 0.5 or abs(s.get("ty") or 0) > 0.5 or s.get("resizing") for s in d["samples"])'
sleep 0.4

echo "== policy: user settings and restore-animations key =="
gsettings set org.gnome.desktop.interface enable-animations false
sleep 0.25
probe_instant "enable-animations=false keeps ease() instant"
check_force "enable-animations=false releases force_animations" False
gsettings set org.gnome.desktop.interface enable-animations true
sleep 0.25
probe_mid "enable-animations=true restores animation"
check_force "enable-animations=true re-acquires force_animations" True

gsettings set org.gnome.desktop.a11y.interface reduced-motion 'reduce'
sleep 0.25
probe_instant "reduced-motion=reduce keeps ease() instant"
check_force "reduced-motion=reduce releases force_animations" False
gsettings set org.gnome.desktop.a11y.interface reduced-motion 'no-preference'
sleep 0.25
probe_mid "reduced-motion=no-preference restores animation"

gsettings set org.gnome.shell.extensions.macos-motion restore-animations false
sleep 0.25
probe_instant "restore-animations=false keeps ease() instant"
check_force "restore-animations=false releases force_animations" False
gsettings set org.gnome.shell.extensions.macos-motion restore-animations true
sleep 0.25
probe_mid "restore-animations=true restores animation"

echo "== restore on disable / re-enable =="
call DisableExtension "'macos-motion@macos-ui.local'" >/dev/null 2>&1
sleep 0.6
probe_instant "disabling macos-motion restores instant baseline"
check_force "disabling macos-motion restores force_animations" False
call EnableExtension "'macos-motion@macos-ui.local'" >/dev/null 2>&1
sleep 0.7
probe_mid "re-enabling macos-motion restores animation"
check_force "re-enabling macos-motion re-acquires force_animations" True

kill $APP $GSPID 2>/dev/null || true
sleep 0.4
kill -9 $APP $GSPID 2>/dev/null || true
echo "MOTION SUMMARY: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] && echo "MOTION VERIFY: ALL PASS" || echo "MOTION VERIFY: FAILURES"
exit "$FAIL"
INNER
RC=$?
tail -8 "$OUT/motion-verify.log"
[ "$RC" -eq 0 ] || { echo "motion verification failed (rc=$RC)"; tail -40 "$OUT/motion-verify.log"; exit 1; }
exit 0
