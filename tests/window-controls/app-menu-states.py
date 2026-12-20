#!/usr/bin/env python3
"""Phased checks for FEAT-2026-12-20-003 / ADR-0007 (AC-4, AC-5, AC-6).

Runs inside a disposable headless GNOME Shell 50 session started by
tests/window-controls/verify-app-menu-states.sh.

Phases:
  lifecycle : AT-SPI accessible names/roles for the app menu, menu-open
              window close (stale item check), disable/enable extension rollback
  theme     : open the app menu, verify popup geometry fits the screen and save
              a screenshot (used for dark / high-contrast / 2x text scaling)
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
import gi
gi.require_version('Gio', '2.0')
from gi.repository import Gio, GLib

HARNESS = 'org.macosui.Harness'
HPATH = '/org/macosui/Harness'
TOPBAR_UUID = 'macos-top-bar@macos-ui.local'


class HarnessError(RuntimeError):
    pass

_lang = (os.environ.get('LANGUAGE') or os.environ.get('LANG') or '')
ZH = any(part.startswith('zh') for part in _lang.split(':'))
def T(en, zh):
    return zh if ZH else en

NEW_WINDOW = T('New Window', '新建窗口')
WINDOWS = T('Windows', '窗口')
MINIMIZE = T('Minimize', '最小化')
MAXIMIZE = T('Maximize', '最大化')
RESTORE = T('Restore', '还原')
CLOSE_WINDOW = T('Close Window', '关闭窗口')
NO_ACTIVE = T('No active window', '没有活动窗口')
def quit_label(app):
    return T(f'Quit {app}', f'退出 {app}')


class Checker:
    def __init__(self):
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.passed = 0
        self.failed = 0

    def call(self, method, params=None):
        try:
            reply = self.bus.call_sync(HARNESS, HPATH, HARNESS, method, params,
                                       None, Gio.DBusCallFlags.NONE, 8000, None)
        except GLib.Error as e:
            raise HarnessError(f'{method} call failed: {e}')
        return reply.unpack()

    def ok(self, cond, label):
        if cond:
            self.passed += 1
            print(f'PASS: {label}')
        else:
            self.failed += 1
            print(f'FAIL: {label}')

    def ui(self):
        raw = self.call('DumpUi')[0]
        if not isinstance(raw, str) or raw.startswith('error:'):
            raise HarnessError(f'DumpUi returned error: {raw!r}')
        return raw

    def parse_json(self, method, raw):
        if not isinstance(raw, str) or raw.startswith('error:'):
            raise HarnessError(f'{method} returned error: {raw!r}')
        try:
            data = json.loads(raw)
        except ValueError as e:
            raise HarnessError(f'{method} returned invalid JSON: {raw!r} ({e})')
        if not isinstance(data, dict):
            raise HarnessError(f'{method} is not an object: {raw!r}')
        if 'error' in data:
            raise HarnessError(f'{method} returned error: {data["error"]!r}')
        return data

    def call_json(self, method, params=None):
        return self.parse_json(method, self.call(method, params)[0])

    def visible_texts(self):
        """Texts of actors whose own and ancestor visibility is true."""
        out = set()
        stack = []  # (depth, visible)
        for line in self.ui().splitlines():
            indent = len(line) - len(line.lstrip(' '))
            depth = indent // 2
            while stack and stack[-1][0] >= depth:
                stack.pop()
            parent_visible = all(vis for _, vis in stack)
            m_vis = re.search(r'\bvis=(true|false)\b', line)
            own_visible = bool(m_vis and m_vis.group(1) == 'true')
            visible = parent_visible and own_visible
            stack.append((depth, visible))
            if (not visible or 'tx=NaN' in line or 'ty=NaN' in line or
                    "text='" not in line):
                continue
            m = re.search(r"text='([^']*)'", line)
            if m:
                out.add(m.group(1))
        return out

    def wait_visible(self, predicate, timeout=3.0):
        end = time.time() + timeout
        vis = set()
        while True:
            vis = self.visible_texts()
            if predicate(vis):
                return vis, True
            if time.time() >= end:
                return vis, False
            time.sleep(0.2)

    def find_center(self, needle):
        for line in self.ui().splitlines():
            if needle in line and 'vis=true' in line and 'tx=NaN' not in line:
                m = re.search(r'tx=(-?\d+) ty=(-?\d+) w=(\d+) h=(\d+)', line)
                if m:
                    tx, ty, w, h = map(int, m.groups())
                    if w > 0 and h > 0:
                        return (tx + w // 2, ty + h // 2)
        return None

    def click(self, pos):
        self.call('MovePointer', GLib.Variant('(ii)', (int(pos[0]), int(pos[1]))))
        time.sleep(0.15)
        self.call('Press', GLib.Variant('(u)', (1,)))
        time.sleep(0.08)
        self.call('Release', GLib.Variant('(u)', (1,)))
        time.sleep(0.6)

    def focus_info(self):
        raw = self.call('FocusInfo')[0]
        if raw == 'no-window':
            return {'appName': None}
        info = self.parse_json('FocusInfo', raw)
        if 'appName' not in info:
            raise HarnessError(f'FocusInfo missing appName: {raw!r}')
        return info

    def theme_state(self):
        iface = Gio.Settings(schema_id='org.gnome.desktop.interface')
        a11y = Gio.Settings(schema_id='org.gnome.desktop.a11y.interface')
        return {
            'colorScheme': iface.get_string('color-scheme'),
            'highContrast': a11y.get_boolean('high-contrast'),
            'textScaling': iface.get_double('text-scaling-factor'),
        }

    def wait_focus(self, timeout=12):
        end = time.time() + timeout
        while time.time() < end:
            info = self.focus_info()
            if info.get('appName'):
                return info
            time.sleep(0.5)
        return {}

    def open_menu(self):
        pos = self.find_center("cls='macos-top-bar-appname'")
        if pos is None:
            return False
        self.click(pos)
        return True

    def menu_labels(self, app_name):
        return (NEW_WINDOW, WINDOWS, MINIMIZE, MAXIMIZE, RESTORE, CLOSE_WINDOW,
                quit_label(app_name), NO_ACTIVE)

    def popup_geometry(self):
        for line in self.ui().splitlines():
            if 'BoxPointer' in line and 'macos-top-bar-appmenu' in line:
                m = re.search(r'tx=(-?\d+) ty=(-?\d+) w=(\d+) h=(\d+)', line)
                if m:
                    return tuple(map(int, m.groups()))
        return None


def atspi_menu_items():
    """Return (menu_names, items) from the gnome-shell AT-SPI tree.

    items: dict name -> role for accessible nodes with menu-related roles.
    """
    gi.require_version('Atspi', '2.0')
    from gi.repository import Atspi
    desktop = Atspi.get_desktop(0)
    menu_names = set()
    items = {}
    roles = ('menu', 'menu item', 'check menu item', 'radio menu item',
             'separator', 'label')

    def walk(obj, depth=0):
        if depth > 12:
            return
        try:
            role = obj.get_role_name()
            name = obj.get_name() or ''
            count = obj.get_child_count()
        except Exception:
            return
        if role == 'menu' and name:
            menu_names.add(name)
        if role in roles and name and role != 'label':
            items.setdefault(name, role)
        for i in range(min(count, 160)):
            try:
                walk(obj.get_child_at_index(i), depth + 1)
            except Exception:
                pass

    for i in range(desktop.get_child_count()):
        app = desktop.get_child_at_index(i)
        try:
            if app.get_name() == 'gnome-shell':
                walk(app)
        except Exception:
            pass
    return menu_names, items


def phase_theme(chk, args):
    focus = chk.wait_focus()
    app_name = focus.get('appName') or ''
    chk.ok(app_name != '', f'focused app reported ({app_name})')
    opened = chk.open_menu()
    chk.ok(opened, 'app name menu opened')
    vis, visible_ok = chk.wait_visible(
        lambda v: NEW_WINDOW in v and quit_label(app_name) in v and
        (MAXIMIZE in v or RESTORE in v) and MINIMIZE in v and
        CLOSE_WINDOW in v, timeout=3.0)
    chk.ok(visible_ok, 'all app menu actions are visible')
    geom = chk.popup_geometry()
    print('popup geometry:', geom)
    sw, sh = args.screen
    if geom:
        tx, ty, w, h = geom
        chk.ok(tx >= 0 and ty >= 0 and tx + w <= sw and ty + h <= sh and w > 0 and h > 0,
               f'app menu popup fits inside the {sw}x{sh} screen')
    else:
        chk.ok(False, 'app menu popup geometry is available')
    shot_name = os.path.basename(args.screenshot or '')
    theme = chk.theme_state()
    print('theme state:', theme)
    if 'high-contrast' in shot_name:
        chk.ok(theme['highContrast'] is True,
               f'high-contrast theme is active (high-contrast={theme["highContrast"]})')
    elif 'dark' in shot_name:
        chk.ok('dark' in (theme['colorScheme'] or ''),
               f'dark color scheme is active (color-scheme={theme["colorScheme"]!r})')
    elif '2x' in shot_name:
        chk.ok(abs(theme['textScaling'] - 2.0) < 0.01,
               f'2x text scaling is active ({theme["textScaling"]})')
        if geom:
            chk.ok(geom[2] >= 400 and geom[3] >= 230,
                   f'2x popup geometry reflects text scaling (w={geom[2]}, h={geom[3]})')
    else:
        chk.ok(False, f'known theme phase for screenshot {shot_name!r}')
    shot = os.path.join(args.out, args.screenshot)
    subprocess.run([sys.executable,
                    os.path.join(args.root, 'tests/window-controls/shell-screenshot.py'),
                    shot], check=True, timeout=30)
    chk.ok(os.path.isfile(shot) and os.path.getsize(shot) > 0,
           f'screenshot saved ({args.screenshot})')


def phase_lifecycle(chk, args):
    focus = chk.wait_focus()
    app_name = focus.get('appName') or ''
    chk.ok(app_name != '', f'focused app reported ({app_name})')
    opened = chk.open_menu()
    chk.ok(opened, 'app name menu opened')

    # --- AC-5: AT-SPI accessible names / roles ---
    try:
        menu_names, items = atspi_menu_items()
        print('AT-SPI menus:', sorted(menu_names)[:10])
        print('AT-SPI items:', {k: v for k, v in items.items()
                                if k in (NEW_WINDOW, MINIMIZE, MAXIMIZE, RESTORE,
                                         CLOSE_WINDOW, quit_label(app_name), app_name)})
        chk.ok(app_name in menu_names,
               'app name button is exposed in AT-SPI as a menu named <app>')
        for label in (NEW_WINDOW, MINIMIZE, CLOSE_WINDOW, quit_label(app_name)):
            chk.ok(items.get(label) == 'menu item',
                   f'AT-SPI exposes menu item with name: {label}')
        chk.ok(items.get(MAXIMIZE) == 'menu item' or items.get(RESTORE) == 'menu item',
               'AT-SPI exposes Maximize/Restore as a named menu item')
    except Exception as e:
        chk.ok(False, f'AT-SPI accessibility tree readable ({e})')

    # --- AC-4: window closes while the menu is open ---
    chk.call('CloseFocus')
    time.sleep(1.5)
    end = time.time() + 4
    while time.time() < end and chk.focus_info().get('appName'):
        time.sleep(0.4)
    vis = chk.visible_texts()
    labels = chk.menu_labels(app_name)
    stale = [v for v in vis if v in (quit_label(app_name), NEW_WINDOW, MINIMIZE,
                                     MAXIMIZE, RESTORE, CLOSE_WINDOW)]
    print('visible after external window close:', sorted(v for v in vis if v in labels))
    chk.ok(not stale,
           'menu open while the focused window closes has no stale action items')
    chk.ok(NO_ACTIVE in vis or not chk.popup_geometry(),
           'menu rebuilds to No active window or closes cleanly')

    # --- AC-6: disable / re-enable the extension ---
    disabled = chk.call('DisableExtension', GLib.Variant('(s)', (TOPBAR_UUID,)))[0]
    time.sleep(1.0)
    panel = chk.call_json('PanelInfo')
    print('panel after disable:', panel)
    chk.ok(bool(disabled), 'extension disable call returned true')
    chk.ok(not panel.get('appNameIndicatorOnScreen') and
           'macos-top-bar-appname' not in chk.ui(),
           'disabling macos-top-bar removes the app name button')
    chk.ok(panel.get('activitiesPresent') and panel.get('activitiesVisible'),
           'disabling macos-top-bar restores the Activities button')

    enabled = chk.call('EnableExtension', GLib.Variant('(s)', (TOPBAR_UUID,)))[0]
    time.sleep(1.5)
    panel = chk.call_json('PanelInfo')
    print('panel after re-enable:', panel)
    chk.ok(bool(enabled) and panel.get('appNameIndicatorPresent') and
           panel.get('appNameIndicatorVisible'),
           're-enabling macos-top-bar restores the app name button')
    chk.ok(panel.get('activitiesPresent') and not panel.get('activitiesVisible'),
           're-enabling macos-top-bar hides the Activities button again')


def phase_extra(chk, args):
    focus = chk.wait_focus()
    app_name = focus.get('appName') or ''
    chk.ok(app_name != '', f'focused app reported ({app_name})')
    chk.ok(chk.open_menu(), 'app name menu opened')
    vis = chk.visible_texts()
    chk.ok(NEW_WINDOW in vis, 'New Window item is visible')
    pos = chk.find_center(f"text='{NEW_WINDOW}'")
    if pos is not None:
        chk.click(pos)
        time.sleep(2.0)
    chk.ok(chk.open_menu(), 'app name menu opened with two windows')
    pos = chk.find_center(f"text='{WINDOWS}'")
    chk.ok(pos is not None, 'Windows submenu item is visible')
    if pos is not None:
        chk.click(pos)
        time.sleep(0.8)
    vis = chk.visible_texts()
    action_labels = set(chk.menu_labels(app_name)) | {
        app_name, 'File', 'Edit', 'View',
    }
    try:
        fixture_names = [n for n in os.listdir(os.environ.get('HOME', '.'))
                         if n.endswith('.txt')]
    except OSError:
        fixture_names = []
    titles = [
        t for t in vis
        if t and t not in action_labels and t != quit_label(app_name)
        and not t.startswith('Quit ') and not t.startswith('退出 ')
        and (app_name in t or any(n in t for n in fixture_names))
    ]
    print('submenu window labels:', titles[:5])
    chk.ok(len(titles) >= 2, 'two window entries are visible inside the submenu')
    geom = chk.popup_geometry()
    sw, sh = args.screen
    ok_geom = bool(geom) and geom[0] >= 0 and geom[1] >= 0 and \
        geom[0] + geom[2] <= sw and geom[1] + geom[3] <= sh
    chk.ok(ok_geom, 'submenu popup stays inside the screen')
    shot = os.path.join(args.out, args.screenshot + '-submenu.png')
    subprocess.run([sys.executable,
                    os.path.join(args.root, 'tests/window-controls/shell-screenshot.py'),
                    shot], check=True, timeout=30)
    chk.ok(os.path.isfile(shot) and os.path.getsize(shot) > 0,
           f'submenu screenshot saved ({args.screenshot}-submenu.png)')
    for _ in range(3):
        chk.call('TapKey', GLib.Variant('(i)', (0xff1b,)))
        time.sleep(0.3)

    # Quit the app so the desktop has no focused window -> disabled empty state
    chk.ok(chk.open_menu(), 'app name menu opened before Quit')
    pos = chk.find_center(f"text='{quit_label(app_name)}'")
    chk.ok(pos is not None, 'Quit item is clickable')
    if pos is not None:
        chk.click(pos)
        time.sleep(2.5)
    end = time.time() + 5
    while time.time() < end and chk.focus_info().get('appName'):
        time.sleep(0.4)
    chk.ok(not chk.focus_info().get('appName'), 'app quit leaves no focused window')
    chk.ok(chk.open_menu(), 'app name menu opened on the desktop')
    vis = chk.visible_texts()
    chk.ok(NO_ACTIVE in vis, 'disabled No active window item is visible')
    shot = os.path.join(args.out, args.screenshot + '-empty.png')
    subprocess.run([sys.executable,
                    os.path.join(args.root, 'tests/window-controls/shell-screenshot.py'),
                    shot], check=True, timeout=30)
    chk.ok(os.path.isfile(shot) and os.path.getsize(shot) > 0,
           f'empty-state screenshot saved ({args.screenshot}-empty.png)')
    chk.call('TapKey', GLib.Variant('(i)', (0xff1b,)))
    time.sleep(0.3)


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--phase', choices=['lifecycle', 'theme', 'extra'], required=True)
    p.add_argument('--root', default='/home/lyobin/macos-ui-work')
    p.add_argument('--out', default='/home/lyobin/macos-ui-work/out-host')
    p.add_argument('--screenshot', default='')
    p.add_argument('--screen', default='1280x800')
    args = p.parse_args()
    args.screen = tuple(int(x) for x in args.screen.split('x'))

    chk = Checker()
    try:
        if args.phase == 'lifecycle':
            phase_lifecycle(chk, args)
        elif args.phase == 'extra':
            phase_extra(chk, args)
        else:
            phase_theme(chk, args)
    except HarnessError as e:
        chk.ok(False, f'harness error: {e}')
    print(f'SUMMARY: {chk.passed} passed, {chk.failed} failed')
    return 0 if chk.failed == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
