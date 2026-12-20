#!/bin/bash
# Headless GNOME Shell 50.1 verification for FEAT-2026-12-20-003 / ADR-0007:
#   - AC-5: AT-SPI accessible names/roles of the app menu; dark, high-contrast
#           and 2x text-scaling screenshots + popup geometry within the screen
#   - AC-4: closing the focused window while the app menu is open leaves no
#           stale action items (menu rebuilds or closes cleanly)
#   - AC-6: disabling macos-top-bar removes the app name button and restores
#           the Activities button; re-enabling restores the button
#
# Target: Ubuntu 26.04 LTS, GNOME Shell 50.1, gnome-text-editor, python3-gi
# (Gio + Atspi), gdbus, at-spi2-core. Run as a normal user (not root).
# Evidence screenshots/logs are written to OUT (default $WORK/out-host).
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
TESTHOME="${TESTHOME:-$WORK/appstates-home}"
CONF="$TESTHOME/.config"
EXT="$TESTHOME/.local/share/gnome-shell/extensions"
TOPBAR="$EXT/macos-top-bar@macos-ui.local"
HARNESS="$EXT/macos-ui-pointer@harness.local"
RUNTIME="$TESTHOME/run"
OUT="${OUT:-$WORK/out-host}"
LOG="$OUT/app-menu-states.log"
mkdir -p "$OUT" "$TOPBAR" "$HARNESS" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache" "$RUNTIME"
chmod 700 "$RUNTIME"
cp "$ROOT/tests/window-controls/harness-extension/"* "$HARNESS/"
cp "$ROOT/packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/"* "$TOPBAR/"
if command -v msgfmt >/dev/null 2>&1 && [ -f "$ROOT/packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/macos-top-bar@macos-ui.local.po" ]; then
  LOCDIR="$TOPBAR/locale/zh_CN/LC_MESSAGES"
  mkdir -p "$LOCDIR"
  msgfmt --check -o "$LOCDIR/macos-top-bar@macos-ui.local.mo" \
    "$ROOT/packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/macos-top-bar@macos-ui.local.po"
fi
export ROOT OUT HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF"
export XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
: > "$LOG"
OVERALL=0

run_phase() {
  local phase="$1" parg="$2" scheme="$3" hc="$4" scale="$5" a11y="$6" vmon="$7" shot="$8" screen="$9"
  rm -f "$RUNTIME/wayland-0" "$RUNTIME/wayland-0.lock" "$RUNTIME/gnome-shell-disable-extensions"
  echo "=== phase $phase ===" >> "$LOG"
  PHASE="$phase" PHASE_ARG="$parg" PH_SCHEME="$scheme" PH_HC="$hc" PH_SCALE="$scale" \
  PH_A11Y="$a11y" PH_VMON="$vmon" PH_SHOT="$shot" PH_SCREEN="$screen" \
  timeout 150 dbus-run-session -- bash -s >> "$LOG" 2>&1 <<'INNER'
set -u
gsettings set org.gnome.shell enabled-extensions "['macos-ui-pointer@harness.local', 'macos-top-bar@macos-ui.local']"
gsettings set org.gnome.shell disabled-extensions "[]"
gsettings set org.gnome.desktop.interface color-scheme "$PH_SCHEME"
gsettings set org.gnome.desktop.a11y.interface high-contrast "$PH_HC"
gsettings set org.gnome.desktop.interface text-scaling-factor "$PH_SCALE"
gsettings set org.gnome.desktop.interface toolkit-accessibility "$PH_A11Y"
gnome-shell --headless --wayland --no-x11 --virtual-monitor "$PH_VMON" >"$HOME/gs-$PHASE.log" 2>&1 &
GSPID=$!
for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.5; done
export WAYLAND_DISPLAY=wayland-0
sleep 5
for i in $(seq 1 40); do
  gdbus introspect --session --dest org.macosui.Harness --object-path /org/macosui/Harness >/dev/null 2>&1 && break
  sleep 0.5
done
printf 'hello\n' > "$HOME/$PHASE.txt"
gnome-text-editor "$HOME/$PHASE.txt" >"$HOME/editor-$PHASE.log" 2>&1 &
APP=$!
sleep 5
python3 "$ROOT/tests/window-controls/app-menu-states.py" --phase "$PHASE_ARG" \
  --root "$ROOT" --out "$OUT" --screenshot "$PH_SHOT" --screen "$PH_SCREEN"
RC=$?
echo "=== phase $PHASE rc=$RC ==="
kill $APP 2>/dev/null; kill $GSPID 2>/dev/null; wait 2>/dev/null
exit $RC
INNER
  local rc=$?
  if [ $rc -ne 0 ]; then
    OVERALL=1
    echo "FAIL: phase $phase exited $rc" >> "$LOG"
  fi
}

run_phase "lifecycle" "lifecycle" "default" "false" "1.0" "true" "1280x800" "" "1280x800"
run_phase "dark" "theme" "prefer-dark" "false" "1.0" "false" "1280x800" "app-menu-open-dark.png" "1280x800"
run_phase "high-contrast" "theme" "default" "true" "1.0" "false" "1280x800" "app-menu-open-high-contrast.png" "1280x800"
run_phase "2x" "theme" "default" "false" "2.0" "false" "2560x1600" "app-menu-open-2x.png" "2560x1600"
run_phase "submenu-light" "extra" "default" "false" "1.0" "false" "1280x800" "app-menu-light" "1280x800"
run_phase "submenu-dark" "extra" "prefer-dark" "false" "1.0" "false" "1280x800" "app-menu-dark" "1280x800"

for phase in lifecycle dark high-contrast 2x submenu-light submenu-dark; do
  if grep -qE "JS ERROR|Gjs-ERROR" "$TESTHOME/gs-$phase.log" 2>/dev/null; then
    echo "FAIL: JS ERROR in gs-$phase.log" >> "$LOG"
    OVERALL=1
  else
    echo "PASS: no JS ERROR in gs-$phase.log" >> "$LOG"
  fi
done

cat "$LOG"
echo "OVERALL_RC=$OVERALL"
exit "$OVERALL"
