"""Temple overgrowth (Mortalis #90): roots and vines as a separate mesh, same origin as the temple (build.py, 1 unit = 1 stud).
Bezier curves with bevel depth and a taper curve, conformed to the temple surface (nearest surface point + small offset, the
Shrinkwrap operation done on the sampled centre line, because curve objects cannot take a Shrinkwrap modifier), then meshed,
adaptively dissolved to the triangle budget and joined with vine leaf cards (alpha texture).
blender -b --python art/mortalis/temple_v3/overgrowth.py -> temple_overgrowth.blend/.fbx/_color.png, renders/*.png
Needs temple_v3.blend from build.py. North = +Y (the stairs face -Y)."""
import bpy, bmesh, math, os, random
import numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree

OUT = os.path.dirname(os.path.abspath(__file__))
random.seed(5)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

with bpy.data.libraries.load(os.path.join(OUT, "temple_v3.blend")) as (src, dst):
    dst.objects = ["temple"]
temple = dst.objects[0]
sc.collection.objects.link(temple)
bpy.context.view_layer.update()
bvh = BVHTree.FromObject(temple, bpy.context.evaluated_depsgraph_get())

GROUND_Z = 0.3  # the temple sits 0.3 into the plateau, so the soil surface is z = 0.3
ANGLE = float(os.environ.get("ANGLE", "12"))  # adaptive dissolve limit, degrees
MAX_TRIS = 2500


def dense(pts, step):
    out = [pts[0].copy()]
    for a, b in zip(pts, pts[1:]):
        n = max(1, int((b - a).length / step))
        for i in range(1, n + 1):
            out.append(a.lerp(b, i / n))
    return out


def smooth_pts(p, passes, free):
    for _ in range(passes):
        q = [p[0]] + [(p[i - 1] + 2 * p[i] + p[i + 1]) / 4 for i in range(1, len(p) - 1)] + [p[-1]]
        p = [x if not free(x) else o for x, o in zip(q, p)]
    return p


def hug(path, off_of, free):
    """snap each sample to the nearest temple surface point, pushed out along the normal by off_of(t)"""
    n = len(path)
    out = []
    for i, p in enumerate(path):
        if free(p):
            out.append(p.copy())
            continue
        loc, nor, _, _ = bvh.find_nearest(p)
        out.append(loc + nor * off_of(i / max(1, n - 1)))
    return out


def conform(design, step, off_of, free, meander=0.0):
    p = dense(design, step)
    if meander:  # sideways wander along the length, zero at both ends
        n = len(p)
        ph = random.uniform(0, 6.28)
        for i, q in enumerate(p):
            q.x += meander * math.sin(i * step * 0.55 + ph) * math.sin(math.pi * i / (n - 1))
    p = hug(p, off_of, free)
    p = smooth_pts(p, 3, free)
    return hug(p, off_of, free)


def push_out(path, off_of, free):
    """Shrinkwrap 'outside' style: only move a sample that is closer to the surface than the offset (or inside it)"""
    n = len(path)
    out = []
    for i, p in enumerate(path):
        if free(p):
            out.append(p)
            continue
        loc, nor, _, _ = bvh.find_nearest(p)
        off = off_of(i / max(1, n - 1))
        out.append(loc + nor * off if (p - loc).dot(nor) < off else p)
    return out


def drape(design, step, off_of, free, meander):
    """a root hangs in a smooth arc: wander, smooth hard so it bridges concave corners, then keep it out of the stone"""
    p = dense(design, step)
    n = len(p)
    ph = random.uniform(0, 6.28)
    for i, q in enumerate(p):
        q.x += meander * math.sin(i * step * 0.5 + ph) * math.sin(math.pi * i / (n - 1))
    p = push_out(smooth_pts(p, 6, free), off_of, free)
    p = push_out(smooth_pts(p, 4, free), off_of, free)
    return p


def controls(p, spacing):
    out = [p[0]]
    acc = 0.0
    for a, b in zip(p, p[1:]):
        acc += (b - a).length
        if acc >= spacing:
            out.append(b)
            acc = 0.0
    if out[-1] != p[-1]:
        out.append(p[-1])
    return out


def tube(ctrl, radius, t0, t1, bres, ures):
    cu = bpy.data.curves.new("c", "CURVE")
    cu.dimensions = "3D"
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(ctrl) - 1)
    for bp, p in zip(sp.bezier_points, ctrl):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    cu.bevel_depth = radius
    cu.bevel_resolution = bres
    cu.resolution_u = ures
    cu.use_fill_caps = True
    tc = bpy.data.curves.new("t", "CURVE")
    ts = tc.splines.new("POLY")
    ts.points.add(1)
    ts.points[0].co = (0, t0, 0, 1)
    ts.points[1].co = (1, t1, 0, 1)
    tobj = bpy.data.objects.new("t", tc)
    sc.collection.objects.link(tobj)
    cu.taper_object = tobj
    cu.taper_radius_mode = "MULTIPLY"
    o = bpy.data.objects.new("c", cu)
    sc.collection.objects.link(o)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    bpy.data.objects.remove(tobj)
    return me


# atlas regions (bottom-left origin): A roots, bottom-left; B vines, bottom-right; C leaf cards, top half
def uv_root(p):
    return (0.03 + 0.44 * min(1, max(0, (p.z + 1) / 14)), 0.03 + 0.44 * min(1, max(0, (p.x + 25) / 50)))


def uv_vine(p):
    u, v = uv_root(p)
    return (u + 0.5, v)


def finish(me, uvfn):
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(ANGLE), use_dissolve_boundaries=False, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    lay = bm.loops.layers.uv.new("UV")
    for f in bm.faces:
        f.smooth = True
        for l in f.loops:
            l[lay].uv = uvfn(l.vert.co)
    out = bpy.data.meshes.new("part")
    bm.to_mesh(out)
    bm.free()
    return out


# ---------------------------------------------------------------- roots
def below_plinth(p):  # beyond the plinth edge: the soil, no temple surface to hug
    return p.y > 21.4 and p.z < 1.3


def root_design(x, start):
    if start == "t2":  # starts on the middle ledge, over its lip, drapes to the lower ledge
        d = [V((x, 10.8, 11.1)), V((x, 13.9, 11.3)), V((x + 0.6, 14.9, 9.6)), V((x + 0.9, 15.3, 7.6)), V((x + 1.2, 16.4, 6.6))]
    else:  # starts on the lower ledge
        d = [V((x, 15.6, 6.5))]
        x -= 0.4
    d += [V((x + 1.6, 18.9, 6.3)), V((x + 1.9, 20.0, 4.4)), V((x + 2.0, 20.5, 2.2)), V((x + 2.1, 21.7, 1.0)), V((x + 2.5, 23.0, 0.1)),
          V((x + 3.0, 24.4, -0.9))]
    return d[::-1]  # ground end first, so the taper starts thick in the soil and thins toward the ledge


ROOTS = [(-9.5, "t2", 0.95, 1.5), (-1.5, "t2", 1.1, 1.9), (6.5, "t2", 0.8, 1.2), (-15.0, "t1", 0.7, 1.4), (12.5, "t1", 0.9, 1.7),
         (2.5, "t1", 0.5, 1.6)]  # (x, start ledge, radius, sideways wander)
parts = []
for x, start, root_r, wander in ROOTS:
    path = drape(root_design(x, start), 0.35, lambda t: 0.45 * root_r * (1.0 - 0.75 * t), below_plinth, wander)
    path[0].z = min(path[0].z, -0.9)  # the thick end is buried well below the soil (soil surface is z 0.3)
    ctrl = controls(path, 3.2)
    parts.append(finish(tube(ctrl, root_r, 1.0, 0.2, 1, 12), uv_root))
    print("root", x, start, "len", round(sum((b - a).length for a, b in zip(path, path[1:])), 1), "ground end z", round(path[0].z, 2))

# ---------------------------------------------------------------- vines + leaf cards
LIPS = [  # (axis, fixed coord, along coord, z, length): hang from the cornice lips
    ("n", 13.8, -11, 10, 5.0), ("n", 13.8, -4, 10, 6.5), ("n", 13.8, 1, 10, 4.0), ("n", 13.8, 8, 10, 5.5),
    ("n", 9.3, -6, 14, 3.5), ("n", 9.3, 5, 14, 4.5), ("n", 18.8, -14, 5, 4.0), ("n", 18.8, 3, 5, 4.5), ("n", 18.8, 13, 5, 3.5),
    ("e", 13.8, 4, 10, 5.0), ("e", 9.3, -3, 14, 3.5), ("w", 13.8, 6, 10, 4.5), ("w", 9.3, 2, 14, 3.0),
]
vine_r = 0.1
cards = []  # (position, normal, up) for each leaf card


def lip_point(kind, fixed, along, z, dy, dz):
    if kind == "n":
        return V((along, fixed + dy, z + dz))
    if kind == "e":
        return V((fixed + dy, along, z + dz))
    return V((-(fixed + dy), along, z + dz))


vine_parts = []
for kind, fixed, along, z, length in LIPS:
    design = [lip_point(kind, fixed, along, z, -0.4, 0.25), lip_point(kind, fixed, along, z, 0.12, 0.0)]
    n = int(length / 0.8)
    sway = random.uniform(-0.5, 0.5)
    for i in range(1, n + 1):
        q = lip_point(kind, fixed, along + sway * math.sin(i * 0.9), z, 0.2, -i * 0.8)
        design.append(q)
    path = conform(design, 0.3, lambda t: 0.16, lambda p: False)
    vine_parts.append(finish(tube(controls(path, 1.6), vine_r, 1.0, 0.5, 0, 12), uv_vine))
    for t in (0.4, 0.62, 0.84):
        i = int(t * (len(path) - 1))
        loc, nor, _, _ = bvh.find_nearest(path[i])
        cards.append((path[i] + nor * 0.3, nor, random.uniform(0, 6.28)))
    print("vine", kind, fixed, along, "pts", len(path))

# leaf cards: one quad each (a cluster of three leaves drawn in the atlas), facing out from the wall
cb = bmesh.new()
cl = cb.loops.layers.uv.new("UV")
for pos, nor, rot in cards:
    ref = V((0, 0, 1)) if abs(nor.z) < 0.9 else V((1, 0, 0))
    a = nor.cross(ref).normalized()
    b = nor.cross(a).normalized()
    ca, sa = math.cos(rot), math.sin(rot)
    ax = (a * ca + b * sa) * 0.95  # half width 0.8 (card 1.6 x 0.8: the atlas region is 2:1)
    ay = (b * ca - a * sa) * 0.475
    vs = [cb.verts.new(pos + sx * ax + sy * ay) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f = cb.faces.new(vs)
    for l, uv in zip(f.loops, ((0.02, 0.52), (0.98, 0.52), (0.98, 0.98), (0.02, 0.98))):
        l[cl].uv = uv
bmesh.ops.triangulate(cb, faces=cb.faces[:])
card_me = bpy.data.meshes.new("cards")
cb.to_mesh(card_me)
cb.free()

# ---------------------------------------------------------------- join
fb = bmesh.new()
for me in parts + vine_parts + [card_me]:
    fb.from_mesh(me)
me = bpy.data.meshes.new("TempleOvergrowth")
fb.to_mesh(me)
fb.free()
obj = bpy.data.objects.new("TempleOvergrowth", me)
sc.collection.objects.link(obj)
tris = len(me.polygons)
print("TRIS roots", sum(len(m.polygons) for m in parts), "vines", sum(len(m.polygons) for m in vine_parts), "cards", len(card_me.polygons), "total", tris,
      "budget", MAX_TRIS)

# ---------------------------------------------------------------- atlas 256 px: A roots, B vines, C leaf cluster with alpha
S = 256
rng = np.random.default_rng(3)
img_a = np.zeros((S, S, 4), dtype=np.float32)
yy, xx = np.mgrid[0:S, 0:S]


def noise2(scale):
    g = rng.random((S // scale + 2, S // scale + 2))
    gy, gx = yy / scale, xx / scale
    iy, ix = gy.astype(int), gx.astype(int)
    fy, fx = gy - iy, gx - ix
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    return (g[iy, ix] * (1 - fx) + g[iy, ix + 1] * fx) * (1 - fy) + (g[iy + 1, ix] * (1 - fx) + g[iy + 1, ix + 1] * fx) * fy


n1, n2 = noise2(8), noise2(3)
streak = noise2(32)
img_a[..., :3] = 0.0
# A roots: dark brown with lighter ridges; B vines: dull green
rootc = np.stack([0.12 + 0.08 * n1 + 0.03 * n2, 0.095 + 0.06 * n1 + 0.025 * n2, 0.07 + 0.04 * n1], -1)
vinec = np.stack([0.10 + 0.05 * n1, 0.17 + 0.09 * n1 + 0.03 * n2, 0.055 + 0.03 * n1], -1)
img_a[:128, :128, :3] = rootc[:128, :128]
img_a[:128, 128:, :3] = vinec[:128, 128:]
img_a[:128, :, 3] = 1.0
# C: three leaves fanning from the left-middle of the region, alpha cut-out (rgb stays green outside so mips do not fringe dark)
img_a[128:, :, :3] = np.stack([0.10 + 0.05 * n1, 0.19 + 0.08 * n1, 0.06 + 0.03 * n1], -1)[128:]
img_a[128:, :, 3] = 0.0
cx, cy = 14.0, 192.0  # leaf attachment point, in pixels
for ang, ln, wd in ((-0.55, 120, 24), (0.0, 140, 28), (0.55, 118, 24)):
    ca, sa = math.cos(ang), math.sin(ang)
    dx, dy = xx - cx, yy - cy
    s = dx * ca + dy * sa  # along the leaf
    p = -dx * sa + dy * ca  # across
    t = np.clip(s / ln, 0, 1)
    halfw = wd * np.sin(np.pi * t) ** 0.8 * (1 - 0.15 * t)
    inside = (s > 0) & (s < ln) & (np.abs(p) < halfw) & (yy >= 128)
    mid = inside & (np.abs(p) < 1.6)
    col = np.stack([0.11 + 0.05 * n2, 0.21 + 0.07 * n2, 0.06 + 0.02 * n2], -1)
    col[mid] += np.array([0.05, 0.07, 0.02])
    img_a[inside, :3] = col[inside]
    img_a[inside, 3] = 1.0
img = bpy.data.images.new("overgrowth", S, S, alpha=True)
img.pixels = img_a.ravel().tolist()
img.filepath_raw = os.path.join(OUT, "temple_overgrowth_color.png")
img.file_format = "PNG"
img.save()
img.pack()

m = bpy.data.materials.new("overgrowth")
m.use_nodes = True
nt = m.node_tree
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = img
tex.interpolation = "Linear"
pb = nt.nodes["Principled BSDF"]
nt.links.new(tex.outputs["Color"], pb.inputs["Base Color"])
nt.links.new(tex.outputs["Alpha"], pb.inputs["Alpha"])
pb.inputs["Roughness"].default_value = 0.95
try:
    m.surface_render_method = "DITHERED"
except Exception:
    pass
obj.data.materials.append(m)

col_ = bpy.data.collections.new("Export")
sc.collection.children.link(col_)
col_.objects.link(obj)
sc.collection.objects.unlink(obj)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "temple_overgrowth.blend"))
bpy.ops.object.select_all(action="DESELECT")
obj.select_set(True)
bpy.context.view_layer.objects.active = obj
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "temple_overgrowth.fbx"), use_selection=True, path_mode="COPY", embed_textures=True,
                         apply_scale_options="FBX_SCALE_ALL", add_leaf_bones=False, bake_anim=False)

# ---------------------------------------------------------------- turntable renders (temple + overgrowth)
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        pass
sc.render.resolution_x, sc.render.resolution_y = 900, 600
w = bpy.data.worlds.new("w")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.75, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
sc.world = w
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(55), 0, math.radians(35))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 38
sc.collection.objects.link(cam)
sc.camera = cam
tgt = bpy.data.objects.new("tgt", None)
tgt.location = (0, 6, 7)
sc.collection.objects.link(tgt)
con = cam.constraints.new("TRACK_TO")
con.target, con.track_axis, con.up_axis = tgt, "TRACK_NEGATIVE_Z", "UP_Y"
VIEWS = {"high": (6, 52, 44), "north": (0, 95, 20), "north_east": (68, 68, 22), "east": (95, 0, 20), "north_close": (4, 48, 8), "north_west": (-68, 68, 22)}
for name, loc in VIEWS.items():
    cam.location = loc
    sc.render.filepath = os.path.join(OUT, "renders", f"og_{name}.png")
    bpy.ops.render.render(write_still=True)
print("done")
