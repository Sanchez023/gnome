#!/bin/sh
# Unit tests for macos-ui-user-css (GTK4 + GTK3 managed blocks). Runs as any
# user; no root/GUI required. Defaults target the installed paths; override
# env for local development:
#   MACOS_UI_USER_CSS_BIN=packaging/macos-ui-defaults/src/macos-ui-user-css
#   MACOS_UI_CSS_SRC_GTK4=packaging/macos-ui-defaults/src/macos-ui-tokens.css
#   MACOS_UI_CSS_SRC_GTK3=packaging/macos-ui-defaults/src/macos-ui-tokens-gtk3.css
# Legacy MACOS_UI_CSS_SRC is still accepted as the GTK4 payload alias.
set -eu

SCRIPT="${MACOS_UI_USER_CSS_BIN:-/usr/bin/macos-ui-user-css}"
SRC4="${MACOS_UI_CSS_SRC_GTK4:-${MACOS_UI_CSS_SRC:-/usr/share/macos-ui/css/macos-ui-tokens.css}}"
SRC3="${MACOS_UI_CSS_SRC_GTK3:-/usr/share/macos-ui/css/macos-ui-tokens-gtk3.css}"
export MACOS_UI_CSS_SRC_GTK4="$SRC4"
export MACOS_UI_CSS_SRC_GTK3="$SRC3"
unset MACOS_UI_CSS_SRC 2>/dev/null || true

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
export HOME="$work/home"
export XDG_CONFIG_HOME="$HOME/.config"
mkdir -p "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/gtk-3.0"
T4="$XDG_CONFIG_HOME/gtk-4.0/gtk.css"
T3="$XDG_CONFIG_HOME/gtk-3.0/gtk.css"
START='/* >>> macos-ui-managed-block v1:start >>> */'
END='/* <<< macos-ui-managed-block v1:end <<< */'

fail=0
pass() { echo "PASS: $*"; }
flunk() { echo "FAIL: $*" >&2; fail=1; }
count_marker() { grep -cF "$START" "$1" 2>/dev/null || true; }

# 1. fresh user: apply creates both gtk-4.0 and gtk-3.0 managed blocks
rm -f "$T4" "$T3"
"$SCRIPT" apply
[ -f "$T4" ] && pass "fresh apply creates gtk-4.0/gtk.css" || flunk "gtk-4.0/gtk.css missing"
[ -f "$T3" ] && pass "fresh apply creates gtk-3.0/gtk.css" || flunk "gtk-3.0/gtk.css missing"
[ "$(count_marker "$T4")" = "1" ] && pass "gtk-4.0 has exactly one managed block" || flunk "gtk-4.0 marker count=$(count_marker "$T4")"
[ "$(count_marker "$T3")" = "1" ] && pass "gtk-3.0 has exactly one managed block" || flunk "gtk-3.0 marker count=$(count_marker "$T3")"
grep -qF 'background-color: #ff5f57' "$T4" && pass "GTK4 payload (traffic-light color) present" || flunk "GTK4 payload missing"
grep -qF 'button.titlebutton' "$T3" && grep -qF '#ff5f57' "$T3" && pass "GTK3 payload (titlebutton + traffic-light color) present" || flunk "GTK3 payload missing"
grep -qF "$END" "$T4" && grep -qF "$END" "$T3" && pass "end markers present in both targets" || flunk "end marker missing"

# 2. status reports both present and returns 0
st=$("$SCRIPT" status); rc=$?
[ "$rc" -eq 0 ] && pass "status exits 0 when both targets present" || flunk "status present rc=$rc ($st)"
echo "$st" | grep -qF 'gtk-4.0: present' && echo "$st" | grep -qF 'gtk-3.0: present' \
  && pass "status lists gtk-4.0 and gtk-3.0 present" || flunk "status output wrong: $st"

# 3. idempotent re-apply: both files byte-identical
cp "$T4" "$work/g4.first"; cp "$T3" "$work/g3.first"
"$SCRIPT" apply
cmp -s "$work/g4.first" "$T4" && cmp -s "$work/g3.first" "$T3" \
  && pass "second apply is byte-identical for both targets" || flunk "second apply changed a target"

# 4. existing user content preserved + single block in both files
printf '/* user-own-4 */\nheaderbar { color: red; }\n' > "$T4"
printf '/* user-own-3 */\nwindow { color: blue; }\n' > "$T3"
"$SCRIPT" apply
"$SCRIPT" apply
[ "$(count_marker "$T4")" = "1" ] && [ "$(count_marker "$T3")" = "1" ] \
  && pass "existing content + double apply keeps one block per target" || flunk "marker count wrong"
grep -qF '/* user-own-4 */' "$T4" && grep -qF 'headerbar { color: red; }' "$T4" \
  && grep -qF '/* user-own-3 */' "$T3" && grep -qF 'window { color: blue; }' "$T3" \
  && pass "user content preserved in both targets" || flunk "user content lost"
head -n 1 "$T4" | grep -qF '/* user-own-4 */' && head -n 1 "$T3" | grep -qF '/* user-own-3 */' \
  && pass "user content stays before managed blocks" || flunk "user content order changed"

# 5. remove strips both blocks and keeps user content; status exits non-zero
"$SCRIPT" remove
if [ -f "$T4" ] && grep -qF 'headerbar { color: red; }' "$T4" && ! grep -qF "$START" "$T4" \
   && [ -f "$T3" ] && grep -qF 'window { color: blue; }' "$T3" && ! grep -qF "$START" "$T3"; then
  pass "remove strips blocks and keeps user content in both targets"
else
  flunk "remove behavior wrong"
fi
if "$SCRIPT" status >/dev/null 2>&1; then flunk "status should be non-zero when both absent"; else pass "status returns non-zero when both absent"; fi

# 6. remove deletes files that only held the managed block; absent dirs no-op
: > "$T4"; : > "$T3"
"$SCRIPT" apply
"$SCRIPT" remove
[ ! -e "$T4" ] && [ ! -e "$T3" ] && pass "remove deletes files containing only the managed block" || flunk "empty leftover gtk.css not removed"
rm -rf "$XDG_CONFIG_HOME/gtk-3.0"
"$SCRIPT" remove
[ ! -e "$T3" ] && pass "remove is a no-op when a target is absent" || flunk "remove recreated absent target"

# 7. per-target apply/status/remove
"$SCRIPT" apply gtk-3.0
[ -f "$T3" ] && [ ! -e "$T4" ] && pass "apply gtk-3.0 touches only gtk-3.0" || flunk "per-target apply wrong"
if "$SCRIPT" status gtk-3.0 >/dev/null; then pass "status gtk-3.0 present exits 0"; else flunk "status gtk-3.0 failed"; fi
if "$SCRIPT" status >/dev/null 2>&1; then flunk "status both should be non-zero with gtk-4.0 absent"; else pass "status partial deployment returns non-zero"; fi
"$SCRIPT" remove gtk-3.0
[ ! -e "$T3" ] && [ ! -e "$T4" ] && pass "remove gtk-3.0 leaves other target absent" || flunk "per-target remove wrong"

# 8. missing payload cleans up only its target; other target still applied
"$SCRIPT" apply
if MACOS_UI_CSS_SRC_GTK3="$work/does-not-exist.css" "$SCRIPT" apply; then
  if [ -f "$T4" ] && grep -qF "$START" "$T4" && { [ ! -e "$T3" ] || ! grep -qF "$START" "$T3"; }; then
    pass "missing GTK3 payload cleans only gtk-3.0 and keeps gtk-4.0"
  else
    flunk "missing GTK3 payload cleanup wrong"
  fi
else
  flunk "missing payload apply crashed"
fi

# 9. malformed markers are left byte-for-byte untouched and reported
printf '%s\nheaderbar { color: red; }\n' "$START" > "$T3"
cp "$T3" "$work/bad3"
if "$SCRIPT" apply gtk-3.0 >/dev/null 2>&1; then
  flunk "apply should fail on malformed (unterminated) block"
else
  pass "apply fails on malformed (unterminated) block"
fi
cmp -s "$work/bad3" "$T3" && pass "malformed file left byte-identical after apply" || flunk "malformed file modified by apply"
if "$SCRIPT" remove gtk-3.0 >/dev/null 2>&1; then
  flunk "remove should fail on malformed block"
else
  pass "remove fails on malformed block"
fi
cmp -s "$work/bad3" "$T3" && pass "malformed file left byte-identical after remove" || flunk "malformed file modified by remove"
st=$("$SCRIPT" status gtk-3.0 2>/dev/null || true)
echo "$st" | grep -qF 'gtk-3.0: malformed' && pass "status reports malformed target" || flunk "status malformed output: $st"

# 10. stray END and duplicate blocks are rejected
printf '%s\n/* user */\n' "$END" > "$T3"
if "$SCRIPT" apply gtk-3.0 >/dev/null 2>&1; then flunk "apply accepted stray END"; else pass "stray END rejected"; fi
printf '%s\n%s\n%s\n%s\n' "$START" "$END" "$START" "$END" > "$T3"
if "$SCRIPT" apply gtk-3.0 >/dev/null 2>&1; then flunk "apply accepted duplicate blocks"; else pass "duplicate blocks rejected"; fi

# 11. legacy MACOS_UI_CSS_SRC alias still supplies GTK4 payload
rm -f "$T4" "$T3"
if MACOS_UI_CSS_SRC_GTK4= MACOS_UI_CSS_SRC="$SRC4" MACOS_UI_CSS_SRC_GTK3="$SRC3" "$SCRIPT" apply gtk-4.0; then
  grep -qF 'background-color: #ff5f57' "$T4" && pass "legacy MACOS_UI_CSS_SRC alias still works for GTK4" || flunk "legacy alias payload wrong"
else
  flunk "legacy alias apply failed"
fi

# 12. bad target / usage exits 2
if "$SCRIPT" apply gtk-2.0 >/dev/null 2>&1; then flunk "unknown target accepted"; else rc=$?; [ "$rc" -eq 2 ] && pass "unknown target exits 2" || flunk "unknown target rc=$rc"; fi
if "$SCRIPT" bogus >/dev/null 2>&1; then flunk "bad command accepted"; else rc=$?; [ "$rc" -eq 2 ] && pass "bad command exits 2" || flunk "bad command rc=$rc"; fi

line_of() {
  grep -nF -- "$2" "$1" 2>/dev/null | head -n 1 | cut -d: -f1 || true
}
file_mode() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || true
}

# 13. managed block is replaced in place: trailing user CSS stays after the block
X13="$work/xdg13"
mkdir -p "$X13/gtk-4.0" "$X13/gtk-3.0"
T13_4="$X13/gtk-4.0/gtk.css"
T13_3="$X13/gtk-3.0/gtk.css"
{
  printf '/* before-4 */\n'
  printf '%s\n' "$START"
  printf 'old-managed-content\n'
  printf '%s\n' "$END"
  printf '/* after-4 */\nheaderbar { color: green; }\n'
} > "$T13_4"
{
  printf '/* before-3 */\n'
  printf '%s\n' "$START"
  printf 'old-managed-content\n'
  printf '%s\n' "$END"
  printf '/* after-3 */\nwindow { color: purple; }\n'
} > "$T13_3"
if XDG_CONFIG_HOME="$X13" "$SCRIPT" apply; then
  order_ok=1
  for pair in "$T13_4:/* before-4 */:/* after-4 */" "$T13_3:/* before-3 */:/* after-3 */"; do
    af=${pair%%:*}; rest=${pair#*:}
    before=${rest%%:*}; after=${rest#*:}
    b=$(line_of "$af" "$before"); n=$(line_of "$af" "$START")
    e=$(line_of "$af" "$END"); a=$(line_of "$af" "$after")
    case "${b:-x}:${n:-x}:${e:-x}:${a:-x}" in
      *[!0-9:]*) order_ok=0 ;;
      *)
        [ "$b" -lt "$n" ] && [ "$n" -lt "$e" ] && [ "$e" -lt "$a" ] || order_ok=0
        ;;
    esac
  done
  [ "$order_ok" -eq 1 ] \
    && pass "trailing user CSS stays after replaced block (prefix < START < END < suffix)" \
    || flunk "block replacement changed cascade order"
  if [ "$(count_marker "$T13_4")" = "1" ] && [ "$(count_marker "$T13_3")" = "1" ] \
     && ! grep -qF 'old-managed-content' "$T13_4" \
     && grep -qF '/* after-4 */' "$T13_4" && grep -qF 'headerbar { color: green; }' "$T13_4" \
     && grep -qF '/* after-3 */' "$T13_3" && grep -qF 'window { color: purple; }' "$T13_3"; then
    pass "in-place replacement keeps one block and preserves suffix content in both targets"
  else
    flunk "in-place replacement content wrong"
  fi
  cp "$T13_4" "$work/t13_4.first"; cp "$T13_3" "$work/t13_3.first"
  XDG_CONFIG_HOME="$X13" "$SCRIPT" apply
  cmp -s "$work/t13_4.first" "$T13_4" && cmp -s "$work/t13_3.first" "$T13_3" \
    && pass "repeat apply on block with trailing CSS is byte-identical" \
    || flunk "repeat apply with trailing CSS changed file"
  XDG_CONFIG_HOME="$X13" "$SCRIPT" remove
  printf '/* before-4 */\n/* after-4 */\nheaderbar { color: green; }\n' > "$work/t13_4.expected"
  printf '/* before-3 */\n/* after-3 */\nwindow { color: purple; }\n' > "$work/t13_3.expected"
  cmp -s "$work/t13_4.expected" "$T13_4" && cmp -s "$work/t13_3.expected" "$T13_3" \
    && pass "remove strips only the block and preserves before/after content order" \
    || flunk "remove changed content outside the block"
else
  flunk "apply failed on file with trailing user CSS"
fi

# 14. empty file and content without final newline remain idempotent
X14="$work/xdg14"
mkdir -p "$X14/gtk-4.0"
T14="$X14/gtk-4.0/gtk.css"
: > "$T14"
XDG_CONFIG_HOME="$X14" "$SCRIPT" apply gtk-4.0
cp "$T14" "$work/t14.empty.first"
XDG_CONFIG_HOME="$X14" "$SCRIPT" apply gtk-4.0
cmp -s "$work/t14.empty.first" "$T14" \
  && pass "apply on empty file is idempotent" || flunk "apply on empty file not idempotent"
printf 'headerbar { color: red; }' > "$T14"
XDG_CONFIG_HOME="$X14" "$SCRIPT" apply gtk-4.0
if [ "$(count_marker "$T14")" = "1" ] \
   && a14=$(line_of "$T14" 'headerbar { color: red; }') \
   && n14=$(line_of "$T14" "$START") \
   && [ -n "$a14" ] && [ -n "$n14" ] && [ "$a14" -lt "$n14" ]; then
  pass "no-final-newline user CSS stays before managed block"
else
  flunk "no-final-newline user CSS ordering wrong"
fi
cp "$T14" "$work/t14.nonl.first"
XDG_CONFIG_HOME="$X14" "$SCRIPT" apply gtk-4.0
cmp -s "$work/t14.nonl.first" "$T14" \
  && pass "apply on no-final-newline file is idempotent" || flunk "no-final-newline apply not idempotent"
XDG_CONFIG_HOME="$X14" "$SCRIPT" remove gtk-4.0
printf 'headerbar { color: red; }\n' > "$work/t14.nonl.expected"
cmp -s "$work/t14.nonl.expected" "$T14" \
  && pass "remove keeps no-final-newline user content" || flunk "remove altered no-final-newline user content"

# 15. existing file permissions preserved (new files 0644)
X15="$work/xdg15"
mkdir -p "$X15/gtk-4.0"
T15="$X15/gtk-4.0/gtk.css"
printf '/* perm-user */\n' > "$T15"
chmod 0600 "$T15" 2>/dev/null || true
mode_before=$(file_mode "$T15")
case "$mode_before" in
  600|0600)
    XDG_CONFIG_HOME="$X15" "$SCRIPT" apply gtk-4.0
    mode_after=$(file_mode "$T15")
    [ "$mode_after" = "$mode_before" ] \
      && pass "apply preserves existing 0600 permissions" \
      || flunk "apply changed mode $mode_before -> $mode_after"
    XDG_CONFIG_HOME="$X15" "$SCRIPT" remove gtk-4.0
    mode_rm=$(file_mode "$T15")
    [ "$mode_rm" = "$mode_before" ] \
      && pass "remove preserves existing 0600 permissions" \
      || flunk "remove changed mode $mode_before -> $mode_rm"
    rm -f "$T15"
    XDG_CONFIG_HOME="$X15" "$SCRIPT" apply gtk-4.0
    mode_new=$(file_mode "$T15")
    case "$mode_new" in
      644|0644) pass "new gtk.css uses mode 0644" ;;
      *) flunk "new gtk.css mode is $mode_new (want 644)" ;;
    esac
    ;;
  *)
    echo "SKIP: POSIX permission changes not observable in this environment (mode=$mode_before)"
    ;;
esac

# 16. symlink targets are preserved (apply/remove update the real target)
X16="$work/xdg16"
mkdir -p "$X16/gtk-4.0"
L16="$X16/gtk-4.0/gtk.css"
R16="$X16/real-gtk.css"
ln -s ../real-gtk.css "$L16" 2>/dev/null || true
if [ -L "$L16" ]; then
  printf '/* sym-user */\nbody { color: teal; }\n' > "$R16"
  if XDG_CONFIG_HOME="$X16" "$SCRIPT" apply gtk-4.0 && [ -L "$L16" ] \
     && [ -f "$R16" ] && grep -qF "$START" "$R16" \
     && grep -qF '/* sym-user */' "$R16"; then
    pass "apply through symlink keeps symlink and updates target file"
  else
    flunk "apply through symlink lost link or target content"
  fi
  cp "$R16" "$work/t16.first"
  XDG_CONFIG_HOME="$X16" "$SCRIPT" apply gtk-4.0
  cmp -s "$work/t16.first" "$R16" \
    && pass "repeat apply through symlink is idempotent" || flunk "symlink apply not idempotent"
  if XDG_CONFIG_HOME="$X16" "$SCRIPT" remove gtk-4.0 && [ -L "$L16" ] \
     && [ -f "$R16" ] && ! grep -qF "$START" "$R16" \
     && grep -qF '/* sym-user */' "$R16"; then
    pass "remove through symlink keeps symlink and strips block from target"
  else
    flunk "remove through symlink lost link or user content"
  fi
  rm -f "$R16"
  if XDG_CONFIG_HOME="$X16" "$SCRIPT" apply gtk-4.0 && [ -L "$L16" ] \
     && [ -f "$R16" ] && grep -qF "$START" "$R16"; then
    pass "apply through dangling symlink creates target and preserves symlink"
  else
    flunk "apply through dangling symlink failed or removed symlink"
  fi
else
  echo "SKIP: symbolic links not supported/writable in this environment"
fi

# 17. failed replacement leaves original untouched and removes temp files
X17="$work/xdg17"
mkdir -p "$X17/gtk-4.0" "$work/fakebin"
T17="$X17/gtk-4.0/gtk.css"
printf '/* fail-user */\nheaderbar { color: red; }\n' > "$T17"
cp "$T17" "$work/t17.original"
printf '#!/bin/sh\nexit 1\n' > "$work/fakebin/mv"
chmod +x "$work/fakebin/mv"
if PATH="$work/fakebin:$PATH" XDG_CONFIG_HOME="$X17" "$SCRIPT" apply gtk-4.0 >/dev/null 2>&1; then
  echo "SKIP: simulated mv failure not triggered on this platform"
else
  if cmp -s "$work/t17.original" "$T17" \
     && ! ls "$X17/gtk-4.0"/.gtk.css.* >/dev/null 2>&1; then
    pass "failed apply replacement leaves original intact and cleans temp files"
  else
    flunk "failed apply replacement damaged original or left temp files"
  fi
fi
XDG_CONFIG_HOME="$X17" "$SCRIPT" apply gtk-4.0
cp "$T17" "$work/t17.withblock"
if PATH="$work/fakebin:$PATH" XDG_CONFIG_HOME="$X17" "$SCRIPT" remove gtk-4.0 >/dev/null 2>&1; then
  echo "SKIP: simulated remove mv failure not triggered on this platform"
elif cmp -s "$work/t17.withblock" "$T17" \
     && ! ls "$X17/gtk-4.0"/.gtk.css.* >/dev/null 2>&1; then
  pass "failed remove replacement leaves original intact and cleans temp files"
else
  flunk "failed remove replacement damaged original or left temp files"
fi

# 18. custom XDG_CONFIG_HOME is honored without touching default ~/.config
X18="$work/xdg18-custom"
H18="$work/home18"
mkdir -p "$X18/gtk-4.0" "$X18/gtk-3.0" "$H18"
C18="$X18/gtk-4.0/gtk.css"
printf '/* custom-user */\n' > "$C18"
if HOME="$H18" XDG_CONFIG_HOME="$X18" "$SCRIPT" apply; then
  if grep -qF "$START" "$C18" && grep -qF '/* custom-user */' "$C18" \
     && [ ! -e "$H18/.config/gtk-4.0/gtk.css" ] \
     && [ ! -e "$H18/.config/gtk-3.0/gtk.css" ]; then
    pass "custom XDG_CONFIG_HOME apply writes relocated config root and leaves default untouched"
  else
    flunk "custom XDG_CONFIG_HOME apply wrote wrong location or lost content"
  fi
else
  flunk "custom XDG_CONFIG_HOME apply failed"
fi
if HOME="$H18" XDG_CONFIG_HOME="$X18" "$SCRIPT" status >/dev/null 2>&1; then
  pass "custom XDG_CONFIG_HOME status reports present"
else
  flunk "custom XDG_CONFIG_HOME status failed"
fi

echo
if [ "$fail" -eq 0 ]; then echo "ALL PASS"; else echo "SOME FAILED"; exit 1; fi
