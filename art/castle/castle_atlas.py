"""Procedural atlas for the fallen-castle kit: ONE 1024x1024 colour map shared by every piece (numpy only, no bpy).

4x4 cells of 256 px; one cell = 16 x 16 studs (16 px per stud everywhere, so texel density is the same on every piece).
Cell v=0 is the bottom (Blender convention). Layout (col, row):
  row 0: pale stone P0..P3 (course masonry, darker mortar, base (168,163,148))
  row 1: M0..M3 same stone with moss and ivy that fade out over the bottom ~half of the cell (cell touching z=0 only)
  row 2: D0 D1 cool grey-brown rock, S0 S1 sooted / blackened stone
  row 3: slate roof, planks and iron bands, void (windows, slits), dirt
Masonry cells put a joint on every cell edge, so neighbouring cells meet without a visible seam.
"""

import struct
import zlib

import numpy as np

S = 256
PALE = np.array([168, 163, 148]) / 255.0


def vnoise(h, w, fy, fx, rng):
    g = rng.random((int(fy) + 2, int(fx) + 2))
    ys = np.linspace(0, fy, h)
    xs = np.linspace(0, fx, w)
    y0, x0 = ys.astype(int), xs.astype(int)
    ty, tx = ys - y0, xs - x0
    ty, tx = ty * ty * (3 - 2 * ty), tx * tx * (3 - 2 * tx)
    a = g[y0][:, x0] * (1 - tx) + g[y0][:, x0 + 1] * tx
    b = g[y0 + 1][:, x0] * (1 - tx) + g[y0 + 1][:, x0 + 1] * tx
    return a * (1 - ty[:, None]) + b * ty[:, None]


def fbm(base, rng, octs=5, fy=None):
    out, amp, tot = np.zeros((S, S)), 1.0, 0.0
    for o in range(octs):
        out += amp * vnoise(S, S, (fy or base) * 2**o, base * 2**o, rng)
        tot += amp
        amp *= 0.5
    return out / tot


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def masonry(rng, grime=0.0):
    """Irregular block courses, joints on all four cell edges. Returns (rgb, vv) where vv is v in 0..1 (bottom = 0)."""
    s = S
    tint = np.ones((s, s, 3))
    edge = np.zeros((s, s))
    mort = np.zeros((s, s))
    chip = fbm(10, rng, 3)
    y = 0
    while y < s:
        h = int(rng.choice([24, 28, 32, 36, 40]))
        if s - (y + h) < 20:
            h = s - y
        x = 0
        while x < s:
            w = int(rng.integers(44, 96))
            if s - (x + w) < 36:
                w = s - x
            sl = (slice(y, y + h), slice(x, x + w))
            ly, lx = np.mgrid[0:h, 0:w]
            dl, dr, db, dt = lx, (w - 1) - lx, ly, (h - 1) - ly
            d = np.minimum(np.minimum(dl, dr), np.minimum(db, dt)).astype(float) + (chip[sl] - 0.5) * 5.0
            mort[sl] = 1 - smooth(d, 1.4, 3.2)
            lt = 1 - smooth(dt, 2, 7)
            dk = 1 - smooth(db, 2, 9)
            edge[sl] = 0.15 * lt - 0.17 * dk + 0.05 * (1 - smooth(dl, 2, 7)) - 0.05 * (1 - smooth(dr, 2, 7))
            tone = 1 + rng.normal(0, 0.06)
            tint[sl] = tone * (1 + rng.normal(0, 0.012, 3))[None, None, :]
            x += w
        y += h
    f1, f2, grain = fbm(4, rng, 4), fbm(14, rng, 4), fbm(48, rng, 2)
    pits = smooth(rng.random((s, s)) * 0.6 + fbm(90, rng, 1) * 0.4, 0.80, 0.93)
    tone = 1.02 + 0.22 * (f1 - 0.5) + 0.16 * (f2 - 0.5) + 0.12 * (grain - 0.5) - 0.10 * pits
    streak = fbm(26, rng, 3, fy=2)  # vertical rain streaks
    tone = tone * (1 - (0.20 + grime * 0.3) * smooth(streak, 0.55, 0.8))
    col = PALE[None, None, :] * (tone * (1 + edge))[:, :, None] * tint
    mc = np.array([0.40, 0.375, 0.33])[None, None, :] * (0.8 + 0.4 * grain)[:, :, None]
    col = col * (1 - 0.8 * mort[:, :, None]) + mc * (0.8 * mort[:, :, None])
    vv = (np.mgrid[0:s, 0:s][0] + 0.5) / s
    return col, vv, mort


def with_moss(rng):
    col, vv, mort = masonry(rng)
    fb = fbm(5, rng, 5)
    hv = np.clip(1 - vv / 0.55, 0, 1) ** 0.8
    score = 0.50 * fb + 0.62 * hv + 0.12 * mort
    m = smooth(score, 0.60, 0.82)
    grain = fbm(40, rng, 3)
    moss = np.array([0.17, 0.235, 0.105])[None, None, :] * (0.65 + 0.7 * grain)[:, :, None]
    col = col * (1 - 0.88 * m[:, :, None]) + moss * (0.88 * m[:, :, None])
    xx = np.mgrid[0:S, 0:S][1]
    for _ in range(int(rng.integers(3, 6))):  # ivy: thin vine up the cell with leaf clusters that thin out with height
        x0, top = rng.integers(20, S - 20), rng.uniform(0.45, 0.92)
        ph = rng.uniform(0, 6)
        xv = x0 + 10 * np.sin(np.arange(S) / 31.0 + ph) + np.cumsum(rng.normal(0, 0.9, S))
        xv = xv[:, None]  # image rows are v-up here
        wv = np.clip(1 - vv / top, 0, 1)
        dist = np.abs(xx - xv)
        leaf = smooth(wv * (6 + 16 * fbm(22, rng, 2)) - dist, 0.0, 5.0)
        vine = (dist < 1.2) * (wv > 0)
        iv = np.clip(leaf * 0.9 + vine * 0.9, 0, 1)
        ivy = np.array([0.15, 0.24, 0.12])[None, None, :] * (0.6 + 0.8 * grain)[:, :, None]
        col = col * (1 - iv[:, :, None]) + ivy * iv[:, :, None]
    return col


def sooted(rng):
    col, vv, mort = masonry(rng, grime=1.0)
    st = smooth(fbm(18, rng, 4, fy=1.5) + 0.25 * vv, 0.45, 0.75)
    col = col * (0.66 - 0.20 * st)[:, :, None] + np.array([0.02, 0.02, 0.025])[None, None, :]
    return col


def rock(rng, warm):
    s = S
    f1, f2, grain = fbm(3, rng, 5), fbm(12, rng, 4), fbm(50, rng, 2)
    yy = np.mgrid[0:s, 0:s][0] / s
    strata = np.sin((yy * 9 + f1 * 3.0) * np.pi) * 0.5 + 0.5
    base = np.array([0.37, 0.36, 0.36]) * (1 - warm) + np.array([0.44, 0.39, 0.33]) * warm
    tone = 0.80 + 0.36 * (f1 - 0.5) + 0.26 * (f2 - 0.5) + 0.14 * (grain - 0.5) + 0.16 * (strata - 0.5)
    crack = 1 - smooth(np.abs(fbm(5, rng, 4) - 0.5), 0.0, 0.02)
    col = base[None, None, :] * tone[:, :, None] * (1 - 0.22 * crack)[:, :, None]
    lichen = smooth(fbm(30, rng, 3), 0.68, 0.8)
    col = col * (1 - 0.35 * lichen[:, :, None]) + np.array([0.46, 0.47, 0.38])[None, None, :] * 0.35 * lichen[:, :, None]
    return col


def slate(rng):
    s = S
    col = np.zeros((s, s, 3))
    rh, sw = 16, 32
    grain = fbm(40, rng, 3)
    for r in range(s // rh):
        off = (r % 2) * (sw // 2)
        for c in range(-1, s // sw + 1):
            x0, x1 = max(0, c * sw + off), min(s, (c + 1) * sw + off)
            if x1 <= x0:
                continue
            ly, lx = np.mgrid[0 : rh, 0 : x1 - x0]
            tone = 1 + rng.normal(0, 0.10)
            tile = np.array([0.215, 0.235, 0.275]) * tone
            sh = 0.75 + 0.25 * smooth(ly.astype(float), 0, rh - 3)  # dark under the overlap above, lit lower lip
            sh = sh * (1 - 0.5 * (lx < 1.5)) * (1 - 0.35 * ((rh - 1 - ly) < 1.5))
            col[r * rh : (r + 1) * rh, x0:x1] = tile[None, None, :] * sh[:, :, None]
    col *= (0.85 + 0.3 * grain)[:, :, None]
    moss = smooth(fbm(7, rng, 3), 0.7, 0.85)
    return col * (1 - 0.5 * moss[:, :, None]) + np.array([0.12, 0.17, 0.09])[None, None, :] * 0.5 * moss[:, :, None]


def wood(rng):
    s = S
    col = np.zeros((s, s, 3))
    for p in range(s // 32):
        x0 = p * 32
        tone = 1 + rng.normal(0, 0.10)
        gr = vnoise(s, 32, 3, 14, rng)
        pl = np.array([0.34, 0.235, 0.14]) * tone
        c = pl[None, None, :] * (0.7 + 0.6 * gr)[:, :, None]
        lx = np.arange(32)
        c *= (1 - 0.7 * ((lx < 2) | (lx > 29)))[None, :, None]
        col[:, x0 : x0 + 32] = c
    yy, xx = np.mgrid[0:s, 0:s]
    for v0, v1 in ((0.13, 0.21), (0.79, 0.87)):  # iron bands, rivets
        band = (yy >= v0 * s) & (yy < v1 * s)
        col[band] = np.array([0.13, 0.13, 0.145])
        riv = band & (((xx % 32) - 16) ** 2 + (yy - (v0 + v1) / 2 * s) ** 2 < 6)
        col[riv] = np.array([0.24, 0.24, 0.26])
    return col


def void(rng):
    return np.array([0.035, 0.035, 0.04])[None, None, :] * (0.7 + 0.6 * fbm(8, rng, 3))[:, :, None]


def dirt(rng):
    return np.array([0.26, 0.23, 0.19])[None, None, :] * (0.7 + 0.6 * fbm(9, rng, 4))[:, :, None]


CELLS = {  # fam -> list of (col, row)
    "pale": [(0, 0), (1, 0), (2, 0), (3, 0)],
    "moss": [(0, 1), (1, 1), (2, 1), (3, 1)],
    "dark": [(0, 2), (1, 2)],
    "soot": [(2, 2), (3, 2)],
    "slate": [(0, 3)],
    "wood": [(1, 3)],
    "void": [(2, 3)],
    "dirt": [(3, 3)],
}


def build(out_png):
    rng = np.random.default_rng(2026)
    img = np.zeros((4 * S, 4 * S, 3))  # row 0 = v 0 (bottom)

    def put(c, r, a):
        img[r * S : (r + 1) * S, c * S : (c + 1) * S] = a

    for c in range(4):
        put(c, 0, masonry(rng, grime=c * 0.15)[0])
        put(c, 1, with_moss(rng))
    put(0, 2, rock(rng, 0.2))
    put(1, 2, rock(rng, 0.6))
    put(2, 2, sooted(rng))
    put(3, 2, sooted(rng))
    put(0, 3, slate(rng))
    put(1, 3, wood(rng))
    put(2, 3, void(rng))
    put(3, 3, dirt(rng))
    a8 = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)[::-1]  # PNG stores the top row first
    write_png(out_png, a8)
    return img


def write_png(path, a8):
    h, w, _ = a8.shape
    raw = b"".join(b"\x00" + a8[i].tobytes() for i in range(h))

    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def cell_uv(col, row, u, v, inset=3.0 / 256):
    return ((col + inset + u * (1 - 2 * inset)) / 4.0, (row + inset + v * (1 - 2 * inset)) / 4.0)
