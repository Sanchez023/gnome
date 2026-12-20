#!/bin/bash
# Capture mid-animation screenshots for Genie / Scale / Suck on a disposable
# headless GNOME Shell 50.1 session (FEAT-2026-12-18-008).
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
RUNTIME=$(mktemp -d "${TMPDIR:-/tmp}/macos-magic-lamp-capture-rt.XXXXXX")
chmod 700 "$RUNTIME"
cleanup() { rm -rf "$RUNTIME"; }
trap cleanup EXIT INT TERM HUP
mkdir -p "$OUT" "$HARNESS_DIR" "$LAMP_DIR" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache" "$SCHEMAS"
cp "$WORK/tests/window-controls/harness-extension/"* "$HARNESS_DIR/"
cp "$WORK/packaging/macos-ui-shell/src/extensions/macos-magic-lamp@macos-ui.local/"* "$LAMP_DIR/"
cp "$WORK/packaging/macos-ui-shell/src/schemas/org.gnome.shell.extensions.macos-magic-lamp.gschema.xml" "$SCHEMAS/"
glib-compile-schemas "$SCHEMAS"
export WORK OUT TESTHOME
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF"
export XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland

set +e
timeout 150 dbus-run-session -- bash -s <<'INNER' > "$OUT/capture-effects.log" 2>&1
set -eu
gsettings set org.gnome.shell enabled-extensions "['macos-magic-lamp@macos-ui.local', 'macos-ui-pointer@harness.local']"
gsettings set org.gnome.desktop.interface color-scheme default
gsettings set org.gnome.desktop.interface enable-animations true
gsettings set org.gnome.desktop.a11y.interface reduced-motion 'no-preference'
gsettings set org.gnome.shell.extensions.macos-magic-lamp minimize-effect genie
gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$TESTHOME/gs-magic-lamp-capture.log" 2>&1 &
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
gnome-text-editor "$HOME/hello.txt" >"$HOME/editor-capture.log" 2>&1 &
APP=$!
sleep 7
for mode in genie scale suck; do
  gsettings set org.gnome.shell.extensions.macos-magic-lamp minimize-effect "$mode"
  sleep 0.3
  python3 "$WORK/tests/magic-lamp/capture-minimize.py" --action minimize --delay-ms 110 --out "$OUT/m5-$mode-min.png"
  sleep 0.6
  python3 "$WORK/tests/magic-lamp/capture-minimize.py" --action unminimize --delay-ms 90 --out "$OUT/m5-$mode-unmin.png"
  sleep 0.7
done
python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/m5-restored.png" >/dev/null 2>&1
kill $APP $GSPID 2>/dev/null || true
sleep 0.4
kill -9 $APP $GSPID 2>/dev/null || true
INNER
RC=$?
set -e
if [ "$RC" -ne 0 ]; then
  echo "capture-effects failed (rc=$RC)" >&2
  tail -30 "$OUT/capture-effects.log" >&2
  exit 1
fi
echo "capture-effects done"
