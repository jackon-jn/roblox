"""Review renders of the textured dais under a warm low Mortalis-dusk sun: spawn eye view and 3/4 close-up.
blender -b art/plaza/out/Dais.blend --python art/plaza/render_dais.py -- <out_dir>
"""

import math
import os
import sys

import bpy
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
s = bpy.context.scene

# dusk-ish paving ground around the dais (flat; the real paving is a Studio material)
bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
g = bpy.context.active_object
gm = bpy.data.materials.new("Ground")
gm.use_nodes = True
gb = gm.node_tree.nodes["Principled BSDF"]
noise = gm.node_tree.nodes.new("ShaderNodeTexNoise")
noise.inputs["Scale"].default_value = 0.6
ramp = gm.node_tree.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].color = (0.16, 0.12, 0.09, 1)
ramp.color_ramp.elements[1].color = (0.30, 0.23, 0.17, 1)
gm.node_tree.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
gm.node_tree.links.new(ramp.outputs["Color"], gb.inputs["Base Color"])
gb.inputs["Roughness"].default_value = 0.9
g.data.materials.append(gm)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4.0
sun.data.color = (1.0, 0.68, 0.42)
sun.data.angle = math.radians(2)
sun.rotation_euler = (math.radians(78), 0, math.radians(35))  # about 12 degrees above the horizon
s.collection.objects.link(sun)

s.world = s.world or bpy.data.worlds.new("w")
s.world.use_nodes = True
bg = s.world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.42, 0.40, 0.52, 1)
bg.inputs["Strength"].default_value = 0.55
try:
    s.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    s.render.engine = "BLENDER_EEVEE"
s.view_settings.view_transform = "Standard"
s.render.resolution_x, s.render.resolution_y = 1280, 720

VIEWS = {
    "spawn": ((0, -62, 5.0), (0, -30, 1.5), 62),  # eye height ~5 studs, dais edge ~30 studs ahead
    "close": ((13, -48, 6.0), (0, -33, 0.9), 50),  # 3/4 view about 12 studs from the steps
}
for name, (pos, look, fov) in VIEWS.items():
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.location = pos
    cam.rotation_euler = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(fov)
    cam.data.clip_end = 1000
    s.collection.objects.link(cam)
    s.camera = cam
    s.render.filepath = os.path.join(out, f"DaisRender_{name}.png")
    bpy.ops.render.render(write_still=True)
