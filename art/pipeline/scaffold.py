"""Create/update empty animation actions for a fighter and save the .blend in place:
    blender -b art/fox/fox.blend --python art/pipeline/scaffold.py -- Fox
Per clip <Prefix>_TP_<Move>: action with fake user, manual frame range 0..N, and for timed moves the pose markers
Hit (end of Windup) and Recover (end of Active) from timing.py. Never deletes keys; adds missing actions/markers,
moves markers/range when the game timing changed (and prints what moved). Sets the scene to 30 fps."""
import os, sys
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import timing

prefix = sys.argv[sys.argv.index("--") + 1]
path = bpy.data.filepath
if "warrior_dog" in path.replace("\\", "/").split("/"):
    sys.exit("scaffold: refusing to modify the uploaded dog file; use art/pipeline/work/dog_anims.blend")
scene = bpy.context.scene
scene.render.fps, scene.render.fps_base = timing.FPS, 1.0

for suffix, tm in timing.table(prefix).items():
    name = "%s_TP_%s" % (prefix, suffix)
    act = bpy.data.actions.get(name)
    if act is None:
        act = bpy.data.actions.new(name)
        print("CREATED", name)
    act.use_fake_user = True
    if tm:
        last, hit, rec = timing.frames(tm)
        wanted = {"Hit": hit, "Recover": rec}
    else:
        last = timing.UNTIMED[suffix][2]
        wanted = {}
    if tm or not act.use_frame_range:  # untimed clips keep the animator's range once set
        if act.use_frame_range and (act.frame_start, act.frame_end) != (0, last):
            print("RANGE   %s: %g..%g -> 0..%d" % (name, act.frame_start, act.frame_end, last))
        act.use_frame_range = True
        act.frame_start, act.frame_end = 0, last
    for mname, frame in wanted.items():
        m = act.pose_markers.get(mname)
        if m is None:
            act.pose_markers.new(mname).frame = frame
        elif m.frame != frame:
            print("MOVED   %s marker %s: %d -> %d" % (name, mname, m.frame, frame))
            m.frame = frame

print("--- %s actions ---" % prefix)
for suffix in timing.table(prefix):
    a = bpy.data.actions["%s_TP_%s" % (prefix, suffix)]
    print("%-22s frames %g..%g  markers %s" % (a.name, a.frame_start, a.frame_end,
                                              {m.name: m.frame for m in a.pose_markers}))
bpy.ops.wm.save_as_mainfile(filepath=path)
print("SAVED", path)
