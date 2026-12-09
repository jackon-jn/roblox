"""Renders the anime cel-shaded VFX flipbook sheets (fire burst, flame loops, smoke, shockwave, slash, sparks, ember).

Run headless from the repo root (about a minute):
  /Applications/Blender.app/Contents/MacOS/Blender -b --python art/vfx/flipbooks.py
Only some sheets (the contact sheet is rebuilt from the PNGs on disk):
  FLIP_ONLY=fire_burst,ember /Applications/Blender.app/Contents/MacOS/Blender -b --python art/vfx/flipbooks.py

Writes art/vfx/textures/flip/<name>.png and flip/contact.png (review sheet, not a game texture).

How it works: every sheet is ONE Eevee render of one emission plane seen by an orthographic camera. The shader
works out which frame a pixel is in (cell -> time t) and where it is inside that frame (x, y), so a whole
8x8 sheet is drawn at once. Each effect is a scalar "heat" field f(x, y, t) built from gradients and 4D noise:
  alpha = f > 0                      hard edge; antialiased by Eevee's render samples, never blurred
  grey  = steps of f (cel bands)     white core, grey bands
  f     = shape - erosion(t) * noise the effect is eaten away by noise instead of fading
The plane emits (grey * alpha, alpha, 0) with the Raw view transform, so the PNG holds the exact numbers;
numpy then turns that into white/grey + straight alpha. All noise is seeded by fixed offsets: same output each run.

Loops (flame_loop, fire_column_loop, ember) use t = frame / N, so the frame after the last one IS the first.
One-shots use t = frame / (N - 1). Frames play left to right, top to bottom.
"""
import math
import os
import tempfile
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "textures", "flip")
TAU = 2 * math.pi
MARGIN = 6  # px of empty border inside every frame (checked after the render)
SAMPLES = 32  # Eevee samples = antialiasing of the hard cel edges

NT = None  # node tree being built


# ---------------------------------------------------------------- shader maths
class V:
    """A number inside the shader. Wraps a node socket so the effect formulas read like normal maths."""

    def __init__(self, s):
        self.s = s

    def __add__(self, o):
        return m("ADD", self, o)

    __radd__ = __add__

    def __sub__(self, o):
        return m("SUBTRACT", self, o)

    def __rsub__(self, o):
        return m("SUBTRACT", o, self)

    def __mul__(self, o):
        return m("MULTIPLY", self, o)

    __rmul__ = __mul__

    def __truediv__(self, o):
        return m("DIVIDE", self, o)

    def __rtruediv__(self, o):
        return m("DIVIDE", o, self)

    def __neg__(self):
        return m("MULTIPLY", self, -1.0)

    def __pow__(self, o):
        return m("POWER", self, o)

    def __gt__(self, o):  # 1 where true, else 0
        return m("GREATER_THAN", self, o)

    def __lt__(self, o):
        return m("LESS_THAN", self, o)

    def __abs__(self):
        return m("ABSOLUTE", self)


def plug(node, key, a):
    a = a.s if isinstance(a, V) else a
    if isinstance(a, (int, float)):
        node.inputs[key].default_value = a
    else:
        NT.links.new(a, node.inputs[key])


def m(op, *args, clamp=False):
    n = NT.nodes.new("ShaderNodeMath")
    n.operation, n.use_clamp = op, clamp
    for i, a in enumerate(args):
        plug(n, i, a)
    return V(n.outputs[0])


def sqrt(a):
    return m("SQRT", a)


def clamp01(a):
    return m("ADD", a, 0.0, clamp=True)


def smooth(a, b, x):
    """Smoothstep: 0 at x = a, 1 at x = b (a > b flips it)."""
    t = m("DIVIDE", x - a, b - a, clamp=True)
    return t * t * (3.0 - 2.0 * t)


def length(x, y):
    return sqrt(x * x + y * y)


def vec(x, y, z):
    n = NT.nodes.new("ShaderNodeCombineXYZ")
    for i, a in enumerate((x, y, z)):
        plug(n, i, a)
    return n.outputs[0]


def noise(x, y, z=0.0, w=0.0, scale=1.0, detail=2.0, rough=0.5, seed=0):
    """4D fractal noise, about 0..1 with mean 0.5. w is usually time. seed moves to another part of the noise."""
    n = NT.nodes.new("ShaderNodeTexNoise")
    n.noise_dimensions = "4D"
    plug(n, "Vector", vec(x, y, z + seed * 17.31))
    plug(n, "W", w)
    plug(n, "Scale", scale)
    plug(n, "Detail", detail)
    plug(n, "Roughness", rough)
    return V(n.outputs[0])


def voronoi(x, y, w, scale, smoothness=0.4):
    """Distance to the nearest cell point (smooth): round bumps, used for smoke puffs."""
    n = NT.nodes.new("ShaderNodeTexVoronoi")
    n.voronoi_dimensions, n.feature = "4D", "SMOOTH_F1"
    plug(n, "Vector", vec(x, y, 0.0))
    plug(n, "W", w)
    plug(n, "Scale", scale)
    plug(n, "Smoothness", smoothness)
    return V(n.outputs["Distance"])


def rand(k, seed):
    """One random number 0..1 per whole number k."""
    n = NT.nodes.new("ShaderNodeTexWhiteNoise")
    n.noise_dimensions = "2D"
    plug(n, "Vector", vec(k, float(seed) + 0.5, 0.0))
    return V(n.outputs["Value"])


def cel(f, base, *steps):
    """Cel bands: grey = base, then jumps to each (threshold, grey) as f passes the threshold."""
    v, prev = base, base
    for threshold, grey in steps:
        v = v + (f > threshold) * (grey - prev)
        prev = grey
    return v


def ease_out(t, power):
    return 1.0 - (1.0 - t) ** power


# ---------------------------------------------------------------- the effects: f(x, y, t) -> (grey, alpha)
# x runs -1..1 across the frame, y runs -ymax..ymax (up is +), t runs 0..1 over the sheet.
def ridge(n, sharp=2.6):
    """Turns smooth noise into sharp crests (1 on the crest, 0 away from it): pointed flame tips, not blobs."""
    return clamp01(1.0 - abs(n - 0.5) * sharp)


def fire_burst(x, y, t, ymax):
    erode = smooth(0.4, 1.12, t)
    radius = 0.16 + 0.5 * ease_out(t, 3.5)
    # domain distortion: bend space so the outline is turbulent
    px = x + (noise(x, y, 0.0, t * 1.2, scale=2.0, seed=1) - 0.5) * 0.3
    py = y + (noise(x, y, 0.0, t * 1.2, scale=2.0, seed=2) - 0.5) * 0.3
    r = length(px, py)
    ux, uy = px / (r + 1e-4), py / (r + 1e-4)
    # noise that depends mostly on the direction = streaks along the radius = flame tongues
    tongue = ridge(noise(ux * 2.2, uy * 2.2, r * 0.8 - t * 1.2, t * 0.8, seed=3))
    lump = noise(px, py, 0.0, t * 1.5, scale=3.0, detail=3.0, seed=4)
    f = 1.0 - r / radius + (tongue - 0.45) * 1.1 * smooth(0.0, 0.15, t) + (lump - 0.5) * 0.7
    hole = ridge(noise(px, py, 0.0, t * 1.6, scale=2.6, detail=2.0, seed=5), 2.0)  # holes open as curved cracks
    f = f - erode * (hole * 1.3 - 0.3) - erode * clamp01(1.0 - r / radius) - erode**5.0  # also hollows out
    swirl = noise(px, py, 0.0, t * 2.0, scale=4.0, seed=6)  # so the inner bands are not copies of the outline
    heat = f + (swirl - 0.5) * 0.5 + (1.0 - t) ** 5.0 * 0.9 - erode * 0.25  # white-hot first, cools as it dies
    return cel(heat, 0.34, (0.25, 0.58), (0.55, 0.82), (0.9, 1.0)), f


def scroll_noise(x, y, t, loop, speed, scale, seed, detail=2.0):
    """Noise that scrolls upward and loops exactly: y is wrapped round a circle, so moving up by `loop`
    (which takes 1 / speed of the sheet) lands on the same noise. speed must be a whole number."""
    angle = (y / loop - t * speed) * TAU
    radius = loop / TAU  # keeps the noise the same size along y as along x
    return noise(x, m("COSINE", angle) * radius, m("SINE", angle) * radius, 0.0, scale=scale, detail=detail, seed=seed)


def flame(x, y, t, ymax, loop, width, point, licks):
    """A teardrop flame: round base, body that narrows to a swaying pointed tip, licks running up its sides.
    point: how early the body narrows (1 = straight cone, 0.5 = stays wide, then closes fast)."""
    c, s = m("COSINE", t * TAU), m("SINE", t * TAU)
    tall = 0.9 + 0.3 * noise(c * 0.9, s * 0.9, 0.0, 0.0, seed=15)  # the tip rises and falls (loops)
    u = (y + ymax * 0.85) / (ymax * 1.6) * tall  # 0 at the base, 1 at the tip
    px = x + (scroll_noise(x, y, t, loop, 1, 1.0, 11) - 0.5) * 1.4 * clamp01(u)  # the tip sways
    half = width * clamp01(1.0 - u) ** point * sqrt(smooth(0.0, 0.16, u)) + 1e-4  # half width at this height
    lick = ridge(scroll_noise(px * 2.2, y * 0.55, t, loop * 0.55, 1, 1.6, 12), 2.4)  # tall crests moving up
    fine = scroll_noise(px, y * 0.7, t, loop * 0.7, 2, 3.6, 13)
    body = 1.0 - abs(px) / half
    f = body + (lick - 0.42) * licks + (fine - 0.5) * 0.5
    heat = body - 1.0 - u + (lick - 0.42) * 0.4 + (fine - 0.5) * 0.3  # inner bands are smaller, lower teardrops
    return cel(heat, 0.34, (-0.95, 0.58), (-0.7, 0.82), (-0.45, 1.0)), f


def flame_loop(x, y, t, ymax):
    return flame(x, y, t, ymax, loop=4.0, width=0.44, point=1.1, licks=1.3)


def fire_column_loop(x, y, t, ymax):
    return flame(x, y, t, ymax, loop=6.0, width=0.6, point=0.65, licks=1.5)


def smoke_toon(x, y, t, ymax):
    erode = smooth(0.45, 1.0, t)
    radius = 0.28 + 0.38 * ease_out(t, 2.5)
    px = x + (noise(x, y, 0.0, t, scale=1.8, seed=21) - 0.5) * 0.2
    py = y + (noise(x, y, 0.0, t, scale=1.8, seed=22) - 0.5) * 0.2 - t * 0.06  # drifts up a little
    qx, qy = px / radius, py / radius  # the puffs grow with the cloud
    puff = voronoi(qx, qy, t * 0.5, 2.1, 0.25)
    f = (1.0 - length(qx, qy)) * 1.6 + (0.6 - puff) * 1.3
    # light from the top left: a point is lit when a step towards the light moves away from its puff centre
    lit = voronoi(qx - 0.13, qy + 0.13, t * 0.5, 2.1, 0.25) - puff
    hole = noise(px, py, 0.0, t * 1.4, scale=2.6, detail=2.5, seed=23)
    f = f - erode * (hole * 3.2 - 0.5) - erode**3.0 * 0.8
    grey = cel(lit, 0.64, (-0.005, 1.0))
    grey = grey + (f < 0.16) * (0.3 - grey)  # darker rim = the outline
    return grey, f


def shockwave(x, y, t, ymax):
    erode = smooth(0.4, 1.0, t)
    radius = 0.12 + 0.68 * ease_out(t, 2.5)
    thick = 0.1 * (1.0 - t) + 0.045
    r = length(x, y)
    ux, uy = x / (r + 1e-4), y / (r + 1e-4)
    r = r + (noise(ux * 1.6, uy * 1.6, 0.0, t * 1.5, seed=31) - 0.5) * 0.1
    gap = noise(ux * 2.6, uy * 2.6, 0.0, t * 1.0, detail=3.0, seed=32)  # depends on direction only: clean breaks
    s = (r - radius) / thick  # -1 inner edge .. +1 outer edge
    f = 1.0 - abs(s) - erode * (gap * 3.0 - 1.0) - erode**6.0 * 1.6
    # a thin echo ring behind the main one
    s2 = (r - radius * 0.72) / (thick * 0.4)
    echo = 0.8 - abs(s2) - smooth(0.1, 0.75, t) * (gap * 4.0 - 0.6)
    grey = cel(f + s * 0.5, 0.42, (0.2, 0.72), (0.75, 1.0))  # the leading (outer) edge is the hottest
    grey = grey + (f < 0.0) * (0.55 - grey)
    return grey, m("MAXIMUM", f, echo)


def slash_arc(x, y, t, ymax):
    start, sweep, outer = math.radians(172), math.radians(160), 0.9
    yc = y + 0.42  # the arc's centre sits below the frame centre
    r = length(x, yc)
    a = m("ARCTAN2", yc, x)
    head = start - sweep * (0.05 + 0.95 * smooth(0.0, 0.4, t))  # the blade tip: sweeps left to right, done at 40%
    s = (start - a) / (start - head)  # 0 at the tail, 1 at the blade tip
    inside = (s > 0.0) * (s < 1.0) * (yc > 0.0)
    sc = clamp01(s)
    thick = 0.18 * m("SINE", sc**1.4 * math.pi) + 1e-4  # pointed at both ends, fattest past the middle
    mid = outer - thick
    erode = smooth(0.38, 1.0, t)
    ribbon = noise(r * 9.0, a * 0.9 + t * 1.5, 0.0, t * 0.6, seed=41)  # stretched along the arc: ribbons
    speck = noise(x, yc, 0.0, t * 2.0, scale=7.0, seed=42)
    f = (thick - abs(r - mid)) * 6.0
    f = f - erode * (ribbon * 2.2 + speck * 0.8 - 0.9) - erode * (1.0 - sc) * 0.3 - erode**6.0 * 1.6
    streak = noise(r * 14.0, a * 0.6, 0.0, 0.0, seed=43)  # speed lines inside the smear
    f = f * inside - (1.0 - inside)
    grey = cel(f + (r - mid) * 4.0 + (streak - 0.5) * 0.5, 0.42, (0.3, 0.7), (0.75, 1.0))  # outer edge hottest
    return grey, f


def spark_burst(x, y, t, ymax):
    r = length(x, y)
    turn = m("ARCTAN2", y, x) / TAU + 0.5  # 0..1 round the circle
    best = None
    for count, seed in ((13, 51), (9, 57), (6, 63)):
        g = m("FRACT", turn + seed * 0.137) * count
        k = m("FLOOR", g)
        side = (m("FRACT", g) - 0.5 - (rand(k, seed + 1) - 0.5) * 0.5) * (TAU / count) * r  # distance off the needle's line
        speed = 0.5 + 0.42 * rand(k, seed)
        delay = rand(k, seed + 2) * 0.15
        tt = m("DIVIDE", t - delay, 1.0 - delay, clamp=True)
        head = speed * ease_out(tt, 2.5)
        long = speed * 0.9 * smooth(0.0, 0.2, tt) * (1.0 - tt) ** 0.8 + 1e-4  # stretches, then shrinks to nothing
        along = (r - (head - long)) / long  # 0 at the tail, 1 at the head
        on = (along > 0.0) * (along < 1.0) * (rand(k, seed + 3) > 0.15)
        width = (0.022 + 0.03 * rand(k, seed + 4)) * (1.0 - tt * 0.6) * along * smooth(1.0, 0.85, along)  # pointed tail
        f = ((width - abs(side)) / 0.04 + (along - 0.6) * 0.4) * on - (1.0 - on)
        best = f if best is None else m("MAXIMUM", best, f)
    # a spiky core flash for the first frames
    spikes = ridge(noise(x / (r + 1e-4) * 3.0, y / (r + 1e-4) * 3.0, 0.0, 0.0, seed=65), 3.0)
    flash = 1.0 - r / ((0.12 + 0.45 * spikes) * (1.0 - smooth(0.0, 0.16, t)) + 1e-4)
    f = m("MAXIMUM", best, flash)
    return cel(f, 0.55, (0.3, 1.0)), f


def ember(x, y, t, ymax):
    c, s = m("COSINE", t * TAU), m("SINE", t * TAU)  # time goes round a circle, so the flicker loops
    px = x + (noise(x, y, c * 0.5, s * 0.5, scale=1.6, seed=71) - 0.5) * 0.35
    py = y + (noise(x, y, c * 0.5, s * 0.5, scale=1.6, seed=72) - 0.5) * 0.35
    flick = noise(c * 1.1, s * 1.1, 0.0, 0.0, seed=73)
    radius = 0.42 + (flick - 0.5) * 0.5
    wobble = noise(px, py, c * 0.7, s * 0.7, scale=2.2, seed=74)
    d = length(px, py) * 0.6 + (abs(px) + abs(py)) * 0.4  # between a disc and a diamond: reads as a glint
    f = 1.0 - d / radius + (wobble - 0.5) * 0.8
    return cel(f, 0.4, (0.28, 0.7), (0.62, 1.0)), f


# name: (effect, columns, rows, frame width, frame height, loops)
SHEETS = {
    "fire_burst": (fire_burst, 8, 8, 256, 256, False),
    "flame_loop": (flame_loop, 8, 8, 256, 256, True),
    "smoke_toon": (smoke_toon, 8, 8, 256, 256, False),
    "shockwave": (shockwave, 8, 8, 256, 256, False),
    "slash_arc": (slash_arc, 8, 8, 256, 256, False),
    "spark_burst": (spark_burst, 8, 8, 256, 256, False),
    "ember": (ember, 4, 4, 128, 128, True),
    "fire_column_loop": (fire_column_loop, 8, 4, 256, 512, True),
}


# ---------------------------------------------------------------- scene, render, images
def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = SAMPLES
    scene.render.filter_size = 1.0  # default 1.5 px softens the cel edges
    scene.render.dither_intensity = 0.0
    scene.view_settings.view_transform = "Raw"  # numbers out = numbers in (no tone curve, no sRGB curve)
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "16"
    scene.world = bpy.data.worlds.new("black")
    scene.world.color = (0, 0, 0)
    bpy.ops.mesh.primitive_plane_add(size=2)
    plane = bpy.context.object
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 2.0
    cam.location = (0, 0, 2)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, plane


def build_material(name):
    """The whole sheet as one material: cell -> t, position in the cell -> x, y, then the effect."""
    global NT
    effect, cols, rows, fw, fh, loops = SHEETS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    NT = mat.node_tree
    NT.nodes.clear()
    uv = NT.nodes.new("ShaderNodeSeparateXYZ")
    NT.links.new(NT.nodes.new("ShaderNodeTexCoord").outputs["UV"], uv.inputs[0])
    gx, gy = V(uv.outputs[0]) * cols, (1.0 - V(uv.outputs[1])) * rows  # gy counts rows from the top
    ymax = fh / fw
    x = m("FRACT", gx) * 2.0 - 1.0
    y = (1.0 - m("FRACT", gy) * 2.0) * ymax
    count = cols * rows
    t = (m("FLOOR", gy) * cols + m("FLOOR", gx)) / (count if loops else count - 1)

    grey, f = effect(x, y, t, ymax)
    # nothing may reach the frame border: push the field down smoothly near it, so shapes erode, not clip
    safe = 1.0 - (MARGIN + 4) / (fw / 2)
    edge = m("MAXIMUM", abs(x), abs(y) - (ymax - 1.0))
    alpha = (f - smooth(safe - 0.12, safe, edge) * 6.0) > 0.0

    emit = NT.nodes.new("ShaderNodeEmission")
    NT.links.new(vec(grey * alpha, alpha, 0.0), emit.inputs["Color"])
    NT.links.new(emit.outputs[0], NT.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    return mat


def read_image(path):
    """PNG -> float array (height, width, 4), top row first, numbers as stored in the file."""
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)[::-1]


def write_image(path, rgba):
    """uint8 array (height, width, 4), top row first -> PNG with straight alpha."""
    h, w = rgba.shape[:2]
    img = bpy.data.images.new("out", w, h, alpha=True)
    img.pixels.foreach_set((rgba[::-1].astype(np.float32) / 255.0).ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    bpy.data.images.remove(img)


def render_sheet(scene, plane, name, tmp):
    _, cols, rows, fw, fh, _ = SHEETS[name]
    plane.data.materials.clear()
    plane.data.materials.append(build_material(name))
    scene.render.resolution_x, scene.render.resolution_y = cols * fw, rows * fh
    scene.render.resolution_percentage = 100
    scene.render.filepath = os.path.join(tmp, name + ".png")
    bpy.ops.render.render(write_still=True)
    raw = read_image(scene.render.filepath)
    alpha = raw[..., 1]
    grey = np.where(alpha > 1e-4, raw[..., 0] / np.maximum(alpha, 1e-4), 0.0)  # undo the premultiply
    # give the transparent pixels next to a shape that shape's grey, so texture filtering has no dark fringe
    known = alpha > 1e-4
    for _ in range(4):
        near = [np.roll(a, shift, axis) for a in (grey * known, known) for axis in (0, 1) for shift in (1, -1)]
        grey = np.where(known, grey, np.maximum.reduce(near[:4]))
        known = known | np.logical_or.reduce(near[4:])
    g8 = np.round(np.clip(grey, 0, 1) * 255).astype(np.uint8)
    a8 = np.round(np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    write_image(os.path.join(OUT, name + ".png"), np.dstack([g8, g8, g8, a8]))


def frames_of(name, rgba):
    _, cols, rows, fw, fh, _ = SHEETS[name]
    return [rgba[r * fh : (r + 1) * fh, c * fw : (c + 1) * fw] for r in range(rows) for c in range(cols)]


def check(name):
    """Fails loudly if a sheet breaks the rules the game relies on. Returns a line for the report."""
    _, cols, rows, fw, fh, loops = SHEETS[name]
    path = os.path.join(OUT, name + ".png")
    rgba = np.round(read_image(path) * 255).astype(np.uint8)
    assert rgba.shape == (rows * fh, cols * fw, 4), (name, rgba.shape)
    assert (rgba[..., 0] == rgba[..., 1]).all() and (rgba[..., 0] == rgba[..., 2]).all(), name + ": not grey"
    cover = []
    for i, fr in enumerate(frames_of(name, rgba)):
        a = fr[..., 3].copy()
        cover.append((a > 127).mean())
        a[MARGIN:-MARGIN, MARGIN:-MARGIN] = 0
        assert a.max() == 0, f"{name}: frame {i} draws inside the {MARGIN} px margin"
    assert max(cover) > 0.03, name + ": empty sheet"
    assert min(cover[: len(cover) // 2]) > 0, name + ": an empty frame in the first half"
    if loops:
        assert min(cover) > 0.01, name + ": a loop frame is empty"
    else:
        assert cover[-1] < 0.25 * max(cover), name + ": one-shot does not die out"
    kb = os.path.getsize(path) / 1024
    assert kb < 2048, f"{name}: {kb:.0f} KB, over the 2 MB target"
    return f"{name:18} {cols * fw}x{rows * fh}  {cols}x{rows} frames of {fw}x{fh}  {kb:6.0f} KB"


# ---------------------------------------------------------------- contact sheet
def fit(img, box):
    """Shrink (average) or grow (repeat pixels) by a whole factor so the image fits a box x box square; centre it."""
    h, w = img.shape[:2]
    big = max(h, w)
    if big > box:
        k = -(-big // box)
        img = img[: h // k * k, : w // k * k].reshape(h // k, k, w // k, k, -1).mean(axis=(1, 3))
    elif box // big > 1:
        img = img.repeat(box // big, 0).repeat(box // big, 1)
    h, w = img.shape[:2]
    out = np.zeros((box, box, img.shape[2]), np.float32)
    out[(box - h) // 2 : (box - h) // 2 + h, (box - w) // 2 : (box - w) // 2 + w] = img
    return out


def over(rgba, colour):
    a = rgba[..., 3:4]
    return rgba[..., :3] * a + np.array(colour, np.float32) * (1 - a)


def contact():
    """One row per sheet: the whole sheet, then 6 evenly spaced frames on dark (top) and on orange (bottom)."""
    dark, orange, cell, gap = (0.09, 0.09, 0.11), (0.91, 0.5, 0.15), 256, 8
    rows = []
    for name in SHEETS:
        path = os.path.join(OUT, name + ".png")
        if not os.path.exists(path):
            continue
        rgba = read_image(path)
        frames = frames_of(name, rgba)
        picks = [frames[round(i * (len(frames) - 1) / 5)] for i in range(6)]
        row = np.full((2 * cell, 8 * cell + gap, 3), 0.04, np.float32)
        row[:, : 2 * cell] = over(fit(rgba, 2 * cell), dark)
        for i, fr in enumerate(picks):
            small = fit(fr, cell)
            x0 = 2 * cell + gap + i * cell
            row[:cell, x0 : x0 + cell] = over(small, dark)
            row[cell:, x0 : x0 + cell] = over(small, orange)
        rows.append(row)
        rows.append(np.full((gap, row.shape[1], 3), 0.04, np.float32))
    sheet = np.vstack(rows[:-1])
    rgba = np.dstack([sheet, np.ones(sheet.shape[:2], np.float32)])
    write_image(os.path.join(OUT, "contact.png"), np.round(rgba * 255).astype(np.uint8))


def main():
    start = time.time()
    os.makedirs(OUT, exist_ok=True)
    only = [n for n in os.environ.get("FLIP_ONLY", "").split(",") if n]
    assert all(n in SHEETS for n in only), f"FLIP_ONLY: unknown sheet in {only}; choose from {list(SHEETS)}"
    scene, plane = setup_scene()
    with tempfile.TemporaryDirectory() as tmp:
        for name in only or SHEETS:
            t0 = time.time()
            render_sheet(scene, plane, name, tmp)
            print(f"rendered {name} in {time.time() - t0:.1f} s")
    contact()
    for name in only or SHEETS:
        print(check(name))
    print(f"done in {time.time() - start:.1f} s")


main()
