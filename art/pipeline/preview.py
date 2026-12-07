"""Render the open .blend to PNGs. Never saves the .blend. Reuses art/rootcrown/v2/scripts/render_lib.py.
blender -b <file.blend> --python preview.py -- --out <dir> [--views front,side,back,three_quarter] [--silhouette] [--lineup]
Meshes whose name starts with Floor/Ground/Stage are hidden. Model faces -Y, feet on z=0."""
import bpy, sys, os, math, argparse
from mathutils import Vector as V
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "rootcrown", "v2", "scripts"))
import render_lib as R

ap = argparse.ArgumentParser()
ap.add_argument("--out", required=True)
ap.add_argument("--views", default="front,side,back,three_quarter")
ap.add_argument("--silhouette", action="store_true")
ap.add_argument("--lineup", action="store_true")
a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
out = os.path.abspath(a.out)
if any(p in ("previews", "renders") for p in out.split(os.sep)):
    sys.exit("refusing: --out is inside a previews/ or renders/ folder")
os.makedirs(out, exist_ok=True)

for o in bpy.data.objects:
    if o.type == 'MESH' and o.name.lower().startswith(("floor", "ground", "stage")): o.hide_render = True
meshes = [o for o in bpy.data.objects if o.type == 'MESH' and not o.hide_render]
pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
lo = V((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = V((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
ctr, H = (lo + hi) / 2, hi.z - lo.z
dist = H * 3.2
DIRS = {"front": (0, -1), "side": (1, 0), "back": (0, 1), "three_quarter": (-0.7071, -0.7071)}

def stage(bg, res):
    R.setup(res=res, samples=16)
    R.world(bg, 1.0)
    for c in [o for o in bpy.data.objects if o.type in ('CAMERA', 'LIGHT')]: bpy.data.objects.remove(c)
def lights():  # neutral three-point
    R.light('SUN', (0, 0, 0), rot=(50, 0, 30), energy=3.0)
    R.light('SUN', (0, 0, 0), rot=(60, 0, -140), energy=1.2)
    R.light('SUN', (0, 0, 0), rot=(-20, 0, 180), energy=0.8)
def view(name, key, res=(900, 900)):
    dx, dy = DIRS[key]
    R.cam((ctr.x + dx * dist, ctr.y + dy * dist, ctr.z), ctr, lens=70)
    R.render(os.path.join(out, name + ".png"))

GREY = (0.18, 0.18, 0.18)
stage(GREY, (900, 900)); lights()
for v in a.views.split(","):
    view(v, v)
if a.silhouette:
    stage((1, 1, 1), (900, 900))
    m = bpy.data.materials.new("sil"); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs[0].default_value = (0, 0, 0, 1)
    o = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(em.outputs[0], o.inputs[0])
    bpy.context.view_layer.material_override = m
    sc = bpy.context.scene; sc.view_settings.look = 'None'
    for v in [x for x in a.views.split(",") if x in ("front", "three_quarter")] or ["front"]:
        view("silhouette_" + v, v)
    bpy.context.view_layer.material_override = None
if a.lineup:
    # 64 px tall: model next to a 5-stud grey capsule, ortho front view, 64 px = max(H, 5) studs
    stage(GREY, (160, 64)); lights()
    S = max(H, 5.0) * 1.08
    cx = ctr.x + (hi.x - lo.x) / 2 + 1.5
    m = R.mat((0.55, 0.55, 0.55), 0.7)
    r = 0.8; h = 5.0
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h - 2 * r, location=(cx, ctr.y, h / 2)); bpy.context.active_object.data.materials.append(m)
    for z in (r, h - r):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(cx, ctr.y, z)); bpy.context.active_object.data.materials.append(m)
    mid = (ctr.x + cx) / 2
    R.cam((mid, ctr.y - 60, S / 2 + lo.z), (mid, ctr.y, S / 2 + lo.z), ortho=S * 160 / 64)  # ortho_scale covers the wider side
    R.render(os.path.join(out, "lineup_64px.png"))
