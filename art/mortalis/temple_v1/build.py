"""Jungle temple (Mortalis regions, #90): stepped pyramid, front stairs, columned shrine. hero_prop class.
blender -b --python art/mortalis/temple_v1/build.py     (writes temple_v1.blend, temple_v1.fbx, temple_v1_color.png next to it)
1 Blender unit = 1 stud, feet on z = 0, the stairs face -Y. Modelled 24 studs tall; scale the MeshPart up in Studio (about 1.8x)."""
import bpy, bmesh, math, os, random
from mathutils import Vector as V

OUT = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)
bm = bmesh.new()


def box(cx, cy, z0, sx, sy, sz):
    r = bmesh.ops.create_cube(bm, size=1.0)
    verts = r["verts"]
    bmesh.ops.scale(bm, verts=verts, vec=(sx, sy, sz))
    bmesh.ops.translate(bm, verts=verts, vec=(cx, cy, z0 + sz / 2))


def prism(cx, cy, z0, radius, h, sides=8):
    r = bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius, radius2=radius * 0.85, depth=h)
    bmesh.ops.translate(bm, verts=r["verts"], vec=(cx, cy, z0 + h / 2))


# three tiers, each with a thin overhanging ledge
tiers = [(36, 6), (26, 5), (17, 4)]  # (width, height); total 15 + shrine 9.2 = 24.2 studs
z = 0.0
for w, h in tiers:
    box(0, 0, z, w, w, h)
    box(0, 0, z + h - 1.0, w + 1.6, w + 1.6, 1.0)  # ledge band
    z += h
top = z  # 21
# front stairs on -Y: 3 flights climbing the tiers, one step per stud
y = -20.0
zz = 0.0
for i, (w, h) in enumerate(tiers):
    steps = int(h)
    for s in range(steps):
        sw = 8 - i
        box(0, -w / 2 - (steps - s - 1) * 0.9 + 0.0, zz, sw, 0.9 + (steps - s) * 0.0 + 0.9, s + 1.0)
    zz += h
# shrine: slab, 4x2 columns, roof, ridge
box(0, 0, top, 15, 15, 0.8)
for ix in (-5.0, 5.0):
    for iy in (-5.0, 5.0, 0):
        prism(ix, iy, top + 0.8, 0.9, 5.2)
box(0, 0, top + 6.0, 16, 16, 1.2)
box(0, 0, top + 7.2, 11, 11, 1.0)
box(0, 0, top + 8.2, 5, 5, 1.0)
# corner pillars on the lowest ledge
for sx in (-1, 1):
    for sy in (-1, 1):
        prism(sx * 18.5, sy * 18.5, 6.0, 1.4, 3.5, 6)

mesh = bpy.data.meshes.new("temple")
bm.to_mesh(mesh)
bm.free()
obj = bpy.data.objects.new("temple", mesh)
bpy.context.scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)

# union the overlapping pieces into one clean shell
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")
parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
base = parts[0]
for p in parts[1:]:
    m = base.modifiers.new("u", "BOOLEAN")
    m.operation, m.solver, m.object = "UNION", "EXACT", p
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.modifier_apply(modifier="u")
    bpy.data.objects.remove(p)
base.name = "temple"
bpy.context.view_layer.objects.active = base
base.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.001)
bpy.ops.mesh.dissolve_limited(angle_limit=math.radians(1))
bpy.ops.mesh.quads_convert_to_tris()
bpy.ops.object.mode_set(mode="OBJECT")
base.location.z -= min((base.matrix_world @ v.co).z for v in base.data.vertices)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# UVs: angle-based unwrap, then pack into 0..1
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
bpy.ops.uv.pack_islands(margin=0.01)
bpy.ops.object.mode_set(mode="OBJECT")

# 512 px painted stone map: weathered blocks with moss in the dark joints (greyscale-readable)
N = 512
random.seed(4)
px = [0.0] * (N * N * 4)
for yy in range(N):
    for xx in range(N):
        bx, by = xx // 64, yy // 32
        shade = 0.5 + 0.06 * math.sin(bx * 12.9898 + by * 78.233 + 1.0) * 3
        seam = (xx % 64 < 2) or (yy % 32 < 2)
        n = random.random() * 0.08
        r, g, b = (0.58 + shade * 0.1 + n, 0.55 + shade * 0.1 + n, 0.46 + shade * 0.08 + n)
        if seam:
            r, g, b = 0.22, 0.30, 0.16
        elif (bx * 7 + by * 3) % 9 == 0:
            r, g, b = r * 0.8, g * 1.05, b * 0.75
        i = (yy * N + xx) * 4
        px[i : i + 4] = [r, g, b, 1.0]
img = bpy.data.images.new("temple_color", N, N)
img.pixels = px
img.filepath_raw = os.path.join(OUT, "temple_v1_color.png")
img.file_format = "PNG"
img.save()
mat = bpy.data.materials.new("temple_stone")
mat.use_nodes = True
tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = img
mat.node_tree.links.new(tex.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
base.data.materials.append(mat)

col = bpy.data.collections.new("Export")
bpy.context.scene.collection.children.link(col)
col.objects.link(base)
bpy.context.scene.collection.objects.unlink(base)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "temple_v1.blend"))
bpy.ops.export_scene.fbx(
    filepath=os.path.join(OUT, "temple_v1.fbx"),
    use_selection=True,
    path_mode="COPY",
    embed_textures=True,
    apply_scale_options="FBX_SCALE_ALL",
    add_leaf_bones=False,
    bake_anim=False,
)
print("TRIS", sum(len(p.vertices) - 2 for p in base.data.polygons), "H", max(v.co.z for v in base.data.vertices))
