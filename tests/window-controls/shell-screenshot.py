#!/usr/bin/env python3
"""Take a screenshot of the GNOME Shell stage from inside a headless/disposable
GNOME Shell 50 session (visual-evidence helper for FEAT-2026-12-18-001).

Usage: shell-screenshot.py OUT.png

GNOME 50's org.gnome.Shell.Screenshot D-Bus service only accepts callers whose
bus name is one of:
  - org.gnome.SettingsDaemon.MediaKeys
  - org.freedesktop.impl.portal.desktop.gnome
(see js/ui/screenshot.js DBusSenderChecker in gnome-shell 50.1), unless the
shell runs in unsafe_mode. Inside our private `dbus-run-session` test bus
there is no real media-keys daemon, so this helper temporarily owns the
`org.gnome.SettingsDaemon.MediaKeys` name on that private bus, takes the
screenshot, and exits. It is a test-harness helper only; it is not installed
by any package.
"""
import os
import sys
import time

import gi
gi.require_version('Gio', '2.0')
from gi.repository import Gio, GLib


MEDIA_KEYS = 'org.gnome.SettingsDaemon.MediaKeys'
SCREENSHOT_DEST = 'org.gnome.Shell.Screenshot'
SCREENSHOT_PATH = '/org/gnome/Shell/Screenshot'
SCREENSHOT_IFACE = 'org.gnome.Shell.Screenshot'


def name_has_owner(conn, name):
    try:
        res = conn.call_sync(
            'org.freedesktop.DBus', '/org/freedesktop/DBus',
            'org.freedesktop.DBus', 'NameHasOwner',
            GLib.Variant('(s)', (name,)),
            GLib.VariantType.new('(b)'), Gio.DBusCallFlags.NONE, 3000, None)
        return bool(res.unpack()[0])
    except GLib.Error:
        return False


def main():
    if len(sys.argv) != 2:
        print('Usage: shell-screenshot.py OUT.png', file=sys.stderr)
        return 2
    out = os.path.abspath(sys.argv[1])
    os.makedirs(os.path.dirname(out) or '.', exist_ok=True)

    conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    owned = {'acquired': False, 'lost': False}

    def on_acquired(*_args):
        owned['acquired'] = True

    def on_lost(*_args):
        owned['lost'] = True

    name_id = Gio.bus_own_name_on_connection(
        conn, MEDIA_KEYS, Gio.BusNameOwnerFlags.NONE,
        on_acquired, on_lost)
    try:
        # Wait until the MediaKeys name is actually owned (by us or another
        # session service), pumping the main context so callbacks run.
        ctx = GLib.MainContext.default()
        deadline = time.monotonic() + 3.0
        got_name = False
        while time.monotonic() < deadline:
            while ctx.pending():
                ctx.iteration(False)
            if owned['acquired'] or name_has_owner(conn, MEDIA_KEYS):
                got_name = True
                break
            if owned['lost'] and not name_has_owner(conn, MEDIA_KEYS):
                break
            time.sleep(0.05)
        if not got_name:
            print(f'Failed to acquire or observe {MEDIA_KEYS} on the session bus',
                  file=sys.stderr)
            return 1
        # Give Shell's name watcher a moment to observe the owner.
        time.sleep(0.8)

        # Check that the Screenshot service and its interface are available.
        try:
            xml_res = conn.call_sync(
                SCREENSHOT_DEST, SCREENSHOT_PATH,
                'org.freedesktop.DBus.Introspectable', 'Introspect',
                None, GLib.VariantType.new('(s)'),
                Gio.DBusCallFlags.NONE, 5000, None)
            xml = xml_res.unpack()[0]
        except GLib.Error as e:
            print(f'Screenshot interface unavailable: {e}', file=sys.stderr)
            return 1
        if (f'interface name="{SCREENSHOT_IFACE}"' not in xml or
                'method name="Screenshot"' not in xml):
            print('Screenshot interface is missing the expected Screenshot method',
                  file=sys.stderr)
            return 1

        params = GLib.Variant('(bbs)', (False, False, out))
        try:
            ret = conn.call_sync(
                SCREENSHOT_DEST, SCREENSHOT_PATH, SCREENSHOT_IFACE,
                'Screenshot', params, GLib.VariantType.new('(bs)'),
                Gio.DBusCallFlags.NONE, 20000, None)
            ok, filename = ret.unpack()
        except GLib.Error as e:
            print(f'Screenshot call failed: {e}', file=sys.stderr)
            return 1
    finally:
        Gio.bus_unown_name(name_id)

    file_deadline = time.monotonic() + 2.0
    while time.monotonic() < file_deadline:
        if os.path.isfile(out) and os.path.getsize(out) > 0:
            break
        time.sleep(0.05)
    if not ok or not (os.path.isfile(out) and os.path.getsize(out) > 0):
        print(f'Screenshot returned ok={ok} filename={filename!r}; '
              f'expected non-empty {out!r}', file=sys.stderr)
        return 1
    print(out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
