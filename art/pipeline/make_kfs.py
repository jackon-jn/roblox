"""Pose samples -> Roblox KeyframeSequences (Rojo .model.json) for any fighter, 30 fps. Plain Python 3 + numpy:
    python3 art/pipeline/make_kfs.py Fox [--out DIR] [--assets DIR] [--rest FILE] [--rbxm Clip ...]
Inputs: <out>/samples.json (export.py; default out art/<folder>/export) and the rest CFrames of the IMPORTED Bones,
read from Studio after inserting the uploaded Model (default art/<folder>/anim/bones_rest.json, same format as the
dog's). Output: <assets>/<Prefix>/<Clip>.model.json (default assets/anims). Markers Hit and Recover become
KeyframeMarkers on the keyframe at that frame. --rbxm also builds <out>/<Clip>.rbxm (needs rojo) and refuses to
overwrite an existing file: an uploaded .rbxm is final.

Conversion (derived from the imported rest pose, nothing assumed; same math as the dog's make_anims.py)
- G: similarity transform Blender armature space -> RootPart space, least-squares fit of the 26 bone heads.
- O_b: per-bone axis offset, O_b = (G_rot * BlenderRest_b)^T * RobloxRest_b.
- Animated frame in RootPart space: W_b(t) = (G_rot * Blender_b(t) * O_b, G * BlenderPos_b(t)).
- Pose.CFrame (= Bone.Transform) = (W_parent(t) * Bone.CFrame)^-1 * W_b(t). Bone scale is not representable in a Pose.
"""
import json, os, subprocess, sys, tempfile
import numpy as np

PIPE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, PIPE)
import timing

args = sys.argv[1:]
prefix = args[0]
folder = timing.FIGHTERS[prefix]["folder"]


def opt(flag, default):
    return os.path.abspath(args[args.index(flag) + 1]) if flag in args else default


OUT = opt("--out", os.path.join(timing.ROOT, "art", folder, "export"))
ASSETS = opt("--assets", os.path.join(timing.ROOT, "assets", "anims"))
REST = opt("--rest", os.path.join(timing.ROOT, "art", folder, "anim", "bones_rest.json"))
RBXM = args[args.index("--rbxm") + 1:] if "--rbxm" in args else []
FPS = timing.FPS
WRAPPER_POSES = ["HumanoidRootPart"]  # parts above the bone holder in the character; never animated (Weight 0)
AUTHORED_HIP_HEIGHT = 2.0  # must equal Humanoid.HipHeight so the Animator applies no translation scaling
if not os.path.exists(REST):
    sys.exit("make_kfs: %s missing. Upload the FBX, insert the Model in Studio and dump the Bone CFrames "
             "(see docs/ART-PIPELINE.md); the fox has no Studio rest data until it is uploaded." % REST)


def quat_to_mat(w, x, y, z):
    n = (w * w + x * x + y * y + z * z) ** 0.5
    w, x, y, z = w / n, x / n, y / n, z / n
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def frame(pos, rot):
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = rot, pos
    return m


def inv(m):
    r = m[:3, :3].T
    return frame(-r @ m[:3, 3], r)


def from_components(c):  # CFrame:GetComponents(): x, y, z, R00, R01, R02, R10, ...
    return frame(c[:3], np.array(c[3:]).reshape(3, 3))


samples = json.load(open(os.path.join(OUT, "samples.json")))
assert samples["fps"] == FPS, "samples are not %d fps" % FPS
studio = json.load(open(REST))
names = [b["name"] for b in samples["bones"]]
rbx = {b["name"]: b for b in studio["bones"]}
assert set(names) == set(rbx), "imported bones differ from the Blender rig: %s" % (set(names) ^ set(rbx))
rest_rbx = {n: from_components(rbx[n]["rest"]) for n in names}
local_rbx = {n: from_components(rbx[n]["cframe"]) for n in names}
parent = {n: rbx[n]["parent"] if rbx[n]["parentClass"] == "Bone" else None for n in names}
holder = studio["rootPart"]
for n in names:  # the dump is self-consistent: rest = parent rest * Bone.CFrame
    chain = (rest_rbx[parent[n]] if parent[n] else np.eye(4)) @ local_rbx[n]
    assert np.abs(chain - rest_rbx[n]).max() < 1e-4, n

P = np.array([b["rest"][:3] for b in samples["bones"]])
Q = np.array([rest_rbx[n][:3, 3] for n in names])
pc, qc = P - P.mean(0), Q - Q.mean(0)
U, S, Vt = np.linalg.svd(qc.T @ pc)
D = np.diag([1, 1, np.sign(np.linalg.det(U @ Vt))])
G_rot = U @ D @ Vt
G_scale = (S * np.diag(D)).sum() / (pc ** 2).sum()
G_pos = Q.mean(0) - G_scale * G_rot @ P.mean(0)
fit = np.abs((G_scale * (G_rot @ P.T).T + G_pos) - Q).max()
print("G scale %.6f, max bone-head residual %.2e studs" % (G_scale, fit))
assert fit < 1e-3 and abs(np.linalg.det(G_rot) - 1) < 1e-6, "rest poses do not match (mirrored or re-rigged import?)"

rest_bl_rot = {b["name"]: quat_to_mat(*b["rest"][3:]) for b in samples["bones"]}
O = {n: (G_rot @ rest_bl_rot[n]).T @ rest_rbx[n][:3, :3] for n in names}
order = []  # parents before children, in the imported hierarchy
while len(order) < len(names):
    order += [n for n in names if n not in order and (parent[n] is None or parent[n] in order)]
children = {n: [c for c in order if parent[c] == n] for n in [None] + names}


def to_roblox(pose):  # one sampled frame -> {bone: Pose CFrame as 4x4}
    world = {n: frame(G_scale * G_rot @ np.array(p[:3]) + G_pos, G_rot @ quat_to_mat(*p[3:]) @ O[n])
             for n, p in zip(names, pose)}
    return {n: inv((world[parent[n]] if parent[n] else np.eye(4)) @ local_rbx[n]) @ world[n] for n in names}


rest_err = max(np.abs(m - np.eye(4)).max() for m in to_roblox([b["rest"] for b in samples["bones"]]).values())
print("rest pose -> Pose CFrames: max deviation from identity %.2e" % rest_err)
assert rest_err < 1e-4


def cframe(m):
    return {"CFrame": {"position": [round(float(v), 5) for v in m[:3, 3]],
                       "orientation": [[round(float(v), 6) for v in row] for row in m[:3, :3]]}}


def pose_node(name, poses):
    return {"Name": name, "ClassName": "Pose", "Properties": {"CFrame": cframe(poses[name]), "Weight": 1},
            "Children": [pose_node(c, poses) for c in children[name]]}


folder_out = os.path.join(ASSETS, prefix)
os.makedirs(folder_out, exist_ok=True)
for clip, act in samples["actions"].items():
    loop, priority = timing.meta(clip)
    markers = act["markers"]
    keyframes, biggest = [], 0.0
    for i, pose in enumerate(act["frames"]):
        poses = to_roblox(pose)
        biggest = max(biggest, max(np.linalg.norm(m[:3, 3]) for m in poses.values()))
        node = {"Name": holder, "ClassName": "Pose", "Properties": {"Weight": 0},
                "Children": [pose_node(c, poses) for c in children[None]]}
        for wrapper in reversed(WRAPPER_POSES):
            node = {"Name": wrapper, "ClassName": "Pose", "Properties": {"Weight": 0}, "Children": [node]}
        kids = [node] + [{"Name": m, "ClassName": "KeyframeMarker", "Properties": {"Value": ""}}
                         for m, f in markers.items() if f == act["first_frame"] + i]
        keyframes.append({"Name": "Keyframe", "ClassName": "Keyframe", "Properties": {"Time": round(i / FPS, 6)},
                          "Children": kids})
    assert all(any(k["ClassName"] == "KeyframeMarker" and k["Name"] == m for kf in keyframes for k in kf["Children"])
               for m in markers), clip + ": marker frame outside the clip"
    if loop:
        first, last = to_roblox(act["frames"][0]), to_roblox(act["frames"][-1])
        assert max(np.abs(first[n] - last[n]).max() for n in names) < 1e-4, clip + " does not loop (first != last frame)"
    model = {"ClassName": "KeyframeSequence",
             "Properties": {"Loop": loop, "Priority": priority, "AuthoredHipHeight": AUTHORED_HIP_HEIGHT},
             "Children": keyframes}
    path = os.path.join(folder_out, clip + ".model.json")
    with open(path, "w") as fh:
        json.dump(model, fh, separators=(",", ":"))
    print("%s: %d keyframes, %.4f s, loop %s, priority %s, markers %s, largest pose offset %.3f studs"
          % (clip, len(keyframes), (len(keyframes) - 1) / FPS, loop, priority,
             {m: round((f - act["first_frame"]) / FPS, 4) for m, f in markers.items()}, biggest))
    if clip in RBXM:
        rb = os.path.join(OUT, clip + ".rbxm")
        if os.path.exists(rb):
            sys.exit("make_kfs: %s exists; an uploaded .rbxm is final, refusing to overwrite" % rb)
        with tempfile.TemporaryDirectory() as tmp:
            project = os.path.join(tmp, "default.project.json")
            json.dump({"name": clip, "tree": {"$path": path}}, open(project, "w"))
            subprocess.run(["rojo", "build", project, "-o", rb], check=True)
        print("   built %s (%d bytes)" % (rb, os.path.getsize(rb)))
