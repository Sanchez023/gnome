#!/bin/bash
# Headless GNOME Shell 50.1 verification for the minimize-effect modes
# (FEAT-2026-12-18-008, DESIGN.md v1.6 §11.6). Runs a disposable private D-Bus
# session and checks Genie, Scale and Suck, tight shader quads, position
# restore, a Suck mid-flight interruption, and reduced-motion/animations
# bypass.
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
TESTHOME="${TESTHOME:-$WORK/lamphome}"
EXT_ROOT="$TESTHOME/.local/share/gnome-shell/extensions"
HARNESS_DIR="$EXT_ROOT/macos-ui-pointer@harness.local"
LAMP_DIR="$EXT_ROOT/macos-magic-lamp@macos-ui.local"
CONF="$TESTHOME/.config"
SCHEMAS="$TESTHOME/.local/share/glib-2.0/schemas"
OUT="${OUT:-$WORK/out-host}"
RUNTIME=$(mktemp -d "${TMPDIR:-/tmp}/macos-magic-lamp-rt.XXXXXX")
chmod 700 "$RUNTIME"
cleanup() { rm -rf "$RUNTIME"; }
trap cleanup EXIT INT TERM HUP
mkdir -p "$OUT" "$HARNESS_DIR" "$LAMP_DIR" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache" "$SCHEMAS"
cp "$WORK/tests/window-controls/harness-extension/"* "$HARNESS_DIR/"
cp "$WORK/packaging/macos-ui-shell/src/extensions/macos-magic-lamp@macos-ui.local/"* "$LAMP_DIR/"
cp "$WORK/packaging/macos-ui-shell/src/schemas/org.gnome.shell.extensions.macos-magic-lamp.gschema.xml" "$SCHEMAS/"
glib-compile-schemas "$SCHEMAS"
export ROOT WORK TESTHOME OUT
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF"
export XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland

set +e
timeout 150 dbus-run-session -- bash -s <<'INNER' > "$OUT/magic-lamp-verify.log" 2>&1
set -u
gset() { gsettings set "$@" || { echo "FAIL: gsettings set $* failed"; exit 1; }; }
gset org.gnome.shell enabled-extensions "['macos-magic-lamp@macos-ui.local', 'macos-ui-pointer@harness.local']"
gset org.gnome.desktop.interface color-scheme default
gset org.gnome.desktop.interface enable-animations true
gset org.gnome.desktop.a11y.interface reduced-motion 'no-preference'
gset org.gnome.shell.extensions.macos-magic-lamp minimize-effect genie
gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$TESTHOME/gs-magic-lamp-verify.log" 2>&1 &
GSPID=$!
SHELL_READY=0
for i in $(seq 1 60); do
  [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && { SHELL_READY=1; break; }
  sleep 0.5
done
[ "$SHELL_READY" -eq 1 ] || { echo "FAIL: GNOME Shell Wayland socket did not appear"; exit 1; }
export WAYLAND_DISPLAY=wayland-0
sleep 5
HARNESS_READY=0
for i in $(seq 1 40); do
  if gdbus introspect --session --dest org.macosui.Harness --object-path /org/macosui/Harness >/dev/null 2>&1; then
    HARNESS_READY=1
    break
  fi
  sleep 0.5
done
[ "$HARNESS_READY" -eq 1 ] || { echo "FAIL: harness D-Bus service did not appear"; exit 1; }
gnome-text-editor "$HOME/hello.txt" >"$HOME/editor-verify.log" 2>&1 &
APP=$!
sleep 7

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); echo "PASS: $*"; }
flunk() { FAIL=$((FAIL + 1)); echo "FAIL: $*"; }
call() {
  local out rc
  out=$(gdbus call --session --dest org.macosui.Harness --object-path /org/macosui/Harness --method "org.macosui.Harness.$1" ${2:-} 2>&1); rc=$?
  if [ $rc -ne 0 ]; then
    flunk "harness call $1 failed: $out"
  fi
}
state() {
  local out rc
  out=$(gdbus call --session --dest org.macosui.Harness --object-path /org/macosui/Harness --method org.macosui.Harness.WindowState 2>&1); rc=$?
  if [ $rc -ne 0 ]; then
    flunk "harness WindowState call failed: $out"
    echo '{}'
    return 0
  fi
  printf '%s\n' "$out" | sed "s/^('//; s/',)$//; s/\\\\\"/\"/g"
}
check_json() { # check_json STATE_FIELD EXPECTED STATE_JSON LABEL
  python3 - "$1" "$2" "$3" "$4" <<'PY'
import json, sys
field, expect, raw, label = sys.argv[1:5]
def isnum(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)
try:
    d = json.loads(raw)
except Exception:
    print("FAIL: " + label + " invalid window state: " + repr(raw))
    sys.exit(1)
val = d.get(field)
try:
    if expect == 'baseline':
        if field == 'opacity':
            ok = isnum(val) and val == 255
        elif field in ('scaleX', 'scaleY'):
            ok = isnum(val) and abs(val - 1.0) < 1e-6
        else:
            ok = False
    elif expect == 'effect':
        ok = val is True
    elif expect == 'noeffect':
        ok = val is False
    elif expect.startswith('midscale'):
        ok = isnum(val) and 0.0 < val < 0.99
    elif expect.startswith('midopacity'):
        ok = isnum(val) and 0 < val < 255
    elif expect == 'progress':
        ok = isnum(val) and 0.05 < val < 0.95
    elif expect.startswith('lt'):
        ok = isnum(val) and val < float(expect[2:])
    else:
        ok = str(val) == expect
except Exception:
    ok = False
print(('PASS: ' if ok else 'FAIL: ') + label + ' (' + field + '=' + repr(val) + ')')
sys.exit(0 if ok else 1)
PY
}
check_field() { # state_json field expected label
  local out rc
  out=$(check_json "$2" "$3" "$1" "$4"); rc=$?
  echo "$out"
  if [ $rc -eq 0 ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); fi
}
check_same() { # before_json after_json field label
  local out rc
  out=$(python3 - "$1" "$2" "$3" "$4" <<'PY'
import json, sys
before, after, field, label = sys.argv[1:5]
def isnum(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)
try:
    b = json.loads(before).get(field)
    a = json.loads(after).get(field)
except Exception:
    print("FAIL: " + label + " invalid window state")
    sys.exit(1)
if isnum(a) and isnum(b):
    ok = abs(float(a) - float(b)) < 0.5
else:
    ok = a is not None and a == b
print(('PASS: ' if ok else 'FAIL: ') + label +
      ' (' + field + '=' + repr(a) + ', baseline=' + repr(b) + ')')
sys.exit(0 if ok else 1)
PY
); rc=$?
  echo "$out"
  if [ $rc -eq 0 ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); fi
}
check_quad() { # state_json qfield basefield max_add label
  local out rc
  out=$(python3 - "$1" "$2" "$3" "$4" "$5" <<'PY'
import json, sys
raw, qf, bf, maxadd, label = sys.argv[1:6]
def isnum(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)
try:
    d = json.loads(raw)
    q = d.get(qf)
    b = d.get(bf)
except Exception:
    print("FAIL: " + label + " invalid window state")
    sys.exit(1)
ok = isnum(q) and isnum(b) and b < q <= b + float(maxadd)
print(('PASS: ' if ok else 'FAIL: ') + label +
      ' (' + qf + '=' + repr(q) + ', ' + bf + '=' + repr(b) +
      ', expected (' + repr(b) + ',' + repr(b + float(maxadd)) + '])')
sys.exit(0 if ok else 1)
PY
); rc=$?
  echo "$out"
  if [ $rc -eq 0 ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); fi
}

for mode in genie scale suck; do
  echo "== mode: $mode =="
  gset org.gnome.shell.extensions.macos-magic-lamp minimize-effect "$mode"
  sleep 0.3
  S=$(state)
  check_field "$S" scaleX baseline "$mode baseline scaleX"
  check_field "$S" scaleY baseline "$mode baseline scaleY"
  check_field "$S" opacity baseline "$mode baseline opacity"
  check_field "$S" hasEffect noeffect "$mode baseline hasEffect"
  BASE=$S

  call MinimizeFocus
  sleep 0.09
  S=$(state)
  if [ "$mode" = scale ]; then
    check_field "$S" hasEffect noeffect "$mode minimize hasEffect=false"
    check_field "$S" scaleX midscale "$mode minimize mid scaleX"
    check_field "$S" opacity midopacity "$mode minimize mid opacity"
  else
    check_field "$S" hasEffect effect "$mode minimize hasEffect=true"
    check_field "$S" effectKind "$mode" "$mode minimize effectKind"
    check_field "$S" progress progress "$mode minimize progress"
    check_field "$S" effectClass Clutter_ShaderEffect "$mode minimize shader class"
    check_quad "$S" quadWidth width 350 "$mode minimize quad width enlarged-tight"
    check_quad "$S" quadHeight height 400 "$mode minimize quad height enlarged-tight"
    check_field "$S" quadWidth lt1280 "$mode minimize quad width < monitor"
    check_field "$S" quadHeight lt800 "$mode minimize quad height < monitor"
  fi
  sleep 0.5
  S=$(state)
  check_field "$S" hasEffect noeffect "$mode minimize done hasEffect"
  check_field "$S" scaleX baseline "$mode minimize done scaleX"
  check_field "$S" scaleY baseline "$mode minimize done scaleY"
  check_field "$S" opacity baseline "$mode minimize done opacity"
  check_field "$S" minimized True "$mode minimize done minimized"
  check_field "$S" visible False "$mode minimize done actor hidden"

  call UnminimizeLast
  sleep 0.08
  S=$(state)
  if [ "$mode" = scale ]; then
    check_field "$S" hasEffect noeffect "$mode unminimize hasEffect=false"
    check_field "$S" scaleX midscale "$mode unminimize mid scaleX"
    check_field "$S" opacity midopacity "$mode unminimize mid opacity"
  else
    check_field "$S" hasEffect effect "$mode unminimize hasEffect=true"
    check_field "$S" effectKind "$mode" "$mode unminimize effectKind"
    check_field "$S" progress progress "$mode unminimize progress"
    check_field "$S" effectClass Clutter_ShaderEffect "$mode unminimize shader class"
    check_quad "$S" quadWidth width 350 "$mode unminimize quad width enlarged-tight"
    check_quad "$S" quadHeight height 400 "$mode unminimize quad height enlarged-tight"
    check_field "$S" quadWidth lt1280 "$mode unminimize quad width < monitor"
    check_field "$S" quadHeight lt800 "$mode unminimize quad height < monitor"
  fi
  sleep 0.5
  S=$(state)
  check_field "$S" hasEffect noeffect "$mode unminimize done hasEffect"
  check_field "$S" scaleX baseline "$mode unminimize done scaleX"
  check_field "$S" scaleY baseline "$mode unminimize done scaleY"
  check_field "$S" opacity baseline "$mode unminimize done opacity"
  check_field "$S" minimized False "$mode unminimize done minimized"
  check_field "$S" visible True "$mode unminimize done actor shown"
  check_same "$BASE" "$S" x "$mode unminimize done x restored"
  check_same "$BASE" "$S" y "$mode unminimize done y restored"
done

echo "== interruption (suck minimize -> unminimize mid-flight) =="
gset org.gnome.shell.extensions.macos-magic-lamp minimize-effect suck
sleep 0.2
SB=$(state)
call MinimizeFocus
sleep 0.08
S=$(state)
check_field "$S" hasEffect effect "suck interrupt pre-minimize hasEffect=true"
check_field "$S" effectKind suck "suck interrupt pre-minimize effectKind"
check_field "$S" progress progress "suck interrupt pre-minimize progress"
check_field "$S" minimized True "suck interrupt pre-minimize minimized"
call UnminimizeLast
sleep 0.08
S=$(state)
check_field "$S" hasEffect effect "suck interrupt post-unminimize hasEffect=true"
check_field "$S" effectKind suck "suck interrupt post-unminimize effectKind"
check_field "$S" progress progress "suck interrupt post-unminimize progress"
sleep 0.55
S=$(state)
check_field "$S" hasEffect noeffect "suck interrupt done hasEffect"
check_field "$S" scaleX baseline "suck interrupt done scaleX"
check_field "$S" scaleY baseline "suck interrupt done scaleY"
check_field "$S" opacity baseline "suck interrupt done opacity"
check_field "$S" minimized False "suck interrupt done minimized"
check_field "$S" visible True "suck interrupt done actor shown"
check_same "$SB" "$S" x "suck interrupt done x restored"
check_same "$SB" "$S" y "suck interrupt done y restored"

echo "== reduced-motion bypass =="
gset org.gnome.desktop.a11y.interface reduced-motion 'reduce'
for mode in genie scale suck; do
  gset org.gnome.shell.extensions.macos-magic-lamp minimize-effect "$mode"
  sleep 0.15
  call MinimizeFocus
  sleep 0.09
  S=$(state)
  check_field "$S" hasEffect noeffect "$mode reduced-motion hasEffect=false"
  check_field "$S" scaleX baseline "$mode reduced-motion scaleX"
  check_field "$S" scaleY baseline "$mode reduced-motion scaleY"
  check_field "$S" opacity baseline "$mode reduced-motion opacity"
  sleep 0.05
  call UnminimizeLast
  sleep 0.15
  S=$(state)
  check_field "$S" hasEffect noeffect "$mode reduced-motion unmin hasEffect=false"
  check_field "$S" scaleX baseline "$mode reduced-motion unmin scaleX"
  check_field "$S" scaleY baseline "$mode reduced-motion unmin scaleY"
  check_field "$S" opacity baseline "$mode reduced-motion unmin opacity"
done
gset org.gnome.desktop.a11y.interface reduced-motion 'no-preference'
sleep 0.3

echo "== animations disabled bypass =="
gset org.gnome.desktop.interface enable-animations false
sleep 0.3
for mode in genie scale suck; do
  gset org.gnome.shell.extensions.macos-magic-lamp minimize-effect "$mode"
  sleep 0.15
  call MinimizeFocus
  sleep 0.09
  S=$(state)
  check_field "$S" hasEffect noeffect "$mode enable-animations=false hasEffect=false"
  check_field "$S" scaleX baseline "$mode enable-animations=false scaleX"
  check_field "$S" scaleY baseline "$mode enable-animations=false scaleY"
  check_field "$S" opacity baseline "$mode enable-animations=false opacity"
  sleep 0.05
  call UnminimizeLast
  sleep 0.15
  S=$(state)
  check_field "$S" hasEffect noeffect "$mode enable-animations=false unmin hasEffect=false"
  check_field "$S" scaleX baseline "$mode enable-animations=false unmin scaleX"
  check_field "$S" scaleY baseline "$mode enable-animations=false unmin scaleY"
  check_field "$S" opacity baseline "$mode enable-animations=false unmin opacity"
done
gset org.gnome.desktop.interface enable-animations true

kill $APP $GSPID 2>/dev/null || true
sleep 0.4
kill -9 $APP $GSPID 2>/dev/null || true
echo "MAGIC-LAMP SUMMARY: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] && echo "MAGIC-LAMP VERIFY: ALL PASS" || echo "MAGIC-LAMP VERIFY: FAILURES"
exit "$FAIL"
INNER
RC=$?
set -e
tail -5 "$OUT/magic-lamp-verify.log"
if [ "$RC" -ne 0 ]; then
  echo "magic-lamp verification failed (rc=$RC)" >&2
  tail -30 "$OUT/magic-lamp-verify.log" >&2
  exit 1
fi
exit 0
