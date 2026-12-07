"""Builds the Tier 1 Demon from its concept art: 15 blocky R15 body parts textured from the front/back views
(textures cut by tools/looks/paint_parts.py), plus modelled extras: horns, pointed ears, hand claws, foot claws,
tail with an arrowhead tip and a torn loincloth (colour x ambient occlusion baked into one atlas).

Run: /Applications/Blender.app/Contents/MacOS/Blender -b --python art/demon/body_paint.py -- <parts folder> <out folder>
<parts folder> holds <Part>.png and skin.json from paint_parts.py. Writes Body.fbx, Extras.fbx, extras_color.png,
preview_*.png and pieces.json (centres, sizes, extras offsets in Roblox studs) to <out folder>.
Space: designed in Roblox studs (Y up, faces -Z, right is +X, feet on y = 0); rb() converts to Blender (Z up, -Y front).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
PARTS, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
os.makedirs(OUT, exist_ok=True)
SKIN = tuple(json.load(open(os.path.join(PARTS, "skin.json")))["skin"])
BLACK = (0.035, 0.03, 0.035)
CLOTH = (0.06, 0.05, 0.055)

# Blocky R15 body (Studio, 2026-12-08): centre and size per part. Sizes match the blocky body, so joints need no shift.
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


def box(center, size, name, bevel=0.04, segments=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1])) + rb(*center)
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


def tube(path, radius_of, sides, name, flatten=1.0):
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


# ---------------------------------------------------------------- body: boxes UV-mapped onto the 3 x 2 cell textures

CELLS = {"front": (0, 0), "back": (1, 0), "right": (2, 0), "left": (0, 1), "top": (1, 1), "bottom": (2, 1)}


def face_uv(normal, p, lo, hi):
    """Which cell a face belongs to, and (u, v) inside it, for a Roblox-space point p on a box lo..hi."""
    span = hi - lo
    fx, fy, fz = ((p - lo).x / span.x, (p - lo).y / span.y, (p - lo).z / span.z)
    ax = max(range(3), key=lambda i: abs(normal[i]))
    if ax == 2:  # front (-Z) is seen with the character's left (-X) on the right; back (+Z) with +X on the right
        return ("front", 1 - fx, fy) if normal.z < 0 else ("back", fx, fy)
    if ax == 0:  # right side (+X): front (-Z) on the right; left side (-X): front on the left
        return ("right", 1 - fz, fy) if normal.x > 0 else ("left", fz, fy)
    return ("top" if normal.y > 0 else "bottom", 1 - fx, fz)


def body_part(name):
    c, s = BODY[name]
    ob = box(c, s, name, bevel=0.12 if name == "Head" else 0.035, segments=3)
    me = ob.data
    uv = me.uv_layers.new(name="UV")
    lo, hi = Vector(c) - Vector(s) / 2, Vector(c) + Vector(s) / 2
    for poly in me.polygons:
        n = to_roblox(poly.normal)
        cell, _, _ = face_uv(n, to_roblox(me.vertices[poly.vertices[0]].co), lo, hi)
        cx, cy = CELLS[cell]
        for li in poly.loop_indices:
            p = to_roblox(me.vertices[me.loops[li].vertex_index].co)
            _, u, v = face_uv(n, p, lo, hi)
            u, v = min(max(u, 0.004), 0.996), min(max(v, 0.004), 0.996)  # stay inside the cell
            uv.data[li].uv = ((cx + u) / 3, 1 - (cy + 1 - v) / 2)
    mat = bpy.data.materials.new(f"{name}_mat")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(PARTS, f"{name}.png"))
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.append(mat)
    smooth(ob, 0.7)
    return ob


# ---------------------------------------------------------------- extras (vertex colour, baked with AO)


def paint(ob, colour):
    attr = ob.data.color_attributes.get("Col") or ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in colour]
    for v in ob.data.vertices:
        attr.data[v.index].color = (*lin, 1.0)
    return ob


def horns():
    parts = []
    for s in (1, -1):  # short black horns: out from the top corners, up, tips curving in (concept)
        path = bezier((0.42 * s, 5.38, 0.0), (0.78 * s, 5.55, 0.0), (0.85 * s, 6.0, 0.02), (0.58 * s, 6.3, 0.05), 10)
        parts.append(paint(tube(path, lambda t: 0.17 * (1 - t) ** 0.85 + 0.01, 10, "horn"), BLACK))
    ob = join(parts, "Horns")
    smooth(ob, 1.2)
    return ob, "Head"


def ears():
    parts = []
    for s in (1, -1):  # pointed ears sticking out and up from the sides of the head
        path = bezier((0.55 * s, 4.9, 0.08), (0.9 * s, 5.0, 0.1), (1.1 * s, 5.15, 0.14), (1.28 * s, 5.38, 0.2), 9)
        parts.append(paint(tube(path, lambda t: 0.3 * (1 - t) ** 0.8 + 0.01, 8, "ear", flatten=0.28), SKIN))
    ob = join(parts, "Ears")
    smooth(ob, 1.2)
    return ob, "Head"


def claws(side):
    x = 1.472 if side == "Right" else -1.472
    parts = []
    for dz in (-0.36, -0.12, 0.12, 0.36):  # four black claws curling down from the hand
        path = bezier((x, 2.2, dz), (x, 2.08, dz - 0.04), (x, 2.0, dz - 0.09), (x, 1.94, dz - 0.18), 6)
        parts.append(paint(tube(path, lambda t: 0.075 * (1 - t) + 0.006, 6, "claw"), BLACK))
    ob = join(parts, f"Claws{side}")
    smooth(ob, 1.2)
    return ob, f"{side}Hand"


def toes(side):
    x = 0.498 if side == "Right" else -0.498
    parts = []
    for dx in (-0.32, 0.0, 0.32):  # three black toe claws at the front of the foot
        path = bezier((x + dx, 0.13, -0.42), (x + dx, 0.13, -0.6), (x + dx, 0.08, -0.72), (x + dx, 0.0, -0.8), 6)
        parts.append(paint(tube(path, lambda t: 0.11 * (1 - t) + 0.008, 7, "toe", flatten=0.7), BLACK))
    ob = join(parts, f"Toes{side}")
    smooth(ob, 1.2)
    return ob, f"{side}Foot"


def tail():
    path = bezier((0.0, 2.25, 0.5), (0.25, 1.2, 0.95), (0.95, 0.55, 1.0), (1.15, 1.45, 1.0), 16)
    body = paint(tube(path, lambda t: 0.075 * (1 - 0.4 * t), 8, "tail"), SKIN)
    end = Vector(path[-1])
    tip_dir = (end - Vector(path[-2])).normalized()
    bm = bmesh.new()  # arrowhead: a flat, faceted diamond pointing along the tail
    side = tip_dir.cross(Vector((0, 0, 1))).normalized()
    base, tip = end, end + tip_dir * 0.42
    wing = base + tip_dir * 0.1
    pts = [base, wing + side * 0.2, tip, wing - side * 0.2]
    top = [bm.verts.new(rb(*(p + Vector((0, 0, 0.05))))) for p in pts]
    bot = [bm.verts.new(rb(*(p - Vector((0, 0, 0.05))))) for p in pts]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    for i in range(4):
        bm.faces.new((top[i], bot[i], bot[(i + 1) % 4], top[(i + 1) % 4]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    head = paint(link("arrow", bm), BLACK)
    ob = join([body, head], "Tail")
    smooth(ob, 0.6)
    return ob, "LowerTorso"


def loincloth():
    parts = [paint(box((0, 2.33, 0), (2.07, 0.22, 1.08), "band", 0.04), CLOTH)]
    for z, flare in ((-0.55, -1), (0.55, 1)):  # front and back flaps with a torn hem, flaring away from the legs
        bm = bmesh.new()
        cols = 12
        rows = []
        for j, (y, out) in enumerate(((2.26, 0.0), (1.85, 0.08), (1.42, 0.16))):
            row = []
            for i in range(cols + 1):
                x = -0.96 + 1.92 * i / cols
                yy = y - (0.12 * ((i * 7) % 3) if j == 2 else 0)  # jagged hem
                row.append(bm.verts.new(rb(x, yy, z + flare * out)))
            rows.append(row)
        for j in range(2):
            for i in range(cols):
                bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
        flap = link("flap", bm)
        sol = flap.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.04
        apply_mods(flap)
        parts.append(paint(flap, CLOTH))
    ob = join(parts, "Loincloth")
    smooth(ob, 1.0)
    return ob, "LowerTorso"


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
    mat = bpy.data.materials.new("extras_bake")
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
    scene.cycles.samples = 32
    bpy.ops.object.bake(type="EMIT", margin=8)
    path = os.path.join(OUT, "extras_color.png")
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    preview = bpy.data.materials.new("extras_preview")
    preview.use_nodes = True
    t = preview.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    bsdf = preview.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.35
    preview.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(preview)


def bounds(ob):
    pts = [to_roblox(ob.matrix_world @ v.co) for v in ob.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return (lo + hi) / 2, hi - lo


def render(name, cam_r):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.render.resolution_x, scene.render.resolution_y = 800, 1000
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.06, 0.12, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        scene.collection.objects.link(cam)
        scene.camera = cam
        for lname, energy, pos in (("Key", 1000, (-3, 8, -7)), ("Fill", 400, (5, 4, -4)), ("Rim", 600, (2, 6, 7))):
            light = bpy.data.objects.new(lname, bpy.data.lights.new(lname, "AREA"))
            light.data.energy, light.data.size = energy, 4
            light.location = rb(*pos)
            light.rotation_euler = (rb(0, 3.3, 0) - light.location).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(light)
    cam.location = rb(*cam_r)
    cam.rotation_euler = (rb(0, 3.2, 0) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, f"preview_{name}.png")
    bpy.ops.render.render(write_still=True)


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, f"{name}.fbx"), use_selection=True,
                             apply_scale_options="FBX_SCALE_UNITS", path_mode="COPY", embed_textures=False,
                             add_leaf_bones=False, bake_anim=False, axis_forward="-Y", axis_up="Z")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = [body_part(n) for n in BODY]
    extras = [horns(), ears(), claws("Right"), claws("Left"), toes("Right"), toes("Left"), tail(), loincloth()]
    meta = {"body": {}, "extras": {}}
    for o in body:
        c, s = bounds(o)
        meta["body"][o.name] = {"centre": [round(v, 4) for v in c], "size": [round(v, 4) for v in s],
                                "base_centre": list(BODY[o.name][0]), "texture": f"{o.name}.png"}
    for o, attach in extras:
        c, s = bounds(o)
        pc = meta["body"][attach]["centre"]
        meta["extras"][o.name] = {"attach": attach, "offset": [round(c[i] - pc[i], 4) for i in range(3)],
                                  "size": [round(v, 4) for v in s]}
    bake_extras([o for o, _ in extras])
    tris = sum(len(p.vertices) - 2 for o in body + [o for o, _ in extras] for p in o.data.polygons)
    meta["total_tris"] = tris
    json.dump(meta, open(os.path.join(OUT, "pieces.json"), "w"), indent=1)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "demon_t1.blend"))
    export(body, "Body")
    export([o for o, _ in extras], "Extras")
    print("TOTAL TRIS", tris)
    render("front", (2.6, 4.0, -9.0))
    render("back", (-3.2, 4.2, 8.5))


main()
