"""Export a fighter for Roblox: FBX (rig + skinned Export meshes) and per-frame pose samples of every Prefix_TP_* action.
    blender -b art/fox/fox.blend --python art/pipeline/export.py -- Fox [--no-fbx] [--out DIR]
Run it on the .blend that holds the actions (the fox: fox.blend; the dog: art/pipeline/work/dog_anims.blend).
Writes <out>/<Fighter>.fbx and <out>/samples.json; default out = art/<folder>/export (refused for the dog, whose files
are uploaded and final: pass --out art/pipeline/work/<something>). FBX settings follow
create.roblox.com/docs/art/modeling/export-requirements (FBX Unit Scale, no leaf bones, no baked animation, embedded
texture, Z forward / Y up; 1 Blender unit = 1 stud). Never regenerate an FBX that has been uploaded."""
import json, os, shutil, sys
import bpy

PIPE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, PIPE)
import skeleton, timing, validate

args = sys.argv[sys.argv.index("--") + 1:]
prefix = args[0]
fbx_on = "--no-fbx" not in args
fighter = timing.FIGHTERS[prefix]
out = os.path.abspath(args[args.index("--out") + 1]) if "--out" in args else os.path.join(timing.ROOT, "art", fighter["folder"], "export")
if fighter["folder"] == "warrior_dog" and "--out" not in args:
    sys.exit("export: the dog's export/ holds uploaded files; pass --out art/pipeline/work/<dir>")
os.makedirs(out, exist_ok=True)

rig = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
bad = skeleton.check({b.name: b.parent.name if b.parent else None for b in rig.data.bones}, rig.name)
assert not bad, bad
errs, meshes, influenced = validate.check_model(rig)
assert not errs, errs
for o in meshes:
    print("MESH %s tris %d verts %d" % (o.name, len(o.data.polygons), len(o.data.vertices)))
unweighted = sorted({b.name for b in rig.data.bones} - influenced)
print("BONES %d, without influence: %s" % (len(rig.data.bones), unweighted))
if unweighted:
    print("WARNING: the Studio importer drops zero-influence bones (%s) unless 'Keep Zero Influence Bones' is on; "
          "turn it on or the animations lose those bones." % ", ".join(unweighted))


def pq(m):
    loc, q, _ = m.decompose()
    return [round(v, 6) for v in (*loc, q.w, q.x, q.y, q.z)]


# ---------------------------------------------------------------- pose samples (30 fps, scale stripped)
sc = bpy.context.scene
assert sc.render.fps == timing.FPS and sc.render.fps_base == 1.0, "scene is not 30 fps"
ORDER = list(skeleton.BONES)
bones = [{"name": b.name, "parent": b.parent.name if b.parent else None, "rest": pq(b.matrix_local)}
         for b in rig.data.bones]
samples = {"fps": timing.FPS, "prefix": prefix, "bones": bones, "actions": {}}
if rig.animation_data is None:
    rig.animation_data_create()
for suffix in timing.table(prefix):
    act = bpy.data.actions["%s_TP_%s" % (prefix, suffix)]
    rig.animation_data.action = act
    if hasattr(rig.animation_data, "action_slot") and act.slots:
        rig.animation_data.action_slot = act.slots[0]
    f0, f1 = int(round(act.frame_start)), int(round(act.frame_end))
    frames = []
    for f in range(f0, f1 + 1):
        for pb in rig.pose.bones:  # empty / partial clips: unkeyed channels must read as rest
            pb.location, pb.scale = (0, 0, 0), (1, 1, 1)
            pb.rotation_quaternion, pb.rotation_euler = (1, 0, 0, 0), (0, 0, 0)
        sc.frame_set(f)
        frames.append([pq(rig.pose.bones[b["name"]].matrix) for b in bones])
    samples["actions"][suffix] = {"first_frame": f0, "frames": frames, "markers": {m.name: m.frame for m in act.pose_markers}}
    print("ACTION %-12s frames %d..%d (%d keys, %.3f s) markers %s" % (suffix, f0, f1, len(frames), (f1 - f0) / timing.FPS,
                                                                       samples["actions"][suffix]["markers"]))
path = os.path.join(out, "samples.json")
with open(path, "w") as fh:
    json.dump(samples, fh, separators=(",", ":"))
print("SAMPLES %s %d bytes" % (path, os.path.getsize(path)))

# ---------------------------------------------------------------- FBX
if fbx_on:
    fbx = os.path.join(out, rig.name.replace("_Rig", "") + ".fbx")
    for o in bpy.data.objects:
        o.select_set(False)
    for o in [rig] + meshes:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    rig.animation_data.action = None
    for o in meshes:  # packed images are embedded from memory, so the texture survives the move
        o.data.materials[0].node_tree.nodes["Image Texture"].image.pack()
    # the FBX embeds its own folder path and the .blend path: export from Blender's temp dir to keep both neutral
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(bpy.app.tempdir, "export_tmp.blend"), copy=True)
    tmp_fbx = os.path.join(bpy.app.tempdir, os.path.basename(fbx))
    bpy.ops.export_scene.fbx(
        filepath=tmp_fbx, use_selection=True, object_types={'ARMATURE', 'MESH'},
        apply_scale_options='FBX_SCALE_UNITS', global_scale=1.0, apply_unit_scale=True,
        axis_forward='Z', axis_up='Y', path_mode='COPY', embed_textures=True,
        add_leaf_bones=False, bake_anim=False, use_armature_deform_only=False,
        use_mesh_modifiers=True, mesh_smooth_type='OFF', use_custom_props=False)
    shutil.copyfile(tmp_fbx, fbx)
    print("FBX %s %d bytes" % (fbx, os.path.getsize(fbx)))
