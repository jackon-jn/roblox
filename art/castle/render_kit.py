"""Review renders of the castle kit under a warm low sun: 3 angles per piece plus one lineup.
blender -b --python art/castle/render_kit.py -- art/castle/out
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

out = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
rdir = os.path.join(out, "renders")
os.makedirs(rdir, exist_ok=True)
info = json.load(open(os.path.join(out, "kit_info.json")))
names = list(info)

bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
objs = {}
for n in names:
    with bpy.data.libraries.load(os.path.join(out, n + ".blend")) as (src, dst):
        dst.objects = list(src.objects)
    objs[n] = [o for o in dst.objects if o is not None]
    for o in objs[n]:
        s.collection.objects.link(o)

bpy.ops.mesh.primitive_plane_add(size=900, location=(0, 0, -0.02))
g = bpy.context.active_object
gm = bpy.data.materials.new("Ground")
gm.use_nodes = True
gb = gm.node_tree.nodes["Principled BSDF"]
gb.inputs["Base Color"].default_value = (0.20, 0.17, 0.12, 1)
gb.inputs["Roughness"].default_value = 0.95
g.data.materials.append(gm)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4.5
sun.data.color = (1.0, 0.70, 0.46)
sun.data.angle = math.radians(2)
sun.rotation_euler = (math.radians(68), 0, math.radians(35))
s.collection.objects.link(sun)
s.world = bpy.data.worlds.new("w")
s.world.use_nodes = True
bg = s.world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.45, 0.46, 0.58, 1)
bg.inputs["Strength"].default_value = 0.7
for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
    try:
        s.render.engine = eng
        break
    except TypeError:
        pass
s.view_settings.view_transform = "Standard"

cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
s.collection.objects.link(cam)
s.camera = cam
cam.data.clip_end = 3000


def shoot(path, pos, look, fov, w=1280, h=720):
    s.render.resolution_x, s.render.resolution_y = w, h
    cam.location = pos
    cam.rotation_euler = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(fov)
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)


def place(n, x, y):
    for o in objs[n]:
        o.location = (x, y, 0)


def show(only):
    for n, lst in objs.items():
        for o in lst:
            o.hide_render = n not in only


# per piece: 3 angles around its own bounding box
for n in names:
    show([n])
    place(n, 0, 0)
    mn, mx = Vector(info[n]["min"]), Vector(info[n]["max"])
    c = (mn + mx) / 2
    d = max(mx - mn) * 2.5 + 8
    for k, az in enumerate((-40, 35, 150)):
        a = math.radians(az - 90)
        pos = (c.x + d * math.cos(a), c.y + d * math.sin(a), c.z + d * 0.18 + 2)
        shoot(os.path.join(rdir, f"{n}_{k + 1}.png"), pos, (c.x, c.y, c.z * 0.9), 38)

# lineup: two rows, front row small pieces
show(names)
row_big = ["Keep", "GateHouse", "TowerIntact", "TowerBroken", "GatePosts"]
row_small = ["WallRun_Intact", "WallRun_Broken", "WallRun_Collapsed", "RetainWall_Straight", "CliffRock_A", "CliffRock_B", "CliffRock_C", "HouseIntact", "HouseRuin"]
x = -(sum(info[n]["dim"][0] + 14 for n in row_big) - 14) / 2
for n in row_big:
    w = info[n]["dim"][0]
    mn, mx = info[n]["min"], info[n]["max"]
    place(n, x - (mn[0] + mx[0]) / 2 + w / 2, 60)
    x += w + 14
x = -(sum(info[n]["dim"][0] + 8 for n in row_small) - 8) / 2
for n in row_small:
    w = info[n]["dim"][0]
    mn, mx = info[n]["min"], info[n]["max"]
    place(n, x - (mn[0] + mx[0]) / 2 + w / 2, -22)
    x += w + 8
shoot(os.path.join(rdir, "Lineup.png"), (0, -330, 120), (0, 20, 40), 52, 1920, 1080)
shoot(os.path.join(rdir, "Lineup_high.png"), (-120, -150, 190), (0, 20, 20), 50, 1920, 1080)
print("done")
