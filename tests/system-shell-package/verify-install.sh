#!/bin/sh
# Target-machine checks run as root AFTER `apt install macos-ui-shell`
# on Ubuntu 26.04 LTS (GNOME 50.1). Covers FEAT-2026-12-18-010 plus the
# packaging expectations for delivered extensions (005, 006, ...).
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
OVERRIDE="/usr/share/glib-2.0/schemas/99-macos-ui-shell.gschema.override"
SPOT_SCHEMA="/usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-spotlight.gschema.xml"
LAMP_SCHEMA="/usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-magic-lamp.gschema.xml"
MOTION_SCHEMA="/usr/share/glib-2.0/schemas/org.gnome.shell.extensions.macos-motion.gschema.xml"

echo "== environment =="
. /etc/os-release
echo "NAME=${NAME:-?} VERSION_ID=${VERSION_ID:-?}"
[ "${VERSION_ID:-}" = "26.04" ] && pass "Ubuntu 26.04" || flunk "VERSION_ID is not 26.04"
command -v gnome-shell >/dev/null 2>&1 && echo "gnome-shell: $(gnome-shell --version 2>/dev/null || true)"

echo "== package files =="
for uuid in "$U1" "$U2" "$U3" "$U4" "$U5" "$U6"; do
  for f in metadata.json extension.js stylesheet.css; do
    [ -f "/usr/share/gnome-shell/extensions/$uuid/$f" ] \
      && pass "exists: $uuid/$f" || flunk "missing: $uuid/$f"
  done
done
for f in "$OVERRIDE" "$SPOT_SCHEMA" "$LAMP_SCHEMA" "$MOTION_SCHEMA"; do
  [ -f "$f" ] && pass "exists: $f" || flunk "missing: $f"
done
# Localization catalogs (FEAT-2026-12-20-005): zh_CN gettext MO files in locale/.
for uuid in "$U1" "$U2"; do
  mo="/usr/share/gnome-shell/extensions/$uuid/locale/zh_CN/LC_MESSAGES/$uuid.mo"
  [ -s "$mo" ] && pass "locale catalog exists: $uuid (zh_CN)" || flunk "missing locale catalog: $mo"
done

echo "== metadata =="
for uuid in "$U1" "$U2" "$U3" "$U4" "$U5" "$U6"; do
  if grep -qF "\"uuid\": \"$uuid\"" "/usr/share/gnome-shell/extensions/$uuid/metadata.json"; then
    pass "metadata uuid matches directory ($uuid)"
  else
    flunk "metadata uuid mismatch ($uuid)"
  fi
  if grep -qF '"50"' "/usr/share/gnome-shell/extensions/$uuid/metadata.json"; then
    pass "metadata shell-version declares 50 ($uuid)"
  else
    flunk "metadata shell-version missing 50 ($uuid)"
  fi
done
if grep -qF 'org.gnome.shell.extensions.macos-spotlight' "/usr/share/gnome-shell/extensions/$U2/metadata.json"; then
  pass "spotlight metadata declares settings-schema"
else
  flunk "spotlight metadata missing settings-schema"
fi
if grep -qF 'org.gnome.shell.extensions.macos-magic-lamp' "/usr/share/gnome-shell/extensions/$U3/metadata.json"; then
  pass "magic-lamp metadata declares settings-schema"
else
  flunk "magic-lamp metadata missing settings-schema"
fi
if grep -qF 'org.gnome.shell.extensions.macos-motion' "/usr/share/gnome-shell/extensions/$U6/metadata.json"; then
  pass "motion metadata declares settings-schema"
else
  flunk "motion metadata missing settings-schema"
fi

echo "== package ownership / no upstream file takeover =="
if dpkg -L macos-ui-shell | grep -q 'modes/ubuntu.json'; then flunk "package ships ubuntu.json"; else pass "package does not ship modes/ubuntu.json"; fi
if dpkg -S /usr/share/gnome-shell/modes/ubuntu.json 2>/dev/null | grep -q '^gnome-shell-common'; then
  pass "/usr/share/gnome-shell/modes/ubuntu.json still owned by gnome-shell-common"
else
  flunk "/usr/share/gnome-shell/modes/ubuntu.json not owned by gnome-shell-common"
fi

echo "== schema / defaults =="
glib-compile-schemas --strict /usr/share/glib-2.0/schemas && pass "glib-compile-schemas --strict" || flunk "schema compile failed"
if gsettings list-schemas | grep -qx org.gnome.shell.extensions.macos-spotlight; then
  got_key=$(gsettings get org.gnome.shell.extensions.macos-spotlight toggle-spotlight)
  echo "$got_key" | grep -qF "'<Super>slash'" && pass "spotlight toggle keybinding default <Super>slash ($got_key)" || flunk "toggle-spotlight = $got_key"
  echo "$got_key" | grep -qF "Super>space" && flunk "toggle-spotlight still claims Super+space ($got_key)" || pass "spotlight does not claim Super+space"
else
  flunk "extension schema org.gnome.shell.extensions.macos-spotlight missing"
fi
if gsettings list-schemas | grep -qx org.gnome.shell.extensions.macos-magic-lamp; then
  got_mode=$(gsettings get org.gnome.shell.extensions.macos-magic-lamp minimize-effect)
  echo "$got_mode" | grep -qF "'genie'" && pass "magic-lamp minimize-effect default genie ($got_mode)" || flunk "minimize-effect = $got_mode"
  for m in genie scale suck; do
    if gsettings range org.gnome.shell.extensions.macos-magic-lamp minimize-effect 2>/dev/null | grep -qF "'$m'"; then
      pass "magic-lamp minimize-effect offers $m"
    else
      flunk "magic-lamp minimize-effect missing $m"
    fi
  done
else
  flunk "extension schema org.gnome.shell.extensions.macos-magic-lamp missing"
fi
if gsettings list-schemas | grep -qx org.gnome.shell.extensions.macos-motion; then
  got_restore=$(gsettings get org.gnome.shell.extensions.macos-motion restore-animations)
  [ "$got_restore" = "true" ] && pass "motion restore-animations default true ($got_restore)" || flunk "restore-animations = $got_restore"
else
  flunk "extension schema org.gnome.shell.extensions.macos-motion missing"
fi
got_default=$(gsettings get org.gnome.shell enabled-extensions)
got_ubuntu=$(XDG_CURRENT_DESKTOP=ubuntu:GNOME gsettings get org.gnome.shell enabled-extensions)
for uuid in "$U1" "$U2" "$U3" "$U4" "$U5" "$U6"; do
  echo "$got_default" | grep -qF "'$uuid'" && pass "default enabled-extensions includes $uuid" || flunk "default enabled-extensions missing $uuid ($got_default)"
  echo "$got_ubuntu" | grep -qF "'$uuid'" && pass "ubuntu-mode enabled-extensions includes $uuid" || flunk "ubuntu enabled-extensions missing $uuid ($got_ubuntu)"
done

echo "== dependency range =="
deps=$(dpkg-query -W -f='${Depends}' macos-ui-shell 2>/dev/null || true)
echo "$deps" | grep -qF 'gnome-shell (>= 50~)' && pass "Depends gnome-shell (>= 50~)" || flunk "Depends missing gnome-shell >= 50~ ($deps)"
echo "$deps" | grep -qF 'gnome-shell (<< 51~)' && pass "Depends gnome-shell (<< 51~)" || flunk "Depends missing gnome-shell << 51~ ($deps)"

echo
if [ "$fail" -eq 0 ]; then echo "SHELL INSTALL VERIFY: ALL PASS"; else echo "SHELL INSTALL VERIFY: FAILURES"; exit 1; fi
