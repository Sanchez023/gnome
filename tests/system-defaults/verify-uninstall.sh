#!/bin/sh
# Target-machine checks run as root AFTER `apt purge macos-ui-defaults`.
# Covers FEAT-2026-12-18-002 AC-4 and FEAT-2026-12-18-001 AC-6 rollback.
set -eu

fail=0
pass() { echo "PASS: $*"; }
flunk() { echo "FAIL: $*" >&2; fail=1; }

echo "== removed files =="
for f in \
  /usr/share/glib-2.0/schemas/99-macos-ui.gschema.override \
  /usr/share/macos-ui \
  /usr/bin/macos-ui-user-css \
  /usr/lib/systemd/user/macos-ui-user-css.service \
  /etc/systemd/user/default.target.wants/macos-ui-user-css.service \
  /etc/skel/.config/gtk-4.0/gtk.css \
  /etc/skel/.config/gtk-3.0/gtk.css; do
  [ ! -e "$f" ] && pass "removed: $f" || flunk "leftover: $f"
done

echo "== schema defaults restored =="
glib-compile-schemas --strict /usr/share/glib-2.0/schemas && pass "schema compile clean after removal" || flunk "schema compile failed"
# Stock gsettings-desktop-schemas 50 default globally is 'appmenu:close'; the Ubuntu
# session (:ubuntu override) default is ':minimize,maximize,close'.
stock_global="'appmenu:close'"
stock_ubuntu="':minimize,maximize,close'"
got=$(gsettings get org.gnome.desktop.wm.preferences button-layout)
[ "$got" = "$stock_global" ] && pass "global button-layout restored to stock default $stock_global" || flunk "global button-layout = $got (want $stock_global)"
got_ubuntu=$(XDG_CURRENT_DESKTOP=ubuntu:GNOME gsettings get org.gnome.desktop.wm.preferences button-layout)
[ "$got_ubuntu" = "$stock_ubuntu" ] && pass "Ubuntu-session button-layout restored to $stock_ubuntu" || flunk "ubuntu-mode button-layout = $got_ubuntu (want $stock_ubuntu)"

echo "== existing users' gtk.css cleaned =="
for home in /home/*; do
  [ -d "$home" ] || continue
  for css in "$home/.config/gtk-4.0/gtk.css" "$home/.config/gtk-3.0/gtk.css"; do
    if [ -f "$css" ] && grep -qF '/* >>> macos-ui-managed-block v1:start >>> */' "$css"; then
      flunk "managed block still present in $css"
    else
      pass "no managed block: $css"
    fi
  done
done

echo
if [ "$fail" -eq 0 ]; then echo "UNINSTALL VERIFY: ALL PASS"; else echo "UNINSTALL VERIFY: FAILURES"; exit 1; fi
