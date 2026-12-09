"""Procedural worn-stone atlas for the plaza dais (issue #135): ColorMap, Normal and Roughness, 1024 each.

Layout (u right, v up, 4x4 cells of 256 px): rows 0-2 = 12 flagstone tops (variants 8-11 are mossy),
row 3 cols 0-2 = riser strips (lit top edge, dark foot), row 3 col 3 = joint dirt.
Run inside Blender (numpy + bpy).
"""

import os

import bpy
import numpy as np

N, CELL = 1024, 256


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


def fbm(h, w, base, rng, octs=5):
    out, amp, tot = np.zeros((h, w)), 1.0, 0.0
    for o in range(octs):
        out += amp * vnoise(h, w, base * 2**o, base * 2**o, rng)
        tot += amp
        amp *= 0.5
    return out / tot


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def top_cell(variant, rng):
    s = CELL
    yy, xx = np.mgrid[0:s, 0:s] / (s - 1)
    d = np.minimum(np.minimum(xx, 1 - xx), np.minimum(yy, 1 - yy))  # distance to the slab edge
    f1, f2 = fbm(s, s, 3, rng), fbm(s, s, 9, rng)
    height = 0.55 * f1 + 0.45 * f2
    chip = fbm(s, s, 6, rng, 3)
    edge = smooth(d + (chip - 0.5) * 0.10, 0.0, 0.07)  # worn rounded rim with chips
    height = height * 0.5 * edge + 0.5 * edge
    for _ in range(rng.integers(0, 3)):  # a crack or two
        x0, y0 = rng.random(2)
        ang = rng.random() * 6.28
        t = np.linspace(0, rng.random() * 0.5 + 0.2, 90)
        px = x0 + np.cos(ang) * t + np.cumsum(rng.normal(0, 0.004, 90))
        py = y0 + np.sin(ang) * t + np.cumsum(rng.normal(0, 0.004, 90))
        for a, b in zip(px, py):
            ix, iy = int(a * (s - 1)), int(b * (s - 1))
            if 1 <= ix < s - 1 and 1 <= iy < s - 1:
                height[iy - 1 : iy + 2, ix - 1 : ix + 2] -= 0.25
    grain = fbm(s, s, 40, rng, 3)  # high-frequency pitting so it holds up at 12 studs
    pits = smooth(rng.random((s, s)) * 0.5 + fbm(s, s, 64, rng, 1) * 0.5, 0.78, 0.9)
    height = height + 0.22 * (grain - 0.5) - 0.18 * pits
    tone = 0.80 + 0.30 * (f1 - 0.5) + 0.22 * (f2 - 0.5) + 0.14 * (grain - 0.5) - 0.12 * pits
    base = np.array([0.88, 0.87, 0.86]) * (1 + rng.normal(0, 0.010, 3) + rng.normal(0, 0.05))  # per-slab hue (small) and value jitter; neutral, slightly cool stone: dusk light warms it
    col = base[None, None, :] * tone[:, :, None]
    col *= (0.62 + 0.38 * smooth(d, 0.0, 0.10))[:, :, None]  # grime and AO in the joint
    col *= (1.0 - 0.18 * (1 - smooth(d, 0.0, 0.3)))[:, :, None]
    if variant >= 8:  # moss in low spots and along the rim
        m = 0.8 * smooth(fbm(s, s, 5, rng, 4) + 0.30 * (1 - smooth(d, 0.0, 0.18)) - 0.72, 0.0, 0.18)
        green = np.array([0.30, 0.38, 0.17])
        col = col * (1 - m[:, :, None]) + green[None, None, :] * (0.7 + 0.5 * f2)[:, :, None] * m[:, :, None]
        height += 0.12 * m
    return col, height, 0.80 + 0.18 * f2


def riser_cell(rng):
    s = CELL
    yy = np.mgrid[0:s, 0:s][0] / (s - 1)  # y=1 top edge, y=0 foot
    xx = np.mgrid[0:s, 0:s][1] / (s - 1)
    f1, f2 = fbm(s, s, 4, rng), fbm(s, s, 14, rng)
    grain = fbm(s, s, 40, rng, 3)
    tone = 0.78 + 0.3 * (f1 - 0.5) + 0.2 * (f2 - 0.5) + 0.14 * (grain - 0.5)
    shade = 0.62 + 0.38 * smooth(yy, 0.0, 0.7) - 0.3 * (1 - smooth(yy, 0.0, 0.08))  # shadow line at the foot
    col = np.array([0.74, 0.73, 0.72])[None, None, :] * (tone * shade)[:, :, None]
    col += 0.10 * smooth(yy, 0.93, 1.0)[:, :, None]  # chipped top edge catches light
    j = np.abs(((xx * 2) % 1.0) - 0.5)  # a block joint every half cell
    col *= (0.65 + 0.35 * smooth(0.5 - j, 0.0, 0.05))[:, :, None]
    return col, 0.55 * f1 + 0.45 * f2 + 0.2 * (grain - 0.5), 0.85 + 0.12 * f2


def dirt_cell(rng):
    f = fbm(CELL, CELL, 8, rng)
    col = np.array([0.30, 0.28, 0.25])[None, None, :] * (0.7 + 0.6 * f)[:, :, None]
    return col, f * 0.6, 0.95 + 0 * f


def build(outdir):
    rng = np.random.default_rng(7)
    color = np.zeros((N, N, 3))
    height = np.zeros((N, N))
    rough = np.zeros((N, N))
    for r in range(4):
        for c in range(4):
            if r < 3:
                col, h, ro = top_cell(r * 4 + c, rng)
            elif c < 3:
                col, h, ro = riser_cell(rng)
            else:
                col, h, ro = dirt_cell(rng)
            sl = (slice(r * CELL, (r + 1) * CELL), slice(c * CELL, (c + 1) * CELL))
            color[sl], height[sl], rough[sl] = col, h, ro
    gy, gx = np.gradient(height)
    nx, ny, nz = -gx * 6.0, -gy * 6.0, np.ones_like(height)
    ln = np.sqrt(nx**2 + ny**2 + nz**2)
    normal = np.stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5], -1)
    os.makedirs(outdir, exist_ok=True)
    paths = {}
    maps = (
        ("ColorMap", np.clip(color, 0, 1), True),
        ("Normal", normal, False),
        ("Roughness", np.repeat(np.clip(rough, 0, 1)[:, :, None], 3, 2), False),
    )
    for name, arr, srgb in maps:
        img = bpy.data.images.new("Dais" + name, N, N, alpha=False)
        px = np.ones((N, N, 4))
        px[:, :, :3] = arr**2.2 if srgb else arr  # Blender stores linear; the file gets the sRGB values
        img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        img.pixels.foreach_set(px.astype(np.float32).ravel())
        img.update()
        print("ATLAS", name, "mean", float(np.mean(px[:, :, :3])), "buf", float(np.mean(np.array(img.pixels[:4096]))))
        p = os.path.join(outdir, f"Dais{name}.png")
        img.filepath_raw = p
        img.file_format = "PNG"
        img.save()
        paths[name] = p
    return paths


def cell_uv(col, row, u, v, inset=0.03):
    """Atlas UV for local (u, v) in 0..1 of a cell."""
    return ((col + inset + u * (1 - 2 * inset)) / 4.0, (row + inset + v * (1 - 2 * inset)) / 4.0)
