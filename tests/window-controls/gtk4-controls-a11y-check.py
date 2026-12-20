#!/usr/bin/env python3
"""Inspect a real GTK 4.22 libadwaita window's widget tree for window-control
focusability and accessibility metadata (FEAT-2026-12-18-001 AC-4 evidence).

Prints the widget tree and validates the window-control contract:
  - Gtk.WindowControls buttons are not keyboard-focusable (can_focus False)
  - each control exposes the accessible button role
  - the controls use the stock symbolic window-close/minimize/maximize icons
Exits non-zero if any assertion fails.
"""
import sys

import gi

gi.require_version('Gtk', '4.0')
from gi.repository import Gtk, GLib

WIDGETS = []
PASSES = []
FAILS = []


def check(ok, msg):
    if ok:
        PASSES.append(msg)
        print('PASS:', msg, flush=True)
    else:
        FAILS.append(msg)
        print('FAIL:', msg, flush=True)


def describe(w, depth=0, parent_cls=None):
    info = {'depth': depth, 'cls': type(w).__name__}
    if parent_cls is not None:
        info['parent_cls'] = parent_cls
    try:
        info['can_focus'] = w.get_can_focus()
    except Exception:
        pass
    try:
        info['focusable'] = w.get_focusable()
    except Exception:
        pass
    try:
        role = w.get_accessible_role()
        info['role'] = getattr(role, 'value_nick', str(role))
    except Exception:
        pass
    for meth in ('get_accessible_name',):
        fn = getattr(w, meth, None)
        if fn is not None:
            try:
                info['accessible_name'] = fn()
            except Exception:
                pass
    try:
        if isinstance(w, Gtk.Label):
            info['text'] = w.get_text()
        if isinstance(w, Gtk.Image):
            info['icon_name'] = w.get_icon_name()
    except Exception:
        pass
    WIDGETS.append(info)
    print(repr(info), flush=True)
    child = w.get_first_child()
    while child is not None:
        describe(child, depth + 1, info['cls'])
        child = child.get_next_sibling()


def validate_tree():
    check(bool(WIDGETS), 'widget tree captured')
    window = [w for w in WIDGETS if w['cls'] == 'ApplicationWindow']
    check(bool(window) and window[0].get('role') == 'window',
          "ApplicationWindow exposes role 'window'")
    controls = [w for w in WIDGETS if w['cls'] == 'WindowControls']
    check(bool(controls), 'Gtk.WindowControls present in HeaderBar tree')

    buttons = [w for w in WIDGETS
               if w['cls'] == 'Button' and w.get('parent_cls') == 'WindowControls']
    check(len(buttons) == 3,
          f'three window-control buttons present (got {len(buttons)})')
    if buttons:
        check(all(w.get('can_focus') is False for w in buttons),
              f'window-control buttons are not focusable (can_focus '
              f'{[w.get("can_focus") for w in buttons]})')
        check(all(w.get('role') == 'button' for w in buttons),
              f'window-control buttons expose button role '
              f'({[w.get("role") for w in buttons]})')

    icons = {w.get('icon_name') for w in WIDGETS if w.get('icon_name')}
    for icon in ('window-close-symbolic', 'window-minimize-symbolic',
                 'window-maximize-symbolic'):
        check(icon in icons, f'window-control icon is symbolic: {icon}')


def main():
    app = Gtk.Application(application_id='local.macosui.gtk4check')

    def on_activate(a):
        win = Gtk.ApplicationWindow(application=a, title='GTK4 Controls Check')
        win.set_default_size(420, 220)
        hb = Gtk.HeaderBar()
        hb.set_title_widget(Gtk.Label(label='title'))
        win.set_titlebar(hb)
        win.set_child(Gtk.Label(label='body'))
        win.present()

        def after_realize():
            print('=== widget tree ===', flush=True)
            describe(win)
            print('=== end ===', flush=True)
            validate_tree()
            print(f'GTK4 A11Y CHECK: {len(PASSES)} passed, {len(FAILS)} failed',
                  flush=True)
            a.quit()
            return False

        GLib.timeout_add(1500, after_realize)

    app.connect('activate', on_activate)
    app.run(None)
    if not WIDGETS:
        check(False, 'widget tree captured')
        print(f'GTK4 A11Y CHECK: {len(PASSES)} passed, {len(FAILS)} failed',
              flush=True)
    return 0 if not FAILS else 1


if __name__ == '__main__':
    raise SystemExit(main())
