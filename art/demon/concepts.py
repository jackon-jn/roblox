"""Renders three Demon silhouette concepts (art/demon/DESIGN.md: A faithful, B demon lord, C winged) as flat
blockouts, for the user to choose a direction before any detailed modelling.

Run: /Applications/Blender.app/Contents/MacOS/Blender -b --python art/demon/concepts.py -- <out folder>
Writes concepts_front.png and concepts_back.png (3/4 views, flat colours with outlines) and concepts_silhouette.png.
Same space as build.py: designed in Roblox studs (Y up, faces -Z, right is +X), rb() converts to Blender.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else "concepts_out")
os.makedirs(OUT, exist_ok=True)

COAT = (0.07, 0.055, 0.09)
COAT_EDGE = (0.16, 0.12, 0.2)
CRIMSON = (0.55, 0.04, 0.1)
CRIMSON_LIGHT = (0.85, 0.15, 0.2)
WHITE = (0.93, 0.92, 0.96)
SKIN = (0.06, 0.03, 0.05)
HORN_TIP = (0.03, 0.02, 0.03)
GLOW = (1.0, 0.15, 0.18)

BODY = {
    "Head": ((0, 4.867, 0), (1.24, 1.2, 1.2)),
    "UpperTorso": ((0, 3.442, 0), (1.98, 1.7, 1.06)),
    "LowerTorso": ((0, 2.393, 0), (1.99, 0.42, 1.02)),
    "LeftUpperArm": ((-1.472, 3.621, 0), (1.0, 1.24, 1.0)),
    "RightUpperArm": ((1.472, 3.621, 0), (1.0, 1.24, 1.0)),
    "LeftLowerArm": ((-1.472, 2.991, 0), (0.97, 1.12, 0.97)),
    "RightLowerArm": ((1.472, 2.991, 0), (0.97, 1.12, 0.97)),
    "LeftHand": ((-1.472, 2.327, 0), (0.98, 0.32, 1.02)),
    "RightHand": ((1.472, 2.327, 0), (0.98, 0.32, 1.02)),
    "LeftUpperLeg": ((-0.498, 1.721, 0), (0.99, 1.36, 0.98)),
    "RightUpperLeg": ((0.498, 1.721, 0), (0.99, 1.36, 0.98)),
    "LeftLowerLeg": ((-0.498, 0.858, 0), (0.96, 1.3, 0.95)),
    "RightLowerLeg": ((0.498, 0.859, 0), (0.96, 1.3, 0.95)),
    "LeftFoot": ((-0.498, 0.156, 0), (1.06, 0.31, 1.1)),
    "RightFoot": ((0.498, 0.156, 0), (1.06, 0.31, 1.1)),
}

MATS = {}
SHIFT = [0.0]  # x offset of the concept being built (Roblox studs)


def rb(x, y, z):
    return Vector((-(x + SHIFT[0]), z, y))


def mat(colour):
    key = tuple(round(c, 3) for c in colour)
    if key not in MATS:
        m = bpy.data.materials.new(f"m{len(MATS)}")
        m.diffuse_color = (*colour, 1)
        MATS[key] = m
    return MATS[key]


def link(name, bm, colour):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat(colour))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def box(center, size, colour, bevel=0.06):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1])) + rb(*center)
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=3, affect="EDGES")
    return link("box", bm, colour)


def bezier(p0, p1, p2, p3, n=14):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        u = 1 - t
        pts.append(tuple(u**3 * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t**3 * p3[k] for k in range(3)))
    return pts


def tube(path, radius_of, colour, sides=12, flatten=1.0, tip_colour=None):
    bm = bmesh.new()
    rings = []
    n = len(path)
    for i, p in enumerate(path):
        t = i / (n - 1)
        a = (Vector(path[min(i + 1, n - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
        ref = Vector((0, 1, 0)) if abs(a.y) < 0.9 else Vector((1, 0, 0))
        side = a.cross(ref).normalized()
        up = side.cross(a).normalized()
        r = radius_of(t)
        rings.append([bm.verts.new(rb(*(Vector(p) + side * math.cos(2 * math.pi * k / sides) * r
                                       + up * math.sin(2 * math.pi * k / sides) * r * flatten)))
                      for k in range(sides)])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = link("tube", bm, colour)
    if tip_colour:  # second material on the last third, for horn tips
        ob.data.materials.append(mat(tip_colour))
        cut = n * 2 // 3
        for f in ob.data.polygons:
            if f.index < (n - 1) * sides and f.index // sides >= cut:
                f.material_index = 1
    return ob


def sheet(rows_fn, colour, thickness=0.06):
    """A cloth panel from a function v -> list of Roblox points across (top to bottom)."""
    bm = bmesh.new()
    grid = [[bm.verts.new(rb(*p)) for p in rows_fn(j / 10)] for j in range(11)]
    for j in range(10):
        for i in range(len(grid[j]) - 1):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    ob = link("sheet", bm, colour)
    s = ob.modifiers.new("s", "SOLIDIFY")
    s.thickness = thickness
    return ob


def face():
    for side in (1, -1):  # glowing slanted eyes
        bm = bmesh.new()
        for p in ((0.45 * side, 5.07, -0.61), (0.13 * side, 4.96, -0.61), (0.15 * side, 4.88, -0.61),
                  (0.43 * side, 4.97, -0.61)):
            bm.verts.new(rb(*p))
        bm.faces.new(bm.verts)
        link("eye", bm, GLOW)
    bm = bmesh.new()  # wide jagged grin
    top, bot = [], []
    for i in range(13):
        x = -0.52 + i * (1.04 / 12)
        top.append(bm.verts.new(rb(x, 4.66 - 0.04 * abs(x) ** 0.5 + (0.0 if i % 2 else -0.07), -0.611)))
        bot.append(bm.verts.new(rb(x * 0.92, 4.5 + 0.12 * (abs(x) / 0.52) ** 2 + (0.06 if i % 2 else 0.0), -0.611)))
    for i in range(12):
        bm.faces.new((top[i], top[i + 1], bot[i + 1], bot[i]))
    link("grin", bm, WHITE)


def base_body():
    for name, (c, s) in BODY.items():
        colour = SKIN if name in ("Head", "LeftHand", "RightHand") else COAT
        box(c, s, colour, bevel=0.2 if name == "Head" else 0.06)
    face()


def chest_x():
    for a, b in (((-0.72, 4.1), (0.72, 2.82)), ((0.72, 4.1), (-0.72, 2.82))):
        mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        length = math.dist(a, b)
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            lx, ly, lz = v.co.x * length, v.co.y * 0.24, v.co.z * 0.05
            v.co = rb(mid[0] + lx * math.cos(ang) - ly * math.sin(ang), mid[1] + lx * math.sin(ang) + ly * math.cos(ang),
                      -0.57 + lz)
        link("strap", bm, WHITE)


def crescent_horns(scale=1.0, forward=0.0, back=0.3):
    for side in (1, -1):
        path = bezier((0.5 * side, 5.3, 0.05), (1.3 * side * scale, 5.4, 0.05 - forward),
                      (1.45 * side * scale, 6.2 * scale + 5.3 * (1 - scale), 0.15 - forward),
                      (0.95 * side * scale, 6.95 * scale + 5.3 * (1 - scale), back - forward * 1.6))
        tube(path, lambda t: 0.3 * (1 - t) ** 0.8 + 0.015, CRIMSON, flatten=0.85, tip_colour=HORN_TIP)


def swept_horns():
    for side in (1, -1):
        path = bezier((0.45 * side, 5.35, -0.05), (1.0 * side, 6.0, 0.15), (1.2 * side, 6.9, 0.9), (0.9 * side, 7.2, 1.9))
        tube(path, lambda t: 0.32 * (1 - t) ** 0.8 + 0.015, CRIMSON, flatten=0.8, tip_colour=HORN_TIP)


def hair_block():
    # stand-in mane: big simple lobes (the real hair is a Marketplace mesh); white, wider than the head
    for x, y, z, sx, sy, sz in ((0, 5.5, 0.1, 1.5, 0.5, 1.45), (0, 5.2, 0.45, 1.5, 0.8, 0.7), (0.62, 5.15, 0.05, 0.4, 0.75, 1.1),
                                (-0.62, 5.15, 0.05, 0.4, 0.75, 1.1), (0, 5.3, -0.5, 1.3, 0.4, 0.35)):
        box((x, y, z), (sx, sy, sz), WHITE, bevel=0.15)


def pauldron(side, spike):
    s = 1 if side == "Right" else -1
    x = 1.472 * s
    box((x + 0.05 * s, 4.12, 0), (1.3, 0.48, 1.28), CRIMSON, bevel=0.14)
    box((x + 0.05 * s, 3.88, 0), (1.34, 0.08, 1.32), CRIMSON_LIGHT, bevel=0.03)
    if spike:
        path = bezier((x + 0.15 * s, 4.3, 0.05), (x + 0.45 * s, 4.75, 0.1), (x + 0.7 * s, 5.2, 0.15), (x + 0.55 * s, 5.75, 0.3))
        tube(path, lambda t: 0.26 * (1 - t) ** 0.85 + 0.01, HORN_TIP, sides=8)


def cape(length=3.5, flare=0.8):
    def row(v):
        y = 4.2 - v * length
        half = 1.05 + v * flare
        pts = []
        for i in range(17):
            u = i / 16
            yy = y + (0.5 * abs(math.sin(u * math.pi * 3.5)) - 0.15 if v >= 1 else 0)
            pts.append((-half + 2 * half * u, yy, 0.58 + v * v * 0.6 + 0.18 * (2 * u - 1) ** 2 * v))
        return pts

    sheet(row, CRIMSON)


def long_coat():
    for side in (1, -1):  # split coat tails to the shins, flaring
        def row(v, side=side):
            y = 2.45 - v * 1.75
            x0, x1 = (0.08 * side, 1.02 * side + 0.25 * v * side)
            return [((x0 + (x1 - x0) * u), y - (0.18 if v >= 1 and 0.3 < u < 0.7 else 0), 0.55 + v * 0.35 - 0.6 * (u * u) * 0)
                    for u in (0, 0.25, 0.5, 0.75, 1)]
        sheet(row, COAT_EDGE)
        sheet(lambda v, side=side: [(side * (1.0 + 0.2 * v), 2.45 - v * 1.75, z) for z in (-0.55, -0.2, 0.2, 0.55)], COAT_EDGE)
    box((0, 4.55, 0.15), (1.5, 0.75, 0.12), COAT_EDGE, bevel=0.04)  # tall collar
    box((0, 4.55, 0.08), (1.4, 0.68, 0.04), CRIMSON, bevel=0.01)


def tail():
    tube(bezier((0, 2.3, 0.55), (0, 1.6, 1.4), (0.6, 1.0, 1.5), (0.85, 1.1, 2.2)), lambda t: 0.1 * (1 - t * 0.5), SKIN, sides=8)
    tube([(0.85, 1.1, 2.15), (0.88, 1.15, 2.4), (0.92, 1.2, 2.75)], lambda t: 0.3 * math.sin(math.pi * min(t * 1.2, 1)) + 0.01,
         CRIMSON, sides=4, flatten=0.2)


def wings():
    for side in (1, -1):
        def row(v, side=side):
            pts = []
            for i in range(9):
                u = i / 8  # u along the wing, v from leading edge down to the scalloped trailing edge
                x = side * (0.3 + u * 2.4)
                y = 4.0 + math.sin(u * math.pi) * 0.9 - v * (1.2 + 0.6 * math.sin(u * math.pi * 3) ** 2) * (1 - u * 0.5)
                pts.append((x, y, 0.6 + u * 0.5))
            return pts
        sheet(row, CRIMSON, thickness=0.04)
        tube(bezier((0.3 * side, 4.0, 0.6), (1.2 * side, 4.9, 0.8), (2.1 * side, 4.8, 1.0), (2.7 * side, 4.0, 1.1)),
             lambda t: 0.09 * (1 - t * 0.6), COAT, sides=8)


def concept(letter, x):
    SHIFT[0] = x
    base_body()
    hair_block()
    if letter == "A":
        crescent_horns()
        chest_x()
        pauldron("Right", True)
        pauldron("Left", False)
        cape()
        tail()
    elif letter == "B":
        swept_horns()
        chest_x()
        pauldron("Right", True)
        pauldron("Left", True)
        long_coat()
    else:
        crescent_horns(scale=1.0, forward=0.35, back=0.0)
        chest_x()
        pauldron("Right", True)
        pauldron("Left", True)
        wings()
        tail()


def render(name, silhouette, cam_pos=(9, 6, -30), target=(0, 3.4, 0)):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "FLAT" if silhouette else "STUDIO"
    shading.color_type = "SINGLE" if silhouette else "MATERIAL"
    shading.single_color = (0, 0, 0)
    shading.show_object_outline = not silhouette
    shading.object_outline_color = (0, 0, 0)
    shading.show_cavity = not silhouette
    shading.show_shadows = not silhouette
    shading.background_type = "VIEWPORT"
    shading.background_color = (0.85, 0.83, 0.88) if silhouette else (0.2, 0.17, 0.24)
    scene.render.resolution_x, scene.render.resolution_y = 1800, 900
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        scene.collection.objects.link(cam)
        scene.camera = cam
    SHIFT[0] = 0
    cam.location = rb(*cam_pos)
    cam.rotation_euler = (rb(*target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50
    scene.render.filepath = os.path.join(OUT, f"concepts_{name}.png")
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for letter, x in (("A", -7.5), ("B", 0.0), ("C", 7.5)):
        concept(letter, x)
    render("front", False)
    render("back", False, cam_pos=(-9, 6.5, 30))
    render("silhouette", True, cam_pos=(0, 4, -30))


main()
