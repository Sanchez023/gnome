#!/usr/bin/env python3
"""Window maximized on startup, used to exercise Ubuntu Dock intellihide evidence."""
import gi

gi.require_version('Gtk', '4.0')
from gi.repository import GLib, Gtk


def main():
    app = Gtk.Application(application_id='local.macosui.maxcheck')

    def activate(a):
        win = Gtk.ApplicationWindow(application=a, title='Maximized Window')
        win.set_default_size(1000, 700)
        win.maximize()
        win.set_child(Gtk.Label(label='Maximized window covering the bottom edge'))
        win.present()
        GLib.timeout_add_seconds(60, a.quit)

    app.connect('activate', activate)
    return app.run(None)


if __name__ == '__main__':
    raise SystemExit(main())
