"""Draws the toon VFX particle textures and flipbooks for the game.

What it makes: 13 cel-shaded textures (flipbooks, impact shapes, beam and
trail strips, a rune seal) in art/vfx/textures/, plus contact_sheet.png so a
human can judge them at a glance. See art/vfx/textures/README.md for the list.

The textures are white/grey on transparent. The colour comes from the
emitter's Color in Roblox, so one texture serves every element (fire, frost,
lightning...). Grey bands stay darker after tinting, which keeps the cel look.

How to run (from the repo root):
    uv run --with numpy --with pillow python tools/vfx/maketex.py

Deterministic: every random number comes from a fixed seed.

How it draws: every shape is a yes/no mask on a grid 3x finer than the final
image (SS). Shrinking the grid by 3 gives each hard edge a 1 px smooth border.

Licence: our own code, written for this project. No code was copied from
other projects.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parents[2] / "art" / "vfx" / "textures"
SS = 3  # supersampling: masks are drawn 3x larger, then averaged down
PAD = 4  # transparent border inside every frame, in pixels
TAU = 2 * np.pi

# Grey values of the cel bands (1.0 = pure white = full emitter colour).
WHITE, LIGHT, GREY = 1.0, 0.82, 0.60


# ---------------------------------------------------------------- helpers


class Canvas:
    """A grey + alpha picture drawn at SS times the final size."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.grey = np.ones((h * SS, w * SS), np.float32)
        self.alpha = np.zeros((h * SS, w * SS), np.float32)

    def grid(self):
        """x and y of every sample, in final-image pixels."""
        xs = (np.arange(self.w * SS) + 0.5) / SS
        ys = (np.arange(self.h * SS) + 0.5) / SS
        return np.meshgrid(xs, ys)

    def paint(self, mask, grey, alpha=1.0):
        """Fill the mask with one flat grey. Later paints cover earlier ones."""
        self.grey[mask] = grey
        self.alpha[mask] = alpha

    def polygon(self, points, grey, alpha=1.0):
        img = Image.new("1", (self.w * SS, self.h * SS))
        ImageDraw.Draw(img).polygon([(x * SS, y * SS) for x, y in points], fill=1)
        self.paint(np.array(img, bool), grey, alpha)

    def stroke(self, points, width, grey, alpha=1.0):
        """A line of the given width through the points."""
        img = Image.new("1", (self.w * SS, self.h * SS))
        pts = [(x * SS, y * SS) for x, y in points]
        ImageDraw.Draw(img).line(pts, fill=1, width=round(width * SS), joint="curve")
        self.paint(np.array(img, bool), grey, alpha)

    def image(self, pad_x=PAD, pad_y=PAD, empty_grey=1.0):
        """Shrink to the final size and return an RGBA image.

        pad_x / pad_y: the border forced transparent (0 on an axis that tiles).
        empty_grey: colour stored under fully transparent pixels, so texture
        filtering in the engine does not pull a dark fringe into the edges.
        """
        a = self.alpha.copy()
        if pad_x:
            a[:, : pad_x * SS] = a[:, -pad_x * SS :] = 0
        if pad_y:
            a[: pad_y * SS, :] = a[-pad_y * SS :, :] = 0

        def shrink(m):
            return m.reshape(self.h, SS, self.w, SS).mean(axis=(1, 3))

        alpha = shrink(a)
        colour = shrink(self.grey * a)  # weight grey by alpha, then divide back
        grey = np.where(alpha > 1e-4, colour / np.maximum(alpha, 1e-4), empty_grey)
        g8 = np.round(np.clip(grey, 0, 1) * 255).astype(np.uint8)
        a8 = np.round(np.clip(alpha, 0, 1) * 255).astype(np.uint8)
        return Image.fromarray(np.dstack([g8, g8, g8, a8]), "RGBA")


def noise(x, y, period_x, period_y, seed):
    """Smooth random values in 0..1 that repeat every (period_x, period_y)."""
    lattice = np.random.default_rng(seed).random((period_y, period_x), dtype=np.float32)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)  # ease in/out
    x0, y0, x1, y1 = x0 % period_x, y0 % period_y, (x0 + 1) % period_x, (y0 + 1) % period_y
    top = lattice[y0, x0] * (1 - fx) + lattice[y0, x1] * fx
    bottom = lattice[y1, x0] * (1 - fx) + lattice[y1, x1] * fx
    return top * (1 - fy) + bottom * fy


def fbm(x, y, period_x, period_y, seed, octaves=3):
    """Layered noise (big shapes + smaller detail), 0..1, same repeat period."""
    total, weight = 0.0, 0.0
    for o in range(octaves):
        k = 2**o
        total = total + noise(x * k, y * k, period_x * k, period_y * k, seed + o) / k
        weight += 1 / k
    return total / weight


def spike(px, py, angle, r_base, r_tip, half_width):
    """Mask of a thin triangle along `angle`: wide at r_base, a point at r_tip."""
    along = px * np.cos(angle) + py * np.sin(angle)
    across = -px * np.sin(angle) + py * np.cos(angle)
    f = (along - r_base) / (r_tip - r_base)
    return (f >= 0) & (f <= 1) & (np.abs(across) < half_width * (1 - f))


def lick(px, py, angle, r_start, r_tip, half_width, bend):
    """Mask of a curved flame lick: round at r_start, a bent point at r_tip."""
    along = px * np.cos(angle) + py * np.sin(angle)
    across = -px * np.sin(angle) + py * np.cos(angle)
    f = np.clip((along - r_start) / (r_tip - r_start), 0, 1)
    wide = half_width * np.sin(np.pi * f**0.55) ** 0.85
    return (f > 0) & (f < 1) & (np.abs(across - bend * f * f) < wide)


def tips(angle, count, phase, sharp=1.3):
    """0..1 profile around a circle with `count` pointed peaks (flame tips)."""
    return (1 - np.abs(np.sin(count * angle / 2 + phase))) ** sharp


def saw(z):
    """Sawtooth 0..1: rises slowly, then drops. Makes hooked flame tongues."""
    return z - np.floor(z)


def flipbook(frame_fn, frame_size, rows=4, cols=4):
    """Paste frame_fn(i, count, size) images left-to-right, top-to-bottom."""
    sheet = Image.new("RGBA", (cols * frame_size, rows * frame_size), (255, 255, 255, 0))
    for i in range(rows * cols):
        frame = frame_fn(i, rows * cols, frame_size)
        sheet.paste(frame, ((i % cols) * frame_size, (i // cols) * frame_size))
    return sheet


# ---------------------------------------------------------------- flipbooks


def fire_burst_frame(i, count, size):
    """Toon explosion: star flash -> lobed flame ball -> licks -> fragments."""
    t = i / (count - 1)
    c = Canvas(size, size)
    x, y = c.grid()
    half = size / 2 - PAD - 2
    px, py = (x - size / 2) / half, (y - size / 2) / half
    r, ang = np.hypot(px, py), np.arctan2(py, px)

    grow = 1 - (1 - t) ** 4  # fast at first, then slowing
    R = 0.36 + 0.58 * grow  # radius of the longest flame tip
    # Flame tips lean sideways more as the burst ages.
    curl = ang - (0.25 + 0.55 * t) * r
    # Ragged edge: push the radius in and out with noise.
    rough = fbm(px * 3 + 9, py * 3 + 9, 16, 16, seed=11)
    rr = r + 0.05 * (rough - 0.5)

    def lobes(count, phase, seed, lean=0.72):
        """Pointed flame lobes around the circle, each a different length."""
        f = saw(count * curl / TAU + phase)
        tooth = np.where(f < lean, f / lean, (1 - f) / (1 - lean)) ** 0.9  # leaning triangle
        uneven = 0.80 + 0.20 * noise(curl / TAU * count + phase, curl * 0 + 0.5, count, 2, seed)
        return tooth * uneven

    outer_prof = np.maximum(lobes(5, 0.10, 5), 0.72 * lobes(8, 0.55, 6))
    inner_prof = np.maximum(lobes(5, 0.16, 5), 0.60 * lobes(7, 0.80, 7))

    # Flame licks: hidden inside the ball at first, they fly outward, curl
    # and thin down to slivers as the ball burns away.
    rng = np.random.default_rng(29)
    n = 13
    age = np.clip((t - 0.30) / 0.70, 0, 1)
    for k in range(n):
        big = k % 2 == 0
        a = k * TAU / n + rng.uniform(-0.15, 0.15)
        length = rng.uniform(0.50, 0.70) if big else rng.uniform(0.28, 0.42)
        width = rng.uniform(0.15, 0.20) if big else rng.uniform(0.08, 0.12)
        speed = rng.uniform(0.75, 1.0)
        late = np.clip(age * rng.uniform(0.84, 1.0), 0, 1)  # some die sooner
        if t < 0.30 or late >= 1:
            continue
        length *= 1 - 0.45 * late
        width *= (1 - late) ** 0.75
        tip = min(0.97, R * 0.9 + 0.22 * age * speed)
        bend = -(0.10 + 0.22 * late) * (1 if big else 0.6)
        for shade, size in ((GREY, 1.0), (LIGHT, 0.55)):
            start = tip - length * (0.5 + 0.5 * size)
            c.paint(lick(px, py, a, start, tip - length * 0.12 * (1 - size), width * size, bend), shade)

    # The flame ball, painted over the licks. From t=0.4 blotchy holes eat it away, middle first.
    body = 0.66  # share of the radius that is round ball, the rest is lobes
    blotch = fbm(px * 2.2 + 30, py * 2.2 + 30, 16, 16, seed=23)
    eaten = ((blotch - 0.5) * 2.2 + 0.5 + 0.6 * r) < np.clip((t - 0.36) / 0.60, 0, 1) * 2.1
    c.paint((rr < R * (body + (1 - body) * outer_prof)) & ~eaten, GREY)
    c.paint((rr < R * 0.74 * (body + (1 - body) * inner_prof)) & ~eaten, LIGHT)
    core_fade = np.clip((0.68 - t) / 0.30, 0, 1)  # white core is gone by t=0.68
    c.paint(rr < R * 0.46 * core_fade * (body + (1 - body) * inner_prof), WHITE)

    # Opening flash: a pointed star that fades over the first four frames.
    flash = [1.0, 1.0, 0.7, 0.4][i] if i < 4 else 0
    if flash:
        star_r = [0.50, 0.80, 0.98, 1.0][i]
        for k in range(8):
            long = k % 2 == 0
            length = star_r * (1.0 if long else 0.55)
            width = 0.16 * flash * (1.0 if long else 0.7) * star_r
            c.paint(spike(px, py, k * TAU / 8 + 0.3, 0, length, width), WHITE)
        if i == 0:
            c.paint(r < 0.17, WHITE)
    return c.image()


def flame_loop_frame(i, count, size):
    """One upward flame tongue. Every motion term is periodic over the loop."""
    t = i / count  # 0..1, frame `count` would equal frame 0
    c = Canvas(size, size)
    x, y = c.grid()
    half = size / 2 - PAD - 1
    u = (x - size / 2) / half  # -1 left .. 1 right
    v = (size - PAD - 1 - y) / (size - 2 * PAD - 2)  # 0 base .. 1 top

    def tongue(width, height, phase, ragged):
        h = height * (1 + 0.08 * np.sin(TAU * (t + phase)))  # tip bobs up and down
        s = np.clip(v / h, 0, 1.5)  # 0 base .. 1 tip of this layer
        # The flame sways as waves travel up it; the base stays put.
        sway = 0.30 * s**1.4 * np.sin(TAU * (1.1 * s - t + phase))
        sway += 0.10 * s * np.sin(TAU * (2.3 * s - 2 * t + phase * 3))
        # Teardrop: round base, widest low down, pointed tip.
        profile = np.minimum(1, (s / 0.10) ** 0.5) * np.clip(1 - s, 0, 1) ** 0.85
        du = np.abs(u - sway)
        # Hooked licks slide up both edges (saw), plus noise that scrolls up.
        licks = (saw(3 * s - 2 * t + phase - 0.9 * du) - 0.5) * np.clip(s / 0.3, 0, 1)
        lump = fbm(u * 3 + 20, (v - 2 * t) * 4, 8, 8, seed=31) - 0.5
        edge = width * profile * (1 + ragged * (0.55 * licks + 0.9 * lump))
        return (du < edge) & (v > 0) & (s < 1)

    c.paint(tongue(0.66, 0.97, 0.00, 0.9), GREY)
    c.paint(tongue(0.46, 0.74, 0.07, 0.7), LIGHT)
    c.paint(tongue(0.25, 0.47, 0.15, 0.5), WHITE)
    return c.image()


def smoke_toon_frame(i, count, size):
    """Cloud puff that billows out, then holes eat through it."""
    t = i / (count - 1)
    c = Canvas(size, size)
    x, y = c.grid()
    half = size / 2 - PAD - 1
    px, py = (x - size / 2) / half, (y - size / 2) / half

    rng = np.random.default_rng(41)
    n = 9
    angles = np.arange(n) * TAU / (n - 1) + rng.uniform(-0.2, 0.2, n)  # a ring of blobs
    dist = rng.uniform(0.30, 0.42, n)
    radius = rng.uniform(0.20, 0.31, n)
    dist[0], radius[0] = 0.0, 0.44  # plus one big blob in the middle
    scale = 0.55 + 0.78 * (1 - (1 - t) ** 2.2)  # billows out fast, then slows

    def puff(shift, shrink):
        """Union of the blobs; `shift` moves each one towards the light."""
        inside = np.zeros_like(px, bool)
        for a, d, rad in zip(angles, dist, radius):
            spread = d * (0.6 + 0.4 * t)  # blobs also drift apart
            cx = np.cos(a) * spread * scale - shift * rad * scale
            cy = np.sin(a) * spread * scale - shift * rad * scale
            inside |= np.hypot(px - cx, py - cy) < rad * scale * shrink
        return inside

    # Dissolve: noise threshold rises from the middle of the life.
    holes = fbm(px * 2.4 + 50, py * 2.4 + 50 + t * 0.6, 16, 16, seed=43)
    keep = holes > np.clip((t - 0.40) / 0.60, 0, 1) ** 1.2 * 0.80

    body = puff(0, 1.0)
    c.paint(body & keep, GREY)  # shadow side
    c.paint(body & puff(0.16, 0.98) & keep, LIGHT)  # main body
    c.paint(puff(0.42, 0.52) & body & keep, WHITE)  # highlight on each blob
    return c.image()


# ---------------------------------------------------------------- single shapes


def impact_star(size=512):
    """Anime hit flash: long thin uneven spikes from a bright disc."""
    c = Canvas(size, size)
    x, y = c.grid()
    half = size / 2 - PAD - 1
    px, py = (x - size / 2) / half, (y - size / 2) / half
    r = np.hypot(px, py)

    rng = np.random.default_rng(7)
    n = 12
    angles = np.arange(n) * TAU / n + rng.uniform(-0.16, 0.16, n) + 0.2
    lengths = rng.uniform(0.32, 0.58, n)
    lengths[[0, 3, 6, 9]] = [0.99, 0.80, 0.94, 0.72]  # four long, uneven arms
    lengths[[2, 8]] = [0.68, 0.64]
    widths = 0.035 + 0.075 * lengths

    for a, length, w in zip(angles, lengths, widths):  # grey under-glow
        c.paint(spike(px, py, a, 0, length * 0.62, w * 2.1), GREY)
    c.paint(r < 0.25, GREY)
    for a, length, w in zip(angles, lengths, widths):
        c.paint(spike(px, py, a, 0, length * 0.80, w * 1.45), LIGHT)
    for a, length, w in zip(angles, lengths, widths):
        c.paint(spike(px, py, a, 0, length, w), WHITE)
    c.paint(r < 0.20, LIGHT)
    c.paint(r < 0.155, WHITE)

    # Small flying shards between the arms, pointing away from the centre.
    for a, d in zip(angles + TAU / n / 2, rng.uniform(0.50, 0.80, n)):
        if rng.random() < 0.6:
            c.paint(spike(px, py, a, d, d + 0.13, 0.016) | spike(px, py, a, d, d - 0.05, 0.016), WHITE)
    return c.image()


def shock_ring(size=512):
    """Thin ring with slanted breaks and a faint banded glow inside it."""
    c = Canvas(size, size)
    x, y = c.grid()
    px, py = x - size / 2, y - size / 2
    r, ang = np.hypot(px, py), np.arctan2(py, px)
    radius, thick = 0.42 * size, 0.06 * size

    rng = np.random.default_rng(3)
    n_gaps = 8
    gap_at = np.arange(n_gaps) * TAU / n_gaps + rng.uniform(-0.25, 0.25, n_gaps)
    gap_half = rng.uniform(0.02, 0.06, n_gaps)  # radians
    # Angle to the nearest gap edge. The angle is sheared by the radius, so
    # every gap is a slanted cut, like a ring torn by its own speed.
    slanted = ang + 1.1 * (r - radius) / radius
    to_gap = np.full_like(r, 9.0)
    for g, half in zip(gap_at, gap_half):
        d = np.abs((slanted - g + np.pi) % TAU - np.pi) - half
        to_gap = np.minimum(to_gap, d)

    # Inner glow, two faint flat alpha steps.
    c.paint((r < radius) & (r > radius - 0.10 * size), WHITE, 0.07)
    c.paint((r < radius) & (r > radius - 0.045 * size), WHITE, 0.16)
    off = r - radius
    c.paint((np.abs(off) < thick / 2) & (to_gap > 0), LIGHT)
    c.paint((off > -thick * 0.12) & (off < thick / 2) & (to_gap > 0), WHITE)
    return c.image()


def speed_lines(size=512):
    """Radial streaks pointing at the centre; the middle 30% stays empty."""
    c = Canvas(size, size)
    x, y = c.grid()
    px, py = x - size / 2, y - size / 2
    limit = size / 2 - PAD - 2

    rng = np.random.default_rng(13)
    n = 56
    angles = (np.arange(n) + rng.uniform(-0.4, 0.4, n)) * TAU / n
    for a in angles:
        outer = limit * rng.uniform(0.80, 1.0)
        inner = max(0.30 * size / 2 + 2, outer - limit * rng.uniform(0.20, 0.68))
        width = rng.uniform(1.6, 6.5)
        c.paint(spike(px, py, a, outer, inner, width), WHITE if rng.random() < 0.75 else GREY)
    return c.image()


def _crack_path(rng, start, angle, length, width, steps):
    """A jagged path as (x, y, half_width) points; the width falls to zero."""
    pts = [(start[0], start[1], width)]
    pos = np.array(start, float)
    for k in range(1, steps + 1):
        zig = rng.uniform(0.25, 0.75) * (1 if k % 2 else -1)  # alternate sides
        step = length / steps * rng.uniform(0.7, 1.3)
        pos = pos + step * np.array([np.cos(angle + zig), np.sin(angle + zig)])
        pts.append((pos[0], pos[1], width * (1 - k / steps) ** 0.8))
    return pts


def _crack_polygon(path, grow=1.0, extra=0.0):
    """Outline of a tapered jagged line: left side out, right side back."""
    left, right = [], []
    for k, (x, y, w) in enumerate(path):
        x0, y0, _ = path[max(k - 1, 0)]
        x1, y1, _ = path[min(k + 1, len(path) - 1)]
        d = np.array([x1 - x0, y1 - y0])
        nx, ny = np.array([-d[1], d[0]]) / (np.hypot(*d) + 1e-9)
        w = w * grow + (extra if k < len(path) - 1 else 0)
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left + right[::-1]


def ground_crack(size=512):
    """Jagged branching cracks from a centre crater, thick to thin."""
    c = Canvas(size, size)
    centre = size / 2
    limit = size / 2 - PAD - 8
    rng = np.random.default_rng(17)

    paths = []
    n = 8
    for k in range(n):
        angle = k * TAU / n + rng.uniform(-0.22, 0.22)
        length = limit * rng.uniform(0.78, 1.08)
        start = (centre + 10 * np.cos(angle), centre + 10 * np.sin(angle))
        main = _crack_path(rng, start, angle, length, rng.uniform(7.5, 11), steps=9)
        paths.append(main)
        # Branches fork off the main crack at a clear angle.
        for at in rng.choice(np.arange(2, 7), size=rng.integers(1, 4), replace=False):
            bx, by, bw = main[at]
            side = rng.choice([-1, 1]) * rng.uniform(0.55, 1.0)
            room = limit - np.hypot(bx - centre, by - centre)
            branch_len = min(length * rng.uniform(0.25, 0.45), room * 0.9)
            branch = _crack_path(rng, (bx, by), angle + side, branch_len, bw * 0.75, steps=5)
            paths.append(branch)
            if rng.random() < 0.5:  # a twig off the branch
                tx, ty, tw = branch[2]
                paths.append(_crack_path(rng, (tx, ty), angle + side * -0.6, branch_len * 0.5, tw * 0.8, steps=3))

    # Jagged crater in the middle.
    crater = [
        (centre + rad * np.cos(a), centre + rad * np.sin(a))
        for a, rad in zip(np.linspace(0, TAU, 14, endpoint=False), rng.uniform(13, 27, 14))
    ]
    grown = [(centre + (px - centre) * 1.35, centre + (py - centre) * 1.35) for px, py in crater]

    c.polygon(grown, GREY)
    for p in paths:  # grey rim first, white lines on top
        c.polygon(_crack_polygon(p, grow=1.7, extra=1.5), GREY)
    c.polygon(crater, WHITE)
    for p in paths:
        c.polygon(_crack_polygon(p), WHITE)

    # Loose chips of ground next to the cracks.
    for _ in range(16):
        a, d = rng.uniform(0, TAU), rng.uniform(0.2, 0.8) * limit
        cx, cy, s = centre + d * np.cos(a), centre + d * np.sin(a), rng.uniform(3, 7)
        turn = rng.uniform(0, TAU)
        chip = [(cx + s * rng.uniform(0.6, 1.4) * np.cos(turn + j * TAU / 3), cy + s * np.sin(turn + j * TAU / 3)) for j in range(3)]
        c.polygon(chip, LIGHT)
    return c.image()


def scorch(size=512):
    """Dark burn mark for the ground. Not tintable white: it is a dark decal."""
    c = Canvas(size, size)
    x, y = c.grid()
    half = size / 2 - PAD - 1
    px, py = (x - size / 2) / half, (y - size / 2) / half
    r, ang = np.hypot(px, py), np.arctan2(py, px)

    blotch = fbm(px * 2.2 + 70, py * 2.2 + 70, 16, 16, seed=53, octaves=4)
    rays = tips(ang, 9, 0.7, 2.0) * noise(ang / TAU * 9 + 3, ang * 0, 9, 2, seed=59)
    # depth > 0 inside the mark; it grows towards the middle.
    depth = 0.62 + 0.30 * (blotch - 0.5) * 2 + 0.22 * rays - r

    rng = np.random.default_rng(61)
    for _ in range(26):  # splatter dots thrown outward
        a, d = rng.uniform(0, TAU), rng.uniform(0.62, 0.93)
        rad = rng.uniform(0.02, 0.055) * (1.25 - d)
        dot = rad * 1.6 - np.hypot(px - d * np.cos(a), py - d * np.sin(a))
        depth = np.maximum(depth, dot * 2.5)

    # Soft edge: alpha ramps up over the first part of the depth.
    alpha = np.clip(depth / 0.10, 0, 1) ** 1.5 * 0.92
    # Lighter ash rim, darker burnt middle, in three flat steps.
    grey = np.where(depth > 0.26, 0.04, np.where(depth > 0.11, 0.10, 0.24))
    c.grey[:] = grey
    c.alpha[:] = alpha
    return c.image(empty_grey=0.24)


def swoosh(w=1024, h=256):
    """Slash crescent: white leading edge on top, grey body, trailing streaks."""
    c = Canvas(w, h)
    x, y = c.grid()
    u = (x - w / 2) / (w / 2 - PAD - 6)  # -1 left tip .. 1 right tip
    inside = np.abs(u) < 1
    bulge = np.clip(1 - u * u, 0, 1)

    top = 10 + 190 * u * u  # leading edge: an arc, highest in the middle
    thick = 100 * bulge**1.1
    f = (y - top) / np.maximum(thick, 1e-3)  # 0 leading edge .. 1 back edge

    # Speed streaks behind the back edge, following the same arc.
    rng = np.random.default_rng(19)
    for k in range(5):
        mid, span = rng.uniform(-0.30, 0.30), rng.uniform(0.30, 0.55)
        gap = 10 + 14 * k
        local = np.clip(1 - ((u - mid) / span) ** 2, 0, 1)  # 1 mid .. 0 ends
        line = top + 100 * bulge**1.1 + gap
        c.paint(inside & (np.abs(y - line) < (4.5 - 0.5 * k) * local), LIGHT if k < 2 else GREY)

    body = inside & (f > 0) & (f < 1)
    c.paint(body, GREY)
    c.paint(body & (f < 0.64), LIGHT)
    c.paint(body & (f < 0.30), WHITE)
    return c.image()


def flame_column(w, h, seed, tongues, edge_alpha=1.0):
    """A band of flame that runs the whole height and tiles top-to-bottom.

    Flames point up. Used upright for flame_strip, turned on its side for
    heat_trail.
    """
    c = Canvas(w, h)
    x, y = c.grid()
    s = 1 - y / h  # 0 bottom .. 1 top, repeats
    half = w / 2 - PAD - 1
    centre = w / 2 + 0.06 * half * np.sin(TAU * 2 * s) + 0.03 * half * np.sin(TAU * 5 * s + 1)
    u = np.abs(x - centre) / half  # 0 middle .. 1 edge
    right = x > centre  # the two sides get different tongues

    lump = fbm(x / w * 4, s * 8, 4, 8, seed=seed) - 0.5

    def band(base, big, small, phase):
        ph = np.where(right, phase, phase + 0.47)
        # saw rises going up then drops, and "- u" slants the drop so that
        # each tongue ends in a hooked tip pointing up and out.
        edge = base + big * saw(tongues * s - 1.3 * u + ph)
        edge = edge + small * saw((2 * tongues + 3) * s - 1.0 * u + ph * 2.7)
        return u < edge + 0.16 * lump * (base + big)

    c.paint(band(0.42, 0.34, 0.14, 0.0), GREY, edge_alpha)
    c.paint(band(0.26, 0.26, 0.10, 0.31), LIGHT, min(1.0, edge_alpha + 0.3))
    c.paint(band(0.10, 0.16, 0.05, 0.62), WHITE)
    return c


def flame_strip():
    return flame_column(256, 1024, seed=71, tongues=5).image(pad_y=0)


def heat_trail():
    # Drawn upright, then turned so the flames point left and it tiles in x.
    upright = flame_column(128, 512, seed=73, tongues=4, edge_alpha=0.6).image(pad_y=0)
    return upright.transpose(Image.Transpose.ROTATE_90)


def ember_streak(w=128, h=512):
    """Spark: bright head at the top with a glint, long thin tail below."""
    c = Canvas(w, h)
    x, y = c.grid()
    px, head_y = x - w / 2, 46
    py = y - head_y
    s = np.clip(py / (h - PAD - 4 - head_y), 0, 1)  # 0 head .. 1 tail end

    def comet(head_r, tail_w, reach):
        tail = (py >= 0) & (s < reach) & (np.abs(px) < tail_w * np.clip(1 - s / reach, 0, 1) ** 1.5)
        return tail | (np.hypot(px, py) < head_r)

    c.paint(comet(25, 23, 1.0), GREY)
    c.paint(comet(19, 15, 0.72), LIGHT)
    c.paint(comet(13, 9, 0.45), WHITE)
    for a in (0, np.pi / 2, np.pi, -np.pi / 2):  # four-point glint on the head
        c.paint(spike(px, py, a, 0, 56 if a in (0, np.pi) else 40, 7), WHITE)
    return c.image()


def rune_seal_fire(size=512):
    """Original fire sigil: double ring, six flames, triangle in the middle."""
    c = Canvas(size, size)
    x, y = c.grid()
    m = size / 2
    r = np.hypot(x - m, y - m)

    def ring(radius, width):
        c.paint(np.abs(r - radius) < width / 2, WHITE)

    def at(angle, radial, across=0.0):
        """Point at `radial` from the centre along `angle`, shifted sideways."""
        return (
            m + radial * np.cos(angle) - across * np.sin(angle),
            m + radial * np.sin(angle) + across * np.cos(angle),
        )

    ring(247, 6)
    ring(218, 3)
    ring(96, 4)
    ring(86, 2)

    # Between the two outer rings: 12 diamonds with dashes between them.
    for k in range(12):
        a = k * TAU / 12
        c.polygon([at(a, 241), at(a, 232.5, 6), at(a, 224), at(a, 232.5, -6)], WHITE)
        b = a + TAU / 24
        c.stroke([at(b - 0.06, 232.5), at(b, 232.5), at(b + 0.06, 232.5)], 3, WHITE)

    v = np.linspace(0, 1, 60)
    half_width = 31 * np.sin(np.pi * v**0.55) ** (0.5 + 1.3 * v)  # teardrop
    bend = 30 * v * np.sin(TAU * 0.85 * v)  # S-curve so the tip leans
    for k in range(6):
        a = k * TAU / 6 - np.pi / 2
        radial = 104 + 106 * v
        left = [at(a, rr, bb - ww) for rr, bb, ww in zip(radial, bend, half_width)]
        rightside = [at(a, rr, bb + ww) for rr, bb, ww in zip(radial, bend, half_width)]
        c.stroke(left + rightside[::-1] + left[:1], 5, WHITE)
        # Solid inner flame, same shape at 45% size.
        inner_radial = 118 + 56 * v
        inner = [at(a, rr, 0.45 * (bb - ww)) for rr, bb, ww in zip(inner_radial, bend, half_width)]
        inner += [at(a, rr, 0.45 * (bb + ww)) for rr, bb, ww in zip(inner_radial, bend, half_width)][::-1]
        c.polygon(inner, WHITE)
        # A diamond between each pair of flames.
        b = a + TAU / 12
        c.polygon([at(b, 196), at(b, 180, 8), at(b, 164), at(b, 180, -8)], WHITE)
        c.stroke([at(b, 108), at(b, 150)], 3, WHITE)

    # Centre: a triangle outline pointing up, with a solid one inside.
    corners = [at(k * TAU / 3 - np.pi / 2, 66) for k in range(3)]
    c.stroke(corners + corners[:2], 5, WHITE)
    c.polygon([at(k * TAU / 3 - np.pi / 2, 28) for k in range(3)], WHITE)
    return c.image()


# ---------------------------------------------------------------- output

# name -> (function that returns the image, tiles on x, tiles on y, flipbook frame size)
TEXTURES = {
    "fire_burst_4x4": (lambda: flipbook(fire_burst_frame, 256), False, False, 256),
    "flame_loop_4x4": (lambda: flipbook(flame_loop_frame, 128), False, False, 128),
    "smoke_toon_4x4": (lambda: flipbook(smoke_toon_frame, 128), False, False, 128),
    "impact_star": (impact_star, False, False, None),
    "shock_ring": (shock_ring, False, False, None),
    "speed_lines": (speed_lines, False, False, None),
    "ground_crack": (ground_crack, False, False, None),
    "scorch": (scorch, False, False, None),
    "swoosh": (swoosh, False, False, None),
    "flame_strip": (flame_strip, False, True, None),
    "heat_trail": (heat_trail, True, False, None),
    "ember_streak": (ember_streak, False, False, None),
    "rune_seal_fire": (rune_seal_fire, False, False, None),
}


def check(name, img, tiles_x, tiles_y, frame):
    """Fail loudly if a texture breaks the rules the engine needs."""
    w, h = img.size
    assert img.mode == "RGBA", name
    assert w & (w - 1) == 0 and h & (h - 1) == 0, f"{name}: size is not a power of two"
    alpha = np.array(img)[:, :, 3]
    assert alpha.max() == 255 or name == "scorch", f"{name}: nothing opaque"
    fw, fh = (frame, frame) if frame else (w, h)
    for fy in range(0, h, fh):
        for fx in range(0, w, fw):
            a = alpha[fy : fy + fh, fx : fx + fw]
            if not tiles_x:
                assert not a[:, :PAD].any() and not a[:, -PAD:].any(), f"{name}: no side padding"
            if not tiles_y:
                assert not a[:PAD].any() and not a[-PAD:].any(), f"{name}: no top/bottom padding"


def contact_sheet(images):
    """Every texture on dark grey and on an orange checker, large and 64 px."""
    big, small, gap, label_h, cols = 300, 64, 12, 26, 3
    cell_w = 2 * big + small + 4 * gap
    cell_h = label_h + big + 2 * gap
    rows = -(-len(images) // cols)
    sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (24, 24, 28))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(18)

    def backdrop(size, orange):
        if not orange:
            return Image.new("RGB", (size, size), (58, 58, 62))
        yy, xx = np.mgrid[0:size, 0:size]
        dark = ((xx // 16 + yy // 16) % 2)[:, :, None]
        tile = np.where(dark, (196, 104, 30), (232, 132, 44)).astype(np.uint8)
        return Image.fromarray(tile, "RGB")

    def show(img, size, orange, at):
        bg = backdrop(size, orange)
        fit = img.copy()
        fit.thumbnail((size, size), Image.Resampling.LANCZOS)  # keeps the aspect
        bg.paste(fit, ((size - fit.width) // 2, (size - fit.height) // 2), fit)
        sheet.paste(bg, at)

    for k, (name, img) in enumerate(images.items()):
        x0, y0 = (k % cols) * cell_w + gap, (k // cols) * cell_h + gap
        draw.text((x0, y0), f"{name}  {img.width}x{img.height}", fill=(235, 235, 235), font=font)
        y1 = y0 + label_h
        show(img, big, False, (x0, y1))
        show(img, big, True, (x0 + big + gap, y1))
        show(img, small, False, (x0 + 2 * (big + gap), y1))
        show(img, small, True, (x0 + 2 * (big + gap), y1 + small + gap))
    return sheet


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    images = {}
    for name, (make, tiles_x, tiles_y, frame) in TEXTURES.items():
        img = make()
        check(name, img, tiles_x, tiles_y, frame)
        img.save(OUT / f"{name}.png")
        images[name] = img
        print(f"{name}.png  {img.width}x{img.height}")
    contact_sheet(images).save(OUT / "contact_sheet.png")
    print("contact_sheet.png")


if __name__ == "__main__":
    main()
