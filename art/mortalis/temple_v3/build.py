"""Jungle temple v3 (Mortalis regions, #90): v2 form plus bevelled stone, chipped rubble, moss caps, vines and roots as geometry,
and a colour map with real value contrast (edge wear on edges and top faces, baked AO in crevices and tier joints).
blender -b --python art/mortalis/temple_v3/build.py   -> temple_v3.blend, temple_v3.fbx, temple_v3_color.png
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
        ins = 0.14 * (k % 2) * float(os.environ.get("INS", "1"))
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
        add_prism(bm, (ix, iy, top + 0.8 + h / 2), 0.95, 0.82, h, 6)
        add_prism(bm, (ix, iy, top + 0.8 + 0.3), 1.2, 1.2, 0.6, 6)  # base drum
add_prism(bm, (7.6, 3.8, top + 0.8 + 0.8), 0.85, 0.85, 1.6, 8, rot=(0, math.pi / 2, 0.5))  # fallen drum
add_box(bm, (0, 0, top + 6.4), (16.4, 16.4, 1.2))  # roof slab
add_box(bm, (0, 0, top + 7.5), (11.4, 11.4, 1.0))
add_box(bm, (0, 0, top + 8.5), (6.0, 6.0, 1.0))
for sx in (-1, 1):  # corner pillars on the lowest ledge
    for sy in (-1, 1):
        add_prism(bm, (sx * 16.6, sy * 16.6, 6 + 1.9), 1.4, 1.1, 3.8, 6)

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
# bevel the stone so light catches the block edges (width in studs)
# only the long horizontal edges at tier tops, cornices and slabs (a full bevel is 2.5x the triangle budget)
BEV_Z = (1, 5, 6, 10, 11, 14, 15, 15.8, 20.8, 22, 23, 24)
sbm = bmesh.new()
sbm.from_mesh(obj.data)
sel = [e for e in sbm.edges if e.is_convex and e.calc_length() > 1.0 and abs(e.verts[0].co.z - e.verts[1].co.z) < 0.01
       and any(abs(e.verts[0].co.z - z) < 0.02 for z in BEV_Z)]
bmesh.ops.bevel(sbm, geom=sel, offset=float(os.environ.get("BEVW", "0.13")), segments=1, affect="EDGES")
sbm.to_mesh(obj.data)
sbm.free()
print("TRIS stone after bevel", sum(len(p.vertices) - 2 for p in obj.data.polygons))

# overgrowth, rubble and roots: separate shells (not unioned), tagged with a per-vertex "veg" value the colour bake reads:
# 1 = moss/vine green, 0.5 = root brown, 0 = stone
vbm = new_bm()
veg_layer = vbm.verts.layers.float.new("veg")


def blob(c, size, rot_z, jitter, veg, sub=1, floor_z=None):
    """low-poly lumpy shape: icosphere scaled to size, vertices jittered; floor_z sits it on a surface"""
    vs = bmesh.ops.create_icosphere(vbm, subdivisions=sub, radius=0.5)["verts"]
    for p in vs:
        k = 1 + random.uniform(-jitter, jitter)
        p.co = V((p.co.x * size[0] * k, p.co.y * size[1] * k, p.co.z * size[2] * k))
    bmesh.ops.rotate(vbm, verts=vs, cent=(0, 0, 0), matrix=Euler((0, 0, rot_z)).to_matrix())
    low = min(p.co.z for p in vs)
    bmesh.ops.translate(vbm, verts=vs, vec=(c[0], c[1], c[2] - (low if floor_z is not None else 0)))
    for p in vs:
        p[veg_layer] = veg
    return vs


def limb(p0, p1, r0, r1, veg, sides=4):
    """tapered prism from p0 to p1 (vines, roots)"""
    d = V(p1) - V(p0)
    vs = bmesh.ops.create_cone(vbm, cap_ends=True, segments=sides, radius1=r0, radius2=r1, depth=d.length)["verts"]
    q = V((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
    bmesh.ops.rotate(vbm, verts=vs, cent=(0, 0, 0), matrix=q)
    bmesh.ops.translate(vbm, verts=vs, vec=(V(p0) + V(p1)) / 2)
    for p in vs:
        p[veg_layer] = veg


def on_ring(w_out, w_in, north_bias):
    """random point on the ledge ring between half-widths w_in and w_out, biased to the north (+Y) side"""
    while True:
        x, y = random.uniform(-w_out, w_out), random.uniform(-w_out, w_out)
        if max(abs(x), abs(y)) < w_in or max(abs(x), abs(y)) > w_out:
            continue
        if y < 0 and random.random() < 0.55 + north_bias:  # thin out the stair (south) side
            continue
        return x, y


# chipped rock prototypes reused for rubble: 4 shapes, each placed several times with its own rotation and scale
protos = []
for i in range(4):
    sv = bmesh.new()
    ico = bmesh.ops.create_icosphere(sv, subdivisions=1, radius=0.5)["verts"]
    for p in ico:
        p.co = V((p.co.x * random.uniform(.8, 1.3), p.co.y * random.uniform(.7, 1.2), p.co.z * random.uniform(.55, .85)))
    bmesh.ops.bisect_plane(sv, geom=list(sv.verts) + list(sv.edges) + list(sv.faces),
                           plane_co=(random.uniform(-.1, .1), random.uniform(-.1, .1), random.uniform(.12, .2)),
                           plane_no=(random.uniform(-.5, .5), random.uniform(-.5, .5), 1), clear_outer=True)  # the chipped flat
    protos.append(sv)
placed = []
while len(placed) < 17:
    a = random.uniform(0, 6.28)
    r = random.uniform(19, 28)
    if abs(math.sin(a)) > 0.8 and math.cos(a) < 0:  # keep the stair axis (-Y) clear
        continue
    placed.append((a, r))
for n, (a, r) in enumerate(placed):
    big = n < 5
    sz = random.uniform(1.3, 2.1) if big else random.uniform(0.45, 0.95)
    z = 0.0 if r > 21.5 else 1.0
    m = bpy.data.meshes.new("p")
    protos[n % 4].to_mesh(m)
    pv = [p.co.copy() for p in m.vertices]
    base = len(vbm.verts)
    nv = [vbm.verts.new(c) for c in pv]
    for poly in m.polygons:
        vbm.faces.new([nv[i] for i in poly.vertices])
    bpy.data.meshes.remove(m)
    rot = Euler((random.uniform(-.3, .3), random.uniform(-.3, .3), random.uniform(0, 6.28))).to_matrix()
    for p in nv:
        c = rot @ V((p.co.x * sz, p.co.y * sz * random.uniform(1, 1.2), p.co.z * sz))
        p.co = c
        p[veg_layer] = 0.0
    low = min(p.co.z for p in nv)
    bmesh.ops.translate(vbm, verts=nv, vec=(r * math.cos(a), r * math.sin(a), z - low))
for sv in protos:
    sv.free()

# moss caps: flat lumpy patches on the ledge and slab tops, mostly the upper tiers and the north side
for ti, (w, z0, z1) in enumerate(TIERS):
    for k in range(3 - ti):
        half_ = (w + 1.6) / 2
        x, y = on_ring(half_ - 0.2, half_ - 2.8, 0.0)  # along the lip, where water would sit
        size = (random.uniform(7, 11), random.uniform(4.5, 7), 0.5)
        blob((x, y, z1 + 0.05), size, random.uniform(0, 6.28), 0.2, 1.0)
        n_ = math.hypot(x, y)  # a satellite patch toward the centre breaks the hard edge
        blob((x - x / n_ * size[0] * 0.6 + random.uniform(-1, 1), y - y / n_ * size[1] * 0.6 + random.uniform(-1, 1), z1 + 0.05),
             (random.uniform(1.4, 2.4), random.uniform(1.2, 2.0), 0.4), random.uniform(0, 6.28), 0.25, 1.0)
for k in range(2):  # shrine slab and roof
    blob((random.uniform(-6, 6), random.uniform(-6, 6), top + 0.8), (random.uniform(3.5, 5), random.uniform(3, 4), 0.45), random.uniform(0, 6.28), 0.2, 1.0)
for k in range(3):
    blob((random.uniform(-6, 6), random.uniform(-6, 6), top + 7.0), (random.uniform(2, 4), random.uniform(2, 3), 0.4), random.uniform(0, 6.28), 0.2, 1.0)
for k in range(6):  # base of the walls and the plinth edge, north side
    blob((random.uniform(-15, 15), random.uniform(10, 20), 1.0), (random.uniform(3.5, 5.5), random.uniform(2, 3.2), 0.5), random.uniform(0, 6.28), 0.2, 1.0)

# vines: hang over the cornice lip and down the wall, north and sides only
for ti, (w, z0, z1) in enumerate(TIERS):
    half = (w + 1.6) / 2
    for k in range(3 - ti):
        side = random.choice(["N", "N", "E", "W"])
        u = random.uniform(-half + 2, half - 2)
        top_p = {"N": (u, half, z1), "E": (half, u, z1), "W": (-half, u, z1)}[side]
        nrm = {"N": (0, 1, 0), "E": (1, 0, 0), "W": (-1, 0, 0)}[side]
        ln = random.uniform(3.5, 5.0 - ti * 0.6)
        wob = 0.0  # no sideways offset: a vine stays in one vertical plane (the old wobble made a floating "T")
        # over the cornice lip, then tucked against the recessed wall (0.8 behind the lip)
        pts = [(top_p[0] - nrm[0] * .1, top_p[1] - nrm[1] * .1, top_p[2] + .05),
               (top_p[0] + nrm[0] * .3 + wob, top_p[1] + nrm[1] * .3 + wob, top_p[2] - 0.5),
               (top_p[0] - nrm[0] * .65 + wob, top_p[1] - nrm[1] * .65 + wob, top_p[2] - 1.5),
               (top_p[0] - nrm[0] * .6, top_p[1] - nrm[1] * .6, top_p[2] - ln)]
        for a_, b_ in zip(pts, pts[1:]):
            limb(a_, b_, 0.22, 0.17, 1.0)

# roots at the base: flattened prisms crawling out of the plinth and up the first wall
for k in range(7):
    side = "N" if k < 4 else random.choice(["E", "W"])  # north bias
    u = random.uniform(-12, 12)
    w_ = random.uniform(-.8, .8)
    ax, ay = {"N": (1, 0), "E": (0, 1), "W": (0, 1)}[side]  # along the wall
    d = {"N": (0, 1), "E": (1, 0), "W": (-1, 0)}[side]  # out from the wall

    def pt(off, z, wob=0.0):
        return (ax * (u + wob) + d[0] * off, ay * (u + wob) + d[1] * off, z)

    # curved root: buried in the first wall (face at 18) near its top, hugs the wall, flares over the plinth (top z 1, edge 21) and sinks into the ground
    ctrl = [pt(17.7, 4.8 + random.uniform(0, 0.4)), pt(18.25, 3.6, w_ * .3), pt(18.5, 2.2, w_ * .6), pt(19.5, 1.15, w_ * .9),
            pt(21.6, 0.95, w_ * 1.2), pt(23.8, 0.1, w_ * 1.5)]
    p = [V(c) for c in ctrl]
    pts_ = p  # 5 limbs per root; tri budget is tight, so no extra samples
    for i_, (a_, b_) in enumerate(zip(pts_, pts_[1:])):  # thin at the top, thick where it meets the ground
        k0, k1 = i_ / (len(pts_) - 1), (i_ + 1) / (len(pts_) - 1)
        limb(a_, b_, 0.22 + 0.5 * k0, 0.22 + 0.5 * k1, 0.5, 5)
vm = bpy.data.meshes.new("veg")
vbm.to_mesh(vm)
vbm.free()
vobj = bpy.data.objects.new("veg", vm)
sc.collection.objects.link(vobj)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
vobj.select_set(True)
bpy.ops.object.join()
vattr = obj.data.attributes["veg"]
print("veg verts", sum(1 for d in vattr.data if d.value > 0), "of", len(obj.data.vertices))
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
GREY = lambda v: (v, v, v, 1)  # noqa: E731
stone = ramp(math_("ADD", noise(1.6, 7), math_("MULTIPLY", tone, 0.35)),
             [(0.25, (0.07, 0.066, 0.058, 1)), (0.55, (0.115, 0.108, 0.095, 1)), (0.8, (0.17, 0.16, 0.14, 1))])
# each tier a clear step lighter than the one below (lowest darkest), so the tiers separate
tiernum = math_("ADD", math_("GREATER_THAN", Z, 5.9), math_("GREATER_THAN", Z, 10.9))
stone = mix(1.0, stone, ramp(math_("MULTIPLY", tiernum, 0.5), [(0.0, GREY(0.55)), (0.5, GREY(0.8)), (1.0, GREY(1.1))]), "MULTIPLY")
# undersides (roof slab, cornices) are in shadow: much darker
down = math_("MAXIMUM", math_("MULTIPLY", nsep.outputs["Z"], -1.0), 0.0)
stone = mix(math_("MULTIPLY", down, 0.7), stone, (0.02, 0.02, 0.017, 1))
stone = mix(math_("MULTIPLY", seam, 0.8), stone, (0.04, 0.04, 0.035, 1))
# top faces catch the sun: lighter
stone = mix(math_("MULTIPLY", up, 0.35), stone, (0.2, 0.19, 0.165, 1))
# edge wear: the bevel faces are the only ones not axis-aligned
axisness = math_("MAXIMUM", math_("MAXIMUM", math_("ABSOLUTE", nsep.outputs["X"]), math_("ABSOLUTE", nsep.outputs["Y"])), math_("ABSOLUTE", nsep.outputs["Z"]))
edge = math_("MULTIPLY", math_("SUBTRACT", 0.93, axisness), 12.0, True)
stone = mix(math_("MULTIPLY", edge, 0.8), stone, (0.27, 0.255, 0.225, 1))
# vegetation tagged in geometry: veg 1 = moss/vine green, 0.5 = root brown
veg = node("ShaderNodeAttribute", attribute_name="veg").outputs["Fac"]
moss = ramp(noise(5.0, 3), [(0.2, (0.045, 0.07, 0.025, 1)), (0.8, (0.095, 0.13, 0.045, 1))])
root = ramp(noise(7.0, 3), [(0.2, (0.035, 0.03, 0.018, 1)), (0.8, (0.08, 0.065, 0.035, 1))])
col = mix(math_("GREATER_THAN", veg, 0.25), stone, root)
col = mix(math_("GREATER_THAN", veg, 0.75), col, moss)
# a little procedural moss stays in the cracks (the real moss is geometry)
mossf = math_("ADD", noise(1.1, 5), math_("ADD", math_("MULTIPLY", seam, 0.25), math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("MULTIPLY", Z, 0.04)), 0.1)))
col = mix(math_("MULTIPLY", ramp(math_("SUBTRACT", mossf, 0.45), [(0.28, (0, 0, 0, 1)), (0.42, (1, 1, 1, 1))]), 0.6), col, moss)
grime = math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("MULTIPLY", Z, 0.12)), 0.6, True)  # green-brown stain, heaviest at the base
col = mix(grime, col, (0.04, 0.05, 0.025, 1))
# baked ambient occlusion: crevices, tier joints, under the cornices
ao = node("ShaderNodeAmbientOcclusion", samples=24)
ao.inputs["Distance"].default_value = 2.2
col = mix(1.0, col, ramp(ao.outputs["AO"], [(0.0, GREY(0.16)), (0.55, GREY(0.7)), (1.0, GREY(1.0))]), "MULTIPLY")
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
img = bpy.data.images.new("temple_color", 1024, 1024)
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
img.filepath_raw = os.path.join(OUT, "temple_v3_color.png")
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
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "temple_v3.blend"))
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "temple_v3.fbx"), use_selection=True, path_mode="COPY", embed_textures=True,
                         apply_scale_options="FBX_SCALE_ALL", add_leaf_bones=False, bake_anim=False)
print("TRIS", len(obj.data.polygons), "H", max(v.co.z for v in obj.data.vertices))
