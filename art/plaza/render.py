"""Lit EEVEE preview of the open .blend: blender -b X.blend --python render.py -- <absolute out.png>"""
import bpy, sys, mathutils

out = sys.argv[sys.argv.index("--") + 1]
s = bpy.context.scene
objs = [o for o in bpy.data.objects if o.type == "MESH"]
pts = [o.matrix_world @ mathutils.Vector(c) for o in objs for c in o.bound_box]
lo = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
ctr, size = (lo + hi) / 2, max((hi - lo).x, (hi - lo).y, (hi - lo).z)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
s.collection.objects.link(cam)
cam.data.lens = 40
d = size * 1.9
cam.location = ctr + mathutils.Vector((-d * 0.55, -d * 0.85, d * 0.35))
cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
s.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4.0
sun.rotation_euler = (0.9, 0.2, 0.6)
s.collection.objects.link(sun)
s.world = s.world or bpy.data.worlds.new("w")
s.world.use_nodes = True
bg = s.world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.45, 0.55, 0.7, 1)
bg.inputs["Strength"].default_value = 0.8
try:
    s.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    s.render.engine = "BLENDER_EEVEE"
s.view_settings.view_transform = "Standard"
s.render.resolution_x, s.render.resolution_y = 1000, 800
s.render.filepath = out
bpy.ops.render.render(write_still=True)
