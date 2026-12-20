#!/usr/bin/env python3
"""Minimal GTK3 CSD window with a HeaderBar, used only for toolkit evidence capture."""
import argparse

import gi

gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, GLib


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--width', type=int, default=420)
    parser.add_argument('--height', type=int, default=240)
    parser.add_argument('--title', default='GTK3 CSD Test')
    args = parser.parse_args()

    win = Gtk.Window(title=args.title)
    win.set_default_size(args.width, args.height)
    hb = Gtk.HeaderBar(show_close_button=True)
    hb.set_title(args.title)
    hb.set_subtitle('headerbar window controls')
    win.set_titlebar(hb)
    label = Gtk.Label(label='GTK3 client-side decorated window (Wayland)')
    win.add(label)
    win.connect('destroy', Gtk.main_quit)
    win.show_all()
    # Safety: auto-quit after 45 seconds so headless harness never hangs.
    GLib.timeout_add_seconds(45, Gtk.main_quit)
    Gtk.main()


if __name__ == '__main__':
    main()
