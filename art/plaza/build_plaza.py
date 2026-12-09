"""World Gate plaza hero meshes (issue #89): WorldGate ring, Tavern, Stage. Units = studs (1 Blender unit = 1 stud).
blender -b --python art/plaza/build_plaza.py -- <out_dir>
Writes <out_dir>/<Asset>.glb and <Asset>.blend for each asset. One mesh per material, vertex-free base colours
(colour is set in Studio after import), Z up in Blender, exporter converts to Y up."""
import bpy, bmesh, math, os, sys, random, mathutils

WEAR = ("Stone", "StoneDark", "StoneWorn", "Moss", "Plaster")

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

COL = {  # linear-ish display colours, only used for the preview and as the glTF base colour
    "Stone": (0.42, 0.40, 0.36), "StoneDark": (0.24, 0.23, 0.22), "Rune": (0.12, 0.11, 0.10),
    "Plaster": (0.80, 0.72, 0.58), "Timber": (0.30, 0.18, 0.09), "Roof": (0.45, 0.17, 0.10),
    "StoneWorn": (0.55, 0.51, 0.44), "Moss": (0.27, 0.33, 0.19), "RoofDark": (0.30, 0.12, 0.08),
    "ClothWhite": (0.85, 0.82, 0.75), "Sack": (0.62, 0.5, 0.3), "Produce": (0.6, 0.15, 0.1),
    "Rift": (0.35, 0.65, 1.0), "Wood": (0.50, 0.34, 0.18), "Cloth": (0.55, 0.12, 0.14), "Iron": (0.18, 0.18, 0.2),
    "WoodLight": (0.58, 0.31, 0.13), "SackDark": (0.31, 0.16, 0.06),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if not m:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*COL[name], 1)
        b.inputs["Roughness"].default_value = 0.9
        if name == "Rift":
            b.inputs["Emission Color"].default_value = (*COL[name], 1)
            b.inputs["Emission Strength"].default_value = 0.7
    return m


class Asset:
    def __init__(self, name):
        self.name, self.bms = name, {}

    def bm(self, m):
        if m not in self.bms:
            self.bms[m] = bmesh.new()
        return self.bms[m]

    def box(self, m, c, s, rz=0.0, taper=1.0, rx=0.0, ry=0.0):
        """Box centred c, size s, rotated rx, ry, rz (radians, applied X then Y then Z); taper scales the top face in x/y."""
        b = self.bm(m)
        r = bmesh.ops.create_cube(b, size=1.0)
        vs = r["verts"]
        for v in vs:
            if v.co.z > 0:
                v.co.x *= taper
                v.co.y *= taper
        bmesh.ops.scale(b, vec=s, verts=vs)
        rot = mathutils.Matrix.Rotation(rz, 3, "Z") @ mathutils.Matrix.Rotation(ry, 3, "Y") @ mathutils.Matrix.Rotation(rx, 3, "X")
        bmesh.ops.rotate(b, cent=(0, 0, 0), matrix=rot, verts=vs)
        bmesh.ops.translate(b, vec=c, verts=vs)

    def cyl(self, m, c, r, h, seg=12, r2=None):
        b = self.bm(m)
        res = bmesh.ops.create_cone(b, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
        bmesh.ops.translate(b, vec=c, verts=res["verts"])

    def prism(self, m, x0, x1, y0, y1, z0, zr, over=0.0):
        """Gable roof along X: eaves at z0 spanning y0..y1, ridge at z0+zr, overhanging by `over`."""
        b = self.bm(m)
        ym = (y0 + y1) / 2
        y0, y1, x0, x1 = y0 - over, y1 + over, x0 - over, x1 + over
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, ym, z0 + zr), (x1, ym, z0 + zr)]
        v = [b.verts.new(q) for q in p]
        for f in ((0, 1, 5, 4), (2, 3, 4, 5), (0, 3, 2, 1)):
            b.faces.new([v[i] for i in f])
        for f in ((0, 4, 3), (1, 2, 5)):
            b.faces.new([v[i] for i in f])

    def finish(self):
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        coll = bpy.data.collections.get("Export") or bpy.data.collections.new("Export")
        if coll.name not in bpy.context.scene.collection.children:
            bpy.context.scene.collection.children.link(coll)
        objs = []
        wr = random.Random(sum(map(ord, self.name)))
        for m, b in self.bms.items():
            bmesh.ops.remove_doubles(b, verts=b.verts, dist=0.001)
            if m in WEAR and m != "Moss":  # worn look: two-step chamfer that catches light, then chipped corners
                es = [e for e in b.edges if e.calc_length() > 0.8 and len(e.link_faces) == 2]
                bmesh.ops.bevel(b, geom=es, offset=0.13, offset_type="OFFSET", segments=1, affect="EDGES")
            if m in WEAR or m in ("Timber", "Wood", "WoodLight", "Roof", "RoofDark"):
                for v in b.verts:
                    k = wr.random()
                    amt = wr.uniform(0.25, 0.6) if (k < 0.05 and m in WEAR and m != "Moss") else (0.02 if m == "Moss" else 0.04)
                    v.co += mathutils.Vector((wr.uniform(-1, 1), wr.uniform(-1, 1), wr.uniform(-1, 1))) * amt
            for v in b.verts:
                v.co.z = max(v.co.z, 0.0)  # jitter must not sink below the ground plane
            bmesh.ops.recalc_face_normals(b, faces=b.faces)
            me = bpy.data.meshes.new(f"{self.name}_{m}")
            b.to_mesh(me)
            b.free()
            me.materials.append(mat(m))
            for p in me.polygons:
                p.use_smooth = False
            o = bpy.data.objects.new(f"{self.name}_{m}", me)
            coll.objects.link(o)
            objs.append(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        glb = os.path.join(OUT, self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_format="GLB", export_apply=True,
                                  export_yup=True, export_materials="EXPORT", export_cameras=False, export_lights=False)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, self.name + ".blend"))
        print("WROTE", glb, sum(len(o.data.polygons) for o in objs), "faces")


def shingle_roof(a, x0, x1, y0, y1, z0, zr, over=1.2, rows=9):
    """Gable roof along X with a solid core, plus overlapping shingle rows (two alternating colours) and a ridge cap."""
    a.prism("Timber", x0 + 0.3, x1 - 0.3, y0 + 0.2, y1 - 0.2, z0, zr - 0.35)
    half = (y1 - y0) / 2 + over
    th = math.atan2(zr, (y1 - y0) / 2)
    slope = half / math.cos(th)
    ym = (y0 + y1) / 2
    for s in (-1, 1):
        for k in range(rows):
            along = slope * (k + 0.5) / rows
            row = slope / rows * 1.45
            y = ym + s * (half - along * math.cos(th))
            z = z0 - over * math.tan(th) + along * math.sin(th)
            nrm = 0.22 + 0.1 * (k % 2)
            c = (0, y + s * math.sin(th) * nrm, z + math.cos(th) * nrm)
            a.box("Roof" if (k + (s > 0)) % 3 else "RoofDark", (((x0 + x1) / 2) + c[0], c[1], c[2]),
                  (x1 - x0 + 2 * over - 0.15 * (k % 3), row, 0.5), rx=-s * th)
    a.box("RoofDark", ((x0 + x1) / 2, ym, z0 + zr + 0.25), (x1 - x0 + 2 * over + 0.4, 1.4, 0.8), rx=0)


def rotated(a, m, c, s, ang, rnd, taper=None):
    """Stone block for the ring: x radial, y depth, z tangential, wedge-shaped (wider outside), rotated by ang about Y."""
    b = a.bm(m)
    vs = bmesh.ops.create_cube(b, size=1.0)["verts"]
    for v in vs:
        v.co.z *= 1.2 if v.co.x > 0 else 0.8  # ring radii 18 / 11.5 around mid 14.75: neighbours meet without wedge gaps
    bmesh.ops.scale(b, vec=s, verts=vs)
    bmesh.ops.rotate(b, cent=(0, 0, 0), matrix=mathutils.Matrix.Rotation(-ang, 3, "Y"), verts=vs)
    bmesh.ops.translate(b, vec=c, verts=vs)
    return vs


def marks(a, k, am, mid, wid, arc, y, cz, rnd):
    """Carved mark from parallel strokes and dots only (never crossing strokes, no letters). Position (u radial, v tangential)."""
    kind = k % 3
    parts = []  # (u, v, size_u, size_v)
    if kind == 0:
        parts = [(0, 0, wid * 0.5, 0.28), (wid * 0.3, arc * 0.3, 0.4, 0.4), (wid * 0.3, -arc * 0.3, 0.4, 0.4)]
    elif kind == 1:
        parts = [(0, arc * 0.14, wid * 0.5, 0.26), (0, -arc * 0.14, wid * 0.5, 0.26), (-wid * 0.3, 0, 0.4, 0.4)]
    else:
        parts = [(0, -arc * 0.2, wid * 0.55, 0.26), (wid * 0.08, 0, wid * 0.35, 0.26), (-wid * 0.05, arc * 0.2, wid * 0.45, 0.26)]
    for u, v, su, sv in parts:
        r = mid + u
        t = am + v / mid
        rotated(a, "Rune", (r * math.cos(t), y, cz + r * math.sin(t)), (su, 0.3, sv), t, rnd)


def gate():
    a = Asset("WorldGate")
    R_out, R_in, depth, cz = 18.0, 11.5, 6.0, 21.0  # ring in the X-Z plane, facing +-Y
    rnd = random.Random(7)
    mid = (R_out + R_in) / 2
    key = 0.12  # half-angle of the keystone, radians
    w = [rnd.uniform(0.6, 1.5) for _ in range(18)]
    span = math.tau - 2 * key
    ang = math.pi / 2 + key
    broken = (4, 12)
    for i, wi in enumerate(w):
        da = span * wi / sum(w)
        am = ang + da / 2
        ang += da
        wid = R_out - R_in + rnd.uniform(-0.6, 0.5)
        arc = da * mid * 0.985
        d = depth + rnd.uniform(-0.6, 0.7)
        m = ("Stone", "StoneWorn", "StoneDark", "Stone", "StoneWorn")[(i * 3 + i // 4) % 5] if i % 7 else "StoneDark"
        radial = mid + (rnd.uniform(-0.3, 0.3) if i not in broken else (0.9 if i == 4 else -1.0))
        if i in broken:  # cracked and chipped: shorter, offset block
            wid *= 0.72
        yj = rnd.uniform(-0.3, 0.3)
        rotated(a, m, (radial * math.cos(am), yj, cz + radial * math.sin(am)), (wid, d, arc), am, rnd)
        if i % 3 == 0 and i not in broken:  # carved mark on both faces, 0.5 thick so it stands 0.1-0.2 proud of the face
            for sgn in (-1, 1):
                marks(a, i // 3, am, mid, wid, arc, yj + sgn * (d / 2 + 0.05), cz, rnd)
    # keystone: tall wedge, clearly larger than its neighbours, with a rune diamond
    a.box("StoneDark", (0, 0, cz + R_out - 0.8), (5.0, depth + 1.8, 6.4), taper=1.0)
    a.box("StoneWorn", (0, 0, cz + R_out + 2.6), (6.4, depth + 2.4, 1.2))
    for sgn in (-1, 1):  # two parallel strokes and a dot, no crossing strokes
        for dx in (-0.45, 0.45):
            a.box("Rune", (dx, sgn * (depth / 2 + 1.2), cz + R_out - 0.6), (0.3, 0.12, 2.2))
        a.box("Rune", (0, sgn * (depth / 2 + 1.2), cz + R_out + 0.7), (0.4, 0.12, 0.4))
    # rubble from the broken stones
    for k in range(4):
        t = rnd.uniform(0, math.tau)
        rr = rnd.uniform(12, 20)
        sz = rnd.uniform(0.9, 2.2)
        a.box(rnd.choice(["Stone", "StoneWorn", "StoneDark"]), (rr * math.cos(t) * 0.9, rr * math.sin(t) * 0.55, 2.7 + sz / 2 - 0.2),
              (sz * 1.3, sz, sz), rz=rnd.uniform(0, 3), rx=rnd.uniform(-0.3, 0.3))
    # plinths flanking the ring, then a three-tier dais with worn steps front and back
    for sx in (-1, 1):
        a.box("Stone", (sx * 14.5, 0, 2.0), (9, 9, 4.0), taper=0.9)
        a.box("StoneWorn", (sx * 14.5, 0, 4.5), (7, 7, 1.0))  # lighter top, was StoneDark and read black
    a.box("Stone", (0, 0, 2.6), (11, 8, 4.0), taper=0.88)  # foot the ring sits in
    a.cyl("StoneDark", (0, 0, 0.45), 27, 0.9, seg=20)
    a.cyl("StoneWorn", (0, 0, 1.35), 24, 0.9, seg=20)
    a.cyl("Stone", (0, 0, 2.25), 21, 0.9, seg=20)
    for sgn in (-1, 1):
        for i, (yy, top) in enumerate(((7.2, 3.1), (6.0, 3.5), (4.8, 3.9))):
            a.box("StoneWorn" if i % 2 else "Stone", (rnd.uniform(-0.3, 0.3), sgn * yy, top / 2 + 0.6), (10 - i, 1.15, top - 1.2 + 0.0))
    # moss only where surfaces meet, as irregular blobs of mixed size: tier steps, plinth feet, ring foot corners
    mr = random.Random(11)

    def blob(cx, cy, z, r, rot=0.0, n=7):
        b = a.bm("Moss")
        top, bot = [], []
        for i in range(n):
            t = rot + i / n * math.tau + mr.uniform(-0.2, 0.2)
            rr = r * mr.uniform(0.45, 1.0) * (1.0 if i % 2 else 0.7)
            x, y = cx + rr * math.cos(t) * 1.4, cy + rr * math.sin(t) * 0.8
            top.append(b.verts.new((x, y, z + 0.14)))
            bot.append(b.verts.new((x, y, z)))
        b.faces.new(top)
        b.faces.new(bot[::-1])
        for i in range(n):
            j = (i + 1) % n
            b.faces.new((bot[i], bot[j], top[j], top[i]))

    for rad, z, cnt in ((24.5, 0.9, 3), (21.5, 1.8, 2)):  # where water would sit: foot of each dais step, few and small
        for k in range(cnt):
            t = (k + mr.uniform(0.0, 0.8)) / cnt * math.tau
            blob(rad * math.cos(t), rad * math.sin(t), z, mr.choice((0.7, 1.0, 1.4)), rot=t)
    for sx in (-1, 1):  # plinth feet, on the inner tier next to the stone
        for sy in (-1, 1):
            blob(sx * 14.5 + sx * mr.uniform(-4.4, -3.0), sy * 4.9, 2.7, mr.choice((0.8, 1.2)))
            blob(sx * 14.5 + sx * 5.0, sy * mr.uniform(0, 3), 2.7, mr.choice((0.7, 1.1)))
    for sx in (-1, 1):  # ring foot corners
        blob(sx * 6.0, -4.8, 2.7, 1.0)
        blob(sx * 6.2, 4.8, 2.7, 0.8)
    # the rift surface: a separate mesh so the game can animate / recolour it
    b = a.bm("Rift")
    cone = bmesh.ops.create_cone(b, cap_ends=True, segments=28, radius1=R_in - 0.4, radius2=R_in - 0.4, depth=0.3)
    bmesh.ops.rotate(b, cent=(0, 0, 0), matrix=mathutils.Matrix.Rotation(math.pi / 2, 3, "X"), verts=cone["verts"])
    bmesh.ops.translate(b, vec=(0, 0, cz), verts=cone["verts"])
    a.finish()


def window(a, x, y, z, w, h, front=-1.0, shutters=True):
    """Recessed-looking window on the wall plane at y; front = -1 for the -Y face. Frame stands proud, glass sits flush."""
    f = front
    a.box("StoneDark", (x, y + f * 0.05, z), (w, 0.3, h))  # glass
    a.box("Timber", (x, y + f * 0.45, z + h / 2 + 0.2), (w + 1.4, 0.9, 0.5))  # lintel
    a.box("Stone", (x, y + f * 0.6, z - h / 2 - 0.25), (w + 1.6, 1.2, 0.5))  # sill
    for sx in (-1, 1):
        a.box("Timber", (x + sx * (w / 2 + 0.2), y + f * 0.4, z), (0.4, 0.8, h + 0.4))
    a.box("Timber", (x, y + f * 0.35, z), (0.25, 0.6, h))  # mullion
    a.box("Timber", (x, y + f * 0.35, z), (w, 0.6, 0.25))  # transom
    if shutters:
        for sx in (-1, 1):
            a.box("Wood", (x + sx * (w / 2 + 1.1), y + f * 0.25, z), (0.9, 0.35, h - 0.3), rz=sx * 0.04)


def tavern():
    a = Asset("Tavern")
    rnd = random.Random(11)
    W, D, H1, H2 = 30.0, 18.0, 9.0, 8.0  # x, y footprint; storey heights. Front (door) faces -Y.
    yf, yb = -D / 2, D / 2
    z1, z2 = 2.4, 2.4 + H1
    a.box("Stone", (0, 0, 1.2), (W + 1.6, D + 1.6, 2.4))  # stone base
    for x in range(-14, 15, 4):  # irregular base courses
        a.box("StoneWorn", (x + rnd.uniform(-0.5, 0.5), yf - 1.0, 0.6), (3.4, 0.7, 1.1))
    a.box("Moss", (-6, yf - 0.9, 2.45), (7, 1.4, 0.15))
    a.box("Plaster", (0, 0, z1 + H1 / 2), (W, D, H1))
    a.box("StoneWorn", (0, yf - 0.1, z1 + 1.0), (W + 0.3, 0.4, 2.0))  # splashback skirt
    a.box("Plaster", (-1.5, 0, z2 + H2 / 2), (W - 5, D - 1, H2))  # upper floor, set in; jettied front below
    a.box("Timber", (-1.5, yf - 0.2, z2 + 0.45), (W - 4.5, 1.6, 0.9))  # jetty beam, front proud 0.4
    for i in range(6):  # jetty joist ends
        a.box("Timber", (-12 + i * 4.4, yf - 1.2, z2 - 0.3), (0.5, 1.4, 0.6))
    for x in range(-14, 16, 5):  # ground-floor posts, proud 0.6
        a.box("Timber", (x, yf - 0.3, z1 + H1 / 2), (0.8, 0.9, H1))
        a.box("Timber", (x, yb + 0.3, z1 + H1 / 2), (0.8, 0.9, H1))
    a.box("Timber", (0, yf - 0.5, z1 + 3.6), (W, 1.1, 0.7))  # mid rail, proud of the posts
    a.box("Timber", (0, yf - 0.5, z2 - 0.4), (W, 1.1, 0.6))  # sill rail
    for x in range(-13, 12, 5):  # upper studs and diagonal braces
        a.box("Timber", (x, yf + 0.9, z2 + H2 / 2 + 0.5), (0.7, 0.8, H2 - 0.6))
        a.box("Timber", (x + 2.5, yf + 0.7, z2 + H2 / 2 + 0.5), (0.5, 0.6, 7.0), ry=0.55)
    a.box("Timber", (-1.5, yf + 0.7, z2 + H2 - 0.4), (W - 5, 1.0, 0.7))
    # roof: upper block gets the steep shingled gable; a low slab roof caps the lower storey ends
    shingle_roof(a, -1.5 - (W - 5) / 2, -1.5 + (W - 5) / 2, yf + 0.5, yb - 0.5, z2 + H2, 8.0, over=1.8)
    a.box("RoofDark", (0, 0, z2 + 0.15), (W + 1.8, D + 1.8, 0.5))
    # chimney with a flared cap and pots
    a.box("Stone", (8.5, 3.0, z2 + H2 + 7.0), (3.2, 3.2, 14.0))
    a.box("StoneWorn", (8.5, 3.0, z2 + H2 + 14.2), (4.2, 4.2, 0.8))
    for dx in (-0.8, 0.8):
        a.cyl("Stone", (8.5 + dx, 3.0, z2 + H2 + 15.2), 0.5, 1.4, seg=8)
    # door: stone surround, planked leaf set in, iron bands, step
    for sx in (-1, 1):
        a.box("Stone", (sx * 2.8, yf - 0.55, z1 + 3.4), (1.0, 1.3, 6.8))
    a.box("StoneDark", (0, yf - 0.55, z1 + 7.0), (7.6, 1.3, 1.2))
    for i in range(5):
        a.box("Wood", (-1.6 + i * 0.8, yf + 0.1 - (i % 2) * 0.06, z1 + 3.0), (0.78, 0.4, 6.0))
    for zz in (1.4, 4.4):
        a.box("Iron", (0, yf - 0.25, z1 + zz), (4.0, 0.15, 0.4))
    a.box("StoneWorn", (0, yf - 1.8, z1 + 0.2), (7.0, 2.2, 0.6))
    for x in (-10.0, -5.0, 5.5, 10.0):
        window(a, x, yf, z1 + 4.9, 2.8, 3.0)
    for x in (-10, -4, 2, 8):
        window(a, x - 1.5, yf + 0.5, z2 + 4.3, 2.6, 3.0, shutters=False)
    for x in (-6, 6):  # back-wall windows
        window(a, x, yb, z1 + 4.9, 2.6, 3.0, front=1.0, shutters=False)
    # hanging sign on an iron bracket with a brace and chains
    a.box("Iron", (-9.0, yf - 2.2, z2 - 1.2), (0.35, 4.4, 0.35))
    a.box("Iron", (-9.0, yf - 1.3, z2 - 2.6), (0.3, 3.4, 0.3), rx=0.75)
    for dy in (-1.0, -3.4):
        a.box("Iron", (-9.0, yf + dy - 0.4, z2 - 2.2), (0.15, 0.15, 1.9))
    a.box("Timber", (-9.0, yf - 2.9, z2 - 3.9), (0.7, 3.8, 2.7))
    a.box("Wood", (-9.0, yf - 2.9, z2 - 3.9), (0.9, 3.2, 2.1))
    a.box("Cloth", (-9.0, yf - 2.9, z2 - 3.9), (1.0, 1.6, 1.0))
    for sx in (-1, 1):  # barrels by the door
        a.cyl("Wood", (sx * 6.0, yf - 2.6, z1 + 1.6), 1.4, 3.2, seg=10, r2=1.15)
        a.cyl("Iron", (sx * 6.0, yf - 2.6, z1 + 1.6), 1.5, 0.25, seg=10)
    a.box("Wood", (11.5, yf - 1.8, z1 + 0.9), (2.0, 1.8, 1.8), rz=0.25)  # crate
    a.finish()


def stage():
    a = Asset("Stage")
    rnd = random.Random(5)
    W, D, H = 26.0, 14.0, 3.0  # facing -Y (towards the audience / gate)
    a.box("Stone", (0, 0, H / 2 - 0.3), (W, D, H - 0.6))  # plinth
    a.box("StoneWorn", (0, 0, 0.5), (W + 0.8, D + 0.8, 1.0))
    a.box("Timber", (0, -D / 2 - 0.05, H - 0.1), (W + 0.4, 0.8, 0.5))  # front edge trim, proud
    for i in range(11):  # floor planks, varied
        a.box("Wood" if i % 3 else "Timber", (0, -D / 2 + 0.7 + i * 1.18, H + 0.15 + (i % 2) * 0.04), (W - 1.0, 1.1, 0.3 + (i % 2) * 0.05))
    for i in range(3):  # worn front steps
        h = 2.2 - i * 0.7
        a.box("StoneWorn" if i % 2 else "Stone", (rnd.uniform(-0.3, 0.3), -D / 2 - 0.9 - i * 1.5, h / 2), (8.0 - i * 0.6, 1.4, h))
    a.box("Plaster", (0, D / 2 - 0.9, H + 5.5), (W - 4, 1.6, 11))  # back wall
    a.box("Timber", (0, D / 2 - 1.0, H + 11.4), (W - 2, 2.4, 1.2))
    a.box("StoneDark", (0, D / 2 - 1.95, H + 4.2), (7.0, 0.5, 8.4))  # backdrop arch panel
    a.box("StoneDark", (0, D / 2 - 1.95, H + 8.6), (5.0, 0.5, 1.2))
    a.box("Rune", (0, D / 2 - 2.3, H + 5.6), (1.2, 0.2, 3.0))
    for x in (-8, -4, 4, 8):  # wall studs, proud
        a.box("Timber", (x, D / 2 - 1.9, H + 5.0), (0.6, 0.5, 9.4))
    for sx in (-1, 1):
        for yy in (-D / 2 + 1.5, D / 2 - 1.5):
            px = sx * (W / 2 - 1.5)
            a.cyl("Timber", (px, yy, H + 6.0), 0.75, 12.0, seg=8)
            a.box("StoneWorn", (px, yy, H + 0.5), (2.0, 2.0, 1.0))  # base
            a.box("Timber", (px, yy, H + 12.3), (1.9, 1.9, 0.6))  # capital
    a.box("Timber", (0, -D / 2 + 1.5, H + 12.2), (W - 1, 0.9, 0.9))
    for sx in (-1, 1):  # brace brackets
        a.box("Timber", (sx * (W / 2 - 3.5), -D / 2 + 1.5, H + 11.0), (0.5, 0.5, 3.4), ry=sx * 0.8)
    shingle_roof(a, -W / 2, W / 2, -D / 2, D / 2, H + 12.6, 3.4, over=1.4, rows=6)
    for sx in (-1, 1):  # banners with hems
        a.box("Cloth", (sx * (W / 2 - 4.0), -D / 2 + 1.0, H + 8.3), (2.2, 0.2, 6.0))
        a.box("Timber", (sx * (W / 2 - 4.0), -D / 2 + 1.0, H + 11.4), (2.8, 0.3, 0.3))
        a.box("Iron", (sx * (W / 2 - 4.0), -D / 2 + 1.0, H + 5.2), (2.4, 0.3, 0.3))
    a.box("Wood", (W / 2 - 3.0, -D / 2 + 3.5, H + 0.9), (1.8, 1.8, 1.5), rz=0.3)  # props: crate and barrel
    a.cyl("Wood", (-W / 2 + 3.0, -D / 2 + 3.5, H + 1.0), 1.1, 2.0, seg=10, r2=0.95)
    a.finish()


def stall():
    """Market stall, one mesh set placed 5 times. Faces -Y, front awning edge at y -4.9, ground z 0, bbox about 14 x 10 x 10.6."""
    a = Asset("Stall")
    rnd = random.Random(11)
    a.box("Wood", (0, -1.4, 1.6), (11.0, 2.8, 3.2))  # counter body
    a.box("Timber", (0, -1.4, 3.35), (11.8, 3.4, 0.4))  # counter top
    for i in range(11):  # front planks, proud and uneven
        a.box("Wood" if i % 3 else "Timber", (-5.0 + i * 1.0, -2.95, 1.55 + rnd.uniform(-0.05, 0.05)), (0.95, 0.25, 3.0 + rnd.uniform(-0.15, 0.1)))
    a.box("Timber", (0, -3.05, 0.35), (11.4, 0.4, 0.5))  # foot rail
    a.box("Wood", (0, 3.45, 3.0), (11.2, 0.3, 6.0))  # back board
    for x in (-3.7, 0, 3.7):
        a.box("Timber", (x, 3.25, 3.0), (0.45, 0.2, 6.0))
    for x in (-1.9, 1.9):
        a.box("Timber", (x, 3.2, 3.6), (3.4, 0.5, 0.3))  # shelf
    for sx in (-1, 1):
        a.cyl("Timber", (sx * 5.8, -3.6, 4.1), 0.38, 8.2, seg=8)  # front posts
        a.cyl("Timber", (sx * 5.8, 3.5, 5.1), 0.42, 10.2, seg=8)  # back posts
        a.box("Timber", (sx * 5.8, -3.6, 0.25), (1.0, 1.0, 0.5))
        a.box("Timber", (sx * 5.8, 3.5, 0.25), (1.1, 1.1, 0.5))
        a.box("Timber", (sx * 5.0, 0.0, 6.5), (0.3, 7.6, 0.3), rx=0.24)  # side rafter
    a.box("Timber", (0, -3.6, 8.2), (12.8, 0.45, 0.45))  # front beam
    a.box("Timber", (0, 3.5, 10.2), (12.8, 0.45, 0.45))  # back beam
    ang = math.atan2(2.0, 7.1)
    n = 9
    for i in range(n):  # striped awning: alternating cloth strips on the slope
        x = -6.4 + (i + 0.5) * 12.8 / n
        m = "Cloth" if i % 2 == 0 else "ClothWhite"
        a.box(m, (x, -0.1, 9.25 + 0.06), (12.8 / n + 0.02, 8.1, 0.18), rx=ang)
        a.box(m, (x, -4.35, 7.7 - 0.1 * (i % 2)), (12.8 / n + 0.02, 0.14, 1.0 - 0.15 * (i % 2)))  # valance
    for x in (-3.4, 0.2, 3.6):  # goods: crates, sacks, produce basket
        pass
    a.box("Wood", (-3.6, -1.6, 4.35), (1.7, 1.7, 1.7), rz=0.2)
    a.box("Wood", (-3.4, -1.9, 5.95), (1.3, 1.3, 1.3), rz=-0.3)
    a.cyl("Sack", (0.2, -1.6, 4.1), 0.85, 1.4, seg=8, r2=0.6)
    a.cyl("Sack", (1.5, -1.3, 4.0), 0.75, 1.2, seg=8, r2=0.55)
    a.cyl("Wood", (3.7, -1.5, 3.8), 1.2, 0.6, seg=10, r2=1.4)  # basket
    a.cyl("Produce", (3.7, -1.5, 4.25), 1.15, 0.45, seg=8, r2=0.7)
    a.cyl("Wood", (7.3, -1.0, 1.1), 1.0, 2.2, seg=10, r2=0.9)  # barrel beside
    a.cyl("Wood", (-7.0, -0.5, 0.75), 0.8, 1.5, seg=10, r2=0.7)
    a.box("Iron", (5.8, -4.1, 6.3), (0.15, 0.15, 0.5))  # lantern hook and lantern
    a.box("Iron", (5.8, -4.5, 5.6), (0.6, 0.6, 0.9))
    a.finish()


def stall2():
    """Market stall rebuilt on the layout of the part-built Stall5 (Plaza.MarketStalls). Front (counter, goods) faces -Y, ground z 0.
    Stall5 pivot space (X, Y, Z) maps to (-X, Z, Y + 6): in Studio place it at Stall5's pivot turned 180 degrees about Y."""
    a = Asset("Stall2")

    def tube(m, p0, p1, r, seg=12, r2=None):
        p0, p1 = mathutils.Vector(p0), mathutils.Vector(p1)
        d = p1 - p0
        b = a.bm(m)
        vs = bmesh.ops.create_cone(b, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)["verts"]
        bmesh.ops.rotate(b, cent=(0, 0, 0), matrix=mathutils.Vector((0, 0, 1)).rotation_difference(d).to_matrix(), verts=vs)
        bmesh.ops.translate(b, vec=(p0 + p1) / 2, verts=vs)

    def ball(m, c, r, u=6, v=3):  # r: radius or (rx, ry, rz)
        b = a.bm(m)
        vs = bmesh.ops.create_uvsphere(b, u_segments=u, v_segments=v, radius=1.0)["verts"]
        bmesh.ops.scale(b, vec=r if isinstance(r, tuple) else (r, r, r), verts=vs)
        bmesh.ops.translate(b, vec=c, verts=vs)

    rnd = random.Random(7)

    def lathe(m, c, rings, seg=6, twist=0.0, wob=0.0):
        """Closed solid of revolution about z through c: rings (dz, r) bottom to top; r 0 is a pole, otherwise an n-gon cap closes the end."""
        b = a.bm(m)
        loops = []
        for k, (dz, r) in enumerate(rings):
            if r == 0:
                loops.append([b.verts.new((c[0], c[1], c[2] + dz))] * seg)
                continue
            loops.append([b.verts.new((c[0] + r * (1 + wob * rnd.uniform(-1, 1)) * math.cos(t),
                                       c[1] + r * (1 + wob * rnd.uniform(-1, 1)) * math.sin(t), c[2] + dz))
                          for t in (2 * math.pi * j / seg + k * twist for j in range(seg))])
        for l0, l1 in zip(loops, loops[1:]):
            for j in range(seg):
                b.faces.new(list(dict.fromkeys((l0[j], l0[(j + 1) % seg], l1[(j + 1) % seg], l1[j]))))  # a pole makes a triangle
        for lp in (loops[0], loops[-1]):
            if lp[0] is not lp[1]:
                b.faces.new(lp)

    def bevbox(m, c, s, off):
        """Box with its four top edges chamfered by off."""
        b = a.bm(m)
        vs = bmesh.ops.create_cube(b, size=1.0)["verts"]
        bmesh.ops.scale(b, vec=s, verts=vs)
        bmesh.ops.translate(b, vec=c, verts=vs)
        es = list({e for v in vs for e in v.link_edges if all(u.co.z > c[2] for u in e.verts)})
        bmesh.ops.bevel(b, geom=es, offset=off, offset_type="OFFSET", segments=1, affect="EDGES")

    def scallop(m, x, y, ztop, rx, rz, t, n=3):
        """Valance tongue: half-ellipse (rx wide, rz deep) hanging from ztop, t thick along y."""
        b = a.bm(m)
        pts = [(x + rx * math.cos(math.pi * j / n), ztop - rz * math.sin(math.pi * j / n)) for j in range(n + 1)]
        f = [b.verts.new((px, y - t / 2, pz)) for px, pz in pts]
        k = [b.verts.new((px, y + t / 2, pz)) for px, pz in pts]
        b.faces.new(f)
        b.faces.new(k[::-1])
        for j in range(n + 1):
            b.faces.new((f[j], k[j], k[(j + 1) % (n + 1)], f[(j + 1) % (n + 1)]))

    # counter, 0.5 lower than Stall5 (top 3.5) so the goods stand proud; planks with seams over a dark core
    a.box("Timber", (0, 0, 1.585), (11.9, 6.8, 3.07))
    for i in range(15):
        a.box("Wood", (5.88 - 0.84 * i, -3.55 - rnd.choice((-0.03, 0.0, 0.03)), 1.56), (0.77, 0.4, 3.12))
    for i in range(3):
        a.box("Wood", (-4.2 + 4.2 * i, 3.55, 1.56), (4.13, 0.4, 3.12))
    for k in range(5):
        for sx in (-1, 1):
            a.box("Wood", (sx * 6.1, -2.984 + 1.492 * k, 1.56), (0.4, 1.42, 3.12))
    a.box("Wood", (0, 0, 0.3), (12.81, 7.71, 0.6), taper=0.985)
    bevbox("WoodLight", (0, 0, 3.3), (13.6, 8.5, 0.4), 0.08)
    for sx in (-1, 1):  # log posts, bases, turned knobs, braces
        for sy in (-1, 1):
            x, y = sx * 6.6, sy * 4.05
            tube("WoodLight", (x, y, 0), (x, y, 9.5), 0.3, seg=8, r2=0.26)
            a.box("Wood", (x, y, 0.394), (0.75, 0.75, 0.787), taper=0.82)
            lathe("WoodLight", (x, y, 9.5), ((-0.36, 0), (-0.14, 0.36), (0.14, 0.36), (0.36, 0)))
            tube("WoodLight", (x, y, 7.7), (x - sx * 1.5, y, 9.2), 0.18, seg=4)
            tube("WoodLight", (x, y, 7.7), (x, y - sy * 1.5, 9.2), 0.18, seg=4)
    for s in (-1, 1):  # beams, ends buried in the posts
        tube("WoodLight", (-6.55, s * 4.05, 9.2), (6.55, s * 4.05, 9.2), 0.24, seg=6)
        tube("WoodLight", (s * 6.6, -4.0, 9.2), (s * 6.6, 4.0, 9.2), 0.24, seg=6)
    # awning: red sheet per slope with white stripes standing proud on both faces, rolled hem, scalloped valance
    th = math.atan2(2.5, 5.252)  # eave z 9.568 at y -+5.283, ridge z 12.068
    for sy in (-1, 1):
        a.box("Cloth", (0, sy * 2.657, 10.818), (14.8, 5.8, 0.15), rx=-sy * th)
        tube("Cloth", (-7.4, sy * 5.14, 9.57), (7.4, sy * 5.14, 9.57), 0.24, seg=6)
        for i in range(13):
            x = -6.831 + 1.138 * i
            if i % 2:
                a.box("ClothWhite", (x, sy * 2.657, 10.818), (1.138, 5.78, 0.19), rx=-sy * th)
            scallop("Cloth" if i % 2 == 0 else "ClothWhite", x, sy * 5.14, 9.62, 0.569, 0.69, 0.12)
    tube("Cloth", (-7.4, 0, 12.075), (7.4, 0, 12.075), 0.225, seg=6)

    def crate(cx, cy, w, d, z0, h):  # light boards recessed between dark corner posts, filled to just under the rim
        a.box("WoodLight", (cx, cy, z0 + (h - 0.1) / 2), (w - 0.24, d - 0.24, h - 0.1))
        for sx in (-1, 1):
            for sy in (-1, 1):
                a.box("Wood", (cx + sx * (w / 2 - 0.1), cy + sy * (d / 2 - 0.1), z0 + h / 2), (0.2, 0.2, h))

    crate(-4.8, -0.5, 1.8, 1.6, 3.5, 1.2)
    crate(-2.8, -0.2, 1.8, 1.6, 3.5, 1.2)
    crate(3.8, -0.5, 2.0, 1.8, 3.5, 1.0)
    crate(-4.3, -4.75, 2.2, 1.8, 0.0, 1.5)
    apple = ((-0.2, 0), (-0.08, 0.22), (0.1, 0.22), (0.2, 0))
    turnip = ((-0.32, 0), (-0.1, 0.3), (0.12, 0.28), (0.26, 0))
    ball("Produce", (-4.8, -0.5, 4.6), (0.72, 0.62, 0.32))  # apple heap above the rim (4.7)
    lathe("Produce", (-5.15, -0.75, 4.86), apple)
    lathe("Produce", (-4.45, -0.3, 4.9), apple)
    ball("ClothWhite", (-2.8, -0.2, 4.6), (0.72, 0.62, 0.3))  # turnips
    lathe("ClothWhite", (-2.55, -0.45, 4.9), turnip)
    ball("SackDark", (4.0, -0.6, 4.3), (0.44, 0.36, 0.34))  # Stall5's two potatoes
    ball("SackDark", (3.6, -0.4, 4.4), (0.48, 0.4, 0.38))
    lathe("ClothWhite", (-4.3, -4.75, 1.4), tuple((dz * 1.3, r * 1.3) for dz, r in turnip))  # Stall5's ground-crate turnip
    for (m, x, y, z0, r) in (("Sack", 1.8, -0.2, 3.5, 0.804), ("Sack", 4.8, -4.95, 0.0, 1.005), ("SackDark", 2.8, -4.55, 0.0, 0.9045)):
        zc = z0 + 0.97 * r  # flat-bottomed sack, waist, tied neck, flared top
        lathe(m, (x, y, zc), tuple((dz * r, k * r) for dz, k in ((-0.97, 0.6), (-0.25, 1.0), (0.45, 0.8), (0.68, 0.3), (0.85, 0.5), (1.45, 0))),
              twist=0.25, wob=0.06)
        lathe("Wood", (x, y, zc + 0.68 * r), ((-0.09, 0.36 * r), (0.09, 0.36 * r)), seg=4)
    a.finish()


ONLY = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
for f in (gate, tavern, stage, stall, stall2):
    if not ONLY or f.__name__ in ONLY:
        f()
