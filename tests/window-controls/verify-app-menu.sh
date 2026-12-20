#!/bin/bash
# Headless GNOME Shell 50.1 verification for FEAT-2026-12-20-003 / ADR-0007:
# the focused application name in the top bar opens an application menu with
# real app/window actions (new window, window list, maximize/restore, close,
# quit, ...) built from public Shell/Mutter APIs, with no synthetic File/Edit
# menus. Also checks the global menu (FEAT-2026-12-18-007) still shows real
# exported menus for a GTK3 app that exports org.gtk.Menus.
#
# Target: Ubuntu 26.04 LTS, GNOME Shell 50.1, gnome-text-editor, python3-gi,
# gdbus. Run as a normal user (not root); uses a private runtime dir and
# leaves no state outside WORK.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK="${WORK:-$ROOT}"
TESTHOME="${TESTHOME:-$WORK/appmenu-home}"
CONF="$TESTHOME/.config"
EXT="$TESTHOME/.local/share/gnome-shell/extensions"
TOPBAR="$EXT/macos-top-bar@macos-ui.local"
GLOBALMENU="$EXT/macos-global-menu@macos-ui.local"
HARNESS="$EXT/macos-ui-pointer@harness.local"
RUNTIME="$TESTHOME/run"
OUT="${OUT:-$WORK/out-host}"
mkdir -p "$OUT" "$TOPBAR" "$GLOBALMENU" "$HARNESS" "$CONF/gtk-4.0" "$TESTHOME/.local/share" "$TESTHOME/.cache" "$RUNTIME"
chmod 700 "$RUNTIME"
cp "$ROOT/tests/window-controls/harness-extension/"* "$HARNESS/"
cp "$ROOT/packaging/macos-ui-shell/src/extensions/macos-top-bar@macos-ui.local/"* "$TOPBAR/"
cp "$ROOT/packaging/macos-ui-shell/src/extensions/macos-global-menu@macos-ui.local/"* "$GLOBALMENU/"
# Compile the zh_CN catalog into the user extension's locale/ (FEAT-2026-12-20-005).
if command -v msgfmt >/dev/null 2>&1; then
  LOCDIR="$TOPBAR/locale/zh_CN/LC_MESSAGES"
  mkdir -p "$LOCDIR"
  msgfmt --check -o "$LOCDIR/macos-top-bar@macos-ui.local.mo" \
    "$ROOT/packaging/macos-ui-shell/src/locale/zh_CN/LC_MESSAGES/macos-top-bar@macos-ui.local.po"
fi
export ROOT OUT HOME="$TESTHOME" XDG_CONFIG_HOME="$CONF"
export XDG_CACHE_HOME="$TESTHOME/.cache" XDG_DATA_HOME="$TESTHOME/.local/share"
export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
rm -f "$XDG_RUNTIME_DIR/wayland-0" "$XDG_RUNTIME_DIR/wayland-0.lock" \
  "$XDG_RUNTIME_DIR/gnome-shell-disable-extensions"

timeout 240 dbus-run-session -- bash -s <<'INNER' > "$OUT/app-menu-verify.log" 2>&1
set -u
gsettings set org.gnome.shell enabled-extensions "['macos-ui-pointer@harness.local', 'macos-top-bar@macos-ui.local', 'macos-global-menu@macos-ui.local']"
gsettings set org.gnome.shell disabled-extensions "[]"
gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 >"$HOME/gs-appmenu.log" 2>&1 &
GSPID=$!
for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.5; done
export WAYLAND_DISPLAY=wayland-0
sleep 5
for i in $(seq 1 40); do
  gdbus introspect --session --dest org.macosui.Harness --object-path /org/macosui/Harness >/dev/null 2>&1 && break
  sleep 0.5
done
printf 'hello\n' > "$HOME/appmenu.txt"
gnome-text-editor "$HOME/appmenu.txt" >"$HOME/editor.log" 2>&1 &
APP=$!
sleep 7

python3 - <<'PY'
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
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
# UI strings follow the process/system language via gettext (FEAT-2026-12-20-005).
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

class HarnessError(RuntimeError):
    pass


PASS = 0
FAIL = 0


def _excepthook(exc_type, exc, tb):
    if issubclass(exc_type, HarnessError):
        global FAIL
        FAIL += 1
        print(f'FAIL: harness error: {exc}')
        print(f'SUMMARY: {PASS} passed, {FAIL} failed')
        return
    sys.__excepthook__(exc_type, exc, tb)


sys.excepthook = _excepthook


def call(method, params=None):
    try:
        reply = bus.call_sync(HARNESS, HPATH, HARNESS, method,
                              params, None, Gio.DBusCallFlags.NONE, 8000, None)
    except GLib.Error as e:
        raise HarnessError(f'{method} call failed: {e}')
    return reply.unpack()


def ok(cond, label):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f'PASS: {label}')
    else:
        FAIL += 1
        print(f'FAIL: {label}')


def ui():
    raw = call('DumpUi')[0]
    if not isinstance(raw, str) or raw.startswith('error:'):
        raise HarnessError(f'DumpUi returned error: {raw!r}')
    return raw


def visible_texts_from_ui(raw):
    """Texts of actors with own and ancestor visibility true."""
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


def ui_texts():
    return visible_texts_from_ui(ui())


def find_center(needle):
    """Return (x, y) center of the first visible DumpUi line containing needle."""
    for line in ui().splitlines():
        if needle in line and 'vis=true' in line and 'tx=NaN' not in line:
            m = re.search(r'tx=(-?\d+) ty=(-?\d+) w=(\d+) h=(\d+)', line)
            if m:
                tx, ty, w, h = map(int, m.groups())
                if w > 0 and h > 0:
                    return (tx + w // 2, ty + h // 2)
    return None


def click(pos):
    call('MovePointer', GLib.Variant('(ii)', (int(pos[0]), int(pos[1]))))
    time.sleep(0.15)
    call('Press', GLib.Variant('(u)', (1,)))
    time.sleep(0.08)
    call('Release', GLib.Variant('(u)', (1,)))
    time.sleep(0.6)


def focus_info():
    raw = call('FocusInfo')[0]
    if raw == 'no-window':
        return {'appName': None}
    if not isinstance(raw, str) or raw.startswith('error:'):
        raise HarnessError(f'FocusInfo returned error: {raw!r}')
    try:
        info = json.loads(raw)
    except ValueError as e:
        raise HarnessError(f'FocusInfo returned invalid JSON: {raw!r} ({e})')
    if not isinstance(info, dict) or 'appName' not in info:
        raise HarnessError(f'FocusInfo missing appName: {raw!r}')
    if 'error' in info:
        raise HarnessError(f'FocusInfo returned error: {info["error"]!r}')
    return info


def window_state():
    raw = call('WindowState')[0]
    try:
        data = json.loads(raw)
    except ValueError as e:
        raise HarnessError(f'WindowState returned invalid JSON: {raw!r} ({e})')
    if not isinstance(data, dict):
        raise HarnessError(f'WindowState is not an object: {raw!r}')
    if 'error' in data:
        raise HarnessError(f'WindowState returned error: {data["error"]!r}')
    return data


def open_app_menu():
    pos = find_center("cls='macos-top-bar-appname'")
    ok(pos is not None, 'top bar app name indicator is present')
    if pos is None:
        return False
    click(pos)
    return True


def press_escape(times=1):
    for _ in range(times):
        # Escape keysym
        call('TapKey', GLib.Variant('(i)', (0xff1b,)))
        time.sleep(0.4)


def tap_key(keyval, wait=0.45):
    call('TapKey', GLib.Variant('(i)', (keyval,)))
    time.sleep(wait)


def key_down(keyval):
    call('KeyDown', GLib.Variant('(i)', (keyval,)))
    time.sleep(0.1)


def key_up(keyval):
    call('KeyUp', GLib.Variant('(i)', (keyval,)))
    time.sleep(0.1)


def focus_actor():
    raw = call('FocusActor')[0]
    if raw == 'none':
        return {}
    if not isinstance(raw, str) or raw.startswith('error:'):
        raise HarnessError(f'FocusActor returned error: {raw!r}')
    try:
        actor = json.loads(raw)
    except ValueError as e:
        raise HarnessError(f'FocusActor returned invalid JSON: {raw!r} ({e})')
    if not isinstance(actor, dict):
        raise HarnessError(f'FocusActor is not an object: {raw!r}')
    if 'error' in actor:
        raise HarnessError(f'FocusActor returned error: {actor["error"]!r}')
    return actor


def focus_top_bar_keyboard():
    # GNOME Shell 50 keyboard entry to the panel: Ctrl+Alt+Tab pops up the
    # focus-group switcher (Top Bar is the initially selected item); Enter
    # activates the group and focuses the first panel button (the app name).
    # Park the pointer away from the menu area so hover does not pre-select an
    # item when the menu opens via keyboard.
    call('MovePointer', GLib.Variant('(ii)', (640, 720)))
    time.sleep(0.2)
    key_down(0xffe3)  # Control_L
    key_down(0xffe9)  # Alt_L
    tap_key(0xff09, 0.2)  # Tab
    time.sleep(0.2)
    tap_key(0xff0d, 0.5)  # Return selects the highlighted Top Bar group
    key_up(0xffe9)
    key_up(0xffe3)
    time.sleep(0.5)


# --- 1. focused app is a libadwaita app without exported menubar ---
focus = focus_info()
app_name = focus.get('appName') or ''
ok(app_name != '', f'focused app reported ({app_name})')

# --- 2. clicking the app name opens the app actions menu ---
opened = open_app_menu()
texts = ui_texts()
print('menu texts:', sorted(t for t in texts if t in (
    NEW_WINDOW, WINDOWS, MINIMIZE, MAXIMIZE, RESTORE, CLOSE_WINDOW,
    quit_label(app_name), NO_ACTIVE, 'File', 'Edit', 'View')))
ok(opened and quit_label(app_name) in texts, 'menu shows Quit <app>')
ok(MINIMIZE in texts, 'menu shows Minimize')
ok(MAXIMIZE in texts or RESTORE in texts, 'menu shows Maximize/Restore')
ok(CLOSE_WINDOW in texts, 'menu shows Close Window')
ok('File' not in texts and 'Edit' not in texts,
   'no synthetic File/Edit menus for a non-exporting app')

# visual evidence: menu open (light theme)
try:
    shot = os.path.join(os.environ['OUT'], 'app-menu-open.png')
    subprocess.run([sys.executable,
                    os.path.join(os.environ['ROOT'], 'tests/window-controls/shell-screenshot.py'),
                    shot], check=True, timeout=30)
    ok(os.path.getsize(shot) > 0, 'screenshot of the open app menu captured')
except Exception as e:
    ok(False, f'screenshot of the open app menu captured ({e})')
press_escape()

# --- 3. Maximize -> Restore through the menu (real window state change) ---
open_app_menu()
pos = find_center(f"text='{MAXIMIZE}'")
ok(pos is not None, 'Maximize item is clickable')
if pos is not None:
    click(pos)
    time.sleep(1.2)
    ok(window_state().get('maximized') is True, 'clicking Maximize maximizes the window')
    open_app_menu()
    texts = ui_texts()
    ok(RESTORE in texts, 'menu rebuilds on open and shows Restore for maximized window')
    pos = find_center(f"text='{RESTORE}'")
    if pos is None:
        ok(False, 'Restore item is clickable')
    else:
        click(pos)
        time.sleep(1.2)
        ok(window_state().get('maximized') is False,
           'clicking Restore unmaximizes the window')

# --- 4. New Window creates a second window; Window submenu appears ---
open_app_menu()
pos = find_center(f"text='{NEW_WINDOW}'")
ok(pos is not None, 'New Window item is clickable')
if pos is not None:
    click(pos)
    time.sleep(2.5)
    open_app_menu()
    texts = ui_texts()
    ok(WINDOWS in texts, 'Windows submenu appears once the app has >1 window')
    # open the Windows submenu and switch to the other window
    win_before = window_state().get('windowId')
    sub_pos = find_center(f"text='{WINDOWS}'")
    if sub_pos is not None:
        click(sub_pos)
        time.sleep(0.8)
        # Window-list labels are "<title> - <app>" (localized) and expand
        # inline; exclude root/action items such as "Quit <app>" so a failed
        # lookup can never click Quit by mistake.
        excluded = {
            app_name, quit_label(app_name), NEW_WINDOW, WINDOWS, MINIMIZE,
            MAXIMIZE, RESTORE, CLOSE_WINDOW, NO_ACTIVE, 'File', 'Edit', 'View',
        }
        candidates = []
        current_ui = ui()
        visible_now = visible_texts_from_ui(current_ui)
        try:
            fixture_names = [n for n in os.listdir(os.environ.get('HOME', '.'))
                             if n.endswith('.txt')]
        except OSError:
            fixture_names = []
        for line in current_ui.splitlines():
            if 'tx=NaN' in line or 'vis=true' not in line or "text='" not in line:
                continue
            m_text = re.search(r"text='([^']*)'", line)
            m_pos = re.search(r'tx=(-?\d+) ty=(-?\d+) w=(\d+) h=(\d+)', line)
            if not m_text or not m_pos:
                continue
            text = m_text.group(1)
            if text not in visible_now:
                continue
            if text in excluded or text.startswith('Quit ') or text.startswith('退出 '):
                continue
            if app_name not in text and not any(n in text for n in fixture_names):
                continue
            tx, ty, w, h = map(int, m_pos.groups())
            if w > 0 and h > 0:
                candidates.append((tx + w // 2, ty + h // 2))
        print('window submenu item centers:', candidates)
        switched = False
        for target in candidates:
            click(target)
            time.sleep(1.0)
            if window_state().get('windowId') != win_before:
                switched = True
                break
            open_app_menu()
            sub_again = find_center(f"text='{WINDOWS}'")
            if sub_again is None:
                break
            click(sub_again)
            time.sleep(0.8)
        ok(switched, 'clicking a window list entry switches to that window')
    else:
        ok(False, 'Windows submenu item is clickable')
    press_escape()

    # --- 4b. Minimize moves focus to the app's other window ---
    open_app_menu()
    pos = find_center(f"text='{MINIMIZE}'")
    ok(pos is not None, 'Minimize item is clickable')
    if pos is not None:
        win_before_min = window_state().get('windowId')
        click(pos)
        time.sleep(1.5)
        win_after_min = window_state().get('windowId')
        print('window ids around minimize:', win_before_min, win_after_min)
        ok(win_after_min != win_before_min,
           'clicking Minimize minimizes the focused window (focus moves to the other window)')

        # --- 4c. Keyboard-only flow (AC-3) ---
        focus_top_bar_keyboard()
        actor = focus_actor()
        ok(actor.get('cls') == 'panel-button' and actor.get('aname') == app_name,
           'Ctrl+Alt+Tab -> Top Bar focuses the app name button and keeps the app context')
        tap_key(0xff0d, 0.7)
        actor = focus_actor()
        texts = ui_texts()
        print('KBD after Return:', actor, 'items:', sorted(t for t in texts if t in (
            NEW_WINDOW, WINDOWS, MINIMIZE, MAXIMIZE, RESTORE, CLOSE_WINDOW,
            quit_label(app_name), NO_ACTIVE)))
        ok(str(actor.get('cls', '')).startswith('popup-menu-boxpointer') and
           NEW_WINDOW in texts and quit_label(app_name) in texts,
           'Return on the focused app name opens the app menu')
        tap_key(0xff54, 0.35)  # Down
        ok((focus_actor().get('label') or '') == NEW_WINDOW,
           'Down focuses the first menu item (New Window)')
        tap_key(0xff54, 0.35)  # Down
        ok((focus_actor().get('label') or '') == WINDOWS,
           'Down moves focus to the Windows submenu item')
        try:
            kbd_shot = os.path.join(os.environ['OUT'], 'app-menu-keyboard-focus.png')
            subprocess.run([sys.executable,
                            os.path.join(os.environ['ROOT'], 'tests/window-controls/shell-screenshot.py'),
                            kbd_shot], check=True, timeout=30)
            ok(os.path.getsize(kbd_shot) > 0,
               'screenshot of the keyboard-focused menu item captured')
        except Exception as e:
            ok(False, f'screenshot of the keyboard-focused menu item captured ({e})')
        tap_key(0xff53, 0.5)  # Right opens submenu
        sub_actor = focus_actor()
        ok(str(sub_actor.get('cls', '')).startswith('popup-menu-item') and
           sub_actor.get('label') not in (None, NEW_WINDOW, WINDOWS),
           'Right opens the Windows submenu and focuses a window entry')
        tap_key(0xff51, 0.5)  # Left back to root item
        ok((focus_actor().get('label') or '') == WINDOWS,
           'Left returns from the submenu to the Windows item')
        tap_key(0xff52, 0.35)  # Up
        ok((focus_actor().get('label') or '') == NEW_WINDOW,
           'Up moves focus back to New Window')
        tap_key(0xff1b, 0.5)  # Esc closes menu -> app name button
        ok(focus_actor().get('cls') == 'panel-button',
           'Esc closes the app menu and returns focus to the app name button')
        tap_key(0xff1b, 0.5)  # native panel Esc -> back to window
        ok(not focus_actor().get('cls'),
           'Esc again returns focus from the top bar to the window')
        # Keyboard activation: open menu, navigate to Maximize, press Enter.
        focus_top_bar_keyboard()
        tap_key(0xff0d, 0.7)       # open
        tap_key(0xff54, 0.35)      # New Window
        tap_key(0xff54, 0.35)      # Windows
        tap_key(0xff54, 0.35)      # Minimize
        tap_key(0xff54, 0.35)      # Maximize / Restore
        maximize_label = focus_actor().get('label') or ''
        ok(maximize_label in (MAXIMIZE, RESTORE),
           'Down moves focus to the Maximize/Restore item')
        expect_maximized = maximize_label == MAXIMIZE
        tap_key(0xff0d, 1.0)       # Enter activates
        time.sleep(0.8)
        # Activating a window action leaves key focus on the panel button
        # (window input focus was unset by keyboard navigation); Esc returns
        # focus to the window so the real state can be observed.
        tap_key(0xff1b, 0.6)
        time.sleep(0.4)
        ok(window_state().get('maximized') == expect_maximized,
           'Enter activates the focused menu item with the real window effect')
else:
    press_escape()

# --- 5. Quit <app> really quits the app (all its windows close) ---
open_app_menu()
pos = find_center(f"text='{quit_label(app_name)}'")
ok(pos is not None, 'Quit item is clickable')
if pos is not None:
    click(pos)
    time.sleep(2.5)
    pid = subprocess.run(['pgrep', '-f', 'gnome-text-editor.*appmenu.txt'],
                         capture_output=True)
    ok(pid.returncode != 0, 'clicking Quit exits the application process')
    focus_after = {}
    for _ in range(10):
        focus_after = focus_info()
        if not focus_after.get('appName'):
            break
        time.sleep(0.5)
    ok(not focus_after.get('appName'),
       'no focused window remains after Quit')
    # --- 6. No focused window -> disabled "没有活动窗口" item ---
    open_app_menu()
    texts = ui_texts()
    ok(NO_ACTIVE in texts, 'no focused window shows disabled No active window item')
    press_escape()

# --- 7. Regression: global menu still shows exported GTK3 menubar ---
menu_app = subprocess.Popen(
    [sys.executable, os.path.join(os.environ['ROOT'], 'tests/window-controls/menubar-test-app.py')],
    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    menu_focus = {}
    for _ in range(20):
        time.sleep(0.5)
        menu_focus = focus_info()
        if menu_focus.get('appName'):
            break
    menu_name = menu_focus.get('appName') or ''
    ok(menu_name != '', f'GTK3 menu test app focused ({menu_name})')
    time.sleep(1.5)
    texts = ui_texts()
    ok({'File', 'Edit', 'View'} <= texts,
       'global menu still shows real exported File/Edit/View titles')
    open_app_menu()
    texts = ui_texts()
    ok(quit_label(menu_name) in texts and 'File' in texts,
       'app menu and global menu titles coexist for an exporting app')
    press_escape()
finally:
    menu_app.terminate()
    try:
        menu_app.wait(timeout=3)
    except Exception:
        menu_app.kill()

print(f'SUMMARY: {PASS} passed, {FAIL} failed')
sys.exit(0 if FAIL == 0 else 1)
PY
RC=$?
echo "verify-app-menu exit=$RC"
kill "$APP" 2>/dev/null
kill "$GSPID" 2>/dev/null
wait 2>/dev/null
exit "$RC"
INNER
RC=$?
cat "$OUT/app-menu-verify.log"
exit "$RC"
