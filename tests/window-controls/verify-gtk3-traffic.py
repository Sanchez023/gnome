#!/usr/bin/env python3
"""Headless visual verification of GTK3 CSD traffic-light traffic CSS.

Runs inside a disposable GNOME Shell 50 Wayland session (started by
capture-gtk3-states.sh) with the test-only pointer harness enabled. Captures
light rest/hover/active, dark rest, and backdrop states and checks pixel colors,
dot geometry and glyph appearance. Requires Pillow (python3-pil).
"""
import json
import math
import os
import subprocess
import sys
import time

import gi
gi.require_version('Gio', '2.0')
from gi.repository import Gio, GLib

from PIL import Image

APP = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'gtk3-csd-app.py')
HARNESS = 'org.macosui.Harness'
HPATH = '/org/macosui/Harness'

REST = {
    'close': (0xFF, 0x5F, 0x57),
    'minimize': (0xFE, 0xBC, 0x2E),
    'maximize': (0x28, 0xC8, 0x40),
}
HOVER = {
    'close': (0xF2, 0x52, 0x4A),
    'minimize': (0xF0, 0xAA, 0x1B),
    'maximize': (0x22, 0xB3, 0x37),
}
ACTIVE = {
    'close': (0xD9, 0x41, 0x38),
    'minimize': (0xD4, 0x92, 0x10),
    'maximize': (0x1B, 0x9A, 0x2E),
}
# 55% fill over the light Yaru headerbar background (~#EBEBEB), used for the
# backdrop-window dimming assertion.
BACKDROP = {
    'close': tuple(round(0.55 * c + 0.45 * 0xEB) for c in REST['close']),
    'minimize': tuple(round(0.55 * c + 0.45 * 0xEB) for c in REST['minimize']),
    'maximize': tuple(round(0.55 * c + 0.45 * 0xEB) for c in REST['maximize']),
}

FAILS = []
PASSES = []


def check(ok, msg):
    if ok:
        PASSES.append(msg)
        print('PASS:', msg)
    else:
        FAILS.append(msg)
        print('FAIL:', msg)


def dist(a, b):
    return math.sqrt(sum((x - y) ** 2 for x, y in zip(a, b)))


class Orchestrator:
    def __init__(self, outdir):
        self.outdir = outdir
        os.makedirs(outdir, exist_ok=True)
        self.conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.name_id = Gio.bus_own_name_on_connection(
            self.conn, 'org.gnome.SettingsDaemon.MediaKeys',
            Gio.BusNameOwnerFlags.NONE, lambda *_: None, lambda *_: None)
        # Give Shell's screenshot sender checker time to observe the owner.
        time.sleep(0.8)
        self.procs = []

    def close(self):
        for p in self.procs:
            try:
                p.terminate()
            except Exception:
                pass
        time.sleep(0.2)
        for p in self.procs:
            try:
                p.kill()
            except Exception:
                pass
        self.procs = []
        Gio.bus_unown_name(self.name_id)

    def call(self, iface, path, dest, method, params=None, reply=None):
        return self.conn.call_sync(dest, path, iface, method, params, reply,
                                   Gio.DBusCallFlags.NONE, 5000, None)

    def pointer(self, x, y):
        self.call(HARNESS, HPATH, HARNESS, 'MovePointer',
                  GLib.Variant('(ii)', (int(round(x)), int(round(y)))), None)

    def press(self):
        self.call(HARNESS, HPATH, HARNESS, 'Press', GLib.Variant('(u)', (1,)), None)

    def release(self):
        self.call(HARNESS, HPATH, HARNESS, 'Release', GLib.Variant('(u)', (1,)), None)

    def shot(self, name):
        path = os.path.join(self.outdir, name)
        self.call('org.gnome.Shell.Screenshot', '/org/gnome/Shell/Screenshot',
                  'org.gnome.Shell.Screenshot', 'Screenshot',
                  GLib.Variant('(bbs)', (False, False, path)),
                  GLib.VariantType.new('(bs)'))
        return path

    def launch(self, *args, env_extra=None):
        env = os.environ.copy()
        if env_extra:
            env.update(env_extra)
        p = subprocess.Popen([sys.executable, APP, *args], env=env)
        self.procs.append(p)
        return p

    def kill(self, p):
        try:
            p.terminate()
            p.wait(timeout=2)
        except Exception:
            try:
                p.kill()
            except Exception:
                pass
        if p in self.procs:
            self.procs.remove(p)


MAX_BLOB_DIM = 40
CLUSTER_GAP = 4


def connected_components(points):
    """Return 8-connected components (lists of (x, y)) for a pixel set."""
    remaining = set(points)
    comps = []
    while remaining:
        seed = remaining.pop()
        stack = [seed]
        comp = [seed]
        while stack:
            x, y = stack.pop()
            for nx in (x - 1, x, x + 1):
                for ny in (y - 1, y, y + 1):
                    if nx == x and ny == y:
                        continue
                    p = (nx, ny)
                    if p in remaining:
                        remaining.remove(p)
                        stack.append(p)
                        comp.append(p)
        comps.append(comp)
    return comps


def _bbox(points):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return (min(xs), min(ys), max(xs), max(ys))


def _boxes_close(a, b, gap):
    dx = max(b[0] - a[2], a[0] - b[2], 0)
    dy = max(b[1] - a[3], a[1] - b[3], 0)
    return dx <= gap and dy <= gap


def cluster_components(points):
    """Merge nearby 8-connected pieces (e.g. dot fill split by a glyph)."""
    items = [{'pts': comp, 'bbox': _bbox(comp)} for comp in connected_components(points)]
    changed = True
    while changed:
        changed = False
        merged = []
        used = [False] * len(items)
        for i, item in enumerate(items):
            if used[i]:
                continue
            used[i] = True
            cur = item
            for j in range(i + 1, len(items)):
                if used[j]:
                    continue
                if _boxes_close(cur['bbox'], items[j]['bbox'], CLUSTER_GAP):
                    cur = {
                        'pts': cur['pts'] + items[j]['pts'],
                        'bbox': _bbox(cur['pts'] + items[j]['pts']),
                    }
                    used[j] = True
                    changed = True
            merged.append(cur)
        items = merged
    return items


def blobs(path, palette, tol=28, min_pixels=12):
    """Return {name: {'bbox', 'center', 'pixels', 'mean'}} for compact dots.

    Matching pixels are grouped into connected clusters so unrelated
    same-colored pixels elsewhere on the screen are never merged into one
    giant bounding box, while a glyph splitting a dot's fill is recombined.
    The largest compact cluster is returned per color.
    """
    im = Image.open(path).convert('RGB')
    w, h = im.size
    px = im.load()
    masks = {name: [] for name in palette}
    for y in range(h):
        for x in range(w):
            c = px[x, y]
            for name, target in palette.items():
                if dist(c, target) <= tol:
                    masks[name].append((x, y))
                    break
    out = {}
    for name, pts in masks.items():
        if len(pts) < min_pixels:
            continue
        candidates = []
        for blob in cluster_components(pts):
            if len(blob['pts']) < min_pixels:
                continue
            bbox = blob['bbox']
            if bbox[2] - bbox[0] + 1 > MAX_BLOB_DIM or \
                    bbox[3] - bbox[1] + 1 > MAX_BLOB_DIM:
                continue
            candidates.append((len(blob['pts']), bbox, blob['pts']))
        if not candidates:
            continue
        _, bbox, comp = max(candidates, key=lambda item: item[0])
        mean = tuple(
            sum(px[p[0], p[1]][ch] for p in comp) / len(comp)
            for ch in range(3))
        out[name] = {
            'bbox': bbox,
            'center': ((bbox[0] + bbox[2]) / 2.0, (bbox[1] + bbox[3]) / 2.0),
            'pixels': len(comp),
            'mean': mean,
        }
    return out


def closer_to(blob, target, other):
    mean = blob.get('mean')
    return mean is not None and dist(mean, target) < dist(mean, other)


def dark_glyph_pixels(path, bbox):
    """Count dark glyph-ish pixels strictly inside a dot bbox."""
    im = Image.open(path).convert('RGB')
    px = im.load()
    x0, y0, x1, y1 = bbox
    n = 0
    for y in range(y0 + 1, y1):
        for x in range(x0 + 1, x1):
            r, g, b = px[x, y]
            # Dark translucent glyph over a ~200-level fill produces all
            # channels well below the fill and below the 14% ring.
            if max(r, g, b) < 150 and (r + g + b) < 330:
                n += 1
    return n


def main():
    outdir = sys.argv[1] if len(sys.argv) > 1 else os.getcwd()
    orch = Orchestrator(outdir)
    results = {}
    try:
        # --- light rest ---
        app = orch.launch()
        time.sleep(3.5)
        shot = orch.shot('gtk3-01-light-rest.png')
        found = blobs(shot, REST)
        results['light_rest'] = found
        for name in ('close', 'minimize', 'maximize'):
            b = found.get(name)
            check(b is not None, f'light rest {name} dot present (#{REST[name][0]:02X}{REST[name][1]:02X}{REST[name][2]:02X})')
            if b:
                x0, y0, x1, y1 = b['bbox']
                check(10 <= x1 - x0 + 1 <= 14 and 10 <= y1 - y0 + 1 <= 14,
                      f'light rest {name} dot is ~12px (bbox {x1-x0+1}x{y1-y0+1})')
        if all(n in found for n in REST):
            order = [found[n]['center'][0] for n in ('close', 'minimize', 'maximize')]
            check(order[0] < order[1] < order[2],
                  f'left-to-right order close<minimize<maximize (centers {order})')
            check(all(abs(found[n]['center'][1] - found['close']['center'][1]) <= 2 for n in found),
                  'three dots share one titlebar row')
            gyph = {n: dark_glyph_pixels(shot, found[n]['bbox']) for n in found}
            results['light_rest_glyph_dark_pixels'] = gyph
            check(all(v <= 1 for v in gyph.values()),
                  f'glyphs hidden at rest (dark pixels {gyph})')

        # --- light hover close ---
        if 'close' in found:
            cx, cy = found['close']['center']
            orch.pointer(cx, cy)
            time.sleep(0.45)
            hshot = orch.shot('gtk3-02-light-hover-close.png')
            # Hover tolerance is smaller than the rest<->hover color distance
            # (~22.5 for close), and the mean color must be closer to hover.
            hv = blobs(hshot, {'hover_close': HOVER['close']}, tol=10, min_pixels=20)
            results['hover_close_blob'] = hv.get('hover_close')
            check('hover_close' in hv and closer_to(
                hv['hover_close'], HOVER['close'], REST['close']),
                'hover close dot reaches #F2524A')
            if 'hover_close' in hv:
                b = hv['hover_close']
                check(abs(b['center'][0] - cx) <= 2 and abs(b['center'][1] - cy) <= 2,
                      'hovered dot stays at same position')
                g = dark_glyph_pixels(hshot, b['bbox'])
                check(g >= 4, f'hovered close shows a dark glyph ({g} dark pixels)')
            for other, col in (('minimize', REST['minimize']), ('maximize', REST['maximize'])):
                b = blobs(hshot, {other: col}, tol=10, min_pixels=20).get(other)
                check(b is not None, f'non-hovered {other} keeps rest color')

        # --- active maximize (press & hold) ---
        if 'maximize' in found:
            mx, my = found['maximize']['center']
            orch.pointer(mx, my)
            time.sleep(0.3)
            orch.press()
            time.sleep(0.3)
            ashot = orch.shot('gtk3-03-light-active-maximize.png')
            av = blobs(ashot, {'active_max': ACTIVE['maximize']}, tol=12, min_pixels=20)
            results['active_max_blob'] = av.get('active_max')
            check('active_max' in av and closer_to(
                av['active_max'], ACTIVE['maximize'], REST['maximize']),
                'pressed maximize reaches #1B9A2E')
            if 'active_max' in av:
                g = dark_glyph_pixels(ashot, av['active_max']['bbox'])
                check(g >= 4, f'pressed maximize shows glyph ({g} dark pixels)')
            orch.release()
            time.sleep(0.5)
        orch.kill(app)
        orch.pointer(10, 400)
        time.sleep(0.2)

        # --- light backdrop: big unfocused window + small focused window ---
        big = orch.launch('--width', '820', '--height', '520', '--title', 'GTK3 Backdrop')
        time.sleep(3.5)
        small = orch.launch('--width', '300', '--height', '160', '--title', 'GTK3 Focus')
        time.sleep(3.5)
        # Move the pointer away from any titlebar button before capturing so
        # the backdrop window cannot be hovered accidentally.
        orch.pointer(10, 400)
        time.sleep(0.25)
        bshot = orch.shot('gtk3-04-light-backdrop.png')
        focus_found = blobs(bshot, REST, tol=20, min_pixels=20)
        dim_found = blobs(bshot, {f'backdrop_{k}': v for k, v in BACKDROP.items()},
                          tol=22, min_pixels=20)
        results['backdrop_focus'] = focus_found
        results['backdrop_dim'] = dim_found
        check(len(focus_found) == 3,
              f'focused small window has 3 full-color dots (found {sorted(focus_found)})')
        check(len(dim_found) == 3,
              f'backdrop big window has 3 dimmed (55%) dots (found {sorted(dim_found)})')
        if len(focus_found) == 3 and len(dim_found) == 3:
            fx = sorted(b['center'][0] for b in focus_found.values())
            dx = sorted(b['center'][0] for b in dim_found.values())
            check(min(fx) > min(dx), 'focus and backdrop dot groups come from different windows')
        orch.kill(big)
        orch.kill(small)

        # --- dark rest ---
        # Move the pointer off the titlebar area so no dot stays hovered when
        # the next window opens under the previous pointer position.
        orch.pointer(10, 400)
        time.sleep(0.2)
        dapp = orch.launch(env_extra={'GTK_THEME': 'Yaru:dark'})
        time.sleep(3.5)
        orch.pointer(10, 400)
        time.sleep(0.3)
        dshot = orch.shot('gtk3-05-dark-rest.png')
        dfound = blobs(dshot, REST, tol=20, min_pixels=20)
        results['dark_rest'] = dfound
        check(len(dfound) == 3, f'dark theme shows 3 rest dots (found {sorted(dfound)})')
        if len(dfound) == 3:
            dg = {n: dark_glyph_pixels(dshot, dfound[n]['bbox']) for n in dfound}
            check(all(v <= 1 for v in dg.values()),
                  f'dark theme glyphs hidden at rest (dark pixels {dg})')
        orch.kill(dapp)
    finally:
        orch.close()

    with open(os.path.join(outdir, 'gtk3-verify.json'), 'w', encoding='utf-8') as f:
        json.dump({
            'passes': PASSES,
            'fails': FAILS,
            'details': results,
        }, f, indent=1, ensure_ascii=False)
    print(f'GTK3 TRAFFIC VERIFY: {len(PASSES)} passed, {len(FAILS)} failed')
    return 0 if not FAILS else 1


if __name__ == '__main__':
    sys.exit(main())
