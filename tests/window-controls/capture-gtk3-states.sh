#!/bin/bash
# Headless GTK3 CSD traffic-light evidence capture + pixel verification
# (FEAT-2026-12-20-001). Uses an isolated XDG_RUNTIME_DIR/HOME/D-Bus session
# so it does not touch a live desktop Wayland socket.
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
TESTHOME="${TESTHOME:-$WORK/gtk3testhome}"
OUT="${OUT:-$WORK/out-gtk3}"
EXT_DIR="$TESTHOME/.local/share/gnome-shell/extensions/macos-ui-pointer@harness.local"
CONF="$TESTHOME/.config"
RT="$TESTHOME/runtime"
PORTABLE_DIRS="$TESTHOME/.local/share"
CSS_SCRIPT="${MACOS_UI_USER_CSS_BIN:-/usr/bin/macos-ui-user-css}"
SRC4="${MACOS_UI_CSS_SRC_GTK4:-/usr/share/macos-ui/css/macos-ui-tokens.css}"
SRC3="${MACOS_UI_CSS_SRC_GTK3:-/usr/share/macos-ui/css/macos-ui-tokens-gtk3.css}"
for p in "$TESTHOME" "$OUT"; do
  case "$p" in
    ""|"/"|"."|".."|"$ROOT"|"$WORK"|"$HOME")
      echo "capture-gtk3-states: refusing unsafe cleanup path: '$p'" >&2
      exit 2
      ;;
  esac
  case "$ROOT" in
    "$p"/*) echo "capture-gtk3-states: refusing ancestor cleanup path: '$p'" >&2; exit 2 ;;
  esac
done
rm -rf "$TESTHOME" "$OUT"
mkdir -p "$OUT" "$EXT_DIR" "$CONF/gtk-4.0" "$CONF/gtk-3.0" "$PORTABLE_DIRS" "$TESTHOME/.cache" "$RT"
chmod 700 "$RT"
cp "$WORK/tests/window-controls/harness-extension/"* "$EXT_DIR/"
export WORK OUT TESTHOME ROOT
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF" XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$PORTABLE_DIRS"
export XDG_RUNTIME_DIR="$RT" XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
export MACOS_UI_USER_CSS_BIN="$CSS_SCRIPT" MACOS_UI_CSS_SRC_GTK4="$SRC4" MACOS_UI_CSS_SRC_GTK3="$SRC3"
"$CSS_SCRIPT" apply
"$CSS_SCRIPT" status > "$OUT/gtk3-user-css-status.log"

set +e
timeout 160 dbus-run-session -- bash -s <<'INNER' > "$OUT/gtk3-session.log" 2>&1
set -e
gsettings set org.gnome.desktop.interface color-scheme default
gsettings set org.gnome.shell enabled-extensions "['macos-ui-pointer@harness.local']"
gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$TESTHOME/gs-gtk3.log" 2>&1 &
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
VERIFY_RC=0
python3 "$WORK/tests/window-controls/verify-gtk3-traffic.py" "$OUT" > "$OUT/gtk3-verify-runtime.log" 2>&1 || VERIFY_RC=$?
kill $GSPID 2>/dev/null || true
sleep 0.5
kill -9 $GSPID 2>/dev/null || true
exit "$VERIFY_RC"
INNER
RC=$?
set -e
if [ -s "$OUT/gtk3-verify-runtime.log" ]; then
  cat "$OUT/gtk3-verify-runtime.log"
else
  echo "verify-gtk3-traffic.py produced no output (session rc=$RC)" >&2
fi
if [ "$RC" -eq 0 ]; then
  if [ ! -s "$OUT/gtk3-verify-runtime.log" ] || \
     ! tail -n 1 "$OUT/gtk3-verify-runtime.log" | grep -qE 'ALL|0 failed'; then
    RC=1
  fi
fi
if [ "$RC" -ne 0 ]; then
  echo "GTK3 TRAFFIC VERIFY: FAILURES (rc=$RC)" >&2
  tail -n 30 "$OUT/gtk3-session.log" >&2 || true
  exit "$RC"
fi
echo "GTK3 TRAFFIC VERIFY: ALL PASS"
exit 0
