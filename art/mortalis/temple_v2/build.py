"""Jungle temple v2 (Mortalis regions, #90): weathered stepped pyramid, hero_prop class (3000 tris, 512 px).
blender -b --python art/mortalis/temple_v2/build.py   -> temple_v2.blend, temple_v2.fbx, temple_v2_color.png
1 Blender unit = 1 stud, feet on z = 0, the stairs face -Y, 24 studs tall.
Stone courses are real geometry (1 stud, alternating inset); chips, notches, fallen blocks and rubble make it ruined;
moss, grime and seams are baked from a procedural material into the single 512 px colour map."""
import bpy, bmesh, math, os, random
from mathutils import Vector as V, Euler, Matrix

OUT = os.path.dirname(os.path.abspath(__file__))
random.seed(11)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def new_bm():
    return bmesh.new()


def add_box(bm, c, s, rot=(0, 0, 0)):
    r = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    bmesh.ops.scale(bm, verts=r, vec=s)
    bmesh.ops.rotate(bm, verts=r, cent=(0, 0, 0), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, verts=r, vec=c)
    return r


def add_prism(bm, c, r1, r2, h, sides, rot=(0, 0, 0)):
    v = bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r1, radius2=r2, depth=h)["verts"]
    bmesh.ops.rotate(bm, verts=v, cent=(0, 0, 0), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, verts=v, vec=c)
    return v


def add_rock(bm, c, size, jitter=0.3):
    v = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    for p in v:
        p.co = V((p.co.x * size[0] * (1 + random.uniform(-jitter, jitter)),
                  p.co.y * size[1] * (1 + random.uniform(-jitter, jitter)),
                  p.co.z * size[2] * (1 + random.uniform(-jitter, jitter))))
    bmesh.ops.rotate(bm, verts=v, cent=(0, 0, 0),
                     matrix=Euler((random.uniform(-.5, .5), random.uniform(-.5, .5), random.uniform(0, 6.28))).to_matrix())
    low = min(p.co.z for p in v)
    bmesh.ops.translate(bm, verts=v, vec=(c[0], c[1], c[2] - low))


bm = new_bm()
TIERS = [(36, 1, 6), (26, 6, 11), (17, 11, 15)]  # (width, z bottom, z top)
add_box(bm, (0, 0, 0.5), (42, 42, 1))  # plinth
for ti, (w, z0, z1) in enumerate(TIERS):
    n = z1 - z0
    for k in range(n - 2):  # plain courses, alternating inset gives the stone joints a real shadow line
        ins = 0.14 * (k % 2)
        add_box(bm, (0, 0, z0 + k + 0.5), (w - ins * 2, w - ins * 2, 1.0))
    add_box(bm, (0, 0, z1 - 1.5), (w - 0.3, w - 0.3, 1.0))  # recessed frieze course
    add_box(bm, (0, 0, z1 - 0.5), (w + 1.6, w + 1.6, 1.0))  # cornice
    # frieze: raised carved panels on the three non-stair sides, every 4 studs, and on the stair side beside the flight
    for i in range(-int((w - 4) // 12), int((w - 4) // 12) + 1):
        u = i * 6.0
        zc = z1 - 1.5
        for side in range(4):
            if side == 0 and abs(u) < 6:
                continue
            if side == 0:
                add_box(bm, (u, -(w - 0.3) / 2 - 0.1, zc), (2.2, 0.45, 0.8))
            elif side == 1:
                add_box(bm, (u, (w - 0.3) / 2 + 0.1, zc), (2.2, 0.45, 0.8))
            elif side == 2:
                add_box(bm, (-(w - 0.3) / 2 - 0.1, u, zc), (0.45, 2.2, 0.8))
            else:
                add_box(bm, ((w - 0.3) / 2 + 0.1, u, zc), (0.45, 2.2, 0.8))
    # front flight climbing this tier from the tier below, one step per stud
    sw = 8 - ti
    for s in range(n):
        add_box(bm, (0, -w / 2 - (n - s - 1) * 0.9 - 0.45 + 0.9, z0 + (s + 1) / 2), (sw, 1.8, s + 1.0))
    # low parapet blocks flanking the flight
    for sx in (-1, 1):
        add_box(bm, (sx * (sw / 2 + 0.7), -w / 2 - n * 0.45 + 0.2, z0 + n * 0.3), (1.2, n * 0.9 + 0.8, n * 0.6 + 0.4))
top = TIERS[-1][2]  # 15
add_box(bm, (0, 0, top + 0.4), (15.4, 15.4, 0.8))  # shrine slab
for ix in (-5.0, 5.0):
    for iy in (-5.0, 0.0, 5.0):
        h = 2.4 if (ix, iy) == (5.0, 5.0) else 5.2  # one column snapped
        add_prism(bm, (ix, iy, top + 0.8 + h / 2), 0.95, 0.82, h, 8)
        add_prism(bm, (ix, iy, top + 0.8 + 0.3), 1.2, 1.2, 0.6, 8)  # base drum
add_prism(bm, (7.6, 3.8, top + 0.8 + 0.8), 0.85, 0.85, 1.6, 8, rot=(0, math.pi / 2, 0.5))  # fallen drum
add_box(bm, (0, 0, top + 6.4), (16.4, 16.4, 1.2))  # roof slab
add_box(bm, (0, 0, top + 7.5), (11.4, 11.4, 1.0))
add_box(bm, (0, 0, top + 8.5), (6.0, 6.0, 1.0))
for sx in (-1, 1):  # corner pillars on the lowest ledge
    for sy in (-1, 1):
        add_prism(bm, (sx * 16.6, sy * 16.6, 6 + 1.9), 1.4, 1.1, 3.8, 6)
# fallen blocks and rubble at the foot, on the plinth and around it
for i in range(14):
    a = random.uniform(0, 6.28)
    r = random.uniform(19, 27)
    if abs(math.sin(a)) > 0.8 and math.cos(a) < 0:  # keep the stair axis (-Y) clear
        r = random.uniform(24, 28)
    sz = random.uniform(1.4, 2.6)
    add_rock(bm, (r * math.cos(a), r * math.sin(a), 0.0 if r > 21.5 else 1.0), (sz, sz * random.uniform(.8, 1.4), sz * .7), 0.08)
for i in range(12):
    a = random.uniform(0, 6.28)
    r = random.uniform(18.5, 29)
    sz = random.uniform(0.5, 1.1)
    add_rock(bm, (r * math.cos(a), r * math.sin(a), 0.0 if r > 21.5 else 1.0), (sz, sz, sz * .8), 0.35)

main = bpy.data.meshes.new("temple")
bm.to_mesh(main)
bm.free()
obj = bpy.data.objects.new("temple", main)
sc.collection.objects.link(obj)

# chips (broken corners/roof) and notches (missing blocks) cut out of the finished union
cb = new_bm()
for ti, (w, z0, z1) in enumerate(TIERS):
    for (sx, sy) in random.sample([(-1, -1), (-1, 1), (1, -1), (1, 1)], 2):
        add_box(cb, (sx * (w / 2 + 0.2), sy * (w / 2 + 0.2), z1 - 0.2), (3.2, 3.2, 1.8),
                (random.uniform(-.5, .5), random.uniform(-.5, .5), random.uniform(0, 1)))
for (sx, sy) in ((-1, 1), (1, 1), (1, -1)):  # roof slab corners
    add_box(cb, (sx * 8.4, sy * 8.4, top + 6.9), (4.5, 4.5, 2.0), (random.uniform(-.5, .5), random.uniform(-.5, .5), random.uniform(0, 1)))
add_box(cb, (2.0, 0, top + 9.0), (4.0, 3.0, 1.6), (0.3, 0.2, 0.4))  # roof peak broken
for i in range(12):  # missing blocks
    ti = random.randrange(3)
    w, z0, z1 = TIERS[ti]
    side = random.randrange(4)
    u = random.uniform(-w / 2 + 3, w / 2 - 3)
    z = z0 + random.randrange(max(1, z1 - z0 - 2)) + 0.5
    if side == 0 and abs(u) < 6:
        u += 8
    pos = [(u, -w / 2, z), (u, w / 2, z), (-w / 2, u, z), (w / 2, u, z)][side]
    sz = (1.5, 1.0, 1.0) if side < 2 else (1.0, 1.5, 1.0)
    add_box(cb, pos, sz)
cm = bpy.data.meshes.new("cutters")
cb.to_mesh(cm)
cb.free()
cut = bpy.data.objects.new("cutters", cm)
sc.collection.objects.link(cut)

def split_collection(src, name):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = src
    src.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="LOOSE")
    bpy.ops.object.mode_set(mode="OBJECT")
    col = bpy.data.collections.new(name)
    sc.collection.children.link(col)
    for o in [o for o in sc.collection.objects if o.select_get()]:
        sc.collection.objects.unlink(o)
        col.objects.link(o)
    return col


def apply_bool(target, op, col):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = target
    target.select_set(True)
    m = target.modifiers.new("x", "BOOLEAN")
    m.operation, m.solver, m.operand_type, m.collection = op, "EXACT", "COLLECTION", col
    bpy.ops.object.modifier_apply(modifier="x")
    for o in list(col.objects):
        bpy.data.objects.remove(o)
    bpy.data.collections.remove(col)


pieces = split_collection(obj, "pieces")
cutcol = split_collection(cut, "cutcol")
obj = bpy.data.objects.new("temple", bpy.data.meshes.new("temple"))
sc.collection.objects.link(obj)
cbm = new_bm()
add_box(cbm, (0, 0, 5), (2, 2, 2))
cbm.to_mesh(obj.data)
cbm.free()
apply_bool(obj, "UNION", pieces)
print("DBG after union", len(obj.data.polygons), max(v.co.z for v in obj.data.vertices))
apply_bool(obj, "DIFFERENCE", cutcol)
print("DBG after diff", len(obj.data.polygons), max(v.co.z for v in obj.data.vertices))

bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.001)
bpy.ops.mesh.dissolve_limited(angle_limit=math.radians(1))
bpy.ops.mesh.select_all(action="DESELECT")
bpy.ops.mesh.select_loose()
bpy.ops.mesh.delete(type="VERT")  # stray slivers
bpy.ops.object.mode_set(mode="OBJECT")
obj.name = "temple"
tm = obj.modifiers.new("t", "TRIANGULATE")
bpy.ops.object.modifier_apply(modifier="t")
obj.location.z -= min(v.co.z for v in obj.data.vertices)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.shade_flat()
print("TRIS after geometry", len(obj.data.polygons))

# UV: unwrap, equalise island scale so texel density is even, pack in 0..1
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003)
bpy.ops.uv.average_islands_scale()
bpy.ops.uv.pack_islands(rotate=False, margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")

# procedural stone -> baked 512 px colour map
mat = bpy.data.materials.new("temple_stone")
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)


def node(t, **kw):
    x = nt.nodes.new(t)
    for k, v in kw.items():
        setattr(x, k, v)
    return x


def math_(op, a, b=None, clamp=False):
    x = node("ShaderNodeMath", operation=op, use_clamp=clamp)
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            x.inputs[i].default_value = v
        else:
            nt.links.new(v, x.inputs[i])
    return x.outputs[0]


def mix(fac, a, b, blend="MIX"):
    x = node("ShaderNodeMix", data_type="RGBA", blend_type=blend)
    for i, v in ((0, fac), (6, a), (7, b)):
        if isinstance(v, (int, float)):
            x.inputs[i].default_value = v
        elif isinstance(v, tuple):
            x.inputs[i].default_value = v
        else:
            nt.links.new(v, x.inputs[i])
    return x.outputs[2]


def ramp(fac, stops):
    x = node("ShaderNodeValToRGB")
    x.color_ramp.elements.remove(x.color_ramp.elements[1])
    x.color_ramp.elements[0].position, x.color_ramp.elements[0].color = stops[0]
    for pos, col in stops[1:]:
        e = x.color_ramp.elements.new(pos)
        e.color = col
    nt.links.new(fac, x.inputs[0])
    return x.outputs[0]


def noise(scale, detail=6.0, rough=0.55):
    x = node("ShaderNodeTexNoise", noise_dimensions="3D")
    x.inputs["Scale"].default_value, x.inputs["Detail"].default_value, x.inputs["Roughness"].default_value = scale, detail, rough
    nt.links.new(coord.outputs["Object"], x.inputs["Vector"])
    return x.outputs["Fac"]


coord = node("ShaderNodeTexCoord")
geo = node("ShaderNodeNewGeometry")
sep = node("ShaderNodeSeparateXYZ")
nt.links.new(coord.outputs["Object"], sep.inputs[0])
nsep = node("ShaderNodeSeparateXYZ")
nt.links.new(geo.outputs["Normal"], nsep.inputs[0])
X, Y, Z = sep.outputs
wall = math_("LESS_THAN", math_("ABSOLUTE", nsep.outputs["Z"]), 0.5)
up = math_("MAXIMUM", nsep.outputs["Z"], 0.0)
seamH = math_("LESS_THAN", math_("FRACT", Z), 0.09)
course = math_("FLOOR", Z)
j = math_("FRACT", math_("ADD", math_("DIVIDE", math_("ADD", X, Y), 3.2), math_("MULTIPLY", course, 0.37)))
seamV = math_("LESS_THAN", j, 0.045)
seam = math_("MULTIPLY", math_("MAXIMUM", seamH, seamV), wall)
block = math_("ADD", math_("FLOOR", math_("DIVIDE", math_("ADD", X, Y), 3.2)), course)  # per-block id
tone = math_("FRACT", math_("MULTIPLY", math_("SINE", math_("MULTIPLY", block, 12.9898)), 43.7585))
stone = ramp(math_("ADD", noise(1.6, 7), math_("MULTIPLY", tone, 0.35)),
             [(0.25, (0.10, 0.09, 0.07, 1)), (0.55, (0.20, 0.18, 0.13, 1)), (0.8, (0.34, 0.30, 0.22, 1))])
stone = mix(math_("MULTIPLY", seam, 0.85), stone, (0.02, 0.02, 0.015, 1))
mossf = math_("ADD", math_("MULTIPLY", noise(1.1, 5), 1.0),
              math_("ADD", math_("ADD", math_("MULTIPLY", up, 0.1), math_("MULTIPLY", seam, 0.25)), math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("MULTIPLY", Z, 0.04)), 0.1)))
mossmask = ramp(math_("SUBTRACT", mossf, 0.335), [(0.28, (0, 0, 0, 1)), (0.42, (1, 1, 1, 1))])
moss = ramp(noise(5.0, 3), [(0.2, (0.061, 0.080, 0.026, 1)), (0.8, (0.114, 0.141, 0.045, 1))])
col = mix(math_("MULTIPLY", mossmask, 0.9), stone, moss)
grime = math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("MULTIPLY", Z, 0.17)), 0.7, True)
col = mix(grime, col, (0.07, 0.06, 0.04, 1))
bsdf = node("ShaderNodeBsdfPrincipled")
nt.links.new(col, bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.92
outn = node("ShaderNodeOutputMaterial")
nt.links.new(bsdf.outputs[0], outn.inputs[0])
if os.environ.get("BAKE"):
    # 1024 px PBR pass: roughness and fine relief come from the procedural material, edge wear from a bevelled HIGH copy
    rough = math_("ADD", 0.72, math_("ADD", math_("MULTIPLY", mossmask, 0.2), math_("MULTIPLY", noise(3.0, 4), 0.12)))
    nt.links.new(rough, bsdf.inputs["Roughness"])
    relief = math_("SUBTRACT", math_("MULTIPLY", noise(2.2, 8), 0.5), math_("MULTIPLY", seam, 0.6))
    bump = node("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = float(os.environ.get("BUMP", "0.6")), 0.2
    nt.links.new(relief, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    high = obj.copy()
    high.data = obj.data.copy()
    high.name = "temple_HIGH"
    sc.collection.objects.link(high)
    bev = high.modifiers.new("b", "BEVEL")
    bev.width, bev.segments, bev.limit_method, bev.angle_limit = 0.07, 2, "ANGLE", math.radians(35)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = high
    high.select_set(True)
    bpy.ops.object.modifier_apply(modifier="b")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(30))
    print("HIGH tris", sum(len(p.vertices) - 2 for p in high.data.polygons))
    for name, o in (("LOW", obj), ("HIGH", high)):
        c = bpy.data.collections.new(name)
        sc.collection.children.link(c)
        sc.collection.objects.unlink(o)
        c.objects.link(o)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "temple_bake_scene.blend"))
    raise SystemExit
img = bpy.data.images.new("temple_color", 512, 512)
imn = node("ShaderNodeTexImage")
imn.image = img
obj.data.materials.clear()
obj.data.materials.append(mat)
obj.active_material_index = 0
for n_ in nt.nodes:
    n_.select = False
imn.select = True
nt.nodes.active = imn
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4
sc.cycles.use_denoising = False
print("DBG bake", obj.name, [s.material.name if s.material else None for s in obj.material_slots], nt.nodes.active.name if nt.nodes.active else None, imn.image, [o.name for o in bpy.context.selected_objects], len(obj.data.uv_layers))
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=6, use_clear=True)
img.filepath_raw = os.path.join(OUT, "temple_v2_color.png")
img.file_format = "PNG"
img.save()
# final material: the baked map only (what Roblox gets)
obj.data.materials.clear()
fm = bpy.data.materials.new("temple_stone_baked")
fm.use_nodes = True
t = fm.node_tree.nodes.new("ShaderNodeTexImage")
t.image = img
fm.node_tree.links.new(t.outputs["Color"], fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.92
obj.data.materials.append(fm)

col_ = bpy.data.collections.new("Export")
sc.collection.children.link(col_)
col_.objects.link(obj)
sc.collection.objects.unlink(obj)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "temple_v2.blend"))
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "temple_v2.fbx"), use_selection=True, path_mode="COPY", embed_textures=True,
                         apply_scale_options="FBX_SCALE_ALL", add_leaf_bones=False, bake_anim=False)
print("TRIS", len(obj.data.polygons), "H", max(v.co.z for v in obj.data.vertices))
