"""Clip list and timing for each fighter, read from the game data (single source of truth, no numbers copied):
    python3 art/pipeline/timing.py            # prints the table for Dog and Fox
Windup/Active/Recovery come from src/shared/Abilities.luau (by ability Id), Classes.luau (Basic per class) and
GameConfig.luau (DodgeActive). Regex over the StyLua-formatted tables; fails loudly when a value is missing.
Clip action name = <Prefix>_TP_<Move>; timed clips are 30 fps with markers Hit at round(W*30) and Recover at
round((W+A)*30), range 0..ceil((W+A+R)*30)."""
import math, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SHARED = os.path.join(ROOT, "src", "shared")
FPS = 30

# Prefix -> class Id in Classes.luau, its 5 ability Ids, basic clip names (Basic1..3 = 3-hit combo), and its ult Id
# once the ult clip is authored (optional "ult" key; the dog's BigDogSlam has no clip yet).
FIGHTERS = {
    "Dog": dict(cls="Bulwark", folder="warrior_dog", basics=["Basic"],
                abilities=["ShieldBash", "Howl", "IronCoat", "BoneToss", "GroundPound"]),
    "Fox": dict(cls="Striker", folder="fox", basics=["Basic1", "Basic2", "Basic3"],
                abilities=["Pounce", "QuickStep", "FoxFire", "Frenzy", "TailSweep"], ult="FoxFury"),
}

# Untimed moves: (loop, Roblox priority, default length in frames used only when the action has no range yet).
UNTIMED = {"Idle": (True, "Idle", 60), "Walk": (True, "Movement", 30), "Run": (True, "Movement", 24),
           "Jump": (False, "Movement", 15), "Fall": (True, "Movement", 15), "Hit": (False, "Action", 9),
           "Stun": (True, "Action", 30), "KO": (False, "Action", 45)}
LEAD = ["Idle", "Walk", "Run", "Jump", "Fall"]
TAIL = ["Dodge", "Hit", "Stun", "KO"]


def _read(name):
    with open(os.path.join(SHARED, name), encoding="utf-8") as fh:
        return fh.read()


def _war(block, what):
    out = []
    for key in ("Windup", "Active", "Recovery"):
        m = re.search(r"^\t*%s = ([0-9.]+),$" % key, block, re.M)
        if not m:
            sys.exit("timing: %s has no %s in the Luau data" % (what, key))
        out.append(float(m.group(1)))
    return tuple(out)


def ability(aid):
    for m in re.finditer(r"^\t\{\n(.*?)^\t\},?$", _read("Abilities.luau"), re.S | re.M):
        if re.search(r'^\t\tId = "%s",$' % aid, m.group(1), re.M):
            return _war(m.group(1), "ability " + aid)
    sys.exit("timing: ability %s not found in Abilities.luau" % aid)


def basic(cls, finisher=False):
    for m in re.finditer(r"^\t\{\n(.*?)^\t\},?$", _read("Classes.luau"), re.S | re.M):
        if re.search(r'^\t\tId = "%s",$' % cls, m.group(1), re.M):
            b = re.search(r"^\t\tBasic = \{\n(.*?)^\t\t\},$", m.group(1), re.S | re.M)
            if not b:
                sys.exit("timing: class %s has no Basic table" % cls)
            if finisher:
                f = re.search(r"^\t\t\tFinisher = \{\n(.*?)^\t\t\t\},$", b.group(1), re.S | re.M)
                if not f:
                    sys.exit("timing: class %s Basic has no Finisher" % cls)
                return _war(f.group(1), "class %s Basic.Finisher" % cls)
            return _war(b.group(1), "class %s Basic" % cls)
    sys.exit("timing: class %s not found in Classes.luau" % cls)


def dodge():
    m = re.search(r"^\tDodgeActive = ([0-9.]+),", _read("GameConfig.luau"), re.M)
    if not m:
        sys.exit("timing: DodgeActive not found in GameConfig.luau")
    return (0.0, float(m.group(1)), 0.0)


def table(prefix):
    """Ordered {clip_suffix: (windup, active, recovery) or None for untimed moves}."""
    f = FIGHTERS[prefix]
    t = {k: None for k in LEAD}
    for b in f["basics"]:
        t[b] = basic(f["cls"], finisher=(b == "Basic3"))
    for a in f["abilities"] + ([f["ult"]] if "ult" in f else []):
        t[a] = ability(a)
    t["Dodge"] = dodge()
    t.update({k: None for k in TAIL if k != "Dodge"})
    return t


def frames(w_a_r):
    """(last frame, Hit frame, Recover frame). Float fuzz is rounded away before ceil."""
    w, a, r = w_a_r
    up = lambda x: math.floor(round(x * FPS, 6) + 0.5)  # round half up (Python's round() is half-to-even)
    return (math.ceil(round((w + a + r) * FPS, 6)), up(w), up(w + a))


def meta(suffix):
    """(loop, priority) for a clip; timed moves are one-shot Action clips."""
    return UNTIMED[suffix][:2] if suffix in UNTIMED else (False, "Action")


if __name__ == "__main__":
    for p in FIGHTERS:
        print("%s (%s)" % (p, FIGHTERS[p]["cls"]))
        for k, v in table(p).items():
            if v:
                n, h, rc = frames(v)
                print("  %-12s W %.2f A %.2f R %.2f  -> frames 0..%d  Hit %d  Recover %d" % (k, *v, n, h, rc))
            else:
                print("  %-12s untimed (default %d frames)" % (k, UNTIMED[k][2]))
