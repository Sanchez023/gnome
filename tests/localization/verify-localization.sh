#!/bin/bash
# Verify UI strings follow the system language (FEAT-2026-12-20-005).
# Builds the zh_CN catalog from source (when needed), then runs isolated
# headless GNOME Shell sessions with LANG=en_US.UTF-8 and zh_CN.UTF-8.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
OUT="${OUT:-$WORK/out-localization}"
SRC_EXT="${MACOS_UI_EXT_SRC:-}"
for p in "$OUT" "$WORK/localization-home-en" "$WORK/localization-home-zh"; do
  case "$p" in
    ""|"/"|"."|".."|"$ROOT"|"$WORK"|"$HOME")
      echo "verify-localization: refusing unsafe cleanup path: '$p'" >&2
      exit 2
      ;;
  esac
  case "$ROOT" in
    "$p"/*) echo "verify-localization: refusing ancestor cleanup path: '$p'" >&2; exit 2 ;;
  esac
done
rm -rf "$OUT"
mkdir -p "$OUT"
RC=0
for pair in "en en_US.UTF-8" "zh zh_CN.UTF-8"; do
  set -- $pair
  TAG="$1"; LOCALE="$2"
  TESTHOME="$WORK/localization-home-$TAG"
  RT="$TESTHOME/runtime"
  CONF="$TESTHOME/.config"
  EXT="$TESTHOME/.local/share/gnome-shell/extensions"
  rm -rf "$TESTHOME"
  mkdir -p "$EXT" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache" "$RT"
  chmod 700 "$RT"
  mkdir -p "$EXT/macos-ui-pointer@harness.local"
  cp "$ROOT/tests/window-controls/harness-extension/"* "$EXT/macos-ui-pointer@harness.local/"
  # Prefer explicit source extension dir for dev; default to installed package.
  if [ -n "$SRC_EXT" ]; then
    for d in "$SRC_EXT"/macos-top-bar@macos-ui.local "$SRC_EXT"/macos-spotlight@macos-ui.local; do
      [ -d "$d" ] || continue
      cp -r "$d" "$EXT/"
    done
    # Compile the zh_CN gettext catalogs into the source-copied extensions.
    for uuid in macos-top-bar@macos-ui.local macos-spotlight@macos-ui.local; do
      PO="$ROOT/packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/$uuid.po"
      if [ -f "$PO" ] && command -v msgfmt >/dev/null 2>&1; then
        mkdir -p "$EXT/$uuid/locale/zh_CN/LC_MESSAGES"
        msgfmt --check -o "$EXT/$uuid/locale/zh_CN/LC_MESSAGES/$uuid.mo" "$PO"
      fi
    done
  fi
  REVERSE_LANG="en"; [ "$TAG" = "zh" ] && REVERSE_LANG="zh_CN"
  set +e
  env HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF" XDG_CACHE_HOME="$TESTHOME/.cache" \
    XDG_DATA_HOME="$TESTHOME/.local/share" XDG_RUNTIME_DIR="$RT" \
    XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland \
    LANG="$LOCALE" LANGUAGE="$REVERSE_LANG" \
    REPO_ROOT="$ROOT" WORK="$WORK" \
    timeout 120 dbus-run-session -- python3 "$ROOT/tests/localization/verify-localization.py" "$TAG" "$OUT" \
    > "$OUT/localization-$TAG.log" 2>&1
  R=$?
  set -e
  cat "$OUT/localization-$TAG.log"
  [ "$R" -eq 0 ] || RC=1
done
[ "$RC" -eq 0 ] && echo "LOCALIZATION VERIFY: ALL PASS" || echo "LOCALIZATION VERIFY: FAILURES"
exit "$RC"
