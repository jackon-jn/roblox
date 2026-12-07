"""Validate a fighter's actions; exit code 1 on any error:
    blender -b art/fox/fox.blend --python art/pipeline/validate.py -- Fox
Checks: action names follow <Prefix>_TP_<Move> (no unknown, none missing), armature bones == skeleton, F-curves only
use skeleton bones and no bone scale, scene 30 fps, timed clips have range 0..N and markers Hit/Recover at the frames
timing.py expects (error when off by more than 1 frame, warning when off by 1). Empty clips are allowed."""
import os, sys
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import skeleton, timing

MAX_TRIS = 20000


def check_model(rig):
    """Model checks shared with export.py. Returns (errors, Export meshes, bones with at least one weighted vertex)."""
    errs, influenced = [], set()
    col = bpy.data.collections.get("Export")
    meshes = sorted(col.objects, key=lambda o: o.name) if col else []
    if not meshes:
        return ["no meshes in the Export collection"], meshes, influenced
    bone_names = {b.name for b in rig.data.bones}
    for o in [rig] + meshes:
        if not (all(abs(v) < 1e-6 for v in o.location) and all(abs(v - 1) < 1e-6 for v in o.scale)
                and all(abs(v) < 1e-6 for v in o.rotation_euler)):
            errs.append("%s: object transforms not applied" % o.name)
    for o in meshes:
        groups = {g.index: g.name for g in o.vertex_groups}
        if len(o.data.polygons) > MAX_TRIS or any(len(p.vertices) != 3 for p in o.data.polygons):
            errs.append("%s: needs triangles only, at most %d" % (o.name, MAX_TRIS))
        bad = 0
        for v in o.data.vertices:
            w = [(groups[g.group], g.weight) for g in v.groups if g.weight > 0]
            if len(w) != 1 or abs(w[0][1] - 1) > 1e-6 or w[0][0] not in bone_names:  # rigid skinning (ART-PIPELINE)
                bad += 1
                if bad <= 3:
                    errs.append("%s: vertex %d has bad weights %s (need exactly 1 bone at weight 1: rigid skinning)" % (o.name, v.index, w))
            influenced.update(n for n, _ in w)
        if bad > 3:
            errs.append("%s: %d vertices with bad weights in total" % (o.name, bad))
        try:
            img = o.data.materials[0].node_tree.nodes["Image Texture"].image
            ok = len(o.data.materials) == 1 and (img.packed_file or os.path.exists(bpy.path.abspath(img.filepath)))
        except (IndexError, KeyError, AttributeError):
            ok = False
        if not ok:
            errs.append("%s: texture missing (one material with an Image Texture node)" % o.name)
    if "root" in influenced:
        errs.append("root bone has weighted vertices")
    return errs, meshes, influenced


if __name__ == "__main__":  # export.py imports check_model
    prefix = sys.argv[sys.argv.index("--") + 1]
    errs, warns = [], []
    tbl = timing.table(prefix)
    rigs = [o for o in bpy.data.objects if o.type == 'ARMATURE']
    if len(rigs) != 1:
        errs.append("expected 1 armature, found %d" % len(rigs))
    else:
        errs += skeleton.check({b.name: b.parent.name if b.parent else None for b in rigs[0].data.bones}, rigs[0].name)
        errs += check_model(rigs[0])[0]
    sc = bpy.context.scene
    if sc.render.fps != timing.FPS or sc.render.fps_base != 1.0:
        errs.append("scene fps %s/%s, expected %d" % (sc.render.fps, sc.render.fps_base, timing.FPS))

    mine = {a.name: a for a in bpy.data.actions if a.name.startswith(prefix + "_")}
    for n in mine:
        if n[len(prefix) + 4:] not in tbl or not n.startswith(prefix + "_TP_"):
            errs.append("%s: name does not follow %s_TP_<Move> or is not a known move" % (n, prefix))
    for suffix, tm in tbl.items():
        name = "%s_TP_%s" % (prefix, suffix)
        a = mine.get(name)
        if a is None:
            errs.append("%s: missing action" % name)
            continue
        for fc in skeleton.fcurves(a):
            b = skeleton.fcurve_bone(fc)
            if b is None:
                warns.append("%s: non-bone curve %s" % (name, fc.data_path))
            elif b not in skeleton.PARENTS:
                errs.append("%s: curve on unknown bone %s" % (name, b))
            elif fc.data_path.endswith(".scale"):
                errs.append("%s: scale keys on bone %s (not representable in Roblox)" % (name, b))
        marks = {m.name: m.frame for m in a.pose_markers}
        if not tm:
            if marks:
                warns.append("%s: untimed clip has markers %s" % (name, marks))
            continue
        last, hit, rec = timing.frames(tm)
        if not a.use_frame_range or (a.frame_start, a.frame_end) != (0, last):
            errs.append("%s: frame range %g..%g, expected 0..%d" % (name, a.frame_start, a.frame_end, last))
        for mname, want in (("Hit", hit), ("Recover", rec)):
            if mname not in marks:
                errs.append("%s: missing marker %s (expected frame %d)" % (name, mname, want))
            elif abs(marks[mname] - want) > 1:
                errs.append("%s: marker %s at %d, expected %d" % (name, mname, marks[mname], want))
            elif marks[mname] != want:
                warns.append("%s: marker %s at %d, expected %d (1 frame off)" % (name, mname, marks[mname], want))
        for extra in set(marks) - {"Hit", "Recover"}:
            warns.append("%s: extra marker %s" % (name, extra))

    for w in warns:
        print("WARN ", w)
    for e in errs:
        print("ERROR", e)
    print("VALIDATE %s: %d clips, %d errors, %d warnings -> %s" % (prefix, len(tbl), len(errs), len(warns),
                                                                    "FAIL" if errs else "PASS"))
    sys.exit(1 if errs else 0)
