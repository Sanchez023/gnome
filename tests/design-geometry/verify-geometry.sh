#!/bin/bash
# Verify the unified corner-radius / item-spacing geometry language
# (DESIGN.md v1.3 §2.3-§2.4, §11.3) against installed system extension CSS.
# Run on the Ubuntu 26.04 target after installing macos-ui-shell.
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
EXT_ROOT=${EXT_ROOT:-/usr/share/gnome-shell/extensions}
SPOT="$EXT_ROOT/macos-spotlight@macos-ui.local"
MENU="$EXT_ROOT/macos-global-menu@macos-ui.local"
TOPBAR="$EXT_ROOT/macos-top-bar@macos-ui.local"
PASS=0
FAIL=0
EXPECTED_CHECKS=35

pass() { PASS=$((PASS + 1)); echo "PASS: $1"; }
flunk() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

if ! command -v python3 >/dev/null 2>&1; then
  echo "GEOMETRY VERIFY: python3 not found" >&2
  exit 1
fi

TMP=$(mktemp "${TMPDIR:-/tmp}/geo-check.XXXXXX") || {
  echo "GEOMETRY VERIFY: cannot create temporary file" >&2
  exit 1
}
trap 'rm -f "$TMP"' EXIT INT TERM HUP

if ! python3 - "$ROOT/DESIGN.md" "$SPOT/stylesheet.css" "$SPOT/extension.js" \
  "$MENU/stylesheet.css" "$MENU/extension.js" "$TOPBAR/stylesheet.css" <<'PY' > "$TMP"
import re, sys
from pathlib import Path
design, spot_css, spot_js, menu_css, menu_js, top_css = [Path(p).read_text(encoding='utf-8') for p in sys.argv[1:7]]

def block(css, selector):
    # Return concatenated declaration bodies for rules whose selector list contains selector.
    out = []
    for m in re.finditer(r'([^{}]+)\{([^{}]*)\}', css):
        sels = m.group(1)
        if selector in sels:
            out.append(m.group(2))
    return '\n'.join(out)

def prop(body, name):
    m = re.search(r'(?:^|[;\s])' + re.escape(name) + r'\s*:\s*([^;]+);', body)
    return m.group(1).strip() if m else None

def px(val):
    if val is None:
        return None
    if val.strip() == '0':
        return 0.0
    m = re.search(r'([0-9]+(?:\.[0-9]+)?)px', val)
    return float(m.group(1)) if m else None

checks = []
def add(ok, msg):
    checks.append((bool(ok), msg))

# --- DESIGN.md tokens exist ---
for tok in ['--space-0-5', '--space-1-5', '--space-2-5', '--radius-none', '--radius-3xl', '--radius-full']:
    add(tok in design, f'DESIGN.md defines {tok}')
add('同心' in design and 'R_outer' in design, 'DESIGN.md states concentric nested-radius law')
add('组件几何矩阵' in design, 'DESIGN.md publishes component geometry matrix')

# --- Global menu surface geometry ---
mc = block(menu_css, '.macos-global-menu-content .popup-menu-content')
r = px(prop(mc, 'border-radius')); p = px(prop(mc, 'padding')); sp = px(prop(mc, 'spacing'))
add(r == 16, f'menu surface radius = 16px (got {r})')
add(p == 10, f'menu surface padding = 10px (got {p})')
add(sp == 2, f'menu surface spacing = 2px (got {sp})')
mi = block(menu_css, '.macos-global-menu-content .popup-menu-item')
ir = px(prop(mi, 'border-radius')); ih = px(prop(mi, 'min-height'))
add(ir == 6, f'menu item radius = 6px (got {ir})')
add(ih == 28, f'menu item height = 28px (got {ih})')
add(p is not None and ir is not None and r == p + ir, f'menu concentric: {r} = padding {p} + item radius {ir}')
ms = block(menu_css, '.macos-global-menu-content .popup-separator-menu-item')
add(prop(ms, 'padding') == '6px 10px' and px(prop(ms, 'min-height')) == 0,
    'menu separator wrapper: min-height 0, padding 6px 10px')
add(("sub.menu.actor.add_style_class_name('macos-global-menu-content')" in menu_js) or
    ("add_style_class_name?.('macos-global-menu-content')" in menu_js),
    'menu submenus share macos-global-menu-content class')
# 16px is the token target; 10px content inset is the requested corner clearance.
add(p >= 10, f'menu corner-to-item inset >= 10px (got {p})')

# --- Spotlight geometry ---
sc = block(spot_css, '.macos-spotlight-container')
cr = px(prop(sc, 'border-radius')); cp = px(prop(sc, 'padding')); cs = px(prop(sc, 'spacing'))
add(cr == 20, f'Spotlight card radius = 20px (got {cr})')
add(cp == 12, f'Spotlight card padding = 12px (got {cp})')
add(cs == 8, f'Spotlight card block spacing = 8px (got {cs})')
se = block(spot_css, '.macos-spotlight-entry')
eh = px(prop(se, 'height')); em = px(prop(se, 'min-height')); er = px(prop(se, 'border-radius'))
ep = prop(se, 'padding')
add(eh == 42 and em == 42, f'Spotlight entry content height 42px + 1px borders = 44px outer (got {eh}/{em})')
add(er == 10, f'Spotlight entry radius = 10px (got {er})')
add(ep == '0 12px', f'Spotlight entry horizontal padding = 12px (got {ep})')
add(cr is not None and cp is not None and er is not None and er <= (cr - cp) + 2 and er <= 44 / 4,
    f'Spotlight entry control rule: {er} <= ({cr}-{cp})+2 and <= 44/4')
sr = block(spot_css, '.macos-spotlight-row')
rr = px(prop(sr, 'border-radius')); rp = prop(sr, 'padding'); rh = px(prop(sr, 'min-height'))
add(rr == 8, f'Spotlight row radius = 8px (got {rr})')
add(rp == '6px 10px' and rh == 26, f'Spotlight row: 6px 10px padding + 26px content = 38px (got {rp}/{rh})')
add(cr == cp + rr, f'Spotlight concentric: card {cr} = padding {cp} + row radius {rr}')
sres = block(spot_css, '.macos-spotlight-results')
add(px(prop(sres, 'spacing')) == 2, 'Spotlight result row gap = 2px')
st = block(spot_css, '.macos-spotlight-section-title')
add(prop(st, 'padding') == '4px 10px 2px 10px', 'Spotlight section title padding 4/10/2/10')
sst = block(spot_css, '.macos-spotlight-status')
add(prop(sst, 'padding') == '4px 12px 0 12px', 'Spotlight status block padding 4px 12px 0 12px')
add('set_height(-1)' in spot_js, 'Spotlight card uses natural St layout height')
add(("Math.floor(monitor.height * 0.2 / 4) * 4" in spot_js) or
    ("Math.floor((areaHeight * 0.2) / 4) * 4" in spot_js),
    'Spotlight top offset snapped to 4px grid')

# --- Top bar visible pill ---
tb = block(top_css, '.panel-button')
tr = px(prop(tb, 'border-radius')); tbw = px(prop(tb, 'border'))
panel = block(top_css, '#panel')
ph = px(prop(panel, 'height'))
add(ph == 28, f'top bar height = 28px (got {ph})')
add(tr == 8 and tbw == 2, f'top bar button outer radius 8px / border 2px (got {tr}/{tbw})')
add(tr is not None and tbw is not None and ph is not None and
    (ph - 2 * tbw) == 24 and (tr - tbw) == 6,
    'top bar visible pill = 24px high / 6px radius (28-4, 8-2)')

for ok, msg in checks:
    print(('PASS' if ok else 'FAIL') + ': ' + msg)
PY
then
  echo "GEOMETRY VERIFY: Python geometry checks failed to run" >&2
  [ -s "$TMP" ] && cat "$TMP" >&2
  exit 1
fi

if [ ! -s "$TMP" ]; then
  echo "GEOMETRY VERIFY: Python geometry checks produced no output" >&2
  exit 1
fi

SEEN=0
UNKNOWN=0
while IFS= read -r line; do
  SEEN=$((SEEN + 1))
  case "$line" in
    PASS:*) pass "${line#PASS: }" ;;
    FAIL:*) flunk "${line#FAIL: }" ;;
    *) UNKNOWN=$((UNKNOWN + 1)) ;;
  esac
done < "$TMP"
if [ "$UNKNOWN" -ne 0 ]; then
  flunk "unexpected output lines from geometry checker ($UNKNOWN)"
fi
if [ "$SEEN" -ne "$EXPECTED_CHECKS" ]; then
  flunk "expected $EXPECTED_CHECKS geometry checks, saw $SEEN"
fi
if [ "$PASS" -eq 0 ] && [ "$FAIL" -eq 0 ]; then
  flunk "geometry assertions did not run"
fi

echo "GEOMETRY VERIFY: $([ "$FAIL" -eq 0 ] && echo 'ALL PASS' || echo "$FAIL FAILED")"
[ "$FAIL" -eq 0 ]
