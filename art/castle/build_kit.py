"""Fallen-castle kit. blender -b --python art/castle/build_kit.py -- art/castle/out [PieceName ...]
Writes atlas.png, <Piece>.glb and <Piece>.blend per piece, and kit_info.json (tris, size, bounds)."""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import castle_atlas  # noqa: E402
import castle_lib as L  # noqa: E402
from castle_lib import DARK, DIRT, PALE, SLATE, SOOT, VOID, WOOD, Piece, pointed_arch  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1 :]
OUT = os.path.abspath(args[0])
ONLY = args[1:]
os.makedirs(OUT, exist_ok=True)
ATLAS = os.path.join(OUT, "atlas.png")
castle_atlas.build(ATLAS)
L.MAT_PNG = ATLAS
TAU = 2 * math.pi


def crown(p, cx, cy, r, z, n, w, depth, h, broken=None, skip=()):
    """Merlons round a round tower top at radius r."""
    for i in range(n):
        if i in skip:
            continue
        a = TAU * (i + 0.5) / n
        hh = (broken or {}).get(i, h)
        tz = None
        if broken and i in broken:
            tz = (0, p.rng.uniform(-0.5, 0.3), p.rng.uniform(-0.9, 0), -0.3)
        p.box(cx + r * math.cos(a), cy + r * math.sin(a), z, w, depth, hh, rot=a + math.pi / 2, taper=0.9, tz=tz)


def rect_merlons(p, half, z, per_side, w, depth, h, broken=None, skip=(), inset=0.9, cx=0.0, cy=0.0):
    """Merlons along the four sides of a square (half = half side) , indices run side by side."""
    idx = 0
    corners = [(-half, -half), (half, -half), (half, half), (-half, half)]
    for s in range(4):
        a, b = corners[s], corners[(s + 1) % 4]
        for i in range(per_side):
            f = (i + 0.5) / per_side
            x, y = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
            nx, ny = (b[1] - a[1]) / (2 * half), -(b[0] - a[0]) / (2 * half)
            x, y = x - nx * inset, y - ny * inset
            if idx not in skip:
                hh = (broken or {}).get(idx, h)
                tz = None
                if broken and idx in broken:
                    tz = (0, p.rng.uniform(-0.5, 0.3), p.rng.uniform(-0.9, 0), -0.3)
                p.box(cx + x, cy + y, z, w, depth, hh, rot=math.atan2(b[1] - a[1], b[0] - a[0]), taper=0.9, tz=tz)
            idx += 1


def slit_windows(p, faces, zs, w, h, frame=True, fam=VOID):
    for c, nrm in faces:
        for z in zs:
            p.window(c, nrm, z, w, h, fam=fam, frame=frame)


def rubble(p, pts, size=(2.6, 2.0, 1.7), seed=3):
    for i, (x, y) in enumerate(pts):
        r = p.rng
        # one big block plus a smaller one beside it, so piles read as fallen masonry rather than single crates
        for k, (m, dx, dy) in enumerate(((1.7, 0, 0), (0.8, 1.0, 0.8))):
            s = [size[0] * m * r.uniform(0.7, 1.4), size[1] * m * r.uniform(0.7, 1.3), size[2] * m * r.uniform(0.7, 1.3)]
            p.tilted(x + dx * size[0] * 0.8, y + dy * size[1] * 0.8, *s,
                     eul=(r.uniform(-0.5, 0.5), r.uniform(-0.5, 0.5), r.uniform(0, 3.1)), ground=0.0, bev=0.18)


# ---------------------------------------------------------------- pieces
def keep():
    p = Piece("Keep", 11)
    H, W = 36.0, 60.0
    h = H / 2
    p.box(0, 0, 0, H, H, W, taper=0.965, lean=(0.25, -0.15), tz=(0, -0.3, 0.2, 0.4), bev=0.5, jit=0.05)
    # plinth step
    p.box(-11.75, 0, 0, 15.5, H + 3, 3.2, taper=0.98, bev=0.4)
    p.box(11.75, 0, 0, 15.5, H + 3, 3.2, taper=0.98, bev=0.4)
    p.box(0, 4, 0, 8, H - 5, 3.2, taper=0.98, bev=0.4)  # plinth gap in front of the door
    # corner buttresses (the NE corner carries the spire)
    for sx, sy in ((-1, -1), (1, -1), (-1, 1)):
        p.box(sx * (h - 0.3), sy * (h - 0.3), 0, 6.4, 6.4, 50, taper=0.55, tz=(0, 0, -1.2, 0.5), bev=0.4, rot=math.radians(45 * 0))
    # mid-face buttresses on the south face
    for x in (-8, 8):
        p.box(x, -h - 0.6, 0, 3.0, 3.2, 38, taper=0.55, bev=0.3, jit=0.05)
    # crown: a thicker parapet lip and crenellations, one section broken, some gone
    p.box(0, 0, 57.4, H + 1.6, H + 1.6, 1.8, taper=0.98, bev=0.3)
    rect_merlons(p, h + 0.4, 59.2, 7, 2.5, 1.6, 3.6, broken={3: 2.0, 4: 1.2, 6: 1.6, 12: 2.4, 15: 1.0, 20: 1.5, 26: 2.2}, skip={5, 13, 14, 21, 22, 24})
    # arched door and narrow windows
    p.window((0, -h * 0.965 + 0.1), (0, -1), 0, 6.0, 10.0, frame=True)
    S = 0.965
    for z in (22, 38):
        for x in (-9, 9):
            p.window((x, -h * S + 0.1 - z * 0.0), (0, -1), z, 2.4, 6.0)
    for z in (18, 33, 47):
        p.window((-h * S + 0.1, 0), (-1, 0), z, 2.4, 6.0)
        p.window((0, h * S - 0.1), (0, 1), z, 2.4, 6.0)
        p.window((h * S - 0.1, -8), (1, 0), z, 2.4, 6.0)
    # signature spire on the NE corner: four walls, east wall broken away, jagged top
    cx, cy, w = 23.0, 23.0, 14.0
    t = 2.4
    r = p.rng
    wt = 0.97

    def spire_wall(x, y, sx, sy, hz, tz):
        p.box(x, y, 0, sx, sy, hz, taper=wt, tz=tz, bev=0.4, jit=0.1)

    spire_wall(cx, cy + w / 2 - t / 2, w, t, 108, (0, -4, -9, 2))
    spire_wall(cx, cy - w / 2 + t / 2, w, t, 96, (2, 0, -7, -3))
    spire_wall(cx - w / 2 + t / 2, cy, t, w - 2 * t, 104, (-6, -1, 1, -8))
    spire_wall(cx + w / 2 - t / 2, cy, t, w - 2 * t, 30, (0, 0.6, -2.5, 1.6))
    p.box(cx, cy, 0, w - 2 * t, w - 2 * t, 0.6, fam=DIRT)
    # a few sooted floor beams stub out of the open side
    for z in (40, 62):
        p.box(cx + 1.0, cy, z, 8.4, 1.0, 0.9, fam=WOOD, bev=0.0)
    for z in (22, 44, 66, 88):
        p.window((cx, cy - w / 2 * wt + 0.1), (0, -1), z, 2.0, 5.0)
        p.window((cx - w / 2 * wt + 0.1, cy), (-1, 0), z + 6, 2.0, 5.0)
    rubble(p, [(cx + 10, cy + 1), (cx + 12.5, cy - 3), (-h - 3, -h - 2), (-h - 1, h + 4), (6, -h - 4)], size=(3.2, 2.4, 2.0))
    return p


def gatehouse():
    p = Piece("GateHouse", 21)
    tw, od = 18.0, 22.0
    cxs = od / 2 + tw / 2
    TH = 37.0  # body height; merlons add 3.4 so the towers read 40
    for sgn in (-1, 1):
        p.box(sgn * cxs, 0, 0, tw, tw, TH, taper=0.96, lean=(0.1 * sgn, 0.0), bev=0.45, jit=0.05)
        p.box(sgn * cxs, 0, 0, tw + 1.4, tw + 1.4, 3.0, taper=0.98, bev=0.35)
        for b in (-1, 1):  # corner pilasters on the outer corners
            p.box(sgn * (cxs + tw / 2 - 0.4), b * (tw / 2 - 0.4), 0, 2.6, 2.6, 32, taper=0.6, bev=0.3)
    # bridge/lintel block 10 tall over the pointed arch opening, flush with both towers
    arch = pointed_arch(od / 2, 8.0, 4)
    outline = arch + [(od / 2, TH), (-od / 2, TH)]
    p.prof(outline, (0, 0), (1, 0), -tw / 2 * 0.97, tw / 2 * 0.97, bev=0.35, flush_ends=True, h=TH)
    # crowns: both towers plus the bridge, one section broken
    for sgn in (-1, 1):
        broken = {5: 1.8, 6: 1.0} if sgn < 0 else None
        skip = {7, 14} if sgn < 0 else {3}
        rect_merlons(p, tw / 2 * 0.96 - 0.7, TH, 4, 2.4, 1.5, 3.4, broken=broken, skip=skip, cx=sgn * cxs)
    for sy in (-1, 1):
        for i in range(3):
            x = -6 + 6 * i
            p.box(x, sy * (tw / 2 * 0.97 - 0.7), TH, 2.6, 1.5, 3.4, taper=0.9)
    # arrow slits and a window row
    for sgn in (-1, 1):
        for z in (14, 26):
            p.window((sgn * cxs, -tw / 2 * 0.97 + 0.15), (0, -1), z, 0.9, 5.0, frame=True)
            p.window((sgn * cxs, tw / 2 * 0.97 - 0.15), (0, 1), z, 0.9, 5.0, frame=True)
        p.window((sgn * (cxs + tw / 2 * 0.97 - 0.15), 0), (sgn, 0), 20, 0.9, 5.0, frame=True)
    p.window((0, -tw / 2 * 0.97 + 0.1), (0, -1), 29.5, 1.2, 4.0, frame=False)  # slit over the arch
    # separate tintable gate: heavy wooden pointed-arch leaf in the opening
    g = p.part("Gate", 5)
    gw = od / 2 - 0.5
    ga = pointed_arch(gw, 8.6, 4)
    g.prof([(-gw, 0.0), (gw, 0.0)] + ga[::-1], (0, 0), (1, 0), -1.4, 1.4, fam=WOOD, bev=0.12, flush_ends=False, h=30.0)
    for x in (-5.5, -1.8, 1.8, 5.5):  # barred cross-planks
        g.box(x, -1.7, 0.3, 0.7, 0.5, 9.5, fam=DARK, jit=0.02)
    return p


def tower_intact():
    p = Piece("TowerIntact", 31)
    seg = 24
    p.ring(0, 0, [(0, 10.6), (30, 10.0), (46.6, 9.7), (46.6, 10.9), (49.2, 10.9)], seg=seg, jit=0.012, lean=(0.3, 0.15), ncell=4)
    crown(p, 0, 0, 10.3, 49.2, 12, 3.7, 1.7, 2.8, broken={4: 1.4}, skip={9})
    for k, z in enumerate((14, 26, 38, 22, 34)):
        a = TAU * (k * 0.21 + 0.13)
        r = 10.4 - 0.02 * z
        p.window((r * math.cos(a), r * math.sin(a)), (math.cos(a), math.sin(a)), z, 1.9, 4.2, frame=True)
    p.window((0, -10.9), (0, -1), 0, 4.0, 6.5, frame=True)
    return p


def tower_broken():
    p = Piece("TowerBroken", 41)
    seg = 24
    rng = p.rng
    a0 = math.radians(40)
    breach_c = math.radians(255)
    top_o, top_i = [], []
    for k in range(seg):
        a = TAU * k / seg
        base = 36.0 + 6.0 * math.cos(a - a0)
        d = abs((a - breach_c + math.pi) % TAU - math.pi)
        hz = base + rng.uniform(-2.2, 2.2)
        if d < math.radians(40):
            hz = 13.0 + d * 6.0 + rng.uniform(-1, 1)
        top_o.append(max(8.0, hz))
        top_i.append(max(7.0, hz + rng.uniform(-1.8, 1.0)))
    p.tube(0, 0, 11.0, 8.5, seg, top_o, top_i, jit=0.015)
    # 7 fallen blocks round the breach and the base
    pts = []
    for i in range(7):
        a = breach_c + math.radians(-60 + 20 * i + rng.uniform(-5, 5))
        r = 14.5 + rng.uniform(-0.5, 4.5)
        pts.append((r * math.cos(a), r * math.sin(a)))
    rubble(p, pts, size=(3.4, 2.6, 2.4))
    for z in (14, 24):
        a = math.radians(40 + z * 3)
        p.window((10.7 * math.cos(a), 10.7 * math.sin(a)), (math.cos(a), math.sin(a)), z, 1.9, 4.2)
    return p


def wall_core(p, polygon, tz=None):
    p.prof(polygon, (0, 0), (1, 0), -3.0, 3.0, sf=0.45, sb=0.45, bev=0.3, h=18.0)


def wall_intact():
    p = Piece("WallRun_Intact", 51)
    poly = [(-12, 0), (12, 0), (12, 15.3), (-12, 15.3)]
    p.prof(poly, (0, 0), (1, 0), -3.0, 3.0, sf=0.45, sb=0.45, bev=0.3, h=16.0)
    p.box(0, 2.45, 15.3, 24, 0.7, 0.9, bev=0.0)  # inner lip of the wall-walk
    p.box(0, -3.45, 13.6, 23.6, 0.9, 1.2, bev=0.15)  # string course
    p.box(0, 3.4, 0, 3.4, 2.0, 13.0, taper=0.6, bev=0.25)
    p.box(-8, -3.5, 0, 3.0, 1.8, 11.0, taper=0.6, bev=0.25)
    for i in range(4):  # crenellations on the outer edge, 18 high overall
        p.box(-9 + 6 * i, -2.35, 15.3, 3.4, 1.6, 2.7, taper=0.9)
    return p


def _wall_poly_ragged(rng, h0, h1, miss=None):
    """Ragged wall top outline from x=-12..12 (counter-clockwise, bottom first)."""
    pts = [(-12.0, 0.0), (12.0, 0.0)]
    xs = [12, 9.5, 7, 4.5, 2, -0.5, -3, -5.5, -8, -10, -12]
    for i, x in enumerate(xs):
        f = i / (len(xs) - 1)
        hz = h0 + (h1 - h0) * f + rng.uniform(-2.2, 1.0)
        if miss and miss[0] <= x <= miss[1]:
            hz = rng.uniform(5.5, 7.5)
        if x in (12, -12):
            hz = h0 if x == 12 else h1
        pts.append((x, hz))
    return pts


def wall_broken():
    p = Piece("WallRun_Broken", 52)
    poly = _wall_poly_ragged(p.rng, 15.3, 14.0, miss=(-2.5, 3.5))
    p.prof(poly, (0, 0), (1, 0), -3.0, 3.0, sf=0.45, sb=0.45, bev=0.3, h=16.0)
    p.box(3.4, 3.4, 0, 3.4, 2.0, 12.0, taper=0.6, bev=0.25)
    for i, x in enumerate((-9.2, -5.8, 5.6, 9.2)):  # merlons only on the standing stretches
        p.box(x, -2.35, 14.6, 3.0, 1.6, 3.4 if i != 1 else 1.8, taper=0.9)
    p.box(-8, -3.5, 0, 3.0, 1.8, 10.0, taper=0.6, bev=0.25)
    rubble(p, [(-1.0, -4.6), (2.5, -5.0), (5.5, -4.4), (0.5, 4.6)], size=(2.4, 1.8, 1.6))
    return p


def wall_collapsed():
    p = Piece("WallRun_Collapsed", 53)
    rng = p.rng
    pts = [(-12.0, 0.0), (12.0, 0.0)]
    for x in (12, 9, 6, 3, 0, -3, -6, -9, -12):
        pts.append((float(x), rng.uniform(5.0, 9.0)))
    p.prof(pts, (0, 0), (1, 0), -3.0, 3.0, sf=0.4, sb=0.4, bev=0.25, h=9.0)
    rubble(p, [(-8, -4.6), (-4, -5.0), (0.5, -4.4), (4.5, -5.0), (8.5, -4.5), (-6, 4.6), (2, 5.0), (7, 4.5)], size=(2.8, 2.0, 1.8))
    return p


def gate_posts():
    p = Piece("GatePosts", 61)
    px = 13.0
    p.box(-px, 0, 0, 7.4, 7.4, 1.6, bev=0.25)
    p.box(px, 0, 0, 7.4, 7.4, 1.6, bev=0.25)
    p.box(-px, 0, 1.6, 6, 6, 20.4, taper=0.94, tz=(0, 0, 0, 0.3), bev=0.4, jit=0.04)  # tall post, 22 total
    p.box(px, 0, 1.6, 6, 6, 9.4, taper=0.97, tz=(2.4, -1.6, 1.0, -2.0), bev=0.4, jit=0.04)  # short broken post
    # start of a broken pointed arch springing from the tall post's inner face
    half, sp, r = 10.0, 13.0, 20.0
    ph = [math.radians(7 * i) for i in range(5)]
    inner = [(half - r * math.cos(a) - 0.0, sp + r * math.sin(a)) for a in ph]
    outer = [(half - (r + 6) * math.cos(a) + 0.0, sp + (r + 6) * math.sin(a)) for a in ph]
    # (u, z) with u = x; band thickness 6 along y
    band = inner + outer[::-1]
    p.prof(band, (0, 0), (1, 0), -3.0, 3.0, bev=0.3, flush_ends=False, h=30.0)
    rubble(p, [(px - 5, -4.5), (px + 2, 5.0), (-px + 5.5, 4.8)], size=(3.0, 2.4, 2.2))
    return p


def retain_wall():
    p = Piece("RetainWall_Straight", 71)
    # cross-section (u = depth from the road face, z) extruded 16 long; batter: 6 deep at the base, 4.6 at the top
    poly = [(-3.0, 0.0), (3.0, 0.0), (2.2, 14.5), (-1.6, 14.5)]
    p.prof(poly, (0, 0), (0, 1), -8.0, 8.0, bev=0.3, flush_ends=True, h=14.5)
    p.box(0, 0.3, 14.5, 16, 5.6, 1.5, bev=0.3, jit=0.03)
    for x in (-5.0, 5.0):
        p.prof([(-5.4, 0.0), (-2.2, 0.0), (-2.2, 12.0)], (0, 0), (0, 1), x - 1.2, x + 1.2, bev=0.25, flush_ends=False, h=12.0)
    return p


def cliff(name, across, hgt, seed):
    p = Piece(name, seed)
    p.smooth = True
    p.dome(0, 0, across / 2, across / 2 * 0.82, hgt, nz=14, ne=5, fam=DARK, noise=0.2, seed=seed, mode=2)
    xs = [v.co.x for v in p.bm.verts]
    k = across / (max(xs) - min(xs))  # noise widens the outline: rescale so it is `across` wide
    for v in p.bm.verts:
        v.co.x *= k
        v.co.y *= k
    return p


def house_intact():
    p = Piece("HouseIntact", 81)
    p.box(0, 0, 0, 12, 11, 9, taper=0.985, tz=(0, 0, 0.2, 0.1), bev=0.3, jit=0.03)
    p.prof([(-6.4, 9.0), (6.4, 9.0), (0.0, 14.8)], (0, 0), (0, 1), -6.8, 6.8, fam=SLATE, bev=0.15, cap_fam=(PALE, PALE), flush_ends=False, h=15.0)
    p.box(3.4, 1.5, 11.0, 1.7, 1.7, 5.2, fam=PALE, bev=0.15)
    p.window((0, -5.45), (0, -1), 0, 2.6, 4.6)
    p.window((-3.8, -5.45), (0, -1), 3.6, 1.5, 2.6)
    p.window((3.8, -5.45), (0, -1), 3.6, 1.5, 2.6)
    p.window((5.95, 0), (1, 0), 3.6, 1.5, 2.6)
    p.window((-5.95, 0), (-1, 0), 3.6, 1.5, 2.6)
    return p


def house_ruin():
    p = Piece("HouseRuin", 82)
    t = 1.1
    p.box(0, 5.5 - t / 2, 0, 12, t, 9, tz=(0, 0, -4.0, -1.5), bev=0.2, jit=0.04)  # north, tallest
    p.box(-6 + t / 2, 0, 0, t, 11 - 2 * t, 5.2, tz=(1.2, -1.0, -0.5, 0.8), bev=0.2, jit=0.04)  # west, low
    p.box(6 - t / 2, 0, 0, t, 11 - 2 * t, 7.4, tz=(-1, -3.2, 0.4, 1.0), bev=0.2, jit=0.04)  # east
    p.box(-3.7, -5.5 + t / 2, 0, 4.6, t, 3.6, tz=(0.4, -0.6, -1, 0.2), bev=0.2)  # south, door gap between
    p.box(3.7, -5.5 + t / 2, 0, 4.6, t, 2.4, tz=(-0.4, 0.2, 0.6, -0.5), bev=0.2)
    p.box(0, 0, 0, 10.8, 8.8, 0.35, fam=DIRT)
    rubble(p, [(-2, 1), (2.5, -1.5), (0.5, 3), (-3.5, -2.5)], size=(1.8, 1.4, 1.2))
    p.window((0, 5.5 - t - 0.05), (0, -1), 2.4, 1.5, 2.6)
    return p


PIECES = {
    "Keep": keep,
    "GateHouse": gatehouse,
    "TowerIntact": tower_intact,
    "TowerBroken": tower_broken,
    "WallRun_Intact": wall_intact,
    "WallRun_Broken": wall_broken,
    "WallRun_Collapsed": wall_collapsed,
    "GatePosts": gate_posts,
    "RetainWall_Straight": retain_wall,
    "CliffRock_A": lambda: cliff("CliffRock_A", 12, 7, 5),
    "CliffRock_B": lambda: cliff("CliffRock_B", 18, 10, 6),
    "CliffRock_C": lambda: cliff("CliffRock_C", 26, 14, 7),
    "HouseIntact": house_intact,
    "HouseRuin": house_ruin,
}

info = {}
for name, fn in PIECES.items():
    if ONLY and name not in ONLY:
        continue
    p = fn()
    meshes = [(p.name, p.build_mesh())] + [(q.name, q.build_mesh()) for q in p.parts.values()]
    tris, dim, mn, mx = L.export(meshes, OUT, name)
    info[name] = dict(tris=tris, total=sum(tris.values()), dim=[round(d, 1) for d in dim], min=[round(d, 1) for d in mn], max=[round(d, 1) for d in mx])
    print(name, info[name], flush=True)
path = os.path.join(OUT, "kit_info.json")
old = json.load(open(path)) if os.path.exists(path) else {}
old.update(info)
json.dump(old, open(path, "w"), indent=1)
