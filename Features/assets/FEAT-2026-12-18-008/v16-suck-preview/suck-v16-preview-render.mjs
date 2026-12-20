// Synthetic offline preview of the v1.6 SUCK_SHADER forward/inverse mapping.
// NOT target-machine evidence: it renders a mock 700x520 window (at 290,156)
// on a 1280x800 canvas with a 48x48 Dock slot at bottom-center (616,736)
// using the same formulas as extension.js SUCK_SHADER / _suckQuad().
// Run: node suck-v16-preview-render.mjs  (writes v16-suck-preview-e*.png here)
import zlib from 'node:zlib';
import fs from 'node:fs';
import path from 'node:path';

const OUT = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const W = 1280, H = 800;
const win = {x: 290, y: 156, w: 700, h: 520};
const target = {x: 616, y: 736, w: 48, h: 48};
const TX = target.x + target.w / 2, TY = target.y + target.h / 2;

function windowPixel(u, v) {
    const titleH = 46;
    if (v < titleH) {
        let r = 232, g = 232, b = 236;
        if (v < 8) { r = 40; g = 44; b = 56; }
        const tx = Math.round(u - (win.w / 2 - 28));
        const ty = Math.round(v - 20);
        if (tx >= 0 && tx < 56 && ty >= 0 && ty < 12 && (tx % 7 < 5))
            { r = 30; g = 30; b = 34; }
        if (u < 150 && v > 26 && (u % 38 < 12))
            { r = 150; g = 152; b = 160; }
        return [r, g, b];
    }
    let r = 250, g = 250, b = 252;
    if (u < 28) { r = 225; g = 228; b = 238; }
    const lx = u - 60, ly = v - titleH - 26;
    if (lx >= 0 && ly >= 0 && ly < 420) {
        const row = Math.floor(ly / 26);
        const len = 120 + ((row * 97) % 520);
        if (ly % 26 < 9 && lx < len) {
            const seg = Math.floor(lx / 9);
            if (seg % 5 !== 4)
                { r = 60 + (row * 17) % 40; g = 70 + (row * 11) % 40; b = 110; }
        }
    }
    return [r, g, b];
}
function sampleBilinear(px, py) {
    if (px < 0 || py < 0 || px > win.w - 1 || py > win.h - 1)
        return [0, 0, 0, 0];
    const x0 = Math.floor(px), y0 = Math.floor(py);
    const x1 = Math.min(win.w - 1, x0 + 1), y1 = Math.min(win.h - 1, y0 + 1);
    const fx = px - x0, fy = py - y0;
    const c00 = windowPixel(x0, y0), c10 = windowPixel(x1, y0);
    const c01 = windowPixel(x0, y1), c11 = windowPixel(x1, y1);
    const out = [0, 0, 0, 1];
    for (let i = 0; i < 3; i++)
        out[i] = (c00[i] * (1 - fx) + c10[i] * fx) * (1 - fy) + (c01[i] * (1 - fx) + c11[i] * fx) * fy;
    return out;
}
const smoothstep = (a, b, x) => {
    const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
    return t * t * (3 - 2 * t);
};

const BASE_X = win.x, BASE_Y = win.y;
const TCX = TX - BASE_X, TCY = TY - BASE_Y;
const corners = [[0, 0], [win.w, 0], [0, win.h], [win.w, win.h]];
const MAXR = Math.max(1, ...corners.map(([x, y]) => Math.hypot(x - TCX, y - TCY)));

function makeParams(spec) {
    return {
        s0: e => spec.s0(e),
        bCoef: spec.bCoef ?? 0.45,
        twist: e => spec.twist(e),
        twR: spec.twR,
        fadeStart: spec.fadeStart ?? 0.88,
        ky: spec.ky ?? (() => 1),
    };
}
const P = {
    S1: makeParams({s0: e => 1 + (0.06 - 1) * e * e, twist: e => e * 2.0, twR: 0.55, fadeStart: 0.82, ky: e => 1 - 0.6 * smoothstep(0.15, 0.7, e)}),
};

function forwardPoint(spec, e, S) {
    const dx = S[0] - TCX, dy = S[1] - TCY;
    const R = Math.hypot(dx, dy);
    const b = spec.bCoef * e;
    const s0 = spec.s0(e);
    const s = s0 / (1 + b);
    const r = R * s / Math.max(1e-6, 1 - R * s * b / MAXR);
    const x = Math.min(1.5, r / MAXR);
    const fo = 1 - smoothstep(0, spec.twR, x);
    const swirl = spec.twist(e) * fo * fo;
    const ang = Math.atan2(dy, dx) - swirl;
    const ky = spec.ky(e);
    const kyBelow = ky * (1 - 0.5 * smoothstep(0.0, 0.15, e));
    const preY = r * Math.sin(ang);
    return [TCX + r * Math.cos(ang), TCY + (preY > 0 ? kyBelow * preY : ky * preY)];
}

function computeQuad(spec, baseX, baseY) {
    // bbox of window rect and forward-mapped silhouette over e samples
    let x0 = baseX, y0 = baseY, x1 = baseX + win.w, y1 = baseY + win.h;
    x0 = Math.min(x0, target.x); y0 = Math.min(y0, target.y);
    x1 = Math.max(x1, target.x + target.w); y1 = Math.max(y1, target.y + target.h);
    const N = 12;
    for (let ei = 0; ei <= 48; ei++) {
        const e = ei / 48;
        for (let i = 0; i <= N; i++) {
            for (let j = 0; j <= N; j++) {
                const [dx, dy] = forwardPoint(spec, e, [win.w * i / N, win.h * j / N]);
                const gx = dx + baseX, gy = dy + baseY;
                x0 = Math.min(x0, gx); y0 = Math.min(y0, gy);
                x1 = Math.max(x1, gx); y1 = Math.max(y1, gy);
            }
        }
    }
    const pad = 8;
    return {x: x0 - pad, y: y0 - pad, width: x1 - x0 + 2 * pad, height: y1 - y0 + 2 * pad};
}

function shade(spec, e, gx, gy, quad) {
    const qx = (gx - quad.x) / quad.width;
    const qy = (gy - quad.y) / quad.height;
    if (qx < 0 || qx > 1 || qy < 0 || qy > 1) return null;
    const qSx = quad.width / win.w, qSy = quad.height / win.h;
    const qOx = (quad.x - BASE_X) / win.w, qOy = (quad.y - BASE_Y) / win.h;
    const px = [(qx * qSx + qOx) * win.w, (qy * qSy + qOy) * win.h];
    const ky = spec.ky(e);
    const kyBelow = ky * (1 - 0.5 * smoothstep(0.0, 0.15, e));
    const dyRaw = px[1] - TCY;
    const kyUse = dyRaw > 0 ? kyBelow : ky;
    const d = [px[0] - TCX, dyRaw / kyUse];
    const r = Math.hypot(d[0], d[1]);
    const x = Math.max(0, Math.min(1.5, r / Math.max(MAXR, 1)));
    const fo = 1 - smoothstep(0, spec.twR, x);
    const swirl = spec.twist(e) * fo * fo;
    const cs = Math.cos(swirl), sn = Math.sin(swirl);
    const rd = [d[0] * cs - d[1] * sn, d[0] * sn + d[1] * cs];
    const b = spec.bCoef * e;
    const suction = spec.s0(e) / (1 + b);
    const stretch = 1 + b * x;
    const src = [TCX + rd[0] / (suction * stretch), TCY + rd[1] / (suction * stretch)];
    const uv = [src[0] / win.w, src[1] / win.h];
    const feather = 1.5 / (suction * stretch);
    const f = [feather / win.w, feather / (Math.max(ky, 0.2) * win.h)];
    const soft = smoothstep(0, f[0], uv[0]) * (1 - smoothstep(1 - f[0], 1, uv[0])) *
        smoothstep(0, f[1], uv[1]) * (1 - smoothstep(1 - f[1], 1, uv[1]));
    const inside = (uv[0] >= 0 && uv[0] <= 1 && uv[1] >= 0 && uv[1] <= 1) ? 1 : 0;
    const aaT = Math.max(0, Math.min(1, e / 0.06));
    const aa = aaT * aaT * (3 - 2 * aaT);
    let mask = inside * (1 - aa) + soft * aa;
    mask *= 1 - smoothstep(spec.fadeStart, 1, e);
    if (mask <= 0.001) return null;
    const c = sampleBilinear(uv[0] * win.w, uv[1] * win.h);
    return [c[0], c[1], c[2], c[3] * mask];
}

function crc32(buf) {
    let c, crc = 0xffffffff;
    for (let n = 0; n < buf.length; n++) {
        c = (crc ^ buf[n]) & 0xff;
        for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        crc = (crc >>> 8) ^ c;
    }
    return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
    const len = Buffer.alloc(4); len.writeUInt32BE(data.length, 0);
    const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td), 0);
    return Buffer.concat([len, td, crc]);
}
function savePng(file, rgb, w, h) {
    const raw = Buffer.alloc((w * 3 + 1) * h);
    for (let y = 0; y < h; y++) {
        raw[y * (w * 3 + 1)] = 0;
        rgb.copy(raw, y * (w * 3 + 1) + 1, y * w * 3, (y + 1) * w * 3);
    }
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
    fs.writeFileSync(file, Buffer.concat([
        Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
        chunk('IDAT', zlib.deflateSync(raw, {level: 6})), chunk('IEND', Buffer.alloc(0)),
    ]));
}

function render(name, spec, e) {
    const quad = computeQuad(spec, BASE_X, BASE_Y);
    const rgb = Buffer.alloc(W * H * 3);
    let lit = 0, bottomEdge = 0, bbox = [W, H, -1, -1];
    for (let y = 0; y < H; y++) {
        for (let x = 0; x < W; x++) {
            let r = 92, g = 40, b = 66;
            const dx = (x - 640) / 440, dy = (y - 320) / 320;
            if (dx * dx + dy * dy < 1) { r += 8; g += 2; b += 8; }
            const c = shade(spec, e, x + 0.5, y + 0.5, quad);
            if (c && c[3] > 0.01) {
                const a = c[3];
                r = Math.round(c[0] * a + r * (1 - a));
                g = Math.round(c[1] * a + g * (1 - a));
                b = Math.round(c[2] * a + b * (1 - a));
                lit++;
                bbox[0] = Math.min(bbox[0], x); bbox[1] = Math.min(bbox[1], y);
                bbox[2] = Math.max(bbox[2], x); bbox[3] = Math.max(bbox[3], y);
                if (y === H - 1) bottomEdge++;
            }
            const o = (y * W + x) * 3;
            rgb[o] = r; rgb[o + 1] = g; rgb[o + 2] = b;
        }
    }
    savePng(path.join(OUT, name), rgb, W, H);
    console.log(name, 'lit', lit, 'bbox', bbox, 'bottomEdge', bottomEdge,
        'quad', [quad.x, quad.y, quad.width, quad.height].map(Math.round));
}

// e=0 identity check, including a window extending below the icon centre
// (700x700 at y=80 on 1280x800 has bottom 780 > icon centre 760).
function identityCheck(name, winGeom, winSize) {
    const tx = 640, ty = 760;
    const bx = winGeom.x, by = winGeom.y;
    const tcx = tx - bx, tcy = ty - by;
    const corners = [[0, 0], [winSize.w, 0], [0, winSize.h], [winSize.w, winSize.h]];
    const maxR = Math.max(1, ...corners.map(([x, y]) => Math.hypot(x - tcx, y - tcy)));
    let worst = 0;
    for (let i = 0; i <= 20; i++) {
        for (let j = 0; j <= 20; j++) {
            const px = winSize.w * i / 20, py = winSize.h * j / 20;
            const ky = 1, kyBelow = 1, d = [px - tcx, py - tcy];
            const r = Math.hypot(d[0], d[1]);
            const x = Math.max(0, Math.min(1.5, r / maxR));
            const fo = 1 - smoothstep(0, 0.55, x);
            const swirl = 0 * 2 * fo * fo;
            const cs = Math.cos(swirl), sn = Math.sin(swirl);
            const rd = [d[0] * cs - d[1] * sn, d[0] * sn + d[1] * cs];
            const suction = 1, stretch = 1;
            const sx = tcx + rd[0] / (suction * stretch);
            const sy = tcy + rd[1] / (suction * stretch);
            worst = Math.max(worst, Math.abs(sx - px), Math.abs(sy - py));
        }
    }
    console.log(`identity e=0 (${name}): max error ${worst.toFixed(6)}px ${worst < 1e-6 ? 'PASS' : 'FAIL'}`);
}

identityCheck('window above icon', win, {w: win.w, h: win.h});
identityCheck('window overlaps dock centre', {x: 290, y: 80}, {w: 700, h: 700});

for (const spec of Object.values(P)) {
    for (const e of [0.25, 0.38, 0.55, 0.72, 0.85, 0.92])
        render(`v16-suck-preview-e${String(Math.round(e * 100)).padStart(2, '0')}.png`, spec, e);
}
