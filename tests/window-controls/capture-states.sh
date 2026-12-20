#!/bin/bash
# Headless evidence capture for high-contrast and 200% scale states (test harness).
# Requires: macos-ui-defaults installed system-wide, Ubuntu 26.04 / GNOME 50,
# gnome-text-editor installed, and tests/window-controls/shell-screenshot.py.
set -eu
WORK="${WORK:-$HOME/macos-ui-work}"
OUT="${OUT:-$WORK/out-host}"
TESTHOME="$WORK/stateshome"
CONF="$TESTHOME/.config"
RUNTIME=$(mktemp -d "${TMPDIR:-/tmp}/macos-capture-states-rt.XXXXXX")
chmod 700 "$RUNTIME"
cleanup() { rm -rf "$RUNTIME"; }
trap cleanup EXIT INT TERM HUP
export WORK OUT
mkdir -p "$OUT" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache"
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF" XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
/usr/bin/macos-ui-user-css apply

# --- Phase 1: high contrast (light + dark) ---
rm -f "$RUNTIME/wayland-0" "$RUNTIME/wayland-0.lock"
if ! timeout 90 dbus-run-session -- bash -c '
  set -e
  gsettings set org.gnome.desktop.a11y.interface high-contrast true
  gsettings set org.gnome.desktop.interface color-scheme default
  echo "hc=$(gsettings get org.gnome.desktop.a11y.interface high-contrast)"
  gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$HOME/gs-hc.log" 2>&1 &
  GSPID=$!
  for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.5; done
  export WAYLAND_DISPLAY=wayland-0
  sleep 4
  for i in $(seq 1 30); do gdbus introspect --session --dest org.gnome.Shell --object-path /org/gnome/Shell >/dev/null 2>&1 && break; sleep 0.5; done
  gnome-text-editor "$HOME/hello.txt" >"$HOME/app-hc.log" 2>&1 &
  APP=$!
  sleep 7
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/hc-01-editor-light-high-contrast.png"
  gsettings set org.gnome.desktop.interface color-scheme prefer-dark
  sleep 1.5
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/hc-02-editor-dark-high-contrast.png"
  kill $APP $GSPID 2>/dev/null || true
  sleep 0.5
  kill -9 $APP $GSPID 2>/dev/null || true
' >"$TESTHOME/session-hc.log" 2>&1; then
  echo "capture-states: high-contrast capture session failed" >&2
  tail -n 30 "$TESTHOME/session-hc.log" >&2 || true
  exit 1
fi

# --- Phase 2: 2x scale (2560x1600 virtual monitor, text-scaling-factor 2.0) ---
rm -f "$RUNTIME/wayland-0" "$RUNTIME/wayland-0.lock"
if ! timeout 90 dbus-run-session -- bash -c '
  set -e
  gsettings set org.gnome.desktop.a11y.interface high-contrast false
  gsettings set org.gnome.desktop.interface color-scheme default
  gsettings set org.gnome.desktop.interface text-scaling-factor 2.0
  echo "text-scaling-factor=$(gsettings get org.gnome.desktop.interface text-scaling-factor)"
  gnome-shell --headless --wayland --no-x11 --virtual-monitor 2560x1600 >"$HOME/gs-2x.log" 2>&1 &
  GSPID=$!
  for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.5; done
  export WAYLAND_DISPLAY=wayland-0
  sleep 4
  for i in $(seq 1 30); do gdbus introspect --session --dest org.gnome.Shell --object-path /org/gnome/Shell >/dev/null 2>&1 && break; sleep 0.5; done
  GDK_SCALE=2 gnome-text-editor "$HOME/hello.txt" >"$HOME/app-2x.log" 2>&1 &
  APP=$!
  sleep 7
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/scale-01-editor-2x.png"
  gsettings reset org.gnome.desktop.interface text-scaling-factor
  kill $APP $GSPID 2>/dev/null || true
  sleep 0.5
  kill -9 $APP $GSPID 2>/dev/null || true
' >"$TESTHOME/session-2x.log" 2>&1; then
  echo "capture-states: 2x scale capture session failed" >&2
  tail -n 30 "$TESTHOME/session-2x.log" >&2 || true
  exit 1
fi

ls -la "$OUT"/hc-*.png "$OUT"/scale-*.png
