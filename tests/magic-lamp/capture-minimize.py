#!/usr/bin/env python3
"""Capture a mid-animation frame of the macOS minimize effects on a headless
Shell session (test-harness helper for FEAT-2026-12-18-008).

Usage: capture-minimize.py --action minimize|unminimize --delay-ms 120 --out OUT.png

Owns org.gnome.SettingsDaemon.MediaKeys on the session bus (required by
org.gnome.Shell.Screenshot in GNOME Shell 50), triggers the harness action,
waits --delay-ms, then requests a screenshot synchronously.
"""
import argparse
import os
import sys
import time

import gi
gi.require_version('Gio', '2.0')
from gi.repository import Gio, GLib

HARNESS_NAME = 'org.macosui.Harness'
HARNESS_PATH = '/org/macosui/Harness'
METHODS = {
    'minimize': 'MinimizeFocus',
    'unminimize': 'UnminimizeLast',
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--action', choices=sorted(METHODS), required=True)
    parser.add_argument('--delay-ms', type=int, default=120)
    parser.add_argument('--out', required=True)
    args = parser.parse_args()

    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out) or '.', exist_ok=True)
    conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)

    name_id = Gio.bus_own_name_on_connection(
        conn, 'org.gnome.SettingsDaemon.MediaKeys',
        Gio.BusNameOwnerFlags.NONE, lambda *_: None, lambda *_: None)
    # Let Shell's screenshot sender checker observe the new owner.
    time.sleep(0.8)

    try:
        conn.call_sync(
            HARNESS_NAME, HARNESS_PATH, f'org.macosui.Harness',
            METHODS[args.action], None, None,
            Gio.DBusCallFlags.NONE, 2000, None)
    except GLib.Error as e:
        print(f'failed to call harness {METHODS[args.action]}: {e}', file=sys.stderr)
        Gio.bus_unown_name(name_id)
        return 1

    time.sleep(args.delay_ms / 1000.0)
    try:
        ret = conn.call_sync(
            'org.gnome.Shell.Screenshot', '/org/gnome/Shell/Screenshot',
            'org.gnome.Shell.Screenshot', 'Screenshot',
            GLib.Variant('(bbs)', (False, False, out)),
            GLib.VariantType.new('(bs)'),
            Gio.DBusCallFlags.NONE, 20000, None)
        ok, filename = ret.unpack()
    except GLib.Error as e:
        print(f'screenshot failed: {e}', file=sys.stderr)
        Gio.bus_unown_name(name_id)
        return 1
    Gio.bus_unown_name(name_id)
    if not ok or not os.path.exists(out):
        print(f'screenshot returned ok={ok} filename={filename!r}', file=sys.stderr)
        return 1
    print(out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
