#!/usr/bin/env python3
"""Verify that user-facing top-bar/Spotlight strings follow the system
language (FEAT-2026-12-20-005). Runs inside a private D-Bus session started
by verify-localization.sh with LANG/LANGUAGE set to en_US or zh_CN."""
import gettext
import json
import os
import re
import subprocess
import sys
import time

import gi
gi.require_version('Gio', '2.0')
from gi.repository import Gio, GLib

TAG = sys.argv[1]
OUT = sys.argv[2]
HARNESS = 'org.macosui.Harness'
HPATH = '/org/macosui/Harness'
RT = os.environ.get('XDG_RUNTIME_DIR')
WAYLAND_SOCK = os.path.join(RT, 'wayland-0')

ZH = TAG == 'zh'
EXPECT = {
    'desktop': '桌面' if ZH else 'Desktop',
    'hint': '搜索应用、设置和计算器…' if ZH else 'Search apps, settings and calculator…',
    'suggestions': '建议' if ZH else 'Suggestions',
    'no_results': '无匹配结果' if ZH else 'No results',
    'no_active': '没有活动窗口' if ZH else 'No active window',
}
CATALOGS = {
    'macos-top-bar@macos-ui.local': {
        'Desktop': '桌面',
        'No active window': '没有活动窗口',
        'New Window': '新建窗口',
        'Windows': '窗口',
        'Minimize': '最小化',
        'Maximize': '最大化',
        'Restore': '还原',
        'Close Window': '关闭窗口',
        'Quit %s': '退出 %s',
    },
    'macos-spotlight@macos-ui.local': {
        'Search apps, settings and calculator…': '搜索应用、设置和计算器…',
        'Suggestions': '建议',
        'Searching…': '搜索中…',
        'No results': '无匹配结果',
        'No suggestions': '无可用建议',
    },
}
PASS = []
FAIL = []


def check(cond, msg):
    if cond:
        PASS.append(msg)
        print('PASS:', msg)
    else:
        FAIL.append(msg)
        print('FAIL:', msg)


def extension_dir(uuid):
    home = os.path.expanduser('~')
    xdg_data = os.environ.get('XDG_DATA_HOME') or os.path.join(
        home, '.local', 'share')
    candidates = [os.path.join(xdg_data, 'gnome-shell', 'extensions', uuid)]
    data_dirs = os.environ.get('XDG_DATA_DIRS', '').split(':')
    for base in data_dirs + ['/usr/local/share', '/usr/share']:
        if base:
            candidates.append(os.path.join(base, 'gnome-shell', 'extensions', uuid))
    for path in candidates:
        if os.path.isdir(path):
            return path
    return None


CJK_RE = re.compile(r'[\u4e00-\u9fff]')


def check_source_strings():
    root = os.environ.get('REPO_ROOT')
    if not root:
        check(False, f'{TAG}: REPO_ROOT available for source string audit')
        return
    ext_root = os.path.join(root, 'packaging', 'macos-ui-shell', 'src', 'extensions')
    try:
        uuids = sorted(d for d in os.listdir(ext_root)
                       if d.endswith('@macos-ui.local'))
    except OSError as e:
        check(False, f'{TAG}: source extension directory readable ({e})')
        return
    for uuid in uuids:
        path = os.path.join(ext_root, uuid, 'extension.js')
        try:
            with open(path, encoding='utf-8') as f:
                src = f.read()
        except OSError as e:
            check(False, f'{TAG}: {uuid} extension.js readable ({e})')
            continue
        check(not CJK_RE.search(src),
              f'{TAG}: {uuid} source has no hardcoded Chinese')


def check_catalogs():
    for uuid, entries in CATALOGS.items():
        ext = extension_dir(uuid)
        check(ext is not None,
              f'{TAG}: extension {uuid} installed for catalog verification')
        if ext is None:
            continue
        mo_path = os.path.join(
            ext, 'locale', 'zh_CN', 'LC_MESSAGES', uuid + '.mo')
        try:
            with open(mo_path, 'rb') as f:
                trans = gettext.GNUTranslations(f)
        except Exception as e:
            check(False, f'{TAG}: {uuid} zh_CN catalog loads ({e})')
            continue
        check(True, f'{TAG}: {uuid} zh_CN catalog loads')
        for msgid, expected in entries.items():
            got = trans.gettext(msgid)
            check(got == expected,
                  f'{TAG}: catalog {uuid} {msgid!r} -> {expected!r} '
                  f'(got {got!r})')


def visible_texts_from_ui(raw):
    out = set()
    stack = []  # (depth, visible)
    for line in raw.splitlines():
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


def visible_has_text(ui, expected):
    return expected in visible_texts_from_ui(ui)


def find_center(ui, cls):
    for line in ui.splitlines():
        if f"cls='{cls}'" not in line or 'vis=true' not in line:
            continue
        if 'tx=NaN' in line or 'ty=NaN' in line:
            continue
        m = re.search(r'tx=(-?\d+) ty=(-?\d+) w=(\d+) h=(\d+)', line)
        if m:
            tx, ty, w, h = map(int, m.groups())
            if w > 0 and h > 0:
                return (tx + w // 2, ty + h // 2)
    return None


def main():
    os.makedirs(OUT, exist_ok=True)
    check_source_strings()
    check_catalogs()
    conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    settings = Gio.Settings(schema_id='org.gnome.shell')
    settings.set_strv('enabled-extensions', [
        'macos-top-bar@macos-ui.local',
        'macos-spotlight@macos-ui.local',
        'macos-ui-pointer@harness.local',
    ])
    settings.set_strv('favorite-apps', [
        'org.gnome.Nautilus.desktop',
        'org.gnome.Calculator.desktop',
        'org.gnome.TextEditor.desktop',
    ])
    Gio.Settings(schema_id='org.gnome.desktop.interface').set_string('color-scheme', 'default')

    log = open(os.path.join(OUT, f'gs-localization-{TAG}.log'), 'w')
    shell = subprocess.Popen(
        ['gnome-shell', '--headless', '--wayland', '--no-x11', '--virtual-monitor', '1280x800'],
        stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        deadline = time.time() + 25
        while time.time() < deadline and not os.path.exists(WAYLAND_SOCK):
            time.sleep(0.2)
        check(os.path.exists(WAYLAND_SOCK), f'{TAG}: GNOME Shell Wayland socket ready')
        ready = False
        while time.time() < deadline:
            try:
                conn.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus',
                               'org.freedesktop.DBus', 'NameHasOwner',
                               GLib.Variant('(s)', (HARNESS,)),
                               GLib.VariantType.new('(b)'), Gio.DBusCallFlags.NONE,
                               1000, None)
                ready = True
                break
            except Exception:
                time.sleep(0.2)
        check(ready, f'{TAG}: harness D-Bus ready')
        if not ready:
            return 1
        time.sleep(1.8)

        def call(method, params=None, reply=None):
            return conn.call_sync(HARNESS, HPATH, HARNESS, method, params, reply,
                                  Gio.DBusCallFlags.NONE, 5000, None)

        def dump():
            return call('DumpUi', None, GLib.VariantType.new('(s)')).unpack()[0]

        def wait_text(pred, timeout=6.0):
            end = time.time() + timeout
            text = ''
            while time.time() < end:
                text = dump()
                if pred(text):
                    return text, True
                time.sleep(0.25)
            return text, False

        def line_text(ui, cls):
            for line in ui.splitlines():
                if (f"cls='{cls}'" in line and 'vis=true' in line and
                        'tx=NaN' not in line and 'ty=NaN' not in line):
                    m = re.search(r"text='([^']*)'", line)
                    if m:
                        return m.group(1)
            return None

        # 1. Top bar desktop label follows system language.
        ui, ok = wait_text(lambda u: line_text(u, 'macos-top-bar-appname') == EXPECT['desktop'])
        try:
            with open(os.path.join(OUT, f'ui-localization-{TAG}.txt'), 'w', encoding='utf-8') as f:
                f.write(ui)
        except Exception:
            pass
        check(ok, f'{TAG}: top bar desktop label is {EXPECT["desktop"]!r} '
                  f'(got {line_text(ui, "macos-top-bar-appname")!r})')

        # 2. Spotlight hint/placeholder and Suggestions heading.
        call('KeyCombo', GLib.Variant('(i)', (47,)), None)
        time.sleep(1.2)
        ui = dump()
        try:
            with open(os.path.join(OUT, f'ui-localization-{TAG}-spotlight.txt'), 'w', encoding='utf-8') as f:
                f.write(ui)
        except Exception:
            pass
        m_hint = re.search(r"cls='macos-spotlight-entry'[^\n]*hint='([^']*)'", ui)
        hint = m_hint.group(1) if m_hint else None
        check(hint == EXPECT['hint'], f'{TAG}: Spotlight hint text is {EXPECT["hint"]!r} (got {hint!r})')
        heading = line_text(ui, 'macos-spotlight-section-title')
        check(heading == EXPECT['suggestions'],
              f'{TAG}: Spotlight section heading is {EXPECT["suggestions"]!r} (got {heading!r})')
        # en must not leak Chinese; zh must contain Chinese.
        if ZH:
            check('搜索应用' in ui and '建议' in ui, f'{TAG}: Spotlight uses Chinese UI strings')
        else:
            check(not re.search(r'[\u4e00-\u9fff]', ui),
                  f'{TAG}: English UI contains no Chinese characters')
        # evidence screenshot
        shot = os.path.join(OUT, f'localization-{TAG}-spotlight.png')
        try:
            subprocess.run([sys.executable,
                            os.path.join(os.environ['REPO_ROOT'], 'tests/window-controls/shell-screenshot.py'),
                            shot], check=True, timeout=25,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception as e:
            print('WARN screenshot', e)

        # 3. No-result status follows system language.
        call('TypeText', GLib.Variant('(s)', ('zzzzzz',)), None)
        ui, ok = wait_text(lambda u: line_text(u, 'macos-spotlight-status') == EXPECT['no_results'], timeout=8.0)
        status = line_text(ui, 'macos-spotlight-status')
        check(ok, f'{TAG}: Spotlight no-result status is {EXPECT["no_results"]!r} (got {status!r})')
        call('TapKey', GLib.Variant('(i)', (65307,)), None)
        time.sleep(0.4)

        # 4. Top-bar app menu empty state follows system language.
        ui = dump()
        pos = find_center(ui, 'macos-top-bar-appname')
        if pos is None:
            check(False, f'{TAG}: top bar app name button is clickable')
        else:
            call('MovePointer', GLib.Variant('(ii)', (int(pos[0]), int(pos[1]))))
            time.sleep(0.15)
            call('Press', GLib.Variant('(u)', (1,)))
            time.sleep(0.08)
            call('Release', GLib.Variant('(u)', (1,)))
            ui_menu, ok_menu = wait_text(
                lambda u: visible_has_text(u, EXPECT['no_active']), timeout=4.0)
            check(ok_menu,
                  f'{TAG}: app menu shows {EXPECT["no_active"]!r} on the desktop')
            call('TapKey', GLib.Variant('(i)', (65307,)), None)
            time.sleep(0.3)
    finally:
        try:
            os.killpg(os.getpgid(shell.pid), 15)
        except Exception:
            pass
        try:
            shell.wait(timeout=4)
        except Exception:
            try:
                os.killpg(os.getpgid(shell.pid), 9)
            except Exception:
                pass
        log.close()
    print(f'LOCALIZATION {TAG}: {len(PASS)} passed, {len(FAIL)} failed')
    return 0 if not FAIL else 1


if __name__ == '__main__':
    sys.exit(main())
