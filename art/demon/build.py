"""Builds the toon Demon's accessory meshes in Blender, bakes a painted colour map for each, renders previews and
exports one FBX per accessory. Style reference: image 10 in references/ideas/characters-and-outfits/character designs.png.

Run headless:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python art/demon/build.py -- <out folder> [--no-bake] [--no-render]
Writes <out>/demon.blend, <out>/<Piece>.fbx, <out>/<Piece>.png (colour map), <out>/preview_*.png and
<out>/pieces.json (attachment name and offset of each piece, in Roblox studs).

Coordinates: pieces are designed in Roblox space (studs, Y up, the character faces -Z, its right is +X, feet on y = 0)
using the real blocky R15 body measured in Studio. rb() converts to Blender space (Z up, faces -Y, right is -X).
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else "demon_out")
BAKE = "--no-bake" not in argv
RENDER = "--no-render" not in argv
os.makedirs(OUT, exist_ok=True)
random.seed(7)

# Blocky R15 body in Roblox space (measured in Studio, 2026-12-08): centre and size of each part.
BODY = {
    "Head": ((0, 4.867, 0), (1.3, 1.25, 1.25)),  # classic block head (Part 1.45 x 1.2 x 1.2, head mesh x1.25)
    "UpperTorso": ((0, 3.442, 0), (1.943, 1.698, 1.004)),
    "LowerTorso": ((0, 2.393, 0), (1.991, 0.401, 1.004)),
    "LeftUpperArm": ((-1.472, 3.621, 0), (1.001, 1.242, 1.002)),
    "RightUpperArm": ((1.472, 3.621, 0), (1.001, 1.242, 1.002)),
    "LeftLowerArm": ((-1.472, 2.991, 0), (1.001, 1.118, 1.002)),
    "RightLowerArm": ((1.472, 2.991, 0), (1.001, 1.118, 1.002)),
    "LeftHand": ((-1.472, 2.327, 0), (0.984, 0.316, 1.028)),
    "RightHand": ((1.472, 2.327, 0), (0.984, 0.316, 1.028)),
    "LeftUpperLeg": ((-0.498, 1.721, 0), (0.993, 1.363, 0.973)),
    "RightUpperLeg": ((0.498, 1.721, 0), (0.993, 1.363, 0.973)),
    "LeftLowerLeg": ((-0.498, 0.858, 0), (0.993, 1.301, 0.973)),
    "RightLowerLeg": ((0.498, 0.859, 0), (0.993, 1.301, 0.973)),
    "LeftFoot": ((-0.498, 0.156, 0), (1.009, 0.312, 1.001)),
    "RightFoot": ((0.498, 0.156, 0), (1.009, 0.312, 1.001)),
}
ATTACH = {  # world positions of the body attachments (Roblox space)
    "HatAttachment": (0, 5.456, 0),
    "HairAttachment": (0, 5.456, 0),
    "NeckAttachment": (0, 4.291, 0),
    "BodyBackAttachment": (0, 3.23, 0.502),
    "WaistCenterAttachment": (0, 2.192, 0),
    "LeftShoulderAttachment": (-1.472, 4.241, 0),
    "RightShoulderAttachment": (1.472, 4.241, 0),
    "LeftFootAttachment": (-0.479, -0.004, -0.05),
    "RightFootAttachment": (0.479, -0.004, -0.05),
}

# Palette (image 10): black coat, crimson, white hair, silver metal.
CRIMSON = (0.62, 0.035, 0.11)
CRIMSON_HI = (0.85, 0.12, 0.2)
BLOOD = (0.25, 0.015, 0.05)
INK = (0.025, 0.02, 0.03)
COAT = (0.06, 0.05, 0.07)
WHITE = (0.93, 0.92, 0.96)
LAVENDER = (0.55, 0.52, 0.66)
SILVER = (0.72, 0.74, 0.8)


def rb(x, y, z):
    """Roblox (x, y, z) -> Blender vector."""
    return Vector((-x, z, y))


def srgb_to_linear(x):
    x = max(0.0, min(1.0, x))
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def ramp(stops, t):
    """stops: [(t, colour), ...] sorted by t."""
    t = max(0.0, min(1.0, t))
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return lerp(c0, c1, (t - t0) / max(t1 - t0, 1e-6))
    return stops[-1][1]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_object(name, bm, collection):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    collection.objects.link(ob)
    return ob


def paint(ob, colour_of):
    """Vertex colours from colour_of(vertex world position in Roblox space, normal) -> rgb."""
    me = ob.data
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in me.vertices:
        w = ob.matrix_world @ v.co
        r = (-w.x, w.z, w.y)
        c = colour_of(r, v.normal)
        attr.data[v.index].color = (*(srgb_to_linear(x) for x in c), 1.0)


def tube(path, radius_of, sides, name, collection, flatten=1.0, twist=0.0):
    """A tapered tube along `path` (Roblox points); radius_of(t). Few sides = faceted look. Closed tip and base."""
    bm = bmesh.new()
    rings = []
    n = len(path)
    for i, p in enumerate(path):
        t = i / (n - 1)
        a = Vector(path[min(i + 1, n - 1)]) - Vector(path[max(i - 1, 0)])
        a.normalize()
        up = Vector((0, 0, 1)) if abs(a.z) < 0.9 else Vector((1, 0, 0))
        side = a.cross(up).normalized()
        up2 = side.cross(a).normalized()
        r = radius_of(t)
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides + twist * t
            off = side * math.cos(ang) * r + up2 * math.sin(ang) * r * flatten
            ring.append(bm.verts.new(rb(*p) + Vector((-off.x, off.z, off.y))))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object(name, bm, collection)


def bezier(p0, p1, p2, p3, n):
    out = []
    for i in range(n):
        t = i / (n - 1)
        u = 1 - t
        out.append(tuple(u**3 * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t**3 * p3[k] for k in range(3)))
    return out


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def shade(ob, smooth, angle=0.6):
    for p in ob.data.polygons:
        p.use_smooth = smooth
    if smooth:
        ob.modifiers.new("autosmooth", "EDGE_SPLIT").split_angle = angle
        apply_mods(ob)


# ---------------------------------------------------------------- pieces


def horns(col):
    parts = []
    for s in (1, -1):
        path = bezier((0.48 * s, 5.22, 0.05), (1.15 * s, 5.3, 0.08), (1.38 * s, 5.95, 0.14), (1.02 * s, 6.65, 0.3), 10)
        ob = tube(path, lambda t: 0.3 * (1 - t) ** 0.9 + 0.015, 6, f"horn{s}", col, flatten=0.85)
        parts.append(ob)
    ob = join(parts, "Horns")
    shade(ob, False)  # faceted, like the reference

    def colour(p, n):
        # distance along the horn ~ height and reach; base band dark, crimson body with a light top edge, black tips
        h = max(0.0, (p[1] - 5.15) / 1.5) * 0.7 + max(0.0, (abs(p[0]) - 0.48) / 0.9) * 0.3
        c = ramp([(0, BLOOD), (0.12, CRIMSON), (0.5, CRIMSON_HI), (0.72, CRIMSON), (0.86, INK), (1, INK)], h)
        light = 0.75 + 0.35 * max(0.0, n.z)  # brighter on top facets
        return tuple(min(1.0, x * light) for x in c)

    paint(ob, colour)
    return ob, "HatAttachment"


def hair(col):
    """Big wild white mane, wider than the head (image 10): a scalp mass plus clumped, overlapping locks."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=1.0)
    for v in bm.verts:  # scalp mass: covers the top, sides and back of the head down to the nape
        v.co = Vector((v.co.x * 0.74, v.co.y * 0.72, v.co.z * 0.6))
        v.co += rb(0, 5.2, 0.2)  # set back so the bangs, not the scalp, make the front
    locks = [new_object("scalp", bm, col)]

    def lock(start, direction, length, radius, name, droop=0.25):
        """A flattened, tapering lock that curves downward (gravity) along its length."""
        d = Vector(direction).normalized()
        p0 = Vector(start)
        p3 = p0 + d * length + Vector((0, -droop * length, 0))
        p1 = p0 + d * length * 0.35
        p2 = p0 + d * length * 0.7 + Vector((0, -droop * length * 0.4, 0))
        path = bezier(tuple(p0), tuple(p1), tuple(p2), tuple(p3), 6)
        locks.append(tube(path, lambda t: radius * (1 - t) ** 1.2 + 0.01, 7, name, col, flatten=0.45, twist=0.6))

    # sides and back: three layers of locks fanning outward and down
    for layer, (y, out_len, rad, count) in enumerate(((5.6, 0.85, 0.34, 11), (5.3, 0.95, 0.33, 13), (5.0, 0.8, 0.3, 11))):
        for i in range(count):
            a = math.pi * (0.28 + 1.44 * i / (count - 1)) + random.uniform(-0.07, 0.07)  # skip the face (front = -Z)
            x, z = math.sin(a), -math.cos(a)
            start = (x * 0.5, y + random.uniform(-0.05, 0.05), 0.1 + z * 0.5)
            up = 0.1 - layer * 0.35 + random.uniform(-0.12, 0.12)
            lock(start, (x, up, z), out_len * random.uniform(0.8, 1.15), rad * random.uniform(0.85, 1.1), f"L{layer}_{i}",
                 droop=0.45 + layer * 0.15)
    # crown: spiky tufts sticking up and back
    for i in range(9):
        a = random.uniform(-2.4, 2.4)
        start = (math.sin(a) * 0.3, 5.7, 0.15 + math.cos(a) * 0.2)
        lock(start, (math.sin(a) * 0.5, 1.0, 0.45), random.uniform(0.45, 0.75), 0.2, f"T{i}", droop=0.05)
    # bangs: thick locks from the hairline hanging over the forehead, splayed, stopping above the grin
    for i, x in enumerate((-0.5, -0.33, -0.16, 0.0, 0.17, 0.34, 0.52)):
        start = (x * 0.85, 5.72, -0.05)  # from the crown, arcing forward and down over the brow
        length = 0.62 + abs(x) * 0.35  # shorter in the middle so the eyes show through
        lock(start, (x * 0.35 + random.uniform(-0.08, 0.08), 0.3, -1.0), length, 0.24, f"B{i}", droop=1.1)
    for s in (1, -1):  # long locks in front of the ears
        lock((0.6 * s, 5.3, -0.3), (0.35 * s, -0.4, -0.25), 0.9, 0.2, f"E{s}", droop=0.7)
    ob = join(locks, "Hair")  # overlapping clean locks; a voxel remesh shredded the thin tips
    shade(ob, True, 1.3)

    def colour(p, n):
        # white locks, lavender towards the scalp and on the undersides
        reach = math.sqrt(p[0] ** 2 + (p[2] - 0.1) ** 2) + max(0.0, 5.3 - p[1]) * 0.3
        t = min(1.0, max(0.0, (reach - 0.5) / 0.7))
        base = lerp(LAVENDER, WHITE, 0.4 + 0.6 * t)
        return lerp(base, LAVENDER, max(0.0, -n.z) * 0.55)

    paint(ob, colour)
    return ob, "HairAttachment"


def box_shell(cx, cy, cz, sx, sy, sz, name, col, bevel=0.06):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))  # Blender axes: x, y(depth), z(up)
        v.co += rb(cx, cy, cz)
    ob = new_object(name, bm, col)
    if bevel:
        b = ob.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        apply_mods(ob)
    return ob


def pauldron(side, col):
    """Shoulder plate on one arm; the right one carries a big black spike (image 10)."""
    s = 1 if side == "Right" else -1
    x = 1.47 * s
    plate = box_shell(x + 0.04 * s, 4.15, 0, 1.2, 0.42, 1.18, f"plate{side}", col, 0.08)
    rim = box_shell(x + 0.04 * s, 3.92, 0, 1.24, 0.1, 1.22, f"rim{side}", col, 0.03)
    parts = [plate, rim]
    if side == "Right":
        path = bezier((x + 0.1, 4.3, 0.05), (x + 0.35, 4.75, 0.1), (x + 0.55, 5.1, 0.15), (x + 0.45, 5.55, 0.25), 7)
        spike = tube(path, lambda t: 0.22 * (1 - t) ** 0.9 + 0.01, 6, "spike", col)
        parts.append(spike)
    ob = join(parts, f"Pauldron{side}")
    shade(ob, False)

    def colour(p, n):
        if p[1] > 4.36 and side == "Right" and abs(p[0] - x) > 0.05 and p[1] > 4.4:
            return lerp(INK, (0.2, 0.18, 0.22), max(0.0, n.z) * 0.6)  # the spike: glossy black
        if p[1] < 4.0:
            return BLOOD  # dark crimson trim
        top = max(0.0, n.z)
        return lerp(CRIMSON, CRIMSON_HI, top * 0.7)

    paint(ob, colour)
    return ob, f"{side}ShoulderAttachment"


def cape(col):
    """Torn crimson cape from the shoulders to the shins, scalloped bottom like a bat wing."""
    bm = bmesh.new()
    cols, rows = 28, 12
    grid = []
    for j in range(rows + 1):
        v = j / rows  # 0 top, 1 bottom
        y = 4.2 - v * 3.55
        half = 1.05 + v * 0.75
        row = []
        for i in range(cols + 1):
            u = i / cols
            x = -half + 2 * half * u
            fold = 0.09 * math.sin(u * math.pi * 5) * v  # folds open up towards the bottom
            z = 0.56 + v * v * 0.55 + fold + 0.18 * (2 * u - 1) ** 2 * v
            yy = y
            if j == rows:  # torn hem: deep points between scallops, plus small random notches
                scallop = abs(math.sin(u * math.pi * 3.5))
                yy = y + 0.5 * scallop - 0.15 + random.uniform(-0.06, 0.06)
            row.append(bm.verts.new(rb(x, yy, z)))
        grid.append(row)
    for j in range(rows):
        for i in range(cols):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    ob = new_object("Cape", bm, col)
    sol = ob.modifiers.new("solidify", "SOLIDIFY")
    sol.thickness = 0.05
    apply_mods(ob)
    shade(ob, True, 1.2)

    def colour(p, n):
        v = (4.2 - p[1]) / 3.55
        outside = n.y > 0  # Blender +Y = Roblox +Z = away from the body
        c = ramp([(0, BLOOD), (0.15, CRIMSON), (0.65, CRIMSON_HI), (1, CRIMSON)], v) if outside else lerp(BLOOD, INK, v)
        return c

    paint(ob, colour)
    return ob, "BodyBackAttachment"


def belt(col):
    y = 2.3
    band = box_shell(0, y, 0, 2.06, 0.2, 1.08, "band", col, 0.03)
    # cut the inside out so it is a ring: make it from 4 thin slabs instead
    band_parts = [
        box_shell(0, y, -0.53, 2.06, 0.2, 0.06, "bf", col, 0.02),
        box_shell(0, y, 0.53, 2.06, 0.2, 0.06, "bb", col, 0.02),
        box_shell(-1.02, y, 0, 0.06, 0.2, 1.08, "bl", col, 0.02),
        box_shell(1.02, y, 0, 0.06, 0.2, 1.08, "br", col, 0.02),
    ]
    bpy.data.objects.remove(band)
    buckle = [
        box_shell(0, y, -0.59, 0.36, 0.06, 0.06, "k1", col, 0.01),
        box_shell(0, y - 0.15, -0.59, 0.36, 0.06, 0.06, "k2", col, 0.01),
        box_shell(-0.15, y - 0.075, -0.59, 0.06, 0.21, 0.06, "k3", col, 0.01),
        box_shell(0.15, y - 0.075, -0.59, 0.06, 0.21, 0.06, "k4", col, 0.01),
    ]
    for o in buckle:
        o.location += rb(0, 0.075, 0) - rb(0, 0, 0)
    grip = box_shell(0.62, y - 0.3, -0.6, 0.09, 0.26, 0.09, "grip", col, 0.02)
    guard = box_shell(0.62, y - 0.45, -0.6, 0.3, 0.06, 0.1, "guard", col, 0.02)
    blade = tube([(0.62, y - 0.47, -0.6), (0.62, y - 0.75, -0.6), (0.62, y - 1.0, -0.6)], lambda t: 0.09 * (1 - t) + 0.006, 4,
                 "blade", col, flatten=0.25)
    chain = [grip, guard]
    ob = join(band_parts + buckle + chain + [blade], "Belt")
    shade(ob, False)

    def colour(p, n):
        if p[2] < -0.56 and (abs(p[0]) < 0.2 or p[0] > 0.5):
            return lerp(SILVER, (1, 1, 1), max(0.0, n.z) * 0.3)
        return lerp((0.12, 0.07, 0.06), (0.22, 0.13, 0.1), max(0.0, n.z))  # dark leather

    paint(ob, colour)
    return ob, "WaistCenterAttachment"


def cuff(side, col):
    """Chunky boot top (black with a crimson band) around the ankle."""
    s = 1 if side == "Right" else -1
    x = 0.498 * s
    parts = [
        box_shell(x, 0.52, -0.56, 1.12, 0.34, 0.08, "f", col, 0.03),
        box_shell(x, 0.52, 0.56, 1.12, 0.34, 0.08, "b", col, 0.03),
        box_shell(x - 0.54, 0.52, 0, 0.08, 0.34, 1.12, "l", col, 0.03),
        box_shell(x + 0.54, 0.52, 0, 0.08, 0.34, 1.12, "r", col, 0.03),
    ]
    ob = join(parts, f"Cuff{side}")
    shade(ob, False)
    paint(ob, lambda p, n: CRIMSON if p[1] > 0.6 else INK)
    return ob, f"{side}FootAttachment"


# ---------------------------------------------------------------- bake, preview, export


def bake(ob, size):
    """Painted colour map: vertex colour x ambient occlusion, baked through an emission shader."""
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(f"{ob.name}_map", size, size)
    mat = bpy.data.materials.new(f"{ob.name}_mat")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.35
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.85
    gamma = nt.nodes.new("ShaderNodeGamma")  # soften the AO
    gamma.inputs["Gamma"].default_value = 0.55
    nt.links.new(ao.outputs["AO"], gamma.inputs["Color"])
    nt.links.new(attr.outputs["Color"], mix.inputs["A"])
    nt.links.new(gamma.outputs["Color"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.device = "CPU"
    bpy.ops.object.bake(type="EMIT", margin=8)
    path = os.path.join(OUT, f"{ob.name}.png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    # swap to a plain textured material for preview and export
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.7
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return path


def body_proxy(col):
    mat = bpy.data.materials.new("body")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*COAT, 1)
    for name, (c, s) in BODY.items():
        ob = box_shell(*c, *s, f"proxy_{name}", col, 0.05 if name != "Head" else 0.25)
        ob.data.materials.append(mat)
    face = bpy.data.materials.new("face")
    face.use_nodes = True
    face.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.9, 0.9, 1)
    for x in (-0.25, 0.25):  # eye slits, so the head reads in the preview
        e = box_shell(x, 4.98, -0.63, 0.3, 0.08, 0.02, "eye", col, 0)
        e.data.materials.append(face)
    m = box_shell(0, 4.62, -0.63, 0.8, 0.22, 0.02, "grin", col, 0)
    m.data.materials.append(face)


def render(name, cam_roblox, target_roblox):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.render.resolution_x = 900
    scene.render.resolution_y = 1100
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("w") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.09, 0.06, 0.1, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        bpy.context.scene.collection.objects.link(cam)
        key = bpy.data.objects.new("Key", bpy.data.lights.new("Key", "AREA"))
        key.data.energy = 900
        key.data.size = 4
        key.location = rb(-3, 9, -6)
        rim = bpy.data.objects.new("Rim", bpy.data.lights.new("Rim", "AREA"))
        rim.data.energy = 700
        rim.data.size = 3
        rim.data.color = (1.0, 0.45, 0.75)
        rim.location = rb(4, 6, 5)
        for light in (key, rim):
            bpy.context.scene.collection.objects.link(light)
            c = light.constraints.new("TRACK_TO")
            c.target = cam  # placeholder, replaced below
        scene.camera = cam
    cam.location = rb(*cam_roblox)
    direction = rb(*target_roblox) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50
    for light in ("Key", "Rim"):
        ob = bpy.data.objects[light]
        ob.constraints.clear()
        d = rb(0, 3.5, 0) - ob.location
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, f"preview_{name}.png")
    bpy.ops.render.render(write_still=True)


def main():
    reset()
    col = bpy.data.collections.new("Export")
    bpy.context.scene.collection.children.link(col)
    stage = bpy.data.collections.new("Stage")
    bpy.context.scene.collection.children.link(stage)
    built = [horns(col), hair(col), pauldron("Right", col), pauldron("Left", col), cape(col), belt(col),
             cuff("Right", col), cuff("Left", col)]
    meta = {}
    for ob, attachment in built:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        corners = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
        hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
        centre_b = (lo + hi) / 2
        centre = (-centre_b.x, centre_b.z, centre_b.y)  # back to Roblox space
        size = (hi.x - lo.x, hi.z - lo.z, hi.y - lo.y)
        a = ATTACH[attachment]
        meta[ob.name] = {
            "attachment": attachment,
            "offset": [round(centre[i] - a[i], 4) for i in range(3)],  # mesh centre relative to the attachment
            "size": [round(v, 4) for v in size],
            "tris": tris,
        }
        if BAKE:
            meta[ob.name]["texture"] = os.path.basename(bake(ob, 512 if ob.name in ("Hair", "Cape") else 256))
    body_proxy(stage)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "demon.blend"))
    for ob, _ in built:  # one FBX per accessory, centred on its own origin like Roblox does on import
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(OUT, f"{ob.name}.fbx"), use_selection=True, apply_scale_options="FBX_SCALE_UNITS",
            path_mode="COPY", embed_textures=True, add_leaf_bones=False, bake_anim=False, axis_forward="-Y", axis_up="Z")
    with open(os.path.join(OUT, "pieces.json"), "w") as f:
        json.dump(meta, f, indent=1)
    print(json.dumps(meta, indent=1))
    if RENDER:
        render("front", (2.2, 4.2, -9.5), (0, 3.4, 0))
        render("back", (-3.5, 4.4, 8.5), (0, 3.4, 0))
        render("side", (9.5, 4.0, -1.0), (0, 3.4, 0))


main()
