#!/usr/bin/env python3
"""Headless common-display compatibility checks (FEAT-2026-12-20-004).

Runs inside a private D-Bus session prepared by verify-display-sizes.sh. For
each logical virtual-monitor size it starts a disposable GNOME Shell 50.1
session, verifies the top bar (28px, centered clock, non-overlapping app name
and global-menu titles, responsive app-name cap), opens Spotlight with 7
suggestion rows and verifies the card's responsive width/centering/work-area
clamping, and optionally saves a screenshot. Requires Pillow only for PNG
dimensions (Gi can write screenshots without it).
"""
import json
import math
import os
import re
import shutil
import signal
import subprocess
import sys
import time

import gi
gi.require_version('Gio', '2.0')
from gi.repository import Gio, GLib

ROOT = os.environ.get('REPO_ROOT', os.getcwd())
WORK = os.environ.get('WORK', ROOT)
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(WORK, 'out-display')
OUT = os.path.abspath(OUT)
TESTHOME = os.environ.get('HOME', os.path.join(WORK, 'displayhome'))
RT = os.environ.get('XDG_RUNTIME_DIR', os.path.join(TESTHOME, 'runtime'))
WAYLAND_SOCK = os.path.join(RT, 'wayland-0')
HARNESS = 'org.macosui.Harness'
HPATH = '/org/macosui/Harness'
SPOT = 'macos-spotlight@macos-ui.local'
TOPBAR = 'macos-top-bar@macos-ui.local'
MENU = 'macos-global-menu@macos-ui.local'
GEST = 'macos-gestures@macos-ui.local'
LAMP = 'macos-magic-lamp@macos-ui.local'
MOTION = 'macos-motion@macos-ui.local'
HARNESS_UUID = 'macos-ui-pointer@harness.local'

# Geometry constants mirrored from the extension layout/spec (DESIGN.md).
GRID = 4
SPOTLIGHT_MAX_WIDTH = 680
SPOTLIGHT_WIDTH_RATIO = 0.9
SPOTLIGHT_TOP_RATIO = 0.2
SPOTLIGHT_BOTTOM_MARGIN = 12
SPOTLIGHT_MAX_ROWS = 7
APP_NAME_MAX_WIDTH = 240
APP_NAME_MIN_WIDTH = 96
APP_NAME_WIDTH_RATIO = 0.16

# Logical viewports covering common physical monitors/scale factors:
# 1024x768 4:3, 1366x768/1280x720/1600x900/1920x1080 16:9,
# 1920x1080 = 4K@200%, 2560x1600 = 2560x1600@150% logical,
# 3440x1440 21:9, 3840x2160 4K@100%, plus a narrow/short viewport that
# exercises the Spotlight 90%-width branch and the bottom clamp.
SIZES = [
    (755, 480),     # narrow/short: Spotlight 90% width + bottom clamp
    (960, 540),     # 1920x1080 @200%
    (1024, 768),    # 4:3 XGA
    (1280, 720),    # 1080p @150% / 720p
    (1280, 800),    # 16:10 WXGA
    (1366, 768),    # common laptop
    (1440, 900),    # 16:10 WXGA+
    (1536, 864),    # 1920x1080 @125%
    (1600, 900),    # HD+
    (1707, 1067),   # 2560x1600 @150% logical (approx)
    (1920, 1080),   # FHD / 4K @200%
    (1920, 1200),   # 16:10 FHD+
    (2560, 1440),   # QHD / 4K @150%
    (2560, 1600),   # 16:10 QHD+
    (3440, 1440),   # 21:9 ultrawide
    (3840, 2160),   # 4K @100%
]
if os.environ.get('DISPLAY_SIZES'):
    SIZES = []
    for item in os.environ['DISPLAY_SIZES'].split(','):
        w, h = item.lower().split('x')
        SIZES.append((int(w), int(h)))

FAVORITES = [
    'org.gnome.Nautilus.desktop',
    'org.gnome.Calculator.desktop',
    'org.gnome.TextEditor.desktop',
    'org.gnome.clocks.desktop',
    'org.gnome.Loupe.desktop',
    'org.gnome.DiskUtility.desktop',
    'org.gnome.Settings.desktop',
    'org.gnome.Yelp.desktop',
]

PASS = []
FAIL = []


def check(cond, msg):
    if cond:
        PASS.append(msg)
        print('PASS:', msg)
    else:
        FAIL.append(msg)
        print('FAIL:', msg)


def call(conn, iface, path, dest, method, params=None, reply=None, timeout=5000):
    return conn.call_sync(dest, path, iface, method, params, reply,
                          Gio.DBusCallFlags.NONE, timeout, None)


def harness_call(conn, method, params=None, reply=None, timeout=5000):
    return call(conn, HARNESS, HPATH, HARNESS, method, params, reply, timeout)


def dump_ui(conn):
    ret = harness_call(conn, 'DumpUi', None, GLib.VariantType.new('(s)'))
    return ret.unpack()[0]


def layout_info(conn):
    ret = harness_call(conn, 'LayoutInfo', None, GLib.VariantType.new('(s)'))
    return json.loads(ret.unpack()[0])


def screenshot(conn, path):
    call(conn, 'org.gnome.Shell.Screenshot', '/org/gnome/Shell/Screenshot',
         'org.gnome.Shell.Screenshot', 'Screenshot',
         GLib.Variant('(bbs)', (False, False, path)),
         GLib.VariantType.new('(bs)'), timeout=20000)


NODE_RE = re.compile(
    r"^(?P<indent> *)(?P<cls>\S+) cls='(?P<style>[^']*)' name='(?P<name>[^']*)' "
    r"x=(?P<x>\S+) y=(?P<y>\S+) tx=(?P<tx>\S+) ty=(?P<ty>\S+) w=(?P<w>\S+) h=(?P<h>\S+) vis=(?P<vis>\w+)")


def parse_nodes(text):
    nodes = []
    stack = []
    for line in text.splitlines():
        m = NODE_RE.match(line)
        if not m:
            continue
        depth = len(m.group('indent')) // 2
        def num(s):
            try:
                v = float(s)
                return v if v == v else None
            except Exception:
                return None
        node = {
            'cls': m.group('cls'), 'style': m.group('style'),
            'name': m.group('name'), 'depth': depth,
            'x': num(m.group('x')), 'y': num(m.group('y')),
            'tx': num(m.group('tx')), 'ty': num(m.group('ty')),
            'w': num(m.group('w')), 'h': num(m.group('h')),
            'vis': m.group('vis') == 'true',
            'parent': None,
        }
        while stack and stack[-1]['depth'] >= depth:
            stack.pop()
        if stack:
            node['parent'] = stack[-1]
        nodes.append(node)
        stack.append(node)
    return nodes


def ancestor_with_style(node, token):
    p = node.get('parent')
    while p is not None:
        if token in p['style'] or token in p['cls']:
            return p
        p = p.get('parent')
    return None


def has_class(style, cls):
    return cls in (style or '').split()


def visible(node):
    return node and node['vis'] and node['tx'] is not None and node['ty'] is not None and node['w'] and node['h']


def start_shell(size, logpath):
    for suffix in ('', '.lock'):
        try:
            os.unlink(WAYLAND_SOCK + suffix)
        except FileNotFoundError:
            pass
    log = open(logpath, 'w')
    p = subprocess.Popen(
        ['gnome-shell', '--headless', '--wayland', '--no-x11',
         '--virtual-monitor', f'{size[0]}x{size[1]}'],
        stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    return p, log


def stop_process(p, sig=signal.SIGTERM, timeout=4):
    if p is None:
        return
    try:
        if p.poll() is None:
            os.killpg(os.getpgid(p.pid), sig)
            try:
                p.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                os.killpg(os.getpgid(p.pid), signal.SIGKILL)
                p.wait(timeout=2)
    except Exception:
        pass


def wait_for(pred, timeout, interval=0.1):
    end = time.time() + timeout
    while time.time() < end:
        try:
            if pred():
                return True
        except Exception:
            pass
        time.sleep(interval)
    return False


def desc_rect(node):
    return f"x={node['tx']:.0f} y={node['ty']:.0f} w={node['w']:.0f} h={node['h']:.0f}"


def main():
    os.makedirs(OUT, exist_ok=True)
    conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    # The Shell screenshot service only accepts MediaKeys/portal callers.
    name_id = Gio.bus_own_name_on_connection(
        conn, 'org.gnome.SettingsDaemon.MediaKeys',
        Gio.BusNameOwnerFlags.NONE, lambda *_: None, lambda *_: None)
    time.sleep(0.8)

    shell_settings = Gio.Settings(schema_id='org.gnome.shell')
    iface_settings = Gio.Settings(schema_id='org.gnome.desktop.interface')
    a11y_settings = Gio.Settings(schema_id='org.gnome.desktop.a11y.interface')
    shell_settings.set_strv('enabled-extensions', [
        TOPBAR, SPOT, MENU, GEST, LAMP, MOTION, HARNESS_UUID])
    shell_settings.set_strv('favorite-apps', FAVORITES)
    iface_settings.set_string('color-scheme', 'default')
    iface_settings.set_boolean('enable-animations', True)
    a11y_settings.set_string('reduced-motion', 'no-preference')

    results = {}
    coverage = {'width90': False, 'bottom_clamp': False}
    app_path = os.environ.get('DISPLAY_APP_PATH', os.path.join(ROOT, 'tests/window-controls/menubar-test-app.py'))
    for (mw, mh) in SIZES:
        label = f'{mw}x{mh}'
        print(f'== display {label} ==')
        r = {'size': [mw, mh]}
        shell = None
        app = None
        try:
            shell, log = start_shell((mw, mh), os.path.join(OUT, f'gs-{label}.log'))
            ok = wait_for(lambda: os.path.exists(WAYLAND_SOCK), 20)
            check(ok, f'{label}: GNOME Shell Wayland socket ready')
            if not ok:
                continue
            ok = wait_for(lambda: call(
                conn, 'org.freedesktop.DBus', '/org/freedesktop/DBus',
                'org.freedesktop.DBus', 'NameHasOwner',
                GLib.Variant('(s)', (HARNESS,)),
                GLib.VariantType.new('(b)')).unpack()[0], 25)
            check(ok, f'{label}: harness D-Bus ready')
            if not ok:
                continue
            time.sleep(2.2)

            li = layout_info(conn)
            r['layout'] = li
            mon = li.get('monitor') or {}
            wa = li.get('workArea') or {}
            check(mon.get('width') == mw and mon.get('height') == mh,
                  f'{label}: monitor logical size {mon.get("width")}x{mon.get("height")}')
            check(wa.get('width', 0) > 0 and wa.get('height', 0) > 0,
                  f'{label}: work area available {wa.get("width")}x{wa.get("height")} @({wa.get("x")},{wa.get("y")})')

            env = os.environ.copy()
            env['WAYLAND_DISPLAY'] = 'wayland-0'
            env['XDG_RUNTIME_DIR'] = RT
            app = subprocess.Popen([sys.executable, app_path], env=env,
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                   start_new_session=True)
            cap = min(APP_NAME_MAX_WIDTH,
                      max(APP_NAME_MIN_WIDTH,
                          math.floor(mw * APP_NAME_WIDTH_RATIO)))
            # Wait for the focused app's top-bar label, responsive truncation
            # (idle Pango layout), global-menu titles and clock to settle.
            deadline = time.time() + 12.0
            ui = ''
            nodes = []
            labels = []
            app_btn = None
            clock = None
            uniq_menu = []
            while time.time() < deadline:
                time.sleep(0.35)
                ui = dump_ui(conn)
                nodes = parse_nodes(ui)
                labels = [n for n in nodes if visible(n) and 'macos-top-bar-appname' in n['style']]
                app_btn = ancestor_with_style(labels[0], 'panel-button') if labels else None
                clock = None
                for n in nodes:
                    if visible(n) and 'clock-display' in n['style'] and 'panel-button' in n['style']:
                        clock = n
                        break
                if clock is None:
                    for n in nodes:
                        if visible(n) and n['cls'].startswith('DateMenuButton'):
                            clock = n
                            break
                menu_titles = []
                for n in nodes:
                    if visible(n) and 'macos-global-menu-title' in n['style']:
                        b = ancestor_with_style(n, 'panel-button')
                        if visible(b):
                            menu_titles.append(b)
                uniq_menu = []
                for b in menu_titles:
                    if not any(b is u or (b['tx'] == u['tx'] and b['ty'] == u['ty'] and b['w'] == u['w']) for u in uniq_menu):
                        uniq_menu.append(b)
                if (labels and abs(labels[0]['w'] - cap) <= 1 and
                        len(uniq_menu) >= 2 and visible(app_btn) and visible(clock)):
                    break
            if os.environ.get('DISPLAY_SAVE_UI'):
                with open(os.path.join(OUT, f'ui-{label}.txt'), 'w', encoding='utf-8') as f:
                    f.write(ui)
            check(bool(labels), f'{label}: top bar app name label visible')
            check(visible(app_btn), f'{label}: app name panel button visible '
                  + (desc_rect(app_btn) if visible(app_btn) else ''))
            check(visible(clock), f'{label}: clock button visible '
                  + (desc_rect(clock) if visible(clock) else ''))
            check(len(uniq_menu) >= 2,
                  f'{label}: global menu titles visible in top bar ({len(uniq_menu)})')
            check(visible(app_btn) and app_btn['h'] == 28,
                  f'{label}: top bar height 28px (app button h={app_btn["h"] if visible(app_btn) else None})')

            if visible(clock):
                ccenter = clock['tx'] + clock['w'] / 2
                mid = mon.get('x', 0) + mw / 2
                check(abs(ccenter - mid) <= 2.0,
                      f'{label}: clock centered (clock center={ccenter:.1f}, screen mid={mid:.1f})')
                left = []
                if visible(app_btn):
                    left.append(('app', app_btn))
                for i, b in enumerate(uniq_menu):
                    left.append((f'menu{i}', b))
                if left:
                    right_edge = max(b['tx'] + b['w'] for _, b in left)
                    check(right_edge <= clock['tx'] - 2,
                          f'{label}: left group ({len(left)} items) clears clock '
                          f'(right={right_edge:.0f}, clock left={clock["tx"]:.0f})')
                # Responsive app-name cap: clamp(96, 16vw, 240), label respects it.
                if labels:
                    lw = labels[0]['w']
                    # The wrapper launches the app under a deliberately long
                    # filename so the responsive cap is exercised on every size.
                    check(abs(lw - cap) <= 1,
                          f'{label}: long app name truncated to responsive cap {cap}px (got {lw:.0f})')
                # Right-side status area should not overlap the clock.
                right_buttons = [n for n in nodes if visible(n) and
                                 'panel-button' in n['style'] and
                                 n is not clock and n is not app_btn and
                                 n not in uniq_menu and
                                 n['tx'] > clock['tx'] + clock['w'] / 2]
                if right_buttons:
                    first = min(right_buttons, key=lambda n: n['tx'])
                    check(first['tx'] >= clock['tx'] + clock['w'] + 2,
                          f'{label}: right status area clears clock (status left={first["tx"]:.0f})')

            # Open Spotlight; favorites produce the maximum 7 suggestion rows.
            harness_call(conn, 'KeyCombo', GLib.Variant('(i)', (47,)), None)
            time.sleep(1.3)
            ui2 = dump_ui(conn)
            nodes2 = parse_nodes(ui2)
            cont = None
            for n in nodes2:
                if visible(n) and 'macos-spotlight-container' in n['style']:
                    cont = n
                    break
            check(visible(cont), f'{label}: Spotlight card visible '
                  + (desc_rect(cont) if visible(cont) else ''))
            rows = [n for n in nodes2 if visible(n) and has_class(n['style'], 'macos-spotlight-row')]
            r['rows'] = len(rows)
            check(len(rows) == SPOTLIGHT_MAX_ROWS,
                  f'{label}: Spotlight shows {SPOTLIGHT_MAX_ROWS} suggestion rows for max-height case ({len(rows)})')
            if visible(cont):
                r['spotlight'] = {'x': cont['tx'], 'y': cont['ty'], 'w': cont['w'], 'h': cont['h']}
                width90 = math.floor(wa['width'] * SPOTLIGHT_WIDTH_RATIO)
                exp_w = min(SPOTLIGHT_MAX_WIDTH, width90)
                if width90 < SPOTLIGHT_MAX_WIDTH:
                    coverage['width90'] = True
                check(abs(cont['w'] - exp_w) <= 1,
                      f'{label}: Spotlight width = min({SPOTLIGHT_MAX_WIDTH}, '
                      f'90% workarea)={exp_w} (got {cont["w"]:.0f})')
                exp_x = mon.get('x', 0) + math.floor((mw - exp_w) / 2)
                check(abs(cont['tx'] - exp_x) <= 1,
                      f'{label}: Spotlight horizontally centered (x={cont["tx"]:.0f}, expect {exp_x})')
                pref_top = wa['y'] + math.floor(
                    (wa['height'] * SPOTLIGHT_TOP_RATIO) / GRID) * GRID
                max_top = math.floor(
                    (wa['y'] + wa['height'] - cont['h'] -
                     SPOTLIGHT_BOTTOM_MARGIN) / GRID) * GRID
                exp_y = max(wa['y'], min(pref_top, max_top))
                if max_top < pref_top:
                    coverage['bottom_clamp'] = True
                check(abs(cont['ty'] - exp_y) <= 1,
                      f'{label}: Spotlight top = 20% workarea clamped/4px ({cont["ty"]:.0f}, expect {exp_y}, preferred {pref_top})')
                bottom = cont['ty'] + cont['h']
                wa_bottom = wa['y'] + wa['height']
                check(cont['ty'] >= wa['y'] and bottom <= wa_bottom,
                      f'{label}: Spotlight card inside work area (top={cont["ty"]:.0f}, bottom={bottom:.0f}, workarea y={wa["y"]}..{wa_bottom})')
                check(bottom <= wa_bottom - SPOTLIGHT_BOTTOM_MARGIN + 1,
                      f'{label}: Spotlight bottom safety margin >={SPOTLIGHT_BOTTOM_MARGIN}px (bottom={bottom:.0f}, wa_bottom={wa_bottom})')
                # screenshot evidence
                shot = os.path.join(OUT, f'display-{label}.png')
                try:
                    screenshot(conn, shot)
                    r['screenshot'] = shot
                except Exception as e:
                    print('WARN: screenshot failed', label, e)
            harness_call(conn, 'TapKey', GLib.Variant('(i)', (65307,)), None)
            time.sleep(0.35)
        finally:
            stop_process(app)
            stop_process(shell)
            time.sleep(0.4)
            for suffix in ('', '.lock'):
                try:
                    os.unlink(WAYLAND_SOCK + suffix)
                except FileNotFoundError:
                    pass
        results[label] = r

    if not os.environ.get('DISPLAY_SIZES'):
        check(coverage['width90'],
              'default matrix covers Spotlight 90% width branch')
        check(coverage['bottom_clamp'],
              'default matrix covers Spotlight bottom clamp')

    Gio.bus_unown_name(name_id)
    with open(os.path.join(OUT, 'display-verify.json'), 'w', encoding='utf-8') as f:
        json.dump({'sizes': SIZES, 'favorites': FAVORITES,
                   'passes': PASS, 'fails': FAIL, 'results': results},
                  f, indent=1, ensure_ascii=False)
    print(f'DISPLAY COMPAT SUMMARY: {len(PASS)} passed, {len(FAIL)} failed')
    print('DISPLAY COMPAT VERIFY: ' + ('ALL PASS' if not FAIL else 'FAILURES'))
    return 0 if not FAIL else 1


if __name__ == '__main__':
    sys.exit(main())
