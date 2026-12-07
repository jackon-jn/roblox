"""Builds the 3D toon Demon in Blender: a detailed blocky R15 body (15 parts) plus extras (horns, hair, cape, tail,
glowing eyes), with procedural fabric, leather, metal, horn, skin and hair materials baked into two texture atlases
(colour with ambient occlusion, normal, roughness, metalness) for Roblox SurfaceAppearance.
Style reference: image 10 in references/ideas/characters-and-outfits/character designs.png, made more demonic.

Run headless:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python art/demon/build.py -- <out folder> <grin.png> [--fast]
Writes to <out>: demon.blend, Body.fbx (15 parts named like R15 body parts), Extras.fbx, body_*.png and extras_*.png
(color, normal, roughness, metalness), preview_*.png and pieces.json (centres, sizes, extras offsets in Roblox studs).
grin.png comes from tools/looks/demon.py. --fast bakes small maps with few samples, for quick shape checks.

Space: everything is designed in Roblox space (studs, Y up, the character faces -Z, its right is +X, feet on y = 0),
on the real blocky R15 body measured in Studio. rb() converts to Blender space (Z up, faces -Y, right is -X).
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
GRIN = os.path.abspath(argv[1]) if len(argv) > 1 and not argv[1].startswith("--") else ""
FAST = "--fast" in argv
MAP = 256 if FAST else 1024
os.makedirs(OUT, exist_ok=True)
random.seed(11)

# Blocky R15 body (Studio, 2026-12-08): centre and size per part, Roblox space.
BODY = {
    "Head": ((0, 4.867, 0), (1.159, 1.182, 1.161)),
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

# Palette (sRGB 0..1): image 10 plus demon skin.
COAT = (0.11, 0.09, 0.12)
COAT_DARK = (0.05, 0.04, 0.06)
CRIMSON = (0.6, 0.05, 0.12)
CRIMSON_DARK = (0.3, 0.02, 0.06)
WHITE_LEATHER = (0.86, 0.84, 0.88)
LEATHER = (0.16, 0.1, 0.09)
SILVER = (0.78, 0.8, 0.84)
SKIN = (0.09, 0.035, 0.05)
CRACK = (0.85, 0.12, 0.08)
HAIR = (0.95, 0.94, 0.97)
HAIR_TIP = (0.62, 0.05, 0.12)
HORN = (0.55, 0.04, 0.1)
HORN_TIP = (0.03, 0.02, 0.03)
NEON = (1.0, 0.12, 0.16)


def srgb(c):
    """sRGB -> linear, for shader colours."""
    return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


def rb(x, y, z):
    return Vector((-x, z, y))


# ---------------------------------------------------------------- geometry helpers


def obj_from_bm(name, bm):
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


def bevelled(ob, width, segments=2):
    if width:
        b = ob.modifiers.new("bevel", "BEVEL")
        b.width = width
        b.segments = segments
        b.limit_method = "NONE"
        apply_mods(ob)


def box(center, size, mat, bevel=0.04, segments=2, name="box"):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1])) + rb(*center)
    ob = obj_from_bm(name, bm)
    bevelled(ob, bevel, segments)
    ob.data.materials.append(mat)
    return ob


def strip(a, b, width, thick, mat, name="strip"):
    """A flat bevelled strap from Roblox point a to b, lying in the XY plane (facing -Z)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    mid = (a + b) / 2
    ang = math.atan2(d.y, d.x)
    ca, sa = math.cos(ang), math.sin(ang)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        lx, ly, lz = v.co.x * d.length, v.co.y * width, v.co.z * thick
        v.co = rb(mid.x + lx * ca - ly * sa, mid.y + lx * sa + ly * ca, mid.z + lz)
    ob = obj_from_bm(name, bm)
    bevelled(ob, min(width, thick) * 0.35)
    ob.data.materials.append(mat)
    return ob


def bezier(p0, p1, p2, p3, n):
    out = []
    for i in range(n):
        t = i / (n - 1)
        u = 1 - t
        out.append(tuple(u**3 * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t**3 * p3[k] for k in range(3)))
    return out


def tube(path, radius_of, sides, mat, flatten=1.0, twist=0.0, name="tube"):
    """Tapered tube along Roblox points; radius_of(t). Closed ends."""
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
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides + twist * t
            off = side * math.cos(ang) * r + up * math.sin(ang) * r * flatten
            ring.append(bm.verts.new(rb(p[0] + off.x, p[1] + off.y, p[2] + off.z)))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = obj_from_bm(name, bm)
    ob.data.materials.append(mat)
    return ob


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


def smooth(ob, angle=0.75):
    for p in ob.data.polygons:
        p.use_smooth = True
    m = ob.modifiers.new("split", "EDGE_SPLIT")
    m.split_angle = angle
    apply_mods(ob)


def vertex_gradient(ob, fn):
    """Col attribute (a 0..1 value) that materials use for gradients."""
    me = ob.data
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in me.vertices:
        w = ob.matrix_world @ v.co
        t = max(0.0, min(1.0, fn((-w.x, w.z, w.y))))
        attr.data[v.index].color = (t, t, t, 1.0)


# ---------------------------------------------------------------- materials (procedural, baked later)


def mix_rgb(nt, factor, a, b_colour):
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(factor, mix.inputs["Factor"])
    nt.links.new(a, mix.inputs["A"])
    if isinstance(b_colour, tuple):
        mix.inputs["B"].default_value = (*srgb(b_colour), 1)
    else:
        nt.links.new(b_colour, mix.inputs["B"])
    return mix.outputs["Result"]


def material(name, base, rough, metal=0.0, bump=None, grad=None, crack=False, face=False, emit=None):
    """bump: (kind, scale, strength), kind in weave / grain / scratch / ridge / strand.
    grad: colour mixed in by the Col attribute (see vertex_gradient)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 6.0
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    shade = nt.nodes.new("ShaderNodeMix")  # painted variation: base darkened up to 18% by soft noise
    shade.data_type = "RGBA"
    shade.blend_type = "MULTIPLY"
    nt.links.new(noise.outputs["Fac"], shade.inputs["Factor"])
    shade.inputs["A"].default_value = (*srgb(base), 1)
    shade.inputs["B"].default_value = (0.82, 0.82, 0.82, 1)
    last = shade.outputs["Result"]
    if grad:
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        last = mix_rgb(nt, attr.outputs["Color"], last, grad)
    if crack:  # thin glowing red cracks in demon skin
        vor = nt.nodes.new("ShaderNodeTexVoronoi")
        vor.feature = "DISTANCE_TO_EDGE"
        vor.inputs["Scale"].default_value = 7.0
        nt.links.new(coord.outputs["Object"], vor.inputs["Vector"])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.0
        ramp.color_ramp.elements[0].color = (1, 1, 1, 1)
        ramp.color_ramp.elements[1].position = 0.03
        ramp.color_ramp.elements[1].color = (0, 0, 0, 1)
        nt.links.new(vor.outputs["Distance"], ramp.inputs["Fac"])
        last = mix_rgb(nt, ramp.outputs["Color"], last, CRACK)
    if face and GRIN:  # grin image projected onto the front of the head
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(coord.outputs["Object"], sep.inputs["Vector"])
        u = nt.nodes.new("ShaderNodeMath")
        u.operation = "MULTIPLY_ADD"  # Blender x -0.66..0.66 = the viewer's left..right
        nt.links.new(sep.outputs["X"], u.inputs[0])
        u.inputs[1].default_value = 1 / 1.32
        u.inputs[2].default_value = 0.5
        v = nt.nodes.new("ShaderNodeMath")
        v.operation = "MULTIPLY_ADD"  # height 4.16..5.48 -> 0..1
        nt.links.new(sep.outputs["Z"], v.inputs[0])
        v.inputs[1].default_value = 1 / 1.32
        v.inputs[2].default_value = 0.5 - 4.82 / 1.32
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(u.outputs[0], comb.inputs["X"])
        nt.links.new(v.outputs[0], comb.inputs["Y"])
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(GRIN)
        tex.extension = "CLIP"
        nt.links.new(comb.outputs["Vector"], tex.inputs["Vector"])
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        dot = nt.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        nt.links.new(geo.outputs["Normal"], dot.inputs[0])
        dot.inputs[1].default_value = (0, -1, 0)
        front = nt.nodes.new("ShaderNodeMath")
        front.operation = "GREATER_THAN"
        front.inputs[1].default_value = 0.6
        nt.links.new(dot.outputs["Value"], front.inputs[0])
        mask = nt.nodes.new("ShaderNodeMath")
        mask.operation = "MULTIPLY"
        nt.links.new(front.outputs[0], mask.inputs[0])
        nt.links.new(tex.outputs["Alpha"], mask.inputs[1])
        last = mix_rgb(nt, mask.outputs[0], last, tex.outputs["Color"])
    nt.links.new(last, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*srgb(emit), 1)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    if bump:
        kind, scale, strength = bump
        if kind == "weave":
            a = nt.nodes.new("ShaderNodeTexWave")
            a.bands_direction = "X"
            b = nt.nodes.new("ShaderNodeTexWave")
            b.bands_direction = "Z"
            for w in (a, b):
                w.inputs["Scale"].default_value = scale
                nt.links.new(coord.outputs["Object"], w.inputs["Vector"])
            h = nt.nodes.new("ShaderNodeMath")
            h.operation = "MULTIPLY"
            nt.links.new(a.outputs["Fac"], h.inputs[0])
            nt.links.new(b.outputs["Fac"], h.inputs[1])
            height = h.outputs[0]
        elif kind in ("grain", "scratch"):
            n = nt.nodes.new("ShaderNodeTexNoise")
            n.inputs["Scale"].default_value = scale
            n.inputs["Detail"].default_value = 8.0
            nt.links.new(coord.outputs["Object"], n.inputs["Vector"])
            height = n.outputs["Fac"]
        else:  # ridge: rings along the height; strand: lines along the length
            w = nt.nodes.new("ShaderNodeTexWave")
            w.bands_direction = "Z" if kind == "ridge" else "X"
            w.inputs["Scale"].default_value = scale
            w.inputs["Distortion"].default_value = 0.4
            nt.links.new(coord.outputs["Object"], w.inputs["Vector"])
            height = w.outputs["Fac"]
        bmp = nt.nodes.new("ShaderNodeBump")
        bmp.inputs["Strength"].default_value = strength
        bmp.inputs["Distance"].default_value = 0.02
        nt.links.new(height, bmp.inputs["Height"])
        nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    target = nt.nodes.new("ShaderNodeTexImage")
    target.name = "BakeTarget"
    return m


def make_materials():
    return dict(
        coat=material("coat", COAT, 0.85, bump=("weave", 160, 0.08)),
        coat_dark=material("coat_dark", COAT_DARK, 0.8, bump=("weave", 160, 0.07)),
        crimson=material("crimson", CRIMSON, 0.6, bump=("weave", 140, 0.08)),
        crimson_metal=material("crimson_metal", CRIMSON, 0.35, metal=0.6, bump=("scratch", 160, 0.06)),
        white_leather=material("white_leather", WHITE_LEATHER, 0.55, bump=("grain", 90, 0.12)),
        leather=material("leather", LEATHER, 0.5, bump=("grain", 90, 0.15)),
        silver=material("silver", SILVER, 0.38, metal=0.75, bump=("scratch", 220, 0.04)),
        skin=material("skin", SKIN, 0.55, bump=("grain", 40, 0.08), crack=True),
        face=material("face", SKIN, 0.55, bump=("grain", 40, 0.06), crack=True, face=True),
        claw=material("claw", HORN_TIP, 0.25, bump=("ridge", 30, 0.2)),
        horn=material("horn", HORN, 0.4, bump=("ridge", 22, 0.45), grad=HORN_TIP),
        hair=material("hair", HAIR, 0.42, bump=("strand", 90, 0.1), grad=HAIR_TIP),
        cape=material("cape", CRIMSON, 0.7, bump=("weave", 120, 0.07), grad=CRIMSON_DARK),
        neon=material("neon", NEON, 0.3, emit=NEON),
    )


# ---------------------------------------------------------------- body parts


def head(M):
    c, _ = BODY["Head"]
    parts = [box(c, (1.24, 1.2, 1.2), M["face"], bevel=0.2, segments=4, name="skull")]
    for side in (1, -1):  # angry brow ridge over the eyes, slanting down to the middle
        parts.append(strip((0.48 * side, 5.13, -0.6), (0.06 * side, 4.99, -0.6), 0.11, 0.1, M["skin"], "brow"))
    for side in (1, -1):  # pointed demon ears
        path = bezier((0.6 * side, 4.92, 0.05), (0.85 * side, 5.0, 0.1), (1.0 * side, 5.12, 0.16), (1.12 * side, 5.3, 0.22), 6)
        parts.append(tube(path, lambda t: 0.16 * (1 - t) + 0.01, 6, M["skin"], flatten=0.35, name="ear"))
    ob = join(parts, "Head")
    smooth(ob, 0.9)
    return ob


def upper_torso(M):
    c, _ = BODY["UpperTorso"]
    parts = [box(c, (1.98, 1.7, 1.06), M["coat"], bevel=0.06, name="coat")]
    # stand-up collar around the neck: black outside, crimson lining
    parts.append(box((0, 4.42, 0.36), (1.05, 0.42, 0.1), M["coat"], 0.03, name="collar_b"))
    for side in (1, -1):
        parts.append(box((0.52 * side, 4.4, 0.02), (0.1, 0.38, 0.72), M["coat"], 0.03, name="collar_s"))
    parts.append(box((0, 4.42, 0.3), (0.95, 0.38, 0.03), M["crimson"], 0.01, name="lining"))
    for side in (1, -1):  # crimson lapels from the shoulders to mid chest
        parts.append(strip((0.62 * side, 4.25, -0.56), (0.2 * side, 3.45, -0.56), 0.2, 0.05, M["crimson"], "lapel"))
    # white leather X straps with a silver ring
    parts.append(strip((-0.76, 4.12, -0.58), (0.76, 2.8, -0.58), 0.2, 0.05, M["white_leather"], "strapA"))
    parts.append(strip((0.76, 4.12, -0.58), (-0.76, 2.8, -0.58), 0.2, 0.05, M["white_leather"], "strapB"))
    ring = bmesh.new()
    bmesh.ops.create_cone(ring, cap_ends=True, segments=16, radius1=0.17, radius2=0.17, depth=0.06)
    for vert in ring.verts:
        vert.co = Vector((vert.co.x, vert.co.z, vert.co.y)) + rb(0, 3.45, -0.61)
    r = obj_from_bm("ring", ring)
    r.data.materials.append(M["silver"])
    parts.append(r)
    parts.append(box((0, 2.66, 0), (2.0, 0.1, 1.08), M["crimson"], 0.02, name="hem"))
    ob = join(parts, "UpperTorso")
    smooth(ob)
    return ob


def coat_tail(x0, x1, M):
    bm = bmesh.new()
    rows = []
    for j, (y, flare) in enumerate(((2.3, 0.0), (1.75, 0.12), (1.2, 0.26))):
        row = []
        for x in (x0, (x0 + x1) / 2, x1):
            yy = y - (0.14 if j == 2 and x == (x0 + x1) / 2 else 0)  # pointed hem
            row.append(bm.verts.new(rb(x * (1 + flare * 0.3), yy, 0.54 + flare)))
        rows.append(row)
    for j in range(2):
        for i in range(2):
            bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
    ob = obj_from_bm("coattail", bm)
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.06
    apply_mods(ob)
    ob.data.materials.append(M["coat"])
    return ob


def lower_torso(M):
    c, _ = BODY["LowerTorso"]
    parts = [box(c, (1.99, 0.42, 1.02), M["coat_dark"], 0.04, name="hips")]
    parts.append(box((0, 2.42, 0), (2.06, 0.2, 1.09), M["leather"], 0.03, name="belt"))
    parts.append(box((0, 2.42, -0.56), (0.32, 0.26, 0.05), M["silver"], 0.02, name="buckle"))
    parts.append(box((0, 2.42, -0.585), (0.18, 0.12, 0.03), M["leather"], 0.01, name="buckle_hole"))
    parts.append(box((0.7, 2.2, -0.58), (0.09, 0.26, 0.09), M["leather"], 0.02, name="grip"))  # dagger, right hip
    parts.append(box((0.7, 2.05, -0.58), (0.3, 0.06, 0.1), M["silver"], 0.02, name="guard"))
    parts.append(tube([(0.7, 2.03, -0.58), (0.7, 1.75, -0.58), (0.7, 1.5, -0.58)], lambda t: 0.09 * (1 - t) + 0.006, 4,
                      M["silver"], flatten=0.25, name="blade"))
    parts += [coat_tail(-1.0, -0.15, M), coat_tail(0.15, 1.0, M)]  # back tails, flared so the legs swing clear
    ob = join(parts, "LowerTorso")
    smooth(ob)
    return ob


def upper_arm(side, M):
    name = f"{side}UpperArm"
    c, _ = BODY[name]
    x = c[0]
    sgn = 1 if side == "Right" else -1
    parts = [box(c, (1.0, 1.24, 1.0), M["coat"], 0.05, name="sleeve")]
    parts.append(box((x + 0.04 * sgn, 4.12, 0), (1.22, 0.42, 1.2), M["crimson_metal"], 0.08, segments=3, name="plate"))
    parts.append(box((x + 0.04 * sgn, 3.9, 0), (1.26, 0.09, 1.24), M["coat_dark"], 0.03, name="rim"))
    for dz in (-0.4, 0, 0.4):  # rivets
        rv = bmesh.new()
        bmesh.ops.create_uvsphere(rv, u_segments=8, v_segments=5, radius=0.045)
        for vert in rv.verts:
            vert.co += rb(x + 0.64 * sgn, 4.1, dz)
        o = obj_from_bm("rivet", rv)
        o.data.materials.append(M["silver"])
        parts.append(o)
    big = side == "Right"  # spikes, the right one big like image 10
    path = bezier((x + 0.12 * sgn, 4.28, 0.05), (x + 0.4 * sgn, 4.7, 0.1), (x + 0.6 * sgn, 5.05 if big else 4.75, 0.15),
                  (x + 0.5 * sgn, 5.5 if big else 4.95, 0.25), 8)
    parts.append(tube(path, lambda t: (0.22 if big else 0.13) * (1 - t) ** 0.9 + 0.01, 6, M["claw"], name="spike"))
    ob = join(parts, name)
    smooth(ob, 0.7)
    return ob


def lower_arm(side, M):
    name = f"{side}LowerArm"
    c, _ = BODY[name]
    parts = [box(c, (0.97, 1.12, 0.97), M["coat"], 0.05, name="sleeve")]
    parts.append(box((c[0], 2.55, 0), (1.14, 0.26, 1.14), M["crimson"], 0.05, name="cuff"))
    parts.append(box((c[0], 2.69, 0), (1.16, 0.05, 1.16), M["silver"], 0.015, name="cuff_trim"))
    ob = join(parts, name)
    smooth(ob)
    return ob


def hand(side, M):
    name = f"{side}Hand"
    c, _ = BODY[name]
    x = c[0]
    parts = [box(c, (0.98, 0.32, 1.02), M["skin"], 0.08, name="palm")]
    for dz in (-0.36, -0.12, 0.12, 0.36):  # claws curling down and forward
        path = bezier((x, 2.2, dz), (x, 2.08, dz - 0.05), (x, 2.0, dz - 0.1), (x, 1.95, dz - 0.2), 5)
        parts.append(tube(path, lambda t: 0.07 * (1 - t) + 0.005, 5, M["claw"], name="claw"))
    ob = join(parts, name)
    smooth(ob)
    return ob


def upper_leg(side, M):
    name = f"{side}UpperLeg"
    c, _ = BODY[name]
    parts = [box(c, (0.99, 1.36, 0.98), M["coat_dark"], 0.05, name="trouser")]
    for y in (1.32, 1.45):  # knee folds
        parts.append(box((c[0], y, -0.47), (0.8, 0.04, 0.06), M["coat_dark"], 0.015, name="fold"))
    ob = join(parts, name)
    smooth(ob)
    return ob


def lower_leg(side, M):
    name = f"{side}LowerLeg"
    c, _ = BODY[name]
    x = c[0]
    parts = [box(c, (0.96, 1.3, 0.95), M["coat_dark"], 0.05, name="shin")]
    parts.append(box((x, 0.62, 0), (1.06, 0.84, 1.05), M["leather"], 0.06, name="boot"))
    parts.append(box((x, 1.02, 0), (1.12, 0.1, 1.11), M["crimson"], 0.03, name="boot_top"))
    for y in (0.5, 0.78):  # straps with buckles
        parts.append(box((x, y, 0), (1.09, 0.07, 1.08), M["coat_dark"], 0.015, name="strap"))
        parts.append(box((x + 0.3, y, -0.55), (0.12, 0.1, 0.03), M["silver"], 0.01, name="strap_buckle"))
    if side == "Left":  # white bandage wraps above the boot, like image 10
        for y in (1.16, 1.27, 1.38):
            parts.append(box((x, y, 0), (1.03, 0.08, 1.02), M["white_leather"], 0.02, name="wrap"))
    ob = join(parts, name)
    smooth(ob)
    return ob


def foot(side, M):
    name = f"{side}Foot"
    c, _ = BODY[name]
    x = c[0]
    parts = [box((x, 0.18, -0.06), (1.06, 0.3, 1.12), M["leather"], 0.08, segments=3, name="boot")]
    parts.append(box((x, 0.04, -0.06), (1.1, 0.08, 1.16), M["coat_dark"], 0.02, name="sole"))
    parts.append(box((x, 0.2, -0.6), (0.9, 0.22, 0.08), M["silver"], 0.03, name="toecap"))
    parts.append(tube([(x, 0.22, 0.52), (x, 0.26, 0.7), (x, 0.32, 0.85)], lambda t: 0.08 * (1 - t) + 0.005, 5, M["claw"],
                      name="heel"))  # heel spike
    ob = join(parts, name)
    smooth(ob)
    return ob


# ---------------------------------------------------------------- extras


def horns(M):
    parts = []
    for side in (1, -1):  # thick ridged horns: out from the temples, up, tips hooking back
        path = bezier((0.5 * side, 5.3, 0.05), (1.15 * side, 5.4, 0.1), (1.35 * side, 6.1, 0.3), (0.95 * side, 6.75, 0.55), 12)
        parts.append(tube(path, lambda t: 0.27 * (1 - t) ** 0.85 + 0.012, 8, M["horn"], name="horn"))
    ob = join(parts, "Horns")
    smooth(ob, 1.0)
    vertex_gradient(ob, lambda p: (p[1] - 5.5) / 1.25)
    return ob, "Head"


def hair(M):
    """Swept-back mane with volume on top: big sculpted locks rising off the brow, sweeping back over the crown and
    falling behind the head, plus a few forelocks across the forehead. Crimson only at the very ends."""
    parts = []
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=1.0)
    for vert in bm.verts:  # scalp volume, a little taller than the head top
        vert.co = Vector((vert.co.x * 0.7, vert.co.y * 0.74, vert.co.z * 0.6)) + rb(0, 5.38, 0.14)
    cap = obj_from_bm("cap", bm)
    cap.data.materials.append(M["hair"])
    parts.append(cap)

    def lock(p0, p1, p2, p3, radius, flatten=0.6):
        parts.append(tube(bezier(p0, p1, p2, p3, 10), lambda t: radius * (1 - t) ** 1.25 + 0.012, 10, M["hair"],
                          flatten=flatten, twist=0.35, name="lock"))

    # top: chunky locks rising off the brow and sweeping back and UP like flames, ends pointing back
    for x in (-0.48, -0.26, -0.05, 0.16, 0.37):
        h = random.uniform(0.0, 0.25)
        lock((x * 0.85, 5.55, -0.48), (x * 0.9, 6.2 + h, -0.2), (x * 1.1, 6.25 + h, 0.35),
             (x * 1.5 + random.uniform(-0.1, 0.1), 6.0 + h, 1.05), 0.34 + random.uniform(-0.03, 0.03))
    for x in (-0.35, 0.0, 0.35):  # a second, lower layer so the back reads full
        lock((x * 0.8, 5.5, -0.1), (x, 5.85, 0.3), (x * 1.3, 5.7, 0.75), (x * 1.6, 5.3, 1.1), 0.3)
    # sides: back past the ears, ends flicking out and up
    for side in (1, -1):
        for y, out in ((5.45, 1.05), (5.12, 1.1), (4.85, 0.95)):
            lock((0.58 * side, y, -0.25), (0.82 * side, y + 0.08, 0.1), (0.95 * side, y + 0.05, 0.5),
                 (out * side, y + 0.12, 0.92), 0.27)
    # forelocks: three across the forehead, swept to one side (character's right), the longest framing the eye
    for x0, x1, y1, r in ((0.05, -0.35, 5.0, 0.2), (0.3, -0.05, 5.1, 0.18), (-0.25, -0.55, 4.95, 0.17)):
        lock((x0, 5.62, -0.42), (x0 - 0.05, 5.55, -0.72), ((x0 + x1) / 2, 5.3, -0.74), (x1, y1, -0.68), r, flatten=0.45)
    for x in (-0.3, 0.0, 0.3):  # back fall to the nape
        lock((x, 5.5, 0.5), (x * 1.1, 5.25, 0.82), (x * 1.2, 4.85, 0.85), (x * 1.3, 4.4, 0.78), 0.3)
    ob = join(parts, "Hair")
    smooth(ob, 1.2)
    # crimson only at the ends: far behind the head, or low at the nape and sides
    vertex_gradient(ob, lambda p: max((p[2] - 0.8) / 0.3, (4.7 - p[1]) / 0.35, 0.0))
    return ob, "Head"


def cape(M):
    bm = bmesh.new()
    cols, rows = 28, 12
    grid = []
    for j in range(rows + 1):
        v = j / rows
        y = 4.2 - v * 3.5
        half = 1.05 + v * 0.75
        row = []
        for i in range(cols + 1):
            u = i / cols
            x = -half + 2 * half * u
            z = 0.58 + v * v * 0.55 + 0.09 * math.sin(u * math.pi * 5) * v + 0.18 * (2 * u - 1) ** 2 * v
            yy = y + (0.5 * abs(math.sin(u * math.pi * 3.5)) - 0.15 + random.uniform(-0.06, 0.06) if j == rows else 0)
            row.append(bm.verts.new(rb(x, yy, z)))
        grid.append(row)
    for j in range(rows):
        for i in range(cols):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    ob = obj_from_bm("Cape", bm)
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.05
    apply_mods(ob)
    ob.data.materials.append(M["cape"])
    smooth(ob, 1.2)
    vertex_gradient(ob, lambda p: (4.2 - p[1]) / 3.6)
    return ob, "UpperTorso"


def tail(M):
    path = bezier((0, 2.3, 0.55), (0, 1.7, 1.3), (0.5, 1.1, 1.4), (0.75, 1.0, 2.1), 12)
    parts = [tube(path, lambda t: 0.09 * (1 - t * 0.6), 7, M["skin"], name="tail")]
    parts.append(tube([(0.75, 1.0, 2.05), (0.77, 1.02, 2.25), (0.8, 1.05, 2.6)],
                      lambda t: 0.26 * math.sin(math.pi * min(t * 1.3, 1)) + 0.01, 4, M["crimson_metal"], flatten=0.2,
                      name="spade"))
    ob = join(parts, "Tail")
    smooth(ob, 0.8)
    return ob, "LowerTorso"


def eyes(M):
    parts = []
    for side in (1, -1):  # slanted slits, angled down towards the nose
        parts.append(strip((0.42 * side, 5.04, -0.62), (0.12 * side, 4.94, -0.62), 0.09, 0.03, M["neon"], "eye"))
    return join(parts, "Eyes"), "Head"


# ---------------------------------------------------------------- bake, preview, export


def atlas(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.003, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")


SWAPPED = {}


def with_emission(mats, make):
    """Temporarily output an emission from each material; make(node_tree, bsdf) returns the colour socket or value."""
    for m in mats:
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        emit = nt.nodes.new("ShaderNodeEmission")
        src = make(nt, bsdf)
        if isinstance(src, float):
            emit.inputs["Color"].default_value = (src, src, src, 1)
        else:
            nt.links.new(src, emit.inputs["Color"])
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        SWAPPED[m] = (emit, bsdf, out)


def restore(mats):
    for m in mats:
        emit, bsdf, out = SWAPPED.pop(m)
        m.node_tree.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        m.node_tree.nodes.remove(emit)


def ao_node(nt, bsdf):
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.only_local = True
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.3
    return ao.outputs["AO"]


def metal_value(nt, bsdf):
    return float(bsdf.inputs["Metallic"].default_value)


def bake_set(objs, prefix):
    atlas(objs)
    mats = {m for o in objs for m in o.data.materials}
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    margin = 4 if FAST else 12
    results = {}

    def target(name, colorspace):
        img = bpy.data.images.new(f"{prefix}_{name}", MAP, MAP)
        img.colorspace_settings.name = colorspace
        for m in mats:
            node = m.node_tree.nodes["BakeTarget"]
            node.image = img
            m.node_tree.nodes.active = node
        return img

    def save(img, name):
        path = os.path.join(OUT, f"{prefix}_{name}.png")
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        results[name] = path

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    scene.cycles.samples = 1
    color = target("color", "sRGB")
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=margin)
    scene.cycles.samples = 8 if FAST else 48
    ao = target("ao", "Non-Color")
    with_emission(mats, ao_node)  # local AO: parts that overlap (elbows, knees) do not darken each other
    bpy.ops.object.bake(type="EMIT", margin=margin)
    restore(mats)
    px_c, px_a = list(color.pixels), list(ao.pixels)
    for i in range(0, len(px_c), 4):  # colour x softened ambient occlusion
        k = 0.35 + 0.65 * (px_a[i] ** 0.7)
        px_c[i], px_c[i + 1], px_c[i + 2] = px_c[i] * k, px_c[i + 1] * k, px_c[i + 2] * k
    color.pixels = px_c
    save(color, "color")
    scene.cycles.samples = 1
    img = target("normal", "Non-Color")
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=margin)
    save(img, "normal")
    img = target("roughness", "Non-Color")
    bpy.ops.object.bake(type="ROUGHNESS", margin=margin)
    save(img, "roughness")
    with_emission(mats, metal_value)
    img = target("metalness", "Non-Color")
    bpy.ops.object.bake(type="EMIT", margin=margin)
    save(img, "metalness")
    restore(mats)
    return results


def preview_material(prefix, maps):
    m = bpy.data.materials.new(f"{prefix}_preview")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    for name, socket, cs in (("color", "Base Color", "sRGB"), ("roughness", "Roughness", "Non-Color"),
                             ("metalness", "Metallic", "Non-Color")):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(maps[name])
        t.image.colorspace_settings.name = cs
        nt.links.new(t.outputs["Color"], bsdf.inputs[socket])
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(maps["normal"])
    t.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(t.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def render(name, cam_r, target_r):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16 if FAST else 64
    scene.render.resolution_x, scene.render.resolution_y = 900, 1100
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.08, 0.05, 0.09, 1)
    bg.inputs["Strength"].default_value = 0.7
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        scene.collection.objects.link(cam)
        scene.camera = cam
        for lname, energy, pos, colour in (("Key", 900, (-3, 9, -6), (1, 0.97, 0.95)), ("Rim", 800, (4, 6, 5), (1, 0.4, 0.7)),
                                           ("Fill", 250, (5, 3, -5), (0.7, 0.75, 1))):
            light = bpy.data.objects.new(lname, bpy.data.lights.new(lname, "AREA"))
            light.data.energy, light.data.size, light.data.color = energy, 4, colour
            light.location = rb(*pos)
            light.rotation_euler = (rb(0, 3.5, 0) - light.location).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(light)
    cam.location = rb(*cam_r)
    cam.rotation_euler = (rb(*target_r) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, f"preview_{name}.png")
    bpy.ops.render.render(write_still=True)


def bounds(ob):
    pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (lo + hi) / 2
    return (-c.x, c.z, c.y), (hi.x - lo.x, hi.z - lo.z, hi.y - lo.y)


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, f"{name}.fbx"), use_selection=True,
                             apply_scale_options="FBX_SCALE_UNITS", path_mode="COPY", embed_textures=False,
                             add_leaf_bones=False, bake_anim=False, axis_forward="-Y", axis_up="Z")


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = make_materials()
    body = [head(M), upper_torso(M), lower_torso(M)]
    for side in ("Left", "Right"):
        body += [upper_arm(side, M), lower_arm(side, M), hand(side, M), upper_leg(side, M), lower_leg(side, M),
                 foot(side, M)]
    extras = [horns(M), hair(M), cape(M), tail(M), eyes(M)]
    extra_objs = [o for o, _ in extras]
    meta = {"body": {}, "extras": {}}
    for o in body:
        centre, size = bounds(o)
        meta["body"][o.name] = {"centre": [round(v, 4) for v in centre], "size": [round(v, 4) for v in size],
                                "base_centre": list(BODY[o.name][0]), "tris": tris(o)}
    for o, attach in extras:
        centre, size = bounds(o)
        pc = meta["body"][attach]["centre"]
        meta["extras"][o.name] = {"attach": attach, "offset": [round(centre[i] - pc[i], 4) for i in range(3)],
                                  "size": [round(v, 4) for v in size], "neon": o.name == "Eyes", "tris": tris(o)}
    maps_body = bake_set(body, "body")
    baked_extras = [o for o in extra_objs if o.name != "Eyes"]  # the eyes are plain Neon in Roblox
    maps_extras = bake_set(baked_extras, "extras")
    meta["maps"] = {"body": {k: os.path.basename(v) for k, v in maps_body.items()},
                    "extras": {k: os.path.basename(v) for k, v in maps_extras.items()}}
    pb, pe = preview_material("body", maps_body), preview_material("extras", maps_extras)
    for objs, mat in ((body, pb), (baked_extras, pe)):
        for o in objs:
            o.data.materials.clear()
            o.data.materials.append(mat)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "demon.blend"))
    export(body, "Body")
    export(extra_objs, "Extras")
    meta["total_tris"] = sum(v["tris"] for v in meta["body"].values()) + sum(v["tris"] for v in meta["extras"].values())
    with open(os.path.join(OUT, "pieces.json"), "w") as f:
        json.dump(meta, f, indent=1)
    print("TOTAL TRIS", meta["total_tris"])
    render("front", (2.4, 4.3, -9.5), (0, 3.3, 0))
    render("back", (-3.6, 4.5, 8.5), (0, 3.3, 0))
    render("side", (9.5, 4.1, -2.0), (0, 3.3, 0))


main()
