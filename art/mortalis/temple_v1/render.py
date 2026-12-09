"""Quick turnaround renders of the open .blend (front and 3/4), textured, for review.
blender -b art/mortalis/temple_v1/temple_v1.blend --python art/mortalis/temple_v1/render.py"""
import bpy, math, os
from mathutils import Vector as V

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "turnaround")
os.makedirs(OUT, exist_ok=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "TEXTURE"
sc.render.resolution_x = sc.render.resolution_y = 768
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.55, 0.65, 0.75)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
for name, (dx, dy) in {"front": (0, -1), "three_quarter": (-0.7071, -0.7071), "side": (1, 0)}.items():
    cam.location = V((dx * 70, dy * 70, 28))
    cam.rotation_euler = (V((0, 0, 12)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
