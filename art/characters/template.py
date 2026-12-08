"""Renders the blocky R15 mannequin (front and back, orthographic) that concept art is painted onto, and writes
crops.json: where each body part's front and back faces land in those images.

Run: /Applications/Blender.app/Contents/MacOS/Blender -b --python art/characters/template.py -- <out folder>
Writes template_front.png, template_back.png (1024 px, plain dark purple background) and crops.json.
Because every concept is generated image-to-image from these renders, the same crops fit every character.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
os.makedirs(OUT, exist_ok=True)
SIZE = 1024
VIEW = 6.6  # studs covered by the orthographic camera, top to bottom
CENTRE_Y = 3.05  # Roblox height at the image centre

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
# visible height of each part from the front (R15 parts overlap at the joints; the lower part shows below)
VISIBLE = {"UpperArm": (3.0, 4.24), "LowerArm": (2.48, 3.0), "Hand": (2.17, 2.48), "UpperLeg": (1.51, 2.19),
           "LowerLeg": (0.31, 1.51), "Foot": (0.0, 0.31)}


def rb(x, y, z):
    return Vector((-x, z, y))


def px(x, y, back):
    """Roblox (x, y) on the front (or back) plane -> image pixel. Front view: the character's right is image left."""
    scale = SIZE / VIEW
    u = (-x if not back else x) * scale + SIZE / 2
    v = (CENTRE_Y - y) * scale + SIZE / 2
    return u, v


def crops():
    out = {}
    for name, (c, s) in BODY.items():
        y0, y1 = c[1] - s[1] / 2, c[1] + s[1] / 2
        for suffix, (lo, hi) in VISIBLE.items():
            if name.endswith(suffix):
                y0, y1 = lo, hi
        x0, x1 = c[0] - s[0] / 2, c[0] + s[0] / 2
        entry = {}
        for view, back in (("front", False), ("back", True)):
            ua, va = px(x0, y1, back)
            ub, vb = px(x1, y0, back)
            entry[view] = [round(min(ua, ub)) + 3, round(va) + 3, round(max(ua, ub)) - 3, round(vb) - 3]
        if name in ("Head", "UpperTorso"):
            entry["cell"] = 512
        if name == "Head":
            entry["sides"] = "back"
        out[name] = entry
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = bpy.data.materials.new("grey")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.55, 0.57, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    for name, (c, s) in BODY.items():
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * s[0], v.co.y * s[2], v.co.z * s[1])) + rb(*c)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.1 if name == "Head" else 0.03, segments=3, affect="EDGES")
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.data.materials.append(mat)
        for p in me.polygons:
            p.use_smooth = True
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.03, 0.025, 0.045, 1)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = VIEW
    scene.collection.objects.link(cam)
    scene.camera = cam
    light = bpy.data.objects.new("Key", bpy.data.lights.new("Key", "AREA"))
    light.data.energy, light.data.size = 1200, 6
    scene.collection.objects.link(light)
    for view, z in (("front", -20), ("back", 20)):
        cam.location = rb(0, CENTRE_Y, z)
        cam.rotation_euler = (rb(0, CENTRE_Y, 0) - cam.location).to_track_quat("-Z", "Y").to_euler()
        light.location = rb(-2.5, 6.5, z * 0.4)
        light.rotation_euler = (rb(0, 3, 0) - light.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, f"template_{view}.png")
        bpy.ops.render.render(write_still=True)
    json.dump(crops(), open(os.path.join(OUT, "crops.json"), "w"), indent=1)


main()
