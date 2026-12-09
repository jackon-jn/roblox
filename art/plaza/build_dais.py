"""Plaza dais, floor tiers and ring steps as flagstone meshes (issue #135). Units = studs, origin at the plaza centre on the
paving top (Test y 29.8), Z up in Blender (exporter converts to Y up).
blender -b --python art/plaza/build_dais.py -- <out_dir>
Writes Dais{Top,Floor,Outer}_{Slabs,Joints}.glb: slabs are individually bevelled, jittered flagstones; joints are the dark
recessed base seen between them. Top-down UVs (1 uv = 16 studs) so a Studio generate_texture keeps a tiling layout."""
import bpy, bmesh, math, os, sys, random, mathutils

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dais_atlas as atlas

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

# (name, r_in, r_out, top, rows) top = height above the paving top; matches the collision cylinders in Test
TIERS = [("Top", 9.0, 27.0, 1.35, 5), ("Floor", 27.0, 35.3, 0.9, 2), ("Outer", 36.7, 44.0, 0.6, 2)]
GAP = 0.2
RECESS = 0.14


def new_mesh(name):
    return bmesh.new(), name


def slab(b, r0, r1, a0, a1, top, rnd, base, variant):
    """Wedge flagstone between radii r0..r1 and angles a0..a1, gap-inset, top bevelled and slightly irregular.
    UVs point into the atlas: top = flagstone cell `variant`, sides = riser cell (v 0 = visible foot at height `base`)."""
    g = GAP / 2 / max(r0, 1)
    pts = []
    for r, a in ((r0 + GAP / 2, a0 + g), (r1 - GAP / 2, a0 + GAP / 2 / r1), (r1 - GAP / 2, a1 - GAP / 2 / r1), (r0 + GAP / 2, a1 - g)):
        pts.append((r * math.cos(a), r * math.sin(a)))
    t = top + rnd.uniform(-0.04, 0.03)
    vb = [b.verts.new((x, y, 0.0)) for x, y in pts]
    vt = [b.verts.new((x + rnd.uniform(-0.05, 0.05), y + rnd.uniform(-0.05, 0.05), t + rnd.uniform(-0.03, 0.03))) for x, y in pts]
    uv = b.loops.layers.uv.verify()
    ft = b.faces.new(vt)
    fu, fv = rnd.random() < 0.5, rnd.random() < 0.5
    for lp, (u, v) in zip(ft.loops, ((0, 0), (0, 1), (1, 1), (1, 0))):
        lp[uv].uv = atlas.cell_uv(variant % 4, variant // 4, 1 - u if fu else u, 1 - v if fv else v)
    b.faces.new(vb[::-1])
    rc = rnd.randrange(3)  # which riser cell this slab uses
    for i in range(4):
        j = (i + 1) % 4
        f = b.faces.new((vb[i], vb[j], vt[j], vt[i]))
        for lp, (u, z) in zip(f.loops, ((0, 0.0), (1, 0.0), (1, vt[j].co.z), (0, vt[i].co.z))):
            lp[uv].uv = atlas.cell_uv(rc, 3, u, max(0.0, (z - base) / max(t - base, 0.05)))


def build_tier(name, r_in, r_out, top, rows, seed, base):
    rnd = random.Random(seed)
    slabs = bmesh.new()
    joints = bmesh.new()
    width = (r_out - r_in) / rows
    for k in range(rows):
        r0 = r_in + k * width * (1 + rnd.uniform(-0.04, 0.04) * (k > 0))
        r1 = r_in + (k + 1) * width
        rm = (r0 + r1) / 2
        n = max(6, round(2 * math.pi * rm / (width * 1.35)))
        off = rnd.uniform(0, 6.28)
        cuts = sorted(off + 2 * math.pi * (i + rnd.uniform(-0.18, 0.18)) / n for i in range(n))
        cuts.append(cuts[0] + 2 * math.pi)
        for i in range(n):
            if rnd.random() < 0.03:  # a missing or cracked slab shows as a recess, not a hole
                continue
            curb = 0.10 if (k == rows - 1 or (k == 0 and name != "Top")) else 0.0  # taller face stones read as a curb course
            moss = rnd.random() < {"Outer": 0.45, "Floor": 0.12, "Top": 0.04}[name]
            variant = rnd.randrange(8, 12) if moss else rnd.randrange(8)
            slab(slabs, r0, r1, cuts[i], cuts[i + 1], top + curb, rnd, base, variant)
    # joint base: full annulus 0.14 below the slab tops
    seg = 96
    if name == "Outer":
        r_in = 35.3  # the joint dirt also fills the gutter between the Floor and Outer tiers
    inner = [joints.verts.new((r_in * math.cos(2 * math.pi * i / seg), r_in * math.sin(2 * math.pi * i / seg), 0)) for i in range(seg)]
    outer = [joints.verts.new((r_out * math.cos(2 * math.pi * i / seg), r_out * math.sin(2 * math.pi * i / seg), 0)) for i in range(seg)]
    innt = [joints.verts.new((v.co.x, v.co.y, top - RECESS)) for v in inner]
    outt = [joints.verts.new((v.co.x, v.co.y, top - RECESS)) for v in outer]
    for i in range(seg):
        j = (i + 1) % seg
        joints.faces.new((innt[i], innt[j], outt[j], outt[i]))
        joints.faces.new((outer[i], outer[j], outt[j], outt[i]))
        joints.faces.new((inner[j], inner[i], innt[i], innt[j]))
        joints.faces.new((inner[i], inner[j], outer[j], outer[i]))  # closed bottom, never seen but keeps it manifold
    uv = joints.loops.layers.uv.verify()
    for f in joints.faces:  # joint dirt cell spread over the whole 88-stud disc so no face wraps
        for lp in f.loops:
            lp[uv].uv = atlas.cell_uv(3, 3, lp.vert.co.x / 88 + 0.5, lp.vert.co.y / 88 + 0.5)
    return slabs, joints


MAT = None


def make_material(paths):
    m = bpy.data.materials.new("DaisStone")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]

    def img(key, cs):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(paths[key])
        n.image.colorspace_settings.name = cs
        return n

    c, nm, ro = img("ColorMap", "sRGB"), img("Normal", "Non-Color"), img("Roughness", "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(c.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(nm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(ro.outputs["Color"], bsdf.inputs["Roughness"])
    return m


def to_object(b, name, coll, bevel):
    bmesh.ops.remove_doubles(b, verts=b.verts, dist=0.001)
    if bevel:
        es = [e for e in b.edges if len(e.link_faces) == 2 and abs(e.verts[0].co.z - e.verts[1].co.z) < 0.1 and e.verts[0].co.z > 0.2]
        bmesh.ops.bevel(b, geom=es, offset=0.1, offset_type="OFFSET", segments=1, affect="EDGES")
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    uv = b.loops.layers.uv.verify()
    for f in b.faces:  # bevel can push edge UVs a hair outside the atlas
        for lp in f.loops:
            lp[uv].uv = (min(max(lp[uv].uv[0], 0.0), 1.0), min(max(lp[uv].uv[1], 0.0), 1.0))
    me = bpy.data.meshes.new(name)
    b.to_mesh(me)
    b.free()
    for p in me.polygons:
        p.use_smooth = False
    me.materials.append(MAT)
    o = bpy.data.objects.new(name, me)
    coll.objects.link(o)
    return o


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    global MAT
    MAT = make_material(atlas.build(os.path.abspath(OUT)))
    coll = bpy.data.collections.new("Export")
    bpy.context.scene.collection.children.link(coll)
    total = 0
    for i, (name, r_in, r_out, top, rows) in enumerate(TIERS):
        slabs, joints = build_tier(name, r_in, r_out, top, rows, 100 + i, 0.9 if name == "Top" else 0.0)
        for kind, b, bev in (("Slabs", slabs, True), ("Joints", joints, False)):
            o = to_object(b, f"Dais{name}_{kind}", coll, bev)
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            glb = os.path.join(OUT, o.name + ".glb")
            bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_format="GLB", export_apply=True,
                                      export_yup=True, export_materials="EXPORT", export_cameras=False, export_lights=False)
            tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
            total += tris
            print("WROTE", glb, tris, "tris")
    print("TOTAL tris", total)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Dais.blend"))


main()
