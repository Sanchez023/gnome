#!/bin/sh
# Target-machine checks run as root AFTER `apt purge macos-ui-shell`.
set -eu

fail=0
pass() { echo "PASS: $*"; }
flunk() { echo "FAIL: $*" >&2; fail=1; }

U1="macos-top-bar@macos-ui.local"
U2="macos-spotlight@macos-ui.local"
U3="macos-magic-lamp@macos-ui.local"
U4="macos-global-menu@macos-ui.local"
U5="macos-gestures@macos-ui.local"
U6="macos-motion@macos-ui.local"

echo "== removed files =="
for f in \
  "/usr/share/gnome-shell/extensions/$U1" \
  "/usr/share/gnome-shell/extensions/$U2" \
  "/usr/share/gnome-shell/extensions/$U3" \
  "/usr/share/gnome-shell/extensions/$U4" \
  "/usr/share/gnome-shell/extensions/$U5" \
  "/usr/share/gnome-shell/extensions/$U6" \
  /usr/share/glib-2.0/schemas/99-macos-ui-shell.gschema.override \
  /usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-spotlight.gschema.xml \
  /usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-magic-lamp.gschema.xml \
  /usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-motion.gschema.xml; do
  [ ! -e "$f" ] && pass "removed: $f" || flunk "leftover: $f"
done

echo "== schema defaults restored =="
glib-compile-schemas --strict /usr/share/glib-2.0/schemas && pass "schema compile clean after removal" || flunk "schema compile failed"
got=$(gsettings get org.gnome.shell enabled-extensions)
got_u=$(XDG_CURRENT_DESKTOP=ubuntu:GNOME gsettings get org.gnome.shell enabled-extensions)
for uuid in "$U1" "$U2" "$U3" "$U4" "$U5" "$U6"; do
  if echo "$got" | grep -qF "'$uuid'"; then flunk "enabled-extensions still contains $uuid ($got)"; else pass "enabled-extensions no longer contains $uuid"; fi
  if echo "$got_u" | grep -qF "'$uuid'"; then flunk "ubuntu enabled-extensions still contains $uuid ($got_u)"; else pass "ubuntu enabled-extensions no longer contains $uuid"; fi
done
if gsettings list-schemas | grep -qx org.gnome.shell.extensions.macos-spotlight; then
  flunk "extension schema still installed after purge"
else
  pass "extension schema removed after purge"
fi
if gsettings list-schemas | grep -qx org.gnome.shell.extensions.macos-magic-lamp; then
  flunk "magic-lamp schema still installed after purge"
else
  pass "magic-lamp schema removed after purge"
fi
if gsettings list-schemas | grep -qx org.gnome.shell.extensions.macos-motion; then
  flunk "motion schema still installed after purge"
else
  pass "motion schema removed after purge"
fi

echo "== upstream files untouched =="
[ -f /usr/share/gnome-shell/modes/ubuntu.json ] && pass "modes/ubuntu.json still present" || flunk "modes/ubuntu.json missing"
dpkg -S /usr/share/gnome-shell/modes/ubuntu.json 2>/dev/null | grep -q '^gnome-shell-common' && pass "modes/ubuntu.json still owned by gnome-shell-common" || flunk "modes/ubuntu.json ownership changed"

echo
if [ "$fail" -eq 0 ]; then echo "SHELL UNINSTALL VERIFY: ALL PASS"; else echo "SHELL UNINSTALL VERIFY: FAILURES"; exit 1; fi
