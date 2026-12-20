#!/bin/bash
# Headless GNOME Shell hover-state evidence capture (test harness).
# Requires: macos-ui-defaults installed system-wide, Ubuntu 26.04 / GNOME 50,
# gnome-text-editor installed, and tests/window-controls/{shell-screenshot.py,harness-extension}.
set -eu
WORK="${WORK:-$HOME/macos-ui-work}"
OUT="${OUT:-$WORK/out-host}"
TESTHOME="$WORK/pointerhome"
EXT_DIR="$TESTHOME/.local/share/gnome-shell/extensions/macos-ui-pointer@harness.local"
CONF="$TESTHOME/.config"
RUNTIME=$(mktemp -d "${TMPDIR:-/tmp}/macos-capture-hover-rt.XXXXXX")
chmod 700 "$RUNTIME"
cleanup() { rm -rf "$RUNTIME"; }
trap cleanup EXIT INT TERM HUP
export WORK OUT
mkdir -p "$OUT" "$EXT_DIR" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache"
cp "$WORK/tests/window-controls/harness-extension/"* "$EXT_DIR/"
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF" XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
/usr/bin/macos-ui-user-css apply
SESSION_LOG="$TESTHOME/session-hover.log"
if ! timeout 100 dbus-run-session -- bash -c '
  set -e
  gsettings set org.gnome.shell enabled-extensions "['\''macos-ui-pointer@harness.local'\'']"
  gsettings set org.gnome.desktop.interface color-scheme default
  gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$HOME/gs-hover.log" 2>&1 &
  GSPID=$!
  for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.5; done
  export WAYLAND_DISPLAY=wayland-0
  sleep 4
  for i in $(seq 1 40); do gdbus introspect --session --dest org.macosui.Harness --object-path /org/macosui/Harness >/dev/null 2>&1 && break; sleep 0.5; done
  gnome-text-editor "$HOME/hello.txt" >"$HOME/app-hover.log" 2>&1 &
  APP=$!
  sleep 7
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/hover-0-default.png"
  gdbus call --session --dest org.macosui.Harness --object-path /org/macosui/Harness --method org.macosui.Harness.MovePointer 311 178 >/dev/null
  sleep 1.5
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/hover-1-close.png"
  gdbus call --session --dest org.macosui.Harness --object-path /org/macosui/Harness --method org.macosui.Harness.MovePointer 351 178 >/dev/null
  sleep 1.2
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/hover-2-minimize.png"
  kill $APP $GSPID 2>/dev/null || true
  sleep 0.5
  kill -9 $APP $GSPID 2>/dev/null || true
' >"$SESSION_LOG" 2>&1; then
  echo "capture-hover: session failed" >&2
  tail -n 30 "$SESSION_LOG" >&2 || true
  exit 1
fi
ls -la "$OUT"/hover-*.png
