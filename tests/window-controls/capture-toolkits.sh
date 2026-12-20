#!/bin/bash
# Headless GNOME Shell evidence capture for other toolkits/browsers (GTK3 CSD,
# Qt6 Adwaita decoration, Chrome). Requires macos-ui-defaults installed
# system-wide on Ubuntu 26.04 / GNOME 50.
set -eu
WORK="${WORK:-$HOME/macos-ui-work}"
OUT="${OUT:-$WORK/out-host}"
TESTHOME="$WORK/toolkithome"
CONF="$TESTHOME/.config"
RUNTIME=$(mktemp -d "${TMPDIR:-/tmp}/macos-capture-toolkits-rt.XXXXXX")
chmod 700 "$RUNTIME"
cleanup() { rm -rf "$RUNTIME"; }
trap cleanup EXIT INT TERM HUP
export WORK OUT
mkdir -p "$OUT" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache"
export HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF" XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
/usr/bin/macos-ui-user-css apply

if ! timeout 150 dbus-run-session -- bash -c '
  set -e
  SHOT_FAIL=0
  cleanup() {
    [ -n "${A:-}" ] && kill "$A" 2>/dev/null || true
    [ -n "${CHROME_PID:-}" ] && kill -KILL -- "-$CHROME_PID" 2>/dev/null || kill -KILL "$CHROME_PID" 2>/dev/null || true
    [ -n "${GSPID:-}" ] && kill "$GSPID" 2>/dev/null || true
  }
  trap cleanup EXIT INT TERM HUP
  gsettings set org.gnome.desktop.interface color-scheme default
  gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$HOME/gs-toolkits.log" 2>&1 &
  GSPID=$!
  SHELL_READY=0
  for i in $(seq 1 60); do
    [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && { SHELL_READY=1; break; }
    sleep 0.5
  done
  [ "$SHELL_READY" -eq 1 ] || { echo "FAIL: GNOME Shell Wayland socket did not appear"; exit 1; }
  export WAYLAND_DISPLAY=wayland-0
  sleep 4
  for i in $(seq 1 30); do gdbus introspect --session --dest org.gnome.Shell --object-path /org/gnome/Shell >/dev/null 2>&1 && break; sleep 0.5; done

  echo "== GTK3 CSD =="
  python3 "$WORK/tests/window-controls/gtk3-csd-app.py" >"$HOME/app-gtk3.log" 2>&1 &
  A=$!; sleep 4
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/toolkit-gtk3-csd.png" || { echo GTK3_SHOT_FAIL; SHOT_FAIL=1; }
  kill "$A" 2>/dev/null || true; sleep 1; kill -9 "$A" 2>/dev/null || true; A=""

  echo "== Qt6 =="
  QT_QPA_PLATFORM=wayland QT_WAYLAND_DECORATION=adwaita python3 "$WORK/tests/window-controls/qt6-app.py" >"$HOME/app-qt6.log" 2>&1 &
  A=$!; sleep 5
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/toolkit-qt6.png" || { echo QT6_SHOT_FAIL; SHOT_FAIL=1; }
  kill "$A" 2>/dev/null || true; sleep 1; kill -9 "$A" 2>/dev/null || true; A=""

  echo "== Chrome =="
  if command -v setsid >/dev/null 2>&1; then
    setsid timeout --foreground 40 google-chrome --ozone-platform=wayland --user-data-dir="$HOME/chrome-profile" \
      --no-first-run --no-default-browser-check --disable-gpu --disable-dev-shm-usage \
      --password-store=basic --window-size=900,600 about:blank >"$HOME/app-chrome.log" 2>&1 &
  else
    timeout 40 google-chrome --ozone-platform=wayland --user-data-dir="$HOME/chrome-profile" \
      --no-first-run --no-default-browser-check --disable-gpu --disable-dev-shm-usage \
      --password-store=basic --window-size=900,600 about:blank >"$HOME/app-chrome.log" 2>&1 &
  fi
  CHROME_PID=$!; sleep 12
  python3 "$WORK/tests/window-controls/shell-screenshot.py" "$OUT/toolkit-chrome.png" || { echo CHROME_SHOT_FAIL; SHOT_FAIL=1; }
  if [ -n "$CHROME_PID" ]; then
    if command -v setsid >/dev/null 2>&1; then
      kill -TERM -- "-$CHROME_PID" 2>/dev/null || kill -TERM "$CHROME_PID" 2>/dev/null || true
    else
      kill -TERM "$CHROME_PID" 2>/dev/null || true
    fi
    sleep 1
    if command -v setsid >/dev/null 2>&1; then
      kill -KILL -- "-$CHROME_PID" 2>/dev/null || kill -KILL "$CHROME_PID" 2>/dev/null || true
    else
      kill -KILL "$CHROME_PID" 2>/dev/null || true
    fi
    wait "$CHROME_PID" 2>/dev/null || true
    CHROME_PID=""
  fi

  kill "$GSPID" 2>/dev/null || true; sleep 0.5; kill -9 "$GSPID" 2>/dev/null || true; GSPID=""
  exit "$SHOT_FAIL"
' >"$TESTHOME/session-toolkits.log" 2>&1; then
  echo "capture-toolkits: session failed" >&2
  tail -n 30 "$TESTHOME/session-toolkits.log" >&2 || true
  exit 1
fi

ls -la "$OUT"/toolkit-*.png 2>&1
