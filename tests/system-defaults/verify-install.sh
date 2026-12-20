#!/bin/sh
# Target-machine checks run as root AFTER `apt install macos-ui-defaults`
# on Ubuntu 26.04 LTS (GNOME 50.1). Covers FEAT-2026-12-18-002 AC-1, AC-3,
# AC-5 (partly) and FEAT-2026-12-18-001 AC-1/AC-6 configuration defaults.
set -eu

fail=0
pass() { echo "PASS: $*"; }
flunk() { echo "FAIL: $*" >&2; fail=1; }
gsettings_default() { GSETTINGS_BACKEND=memory env -u XDG_CURRENT_DESKTOP gsettings "$@"; }
gsettings_ubuntu() { GSETTINGS_BACKEND=memory XDG_CURRENT_DESKTOP=ubuntu:GNOME gsettings "$@"; }

echo "== environment =="
. /etc/os-release
echo "NAME=${NAME:-?} VERSION_ID=${VERSION_ID:-?}"
[ "${VERSION_ID:-}" = "26.04" ] && pass "Ubuntu 26.04" || flunk "VERSION_ID is not 26.04"
if command -v gnome-shell >/dev/null 2>&1; then
  echo "gnome-shell: $(gnome-shell --version 2>/dev/null || true)"
fi

echo "== package files =="
for f in \
  /usr/share/glib-2.0/schemas/99-macos-ui.gschema.override \
  /usr/share/macos-ui/css/macos-ui-tokens.css \
  /usr/share/macos-ui/css/macos-ui-tokens-gtk3.css \
  /usr/bin/macos-ui-user-css \
  /usr/lib/systemd/user/macos-ui-user-css.service \
  /etc/systemd/user/default.target.wants/macos-ui-user-css.service \
  /etc/skel/.config/gtk-4.0/gtk.css \
  /etc/skel/.config/gtk-3.0/gtk.css; do
  [ -e "$f" ] && pass "exists: $f" || flunk "missing: $f"
done
[ -x /usr/bin/macos-ui-user-css ] && pass "user-css script executable" || flunk "user-css script not executable"

echo "== schema =="
glib-compile-schemas --strict /usr/share/glib-2.0/schemas && pass "glib-compile-schemas --strict" || flunk "schema compile failed"
want="'close,minimize,maximize:'"
got=$(gsettings_default get org.gnome.desktop.wm.preferences button-layout)
[ "$got" = "$want" ] && pass "button-layout default = $want" || flunk "button-layout = $got (want $want)"
got_ubuntu=$(gsettings_ubuntu get org.gnome.desktop.wm.preferences button-layout)
[ "$got_ubuntu" = "$want" ] && pass "button-layout under XDG_CURRENT_DESKTOP=ubuntu:GNOME" || flunk "ubuntu-mode button-layout = $got_ubuntu"
if grep -qE '^\[.*a11y' /usr/share/glib-2.0/schemas/99-macos-ui.gschema.override; then
  flunk "override touches a11y schemas"
else
  pass "override does not touch a11y schemas"
fi

echo "== skel =="
for skel in /etc/skel/.config/gtk-4.0/gtk.css /etc/skel/.config/gtk-3.0/gtk.css; do
  [ "$(grep -cF '/* >>> macos-ui-managed-block v1:start >>> */' "$skel")" = "1" ] \
    && pass "$skel has exactly one managed block" || flunk "$skel block count wrong"
  grep -qiF '#ff5f57' "$skel" && pass "$skel contains traffic-light tokens" || flunk "$skel tokens CSS missing"
done

echo "== user css unit test =="
if sh "$(dirname "$0")/verify-user-css.sh"; then pass "verify-user-css.sh"; else flunk "verify-user-css.sh"; fi

echo "== M2: macOS-style shortcuts (FEAT-2026-12-18-003) =="
got_close=$(gsettings_default get org.gnome.desktop.wm.keybindings close)
echo "$got_close" | grep -qF "'<Super>w'" && pass "close includes <Super>w ($got_close)" || flunk "close = $got_close (missing <Super>w)"
echo "$got_close" | grep -qF "'<Alt>F4'" && pass "close keeps <Alt>F4" || flunk "close lost <Alt>F4"
got_min=$(gsettings_default get org.gnome.desktop.wm.keybindings minimize)
echo "$got_min" | grep -qF "'<Super>h'" && pass "minimize includes <Super>h ($got_min)" || flunk "minimize = $got_min (missing <Super>h)"
echo "$got_min" | grep -qF "'<Super>m'" && flunk "minimize still claims <Super>m ($got_min)" || pass "minimize does not claim <Super>m"
got_close_u=$(gsettings_ubuntu get org.gnome.desktop.wm.keybindings close)
echo "$got_close_u" | grep -qF "'<Super>w'" && pass "ubuntu close includes <Super>w" || flunk "ubuntu close = $got_close_u"
got_min_u=$(gsettings_ubuntu get org.gnome.desktop.wm.keybindings minimize)
echo "$got_min_u" | grep -qF "'<Super>h'" && pass "ubuntu minimize includes <Super>h" || flunk "ubuntu minimize = $got_min_u"
echo "$got_min_u" | grep -qF "'<Super>m'" && flunk "ubuntu minimize still claims <Super>m ($got_min_u)" || pass "ubuntu minimize does not claim <Super>m"
[ -f /usr/share/macos-ui/keyd/macos-positions.conf.example ] && pass "keyd example installed (not enabled)" || flunk "keyd example missing"
echo "== M3: input-source switching keeps GNOME native Super+Space (FEAT-2026-12-18-006) =="
got_sw=$(gsettings_ubuntu get org.gnome.desktop.wm.keybindings switch-input-source)
echo "$got_sw" | grep -qF "'<Super>space'" && pass "switch-input-source uses native <Super>space ($got_sw)" || flunk "switch-input-source = $got_sw (missing <Super>space)"
echo "$got_sw" | grep -qF "XF86Keyboard" && pass "switch-input-source keeps XF86Keyboard" || flunk "switch-input-source = $got_sw (missing XF86Keyboard)"
echo "$got_sw" | grep -qF "<Ctrl>space" && flunk "switch-input-source still claims <Ctrl>space ($got_sw)" || pass "Ctrl+space freed from input-source switching"
got_swb=$(gsettings_ubuntu get org.gnome.desktop.wm.keybindings switch-input-source-backward)
echo "$got_swb" | grep -qF "Super>space" && pass "switch-input-source-backward uses native Shift+Super+space ($got_swb)" || flunk "switch-input-source-backward = $got_swb (missing Super+space)"
echo "$got_swb" | grep -qF "<Shift>" && pass "switch-input-source-backward keeps Shift" || flunk "switch-input-source-backward = $got_swb (missing Shift)"
echo "$got_swb" | grep -qF "Ctrl>space" && flunk "switch-input-source-backward still claims <Shift><Ctrl>space ($got_swb)" || pass "Shift+Ctrl+space freed from input-source switching"

echo "== M2: bottom dock defaults (FEAT-2026-12-18-004) =="
if gsettings_default list-schemas | grep -qx org.gnome.shell.extensions.dash-to-dock; then
  check_dock() {
    key="$1"; want="$2"
    got=$(gsettings_ubuntu get org.gnome.shell.extensions.dash-to-dock "$key")
    [ "$got" = "$want" ] && pass "dock $key = $want" || flunk "dock $key = $got (want $want)"
  }
  check_dock dock-position "'BOTTOM'"
  check_dock dock-fixed "false"
  check_dock autohide "false"
  check_dock intellihide "true"
  check_dock intellihide-mode "'ALL_WINDOWS'"
  check_dock custom-theme-shrink "true"
  check_dock icon-size-fixed "true"
  check_dock running-indicator-style "'DOTS'"
  check_dock extend-height "false"
  check_dock dash-max-icon-size "48"
else
  echo "SKIP: org.gnome.shell.extensions.dash-to-dock schema not installed in this environment"
fi

echo
if [ "$fail" -eq 0 ]; then echo "INSTALL VERIFY: ALL PASS"; else echo "INSTALL VERIFY: FAILURES"; exit 1; fi
