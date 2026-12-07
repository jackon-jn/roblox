"""Check the open .blend against a budget class. Read-only; never saves.
blender -b <file.blend> --python asset_check.py -- --class fighter [--json out.json]
UV density/stretch: run .claude/skills/roblox-blender-modelling/scripts/uv_metrics.py separately (needs --blend --objects
--texture-size --meters-per-unit --target-density --density-tolerance --max-stretch --out)."""
import bpy, bmesh, sys, os, json, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from budgets import BUDGETS

ap = argparse.ArgumentParser()
ap.add_argument("--class", dest="cls", required=True, choices=list(BUDGETS))
ap.add_argument("--json")
a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
B = BUDGETS[a.cls]
res, fails = [], 0
def chk(ok, msg):
    global fails
    fails += not ok
    res.append(("PASS" if ok else "FAIL", msg)); print(res[-1][0], msg)

# Check what ships: the "Export" collection if the file has one, else every mesh; stage objects never count.
_exp = bpy.data.collections.get("Export")
_pool = _exp.all_objects if _exp else bpy.data.objects
meshes = sorted((o for o in _pool if o.type == 'MESH' and o.name not in ("Floor", "Ground", "Stage")), key=lambda o: o.name)
rigs = [o for o in bpy.data.objects if o.type == 'ARMATURE']
info = {"class": a.cls, "file": bpy.data.filepath, "meshes": {}, "armatures": {}}
total = 0
zs, pts = [], []
for o in meshes:
    me = o.data
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    total += tris
    bm = bmesh.new(); bm.from_mesh(me)
    nonman = sum(1 for e in bm.edges if not e.is_manifold)
    loose = sum(1 for v in bm.verts if not v.link_edges)
    uv_out = 0
    if me.uv_layers.active:
        uv = me.uv_layers.active.data
        uv_out = sum(1 for l in uv if not (-1e-4 <= l.uv.x <= 1 + 1e-4 and -1e-4 <= l.uv.y <= 1 + 1e-4))
    bm.free()
    infl = max((sum(1 for g in v.groups if g.weight > 0) for v in me.vertices), default=0)
    sc_bad = any(abs(s - 1) > 1e-4 for s in o.scale) or any(abs(r) > 1e-4 for r in o.rotation_euler)
    w = [o.matrix_world @ v.co for v in me.vertices]
    zs += [p.z for p in w]; pts += w
    d = dict(tris=tris, verts=len(me.vertices), non_manifold_edges=nonman, loose_verts=loose, unapplied_scale_rot=sc_bad,
             uv_layers=len(me.uv_layers), uv_outside_0_1=uv_out, materials=len(me.materials), max_influences=infl)
    info["meshes"][o.name] = d
    n = o.name
    chk(tris <= B["max_tris_per_mesh"], f"{n}: {tris} tris (max {B['max_tris_per_mesh']})")
    chk(infl <= B["max_influences"], f"{n}: max influences {infl} (max {B['max_influences']})")
    chk(nonman == 0, f"{n}: non-manifold edges {nonman}")
    chk(loose == 0, f"{n}: loose verts {loose}")
    chk(not sc_bad, f"{n}: object scale/rotation applied")
    chk(len(me.uv_layers) <= 1, f"{n}: UV layers {len(me.uv_layers)} (max 1)")
    chk(uv_out == 0, f"{n}: UV loops outside 0..1: {uv_out}")
    print(f"INFO {n}: verts {len(me.vertices)}, materials {len(me.materials)}")
chk(total <= B["max_tris_total"], f"total {total} tris (max {B['max_tris_total']})")
info["total_tris"] = total

nb = sum(len(r.data.bones) for r in rigs)
chk(nb <= B["max_bones"], f"bones {nb} (max {B['max_bones']})")
for r in rigs:
    bones = r.data.bones
    root = next((b for b in bones if b.parent is None), None)
    at0 = root is not None and (r.matrix_world @ root.head_local).length < 1e-3
    scale_ok = all(abs(s - 1) < 1e-4 for s in r.scale)
    rw = any(g.weight > 0 for o in meshes if root and root.name in o.vertex_groups
             for v in o.data.vertices for g in v.groups if o.vertex_groups[g.group].name == root.name)
    info["armatures"][r.name] = dict(bones=len(bones), root=root and root.name, root_at_origin=at0, root_weighted=rw)
    chk(at0, f"{r.name}: root bone '{root and root.name}' at origin")
    chk(not rw, f"{r.name}: root bone unweighted")
    chk(scale_ok, f"{r.name}: armature scale 1")

if pts:
    lo, hi = min(zs), max(zs)
    h = hi - lo
    info.update(height=h, min_z=lo)
    chk(abs(lo) <= 0.05, f"feet on z=0: min z {lo:.3f}")
    chk(B["target_height_studs"][0] <= h <= B["target_height_studs"][1], f"height {h:.2f} (range {B['target_height_studs']})")
    # facing: head bone vs tail bone along Y (model should face -Y); else UNVERIFIED
    facing = "UNVERIFIED"
    for r in rigs:
        bb = r.data.bones
        hd = next((b for b in bb if b.name == "head"), None); tl = next((b for b in bb if b.name == "tail"), None)
        if hd and tl:
            dy = (r.matrix_world @ hd.head_local).y - (r.matrix_world @ tl.head_local).y
            if abs(dy) > 0.1: facing = "-Y" if dy < 0 else "+Y"
    info["facing"] = facing
    print(f"INFO facing (head bone vs tail bone, y axis): {facing}")
    if facing != "UNVERIFIED": chk(facing == "-Y", "faces -Y")
imgs = [(i.name, max(i.size)) for i in bpy.data.images if i.size[0] and i.type == 'IMAGE']
info["images"] = imgs
if imgs: chk(all(s <= B["texture_px"] for _, s in imgs), f"textures {imgs} (max {B['texture_px']} px)")
print(f"SUMMARY {a.cls}: {len(res) - fails} PASS, {fails} FAIL")
info["results"] = res; info["fails"] = fails
if a.json:
    with open(a.json, "w") as f: json.dump(info, f, indent=1)
sys.stdout.flush()
os._exit(1 if fails else 0)  # exit code survives Blender's own handling
