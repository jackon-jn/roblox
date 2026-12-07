"""Canonical shared skeleton (owner decision 2026-11-23): every animal fighter has exactly these 26 bones.
Plain Python 3, also importable from Blender. `python3 skeleton.py` prints the tree."""

FPS = 30

# (bone, parent); sided bones are listed once and expanded to .L/.R. shield exists only as .L.
_SIDED = [("ear", "head"), ("shoulder", "chest"), ("pauldron", "shoulder"), ("upper_arm", "shoulder"),
          ("forearm", "upper_arm"), ("hand", "forearm"), ("thigh", "hips"), ("shin", "thigh"), ("foot", "shin")]
_CENTER = [("root", None), ("hips", "root"), ("spine", "hips"), ("chest", "spine"), ("neck", "chest"),
           ("head", "neck"), ("tail", "hips")]

PARENTS = dict(_CENTER)
for _b, _p in _SIDED:
    for _s in (".L", ".R"):
        PARENTS[_b + _s] = _p + _s if _p in dict(_SIDED) else _p
PARENTS["shield.L"] = "forearm.L"
BONES = list(PARENTS)
assert len(BONES) == 26


def check(parents, label="rig"):
    """parents: {bone: parent or None}. Returns a list of problems (empty = matches the skeleton)."""
    errs = []
    for b in sorted(set(PARENTS) - set(parents)):
        errs.append("%s: missing bone %s" % (label, b))
    for b in sorted(set(parents) - set(PARENTS)):
        errs.append("%s: extra bone %s" % (label, b))
    for b, p in parents.items():
        if b in PARENTS and PARENTS[b] != p:
            errs.append("%s: bone %s has parent %s, expected %s" % (label, b, p, PARENTS[b]))
    return errs


def fcurves(action):
    """All F-curves of an action (Blender 5 slotted/layered actions, falls back to the legacy list)."""
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    return [fc for layer in action.layers for strip in layer.strips for bag in strip.channelbags for fc in bag.fcurves]


def fcurve_bone(fc):
    """Bone name of a pose-bone F-curve, else None."""
    p = fc.data_path
    return p.split('"')[1] if p.startswith("pose.bones[") else None


if __name__ == "__main__":
    for b in BONES:
        print("%-12s <- %s" % (b, PARENTS[b]))
