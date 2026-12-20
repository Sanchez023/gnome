#!/usr/bin/env python3
"""Minimal GTK3 application with a real app menubar/actions exported on D-Bus
(org.gtk.Menus / org.gtk.Actions) for testing FEAT-2026-12-18-007."""
import gi

gi.require_version('Gtk', '3.0')
from gi.repository import Gio, GLib, Gtk

APP_ID = 'local.macosui.MenuTest'


def main():
    app = Gtk.Application(application_id=APP_ID, flags=Gio.ApplicationFlags.FLAGS_NONE)

    def on_startup(a):
        def make_action(action_name):
            def on_activate(_action, _param):
                try:
                    with open('/tmp/menubar-test-actions.log', 'a') as f:
                        f.write(action_name + '\n')
                except Exception:
                    pass
            return on_activate

        for name in ('new', 'open', 'save', 'save-as', 'copy', 'paste',
                     'zoom-in', 'zoom-out', 'about', 'sub'):
            action = Gio.SimpleAction.new(name, None)
            action.connect('activate', make_action(name))
            a.add_action(action)

        menubar = Gio.Menu()
        file_menu = Gio.Menu()
        file_menu.append('New', 'app.new')
        file_menu.append('Open', 'app.open')
        section = Gio.Menu()
        section.append('Save', 'app.save')
        section.append('Save As…', 'app.save-as')
        file_menu.append_section(None, section)
        menubar.append_submenu('File', file_menu)

        edit_menu = Gio.Menu()
        edit_menu.append('Copy', 'app.copy')
        edit_menu.append('Paste', 'app.paste')
        menubar.append_submenu('Edit', edit_menu)

        view_menu = Gio.Menu()
        view_menu.append('Zoom In', 'app.zoom-in')
        view_menu.append('Zoom Out', 'app.zoom-out')
        more = Gio.Menu()
        more.append('Sub Item', 'app.sub')
        view_menu.append_submenu('More', more)
        menubar.append_submenu('View', view_menu)

        a._menubar = menubar
        app_menu = Gio.Menu()
        app_menu.append('About', 'app.about')
        a._app_menu = app_menu

    def on_activate(a):
        a.set_menubar(a._menubar)
        a.set_app_menu(a._app_menu)
        win = Gtk.ApplicationWindow(application=a, title='Menu Test')
        win.set_default_size(560, 320)
        hb = Gtk.HeaderBar(show_close_button=True)
        hb.set_title('Menu Test')
        hb.set_subtitle('GTK3 org.gtk.Menus export')
        win.set_titlebar(hb)
        win.add(Gtk.Label(label='GTK3 application with exported menubar'))
        win.show_all()
        GLib.timeout_add_seconds(90, a.quit)

    app.connect('startup', on_startup)
    app.connect('activate', on_activate)
    return app.run(None)


if __name__ == '__main__':
    raise SystemExit(main())
