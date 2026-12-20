#!/bin/bash
# Headless common-display-size compatibility verification
# (FEAT-2026-12-20-004). Uses an isolated HOME, XDG_RUNTIME_DIR, private
# D-Bus and virtual monitors so a live RDP desktop is untouched.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
TESTHOME="${TESTHOME:-$WORK/displayhome}"
OUT="${OUT:-$WORK/out-display}"
RT="$TESTHOME/runtime"
EXT_DIR="$TESTHOME/.local/share/gnome-shell/extensions/macos-ui-pointer@harness.local"

for p in "$TESTHOME" "$OUT"; do
  case "$p" in
    ""|"/"|"."|".."|"$ROOT"|"$WORK"|"$HOME")
      echo "verify-display-sizes: refusing unsafe cleanup path: '$p'" >&2
      exit 2
      ;;
  esac
  case "$ROOT" in
    "$p"/*) echo "verify-display-sizes: refusing ancestor cleanup path: '$p'" >&2; exit 2 ;;
  esac
done
rm -rf "$TESTHOME" "$OUT"
mkdir -p "$OUT" "$EXT_DIR" "$RT" "$TESTHOME/.config/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache"
chmod 700 "$RT"
cp "$ROOT/tests/window-controls/harness-extension/"* "$EXT_DIR/"

# Developer/source mode: load local extension sources into the isolated user
# extension dir (overrides system install). Default: test installed package.
if [ -n "${MACOS_UI_EXT_SRC:-}" ]; then
  for d in "$MACOS_UI_EXT_SRC"/macos-*@macos-ui.local; do
    [ -d "$d" ] || continue
    cp -r "$d" "$TESTHOME/.local/share/gnome-shell/extensions/"
  done
fi

# Stress the responsive top-bar app-name cap with a deliberately long app
# basename (same app; symlinked in the isolated test home).
mkdir -p "$TESTHOME/bin"
ln -sf "$ROOT/tests/window-controls/menubar-test-app.py" \
  "$TESTHOME/bin/a-very-long-application-name-for-display-compatibility-testing.py"
export DISPLAY_APP_PATH="${DISPLAY_APP_PATH:-$TESTHOME/bin/a-very-long-application-name-for-display-compatibility-testing.py}"

export REPO_ROOT="$ROOT" WORK OUT
export HOME="$TESTHOME" XDG_CONFIG_HOME="$TESTHOME/.config"
export XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RT" XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
export WAYLAND_DISPLAY=wayland-0

RC=0
timeout 420 dbus-run-session -- python3 "$ROOT/tests/display-compat/verify-display-sizes.py" "$OUT" > "$OUT/display-verify.log" 2>&1 || RC=$?
cat "$OUT/display-verify.log"
exit "$RC"
