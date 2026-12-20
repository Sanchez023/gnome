#!/bin/sh
# Disposable-container smoke test for macos-ui-defaults (Ubuntu 26.04 base image).
# Run as root inside the container with the repo mounted at /work, e.g.:
#   docker run --rm -v "$PWD":/work ubuntu:26.04 sh /work/tests/system-defaults/container-smoke.sh
# Covers install -> schema/dconf defaults -> existing/new user CSS -> verify-install
# -> apt purge -> managed block cleanup + defaults restore -> verify-uninstall.
set -eu

WORK="${WORK:-/work}"
if [ "$#" -gt 0 ]; then
  DEB=$1
else
  DEB=$(ls -1t "$WORK"/packaging/macos-ui-defaults_*_all.deb 2>/dev/null | head -n 1 || true)
  if [ -z "$DEB" ] || [ ! -f "$DEB" ]; then
    echo "container-smoke: no packaging/macos-ui-defaults_*_all.deb found; pass the .deb path as \$1" >&2
    exit 2
  fi
fi
LOG=$(mktemp "${TMPDIR:-/tmp}/container-smoke.XXXXXX") || exit 1
trap 'rm -f "$LOG"' EXIT INT TERM HUP

run_verified() { # LABEL SCRIPT TAIL_LINES
  label=$1 script=$2 nlines=$3
  set +e
  sh "$script" > "$LOG" 2>&1
  rc=$?
  set -e
  tail -n "$nlines" "$LOG"
  if [ "$rc" -ne 0 ]; then
    echo "container-smoke: $label failed (rc=$rc)" >&2
    tail -n 20 "$LOG" >&2
    exit "$rc"
  fi
}

export DEBIAN_FRONTEND=noninteractive

apt-get update -qq >/dev/null 2>&1 || true
apt-get install -y -qq \
  dconf-cli libglib2.0-bin util-linux passwd \
  gsettings-desktop-schemas ubuntu-settings >/dev/null 2>&1

countf() { # countf PATTERN FILE -> number (0 if file missing)
  if [ -f "$2" ]; then grep -cF "$1" "$2" || true; else echo 0; fi
}
MARK='/* >>> macos-ui-managed-block v1:start >>> */'

useradd -m -u 1500 -s /bin/bash tester
mkdir -p /home/tester/.config/gtk-4.0
printf '/* existing-user-line */\n' > /home/tester/.config/gtk-4.0/gtk.css
chown -R tester:tester /home/tester

dpkg -i "$DEB" >/dev/null
echo "BEFORE-INSTALL global=$(gsettings get org.gnome.desktop.wm.preferences button-layout)"
runuser -u tester -- env HOME=/home/tester XDG_CONFIG_HOME=/home/tester/.config \
  /usr/bin/macos-ui-user-css apply
echo "AFTER-INSTALL tester marker=$(countf "$MARK" /home/tester/.config/gtk-4.0/gtk.css) userline=$(countf 'existing-user-line' /home/tester/.config/gtk-4.0/gtk.css)"
useradd -m -u 1501 -s /bin/bash newbie
echo "AFTER-INSTALL newbie-skel marker=$(countf "$MARK" /home/newbie/.config/gtk-4.0/gtk.css)"

run_verified "verify-install" "$WORK/tests/system-defaults/verify-install.sh" 2

dpkg --purge macos-ui-defaults >/dev/null 2>&1
echo "AFTER-PURGE tester marker=$(countf "$MARK" /home/tester/.config/gtk-4.0/gtk.css) userline=$(countf 'existing-user-line' /home/tester/.config/gtk-4.0/gtk.css)"
if [ -f /home/newbie/.config/gtk-4.0/gtk.css ]; then
  echo "AFTER-PURGE newbie gtk.css still present"
else
  echo "AFTER-PURGE newbie gtk.css removed"
fi
echo "AFTER-PURGE global=$(gsettings get org.gnome.desktop.wm.preferences button-layout) ubuntu=$(XDG_CURRENT_DESKTOP=ubuntu:GNOME gsettings get org.gnome.desktop.wm.preferences button-layout)"

run_verified "verify-uninstall" "$WORK/tests/system-defaults/verify-uninstall.sh" 12
