"""Builds one character for Roblox: 15 blocky R15 body parts textured from its concept art (part textures cut by
tools/looks/paint_parts.py with the template crops) plus 3D hair and extras from a small library, all extras
coloured from designs.json and baked (colour x ambient occlusion) into one atlas.

Run: /Applications/Blender.app/Contents/MacOS/Blender -b --python art/characters/build.py -- <designs.json> <Name> <parts folder> <out folder>
Writes Body.fbx, Extras.fbx, extras_color.png, pieces.json and preview.png to <out folder>.
Space: designed in Roblox studs (Y up, faces -Z, right is +X, feet on y = 0); rb() converts to Blender.
Library: hair styles short, spiky, long, ponytail, bun, swept, slick; extras wings_feather, halo, horns_demon,
horns_dragon, ears_pointed, ears_elf, tail_spade, tail_dragon, claws, toes, antlers, hood, loincloth.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
RUN = __name__ == "__main__" and len(argv) >= 4  # imported as a library (kit.py) when not run with arguments
if RUN:
    DESIGN = json.load(open(argv[0]))[argv[1]]
    NAME, PARTS, OUT = argv[1], os.path.abspath(argv[2]), os.path.abspath(argv[3])
    os.makedirs(OUT, exist_ok=True)

BODY = {
    "Head": ((0, 4.867, 0), (1.22, 1.2, 1.2)),
    "UpperTorso": ((0, 3.442, 0), (1.943, 1.698, 1.004)),
    "LowerTorso": ((0, 2.393, 0), (1.991, 0.401, 1.004)),
    "LeftUpperArm": ((-1.472, 3.621, 0), (1.001, 1.242, 1.002)),
    "RightUpperArm": ((1.472, 3.621, 0), (1.001, 1.242, 1.002)),
    "LeftLowerArm": ((-1.472, 2.991, 0), (0.98, 1.118, 0.98)),
    "RightLowerArm": ((1.472, 2.991, 0), (0.98, 1.118, 0.98)),
    "LeftHand": ((-1.472, 2.327, 0), (0.984, 0.316, 1.028)),
    "RightHand": ((1.472, 2.327, 0), (0.984, 0.316, 1.028)),
    "LeftUpperLeg": ((-0.498, 1.721, 0), (0.993, 1.363, 0.973)),
    "RightUpperLeg": ((0.498, 1.721, 0), (0.993, 1.363, 0.973)),
    "LeftLowerLeg": ((-0.498, 0.858, 0), (0.97, 1.301, 0.95)),
    "RightLowerLeg": ((0.498, 0.859, 0), (0.97, 1.301, 0.95)),
    "LeftFoot": ((-0.498, 0.156, 0), (1.009, 0.312, 1.001)),
    "RightFoot": ((0.498, 0.156, 0), (1.009, 0.312, 1.001)),
}
HEAD_TOP = 5.467


def hexcol(h):
    h = h.lstrip("#")
    return tuple(int(h[i : i + 2], 16) / 255 for i in (0, 2, 4))


def rb(x, y, z):
    return Vector((-x, z, y))


def to_roblox(v):
    return Vector((-v.x, v.z, v.y))


def link(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def box(center, size, bevel=0.04, segments=2, name="box", rot=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    c, s = math.cos(rot), math.sin(rot)  # optional tilt about the Roblox X axis
    for v in bm.verts:
        x, y, z = -v.co.x * size[0], v.co.z * size[1], v.co.y * size[2]  # -x: rb() mirrors x, keep faces outward
        y, z = y * c - z * s, y * s + z * c
        v.co = rb(center[0] + x, center[1] + y, center[2] + z)
    ob = link(name, bm)
    if bevel:
        b = ob.modifiers.new("bevel", "BEVEL")
        b.width, b.segments, b.limit_method = bevel, segments, "NONE"
        apply_mods(ob)
    return ob


def bezier(p0, p1, p2, p3, n=10):
    out = []
    for i in range(n):
        t = i / (n - 1)
        u = 1 - t
        out.append(tuple(u**3 * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t**3 * p3[k] for k in range(3)))
    return out


def tube(path, radius_of, sides=8, flatten=1.0, name="tube"):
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
                                       + up * math.sin(2 * math.pi * k / sides) * r * flatten))) for k in range(sides)])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link(name, bm)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = name
    return ob


def smooth(ob, angle=0.8):
    for p in ob.data.polygons:
        p.use_smooth = True
    m = ob.modifiers.new("split", "EDGE_SPLIT")
    m.split_angle = angle
    apply_mods(ob)


def paint(ob, colour):
    attr = ob.data.color_attributes.get("Col") or ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in colour]
    for v in ob.data.vertices:
        attr.data[v.index].color = (*lin, 1.0)
    return ob


def piece(parts, name, colour, angle=0.8):
    ob = join([paint(p, colour) for p in parts], name)
    smooth(ob, angle)
    return ob


# ---------------------------------------------------------------- body


CELLS = {"front": (0, 0), "back": (1, 0), "right": (2, 0), "left": (0, 1), "top": (1, 1), "bottom": (2, 1)}


def face_uv(n, p, lo, hi):
    span = hi - lo
    fx, fy, fz = ((p - lo).x / span.x, (p - lo).y / span.y, (p - lo).z / span.z)
    ax = max(range(3), key=lambda i: abs(n[i]))
    if ax == 2:
        return ("front", 1 - fx, fy) if n.z < 0 else ("back", fx, fy)
    if ax == 0:
        return ("right", 1 - fz, fy) if n.x > 0 else ("left", fz, fy)
    return ("top" if n.y > 0 else "bottom", 1 - fx, fz)


def body_part(name):
    c, s = BODY[name]
    ob = box(c, s, bevel=0.12 if name == "Head" else 0.035, segments=3, name=name)
    me = ob.data
    uv = me.uv_layers.new(name="UV")
    lo, hi = Vector(c) - Vector(s) / 2, Vector(c) + Vector(s) / 2
    for poly in me.polygons:
        n = to_roblox(poly.normal)
        cell, _, _ = face_uv(n, to_roblox(me.vertices[poly.vertices[0]].co), lo, hi)
        cx, cy = CELLS[cell]
        for li in poly.loop_indices:
            _, u, v = face_uv(n, to_roblox(me.vertices[me.loops[li].vertex_index].co), lo, hi)
            u, v = min(max(u, 0.004), 0.996), min(max(v, 0.004), 0.996)
            uv.data[li].uv = ((cx + u) / 3, 1 - (cy + 1 - v) / 2)
    mat = bpy.data.materials.new(f"{name}_mat")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(PARTS, f"{name}.png"))
    mat.node_tree.links.new(tex.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    me.materials.append(mat)
    smooth(ob, 0.7)
    return ob


# ---------------------------------------------------------------- hair library (chunky blocks, Roblox style)


def hair(style, colour):
    y, f = HEAD_TOP, -0.6  # head top and front
    parts = [box((0, y + 0.05, 0.03), (1.34, 0.26, 1.32), 0.1, 3, "cap"),
             box((0, y - 0.4, 0.56), (1.32, 0.8, 0.24), 0.08, 3, "back")]
    if style != "slick":
        for s in (1, -1):
            parts.append(box((0.64 * s, y - 0.3, 0.12), (0.16, 0.62, 1.0), 0.05, 2, "side"))
        for i, x in enumerate((-0.45, -0.15, 0.15, 0.45)):  # notched fringe
            parts.append(box((x, y - 0.16 - 0.06 * (i % 2), f - 0.02), (0.32, 0.36 + 0.08 * (i % 2), 0.16), 0.05, 2, "fringe"))
    if style == "spiky":
        for x, z in ((-0.35, -0.2), (0.0, -0.3), (0.35, -0.2), (-0.3, 0.25), (0.3, 0.25), (0, 0.45)):
            parts.append(tube([(x, y + 0.1, z), (x * 1.2, y + 0.45, z + 0.1)], lambda t: 0.2 * (1 - t) + 0.01, 4, name="spike"))
    elif style == "long":
        parts.append(box((0, y - 1.0, 0.6), (1.34, 1.3, 0.22), 0.08, 3, "fall"))
        for s in (1, -1):
            parts.append(box((0.66 * s, y - 0.85, 0.2), (0.16, 1.0, 0.75), 0.05, 2, "lock"))
    elif style == "ponytail":
        parts += [box((0, y - 0.2, 0.72), (0.34, 0.3, 0.3), 0.08, 3, "tie"),
                  tube(bezier((0, y - 0.25, 0.82), (0, y - 0.6, 1.0), (0, y - 1.0, 0.95), (0, y - 1.35, 0.85), 8),
                       lambda t: 0.22 * (1 - t * 0.6), 8, name="tail")]
    elif style == "bun":
        parts.append(box((0, y + 0.22, 0.42), (0.5, 0.42, 0.46), 0.15, 3, "bun"))
    elif style == "swept":
        parts.append(box((0.1, y + 0.08, -0.45), (1.2, 0.3, 0.4), 0.1, 3, "quiff", rot=0.35))
    elif style == "slick":
        parts[0] = box((0, y + 0.02, 0.05), (1.3, 0.16, 1.3), 0.06, 3, "cap")
    return piece(parts, "Hair", colour, 1.0), "Head"


# ---------------------------------------------------------------- extras library


def wings_feather(colour):
    parts = []
    for s in (1, -1):  # small Tier 1 wings: three fanned feather blades per side
        for lift, length in ((0.9, 1.9), (0.6, 1.75), (0.3, 1.55), (0.0, 1.3), (-0.3, 1.0)):
            path = bezier((0.3 * s, 3.95, 0.55), (0.9 * s, 4.1 + lift * 0.5, 0.8), (1.4 * s, 4.15 + lift, 0.95),
                          ((0.3 + length) * s, 4.0 + lift, 1.0), 8)
            parts.append(tube(path, lambda t: 0.3 * math.sin(math.pi * min(0.15 + t, 1)) + 0.03, 6, flatten=0.22, name="feather"))
    return piece(parts, "Wings", colour, 1.2), "UpperTorso"


def halo(colour):
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=False, radius=0.42, segments=24)
    ring = link("ring", bm)
    ring.location = rb(0, HEAD_TOP + 0.5, 0.05)
    bpy.context.view_layer.objects.active = ring
    bpy.ops.object.select_all(action="DESELECT")
    ring.select_set(True)
    bpy.ops.object.transform_apply(location=True)
    pts = [to_roblox(v.co) for v in ring.data.vertices]
    bpy.data.objects.remove(ring)
    pts.append(pts[0])
    return piece([tube([tuple(p) for p in pts], lambda t: 0.05, 6, name="halo")], "Halo", colour, 1.2), "Head"


def horns(style, colour):
    parts = []
    for s in (1, -1):
        if style == "demon":
            path = bezier((0.42 * s, 5.38, 0.0), (0.78 * s, 5.55, 0.0), (0.85 * s, 6.0, 0.02), (0.58 * s, 6.3, 0.05), 10)
            parts.append(tube(path, lambda t: 0.17 * (1 - t) ** 0.85 + 0.01, 10))
        else:  # dragon: swept back from the top corners
            path = bezier((0.42 * s, 5.4, 0.15), (0.5 * s, 5.6, 0.45), (0.55 * s, 5.7, 0.8), (0.58 * s, 5.78, 1.1), 10)
            parts.append(tube(path, lambda t: 0.15 * (1 - t) ** 0.8 + 0.01, 8))
    return piece(parts, "Horns", colour, 1.2), "Head"


def horns_big(colour):
    """Tier 2: long horns sweeping out, back and up."""
    parts = []
    for s in (1, -1):
        path = bezier((0.45 * s, 5.4, 0.05), (1.05 * s, 5.6, 0.2), (1.35 * s, 6.3, 0.45), (1.05 * s, 7.0, 0.8), 12)
        parts.append(tube(path, lambda t: 0.24 * (1 - t) ** 0.85 + 0.012, 10))
    return piece(parts, "HornsBig", colour, 1.2), "Head"


def horn_crown(colour):
    """Tier 3: big horns plus a ring of smaller spikes across the crown."""
    ob, _ = horns_big(colour)
    spikes = [tube([(x, 5.45, z), (x * 1.15, 5.95 + 0.25 * (1 - abs(x)), z + 0.1)], lambda t: 0.1 * (1 - t) + 0.01, 6)
              for x, z in ((-0.3, -0.15), (0.0, -0.25), (0.3, -0.15), (-0.18, 0.2), (0.18, 0.2))]
    crown = piece(spikes, "spikes", colour, 1.2)
    out = join([ob, crown], "HornCrown")
    return out, "Head"


def wings_bat(colour):
    """Tier 3: bat wings with finger bones and scalloped membrane."""
    parts = []
    for s in (1, -1):
        bones = [((0.3 * s, 4.0, 0.6), (1.4 * s, 4.9, 1.0), (2.6 * s, 4.6, 1.2)),
                 ((0.3 * s, 4.0, 0.6), (1.5 * s, 4.3, 1.0), (2.3 * s, 3.3, 1.15)),
                 ((0.3 * s, 4.0, 0.6), (1.2 * s, 3.7, 0.95), (1.5 * s, 2.7, 1.05))]
        for a, b, c in bones:
            parts.append(tube([a, b, c], lambda t: 0.06 * (1 - t * 0.6), 6))
        bm = bmesh.new()  # membrane between the finger tips, as a fan from the shoulder
        root = bm.verts.new(rb(0.3 * s, 4.0, 0.62))
        tips = [bm.verts.new(rb(*p)) for p in ((1.4 * s, 4.9, 1.0), (2.6 * s, 4.6, 1.2), (2.2 * s, 3.85, 1.15),
                                              (2.3 * s, 3.3, 1.15), (1.85 * s, 3.1, 1.1), (1.5 * s, 2.7, 1.05), (0.8 * s, 3.3, 0.8))]
        for t0, t1 in zip(tips, tips[1:]):
            bm.faces.new((root, t0, t1))
        mem = link("membrane", bm)
        sol = mem.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.03
        apply_mods(mem)
        parts.append(mem)
    return piece(parts, "WingsBat", colour, 1.0), "UpperTorso"


def shoulder_spike(colour):
    """Tier 2: a pauldron plate with a spike on the right shoulder."""
    x = 1.472
    parts = [box((x + 0.05, 4.12, 0), (1.25, 0.42, 1.22), 0.1, 3, "plate"),
             tube(bezier((x + 0.15, 4.3, 0.05), (x + 0.45, 4.75, 0.1), (x + 0.7, 5.2, 0.15), (x + 0.55, 5.7, 0.3), 8),
                  lambda t: 0.24 * (1 - t) ** 0.85 + 0.01, 8)]
    return piece(parts, "ShoulderSpike", colour, 0.9), "RightUpperArm"


def ears(style, colour):
    parts = []
    for s in (1, -1):
        if style == "elf":
            path = bezier((0.58 * s, 4.95, 0.1), (0.85 * s, 5.05, 0.2), (1.0 * s, 5.25, 0.3), (1.12 * s, 5.5, 0.42), 9)
            parts.append(tube(path, lambda t: 0.2 * (1 - t) ** 0.8 + 0.008, 8, flatten=0.3))
        else:
            path = bezier((0.55 * s, 4.9, 0.08), (0.9 * s, 5.0, 0.1), (1.1 * s, 5.15, 0.14), (1.28 * s, 5.38, 0.2), 9)
            parts.append(tube(path, lambda t: 0.3 * (1 - t) ** 0.8 + 0.01, 8, flatten=0.28))
    return piece(parts, "Ears", colour, 1.2), "Head"


def tail(style, colour, tip_colour):
    if style == "spade":
        path = bezier((0.0, 2.25, 0.5), (0.25, 1.2, 0.95), (0.95, 0.55, 1.0), (1.15, 1.45, 1.0), 16)
        body = paint(tube(path, lambda t: 0.075 * (1 - 0.4 * t), 8), colour)
        end, d = Vector(path[-1]), (Vector(path[-1]) - Vector(path[-2])).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized()
        pts = [end, end + d * 0.1 + side * 0.2, end + d * 0.42, end + d * 0.1 - side * 0.2]
        bm = bmesh.new()
        top = [bm.verts.new(rb(*(p + Vector((0, 0, 0.05))))) for p in pts]
        bot = [bm.verts.new(rb(*(p - Vector((0, 0, 0.05))))) for p in pts]
        bm.faces.new(top)
        bm.faces.new(list(reversed(bot)))
        for i in range(4):
            bm.faces.new((top[i], bot[i], bot[(i + 1) % 4], top[(i + 1) % 4]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        tip = paint(link("tip", bm), tip_colour)
    else:  # dragon: thick, tapering, with a dark ridge of small spikes
        path = bezier((0.0, 2.2, 0.5), (0.0, 1.5, 1.2), (0.4, 0.6, 1.6), (0.9, 0.35, 2.2), 16)
        body = paint(tube(path, lambda t: 0.22 * (1 - t) + 0.03, 10), colour)
        spikes = [tube([path[i], (path[i][0], path[i][1] + 0.18 * (1 - i / 16), path[i][2] + 0.05)],
                       lambda t: 0.06 * (1 - t) + 0.005, 4) for i in range(2, 14, 3)]
        tip = paint(join(spikes, "ridge"), tip_colour)
    ob = join([body, tip], "Tail")
    smooth(ob, 0.7)
    return ob, "LowerTorso"


def claws(colour):
    out = []
    for side, x in (("Right", 1.472), ("Left", -1.472)):
        parts = [tube(bezier((x, 2.2, dz), (x, 2.08, dz - 0.04), (x, 2.0, dz - 0.09), (x, 1.94, dz - 0.18), 6),
                      lambda t: 0.075 * (1 - t) + 0.006, 6) for dz in (-0.36, -0.12, 0.12, 0.36)]
        out.append((piece(parts, f"Claws{side}", colour, 1.2), f"{side}Hand"))
    return out


def toes(colour):
    out = []
    for side, x in (("Right", 0.498), ("Left", -0.498)):
        parts = [tube(bezier((x + dx, 0.13, -0.42), (x + dx, 0.13, -0.6), (x + dx, 0.08, -0.72), (x + dx, 0.0, -0.8), 6),
                      lambda t: 0.11 * (1 - t) + 0.008, 7, flatten=0.7) for dx in (-0.32, 0.0, 0.32)]
        out.append((piece(parts, f"Toes{side}", colour, 1.2), f"{side}Foot"))
    return out


def antlers(colour):
    parts = []
    for s in (1, -1):
        main = bezier((0.3 * s, 5.4, 0.0), (0.45 * s, 5.75, -0.05), (0.6 * s, 6.0, 0.0), (0.7 * s, 6.25, 0.05), 8)
        parts.append(tube(main, lambda t: 0.08 * (1 - t) + 0.015, 6))
        parts.append(tube([main[3], (0.75 * s, 5.85, -0.15), (0.95 * s, 5.95, -0.2)], lambda t: 0.05 * (1 - t) + 0.01, 5))
        parts.append(tube([main[5], (0.45 * s, 6.1, -0.05), (0.4 * s, 6.3, -0.1)], lambda t: 0.045 * (1 - t) + 0.01, 5))
    return piece(parts, "Antlers", colour, 1.0), "Head"


def hood(colour):
    y = 4.867
    parts = [box((0, y + 0.72, 0.05), (1.46, 0.14, 1.44), 0.06, 2, "top"),
             box((0, y + 0.05, 0.72), (1.46, 1.42, 0.14), 0.06, 2, "back")]
    for s in (1, -1):
        parts.append(box((0.72 * s, y + 0.05, 0.05), (0.14, 1.42, 1.44), 0.06, 2, "side"))
    parts.append(tube([(0, y + 0.6, 0.8), (0, y + 0.3, 1.15), (0, y - 0.1, 1.3)], lambda t: 0.25 * (1 - t) + 0.02, 6, name="point"))
    return piece(parts, "Hood", colour, 0.6), "Head"


def loincloth(colour):
    parts = [box((0, 2.33, 0), (2.07, 0.22, 1.08), 0.04, 2, "band")]
    for z, flare in ((-0.55, -1), (0.55, 1)):
        bm = bmesh.new()
        rows = []
        for j, (y, out) in enumerate(((2.26, 0.0), (1.85, 0.08), (1.42, 0.16))):
            rows.append([bm.verts.new(rb(-0.96 + 1.92 * i / 12, y - (0.12 * ((i * 7) % 3) if j == 2 else 0),
                                         z + flare * out)) for i in range(13)])
        for j in range(2):
            for i in range(12):
                bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
        flap = link("flap", bm)
        sol = flap.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.04
        apply_mods(flap)
        parts.append(flap)
    return piece(parts, "Loincloth", colour, 1.0), "LowerTorso"


def build_extras():
    out = []
    if DESIGN.get("hair"):
        sampled = json.load(open(os.path.join(PARTS, "skin.json"))).get("hair")  # match the concept's hair colour
        out.append(hair(DESIGN["hair"][0], tuple(sampled) if sampled else hexcol(DESIGN["hair"][1])))
    for spec in DESIGN.get("extras", []):
        kind, cols = spec[0], [hexcol(c) for c in spec[1:]]
        if kind == "wings_feather":
            out.append(wings_feather(cols[0]))
        elif kind == "halo":
            out.append(halo(cols[0]))
        elif kind.startswith("horns_"):
            out.append(horns(kind[6:], cols[0]))
        elif kind.startswith("ears_"):
            out.append(ears(kind[5:], cols[0]))
        elif kind.startswith("tail_"):
            out.append(tail(kind[5:], cols[0], cols[1]))
        elif kind == "claws":
            out += claws(cols[0])
        elif kind == "toes":
            out += toes(cols[0])
        elif kind == "antlers":
            out.append(antlers(cols[0]))
        elif kind == "hood":
            out.append(hood(cols[0]))
        elif kind == "loincloth":
            out.append(loincloth(cols[0]))
    return out


def bake_extras(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.uv.pack_islands(margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new("extras_color", 512, 512)
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Col"
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.only_local = True
    ao.inputs["Distance"].default_value = 0.2
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.7
    nt.links.new(col.outputs["Color"], mix.inputs["A"])
    nt.links.new(ao.outputs["AO"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    target = nt.nodes.new("ShaderNodeTexImage")
    target.image = img
    nt.nodes.active = target
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    bpy.ops.object.bake(type="EMIT", margin=8)
    img.filepath_raw, img.file_format = os.path.join(OUT, "extras_color.png"), "PNG"
    img.save()
    prev = bpy.data.materials.new("prev")
    prev.use_nodes = True
    t = prev.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    prev.node_tree.links.new(t.outputs["Color"], prev.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(prev)


def bounds(ob):
    pts = [to_roblox(ob.matrix_world @ v.co) for v in ob.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return (lo + hi) / 2, hi - lo


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, f"{name}.fbx"), use_selection=True,
                             apply_scale_options="FBX_SCALE_UNITS", path_mode="COPY", embed_textures=False,
                             add_leaf_bones=False, bake_anim=False, axis_forward="-Y", axis_up="Z")


def render():
    scene = bpy.context.scene
    scene.cycles.samples = 24
    scene.render.resolution_x, scene.render.resolution_y = 600, 750
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.09, 0.07, 0.13, 1)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = rb(3.0, 4.3, -9.5)
    cam.rotation_euler = (rb(0, 3.3, 0) - cam.location).to_track_quat("-Z", "Y").to_euler()
    for lname, energy, pos in (("Key", 550, (-3, 8, -7)), ("Fill", 180, (5, 4, -4)), ("Rim", 300, (2, 6, 7))):
        light = bpy.data.objects.new(lname, bpy.data.lights.new(lname, "AREA"))
        light.data.energy, light.data.size = energy, 4
        light.location = rb(*pos)
        light.rotation_euler = (rb(0, 3.3, 0) - light.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(light)
    scene.render.filepath = os.path.join(OUT, "preview.png")
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = [body_part(n) for n in BODY]
    extras = build_extras()
    meta = {"body": {}, "extras": {}}
    for o in body:
        c, s = bounds(o)
        meta["body"][o.name] = {"centre": [round(v, 4) for v in c], "base_centre": list(BODY[o.name][0])}
    for o, attach in extras:
        c, _ = bounds(o)
        pc = meta["body"][attach]["centre"]
        meta["extras"][o.name] = {"attach": attach, "offset": [round(c[i] - pc[i], 4) for i in range(3)]}
    if extras:
        bake_extras([o for o, _ in extras])
    meta["tris"] = sum(len(p.vertices) - 2 for o in body + [o for o, _ in extras] for p in o.data.polygons)
    json.dump(meta, open(os.path.join(OUT, "pieces.json"), "w"), indent=1)
    export(body, "Body")
    if extras:
        export([o for o, _ in extras], "Extras")
    render()
    print("BUILT", NAME, meta["tris"], "tris")


if RUN:
    main()
