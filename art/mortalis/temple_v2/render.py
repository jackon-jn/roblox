"""Textured EEVEE turnaround of temple_v2.blend (what lead reviews): blender -b temple_v2.blend --python render.py"""
import bpy, math, os
from mathutils import Vector as V

OUT = os.environ.get("OUTDIR") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "turnaround")
os.makedirs(OUT, exist_ok=True)
sc = bpy.context.scene
for o in bpy.data.objects:
    if o.name.endswith("_HIGH"):
        o.hide_render = o.hide_viewport = True
sc.render.engine = "BLENDER_EEVEE"
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x = sc.render.resolution_y = 900
w = bpy.data.worlds.new("w")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.68, 0.85, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
sc.world = w
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
sc.collection.objects.link(sun)
g = bpy.data.objects.new("ground", bpy.data.meshes.new("g"))
import bmesh
b = bmesh.new()
bmesh.ops.create_grid(b, x_segments=1, y_segments=1, size=90)
b.to_mesh(g.data)
b.free()
gm = bpy.data.materials.new("gm")
gm.diffuse_color = (0.22, 0.30, 0.12, 1)
g.data.materials.append(gm)
g.location.z = -0.02
sc.collection.objects.link(g)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
for name, (dx, dy) in {"front": (0, -1), "three_quarter": (-0.7071, -0.7071), "back_quarter": (0.7071, 0.7071)}.items():
    cam.location = V((dx * 78, dy * 78, 30))
    cam.rotation_euler = (V((0, 0, 11)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
