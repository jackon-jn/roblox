"""Uploads every built character (art/characters/build_all.py output) through Open Cloud and writes install recipes.

Usage: python3 upload_characters.py <creator user id> <work folder> [Name ...]
Uploads built/<Name>/Body.fbx and Extras.fbx (Model assets), parts/<Name>/<Part>.png and built/<Name>/extras_color.png
(Image assets). Writes recipes/<Name>.json (for install.py; it reads the mesh ids from the uploaded models) and
keeps uploads/<Name>.json so a rerun skips what is already uploaded. The API key comes from upload.py's key file.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from upload import KEY_FILE, upload  # noqa: E402

PARTS = ["Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand",
         "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]


def main():
    user_id, work = sys.argv[1], os.path.abspath(sys.argv[2])
    key = open(KEY_FILE).read().strip()
    names = sys.argv[3:] or sorted(n for n in os.listdir(os.path.join(work, "built"))
                                   if os.path.exists(os.path.join(work, "built", n, "Body.fbx")))
    for d in ("uploads", "recipes"):
        os.makedirs(os.path.join(work, d), exist_ok=True)
    for name in names:
        built, parts = os.path.join(work, "built", name), os.path.join(work, "parts", name)
        record_path = os.path.join(work, "uploads", f"{name}.json")
        rec = json.load(open(record_path)) if os.path.exists(record_path) else {}
        jobs = {"bodyModel": os.path.join(built, "Body.fbx"), "extrasModel": os.path.join(built, "Extras.fbx"),
                "extras": os.path.join(built, "extras_color.png")}
        jobs.update({p: os.path.join(parts, f"{p}.png") for p in PARTS})
        for field, path in jobs.items():
            if field not in rec and os.path.exists(path):
                rec[field] = "rbxassetid://" + upload(path, user_id, key)
                json.dump(rec, open(record_path, "w"), indent=1)
        pieces = json.load(open(os.path.join(built, "pieces.json")))
        recipe = {
            "name": name,
            "extrasFolder": name,
            "source": "art/characters (concept via mflux, built by build.py); assets on omivie's account",
            "bodyModel": rec["bodyModel"],
            "extrasModel": rec.get("extrasModel"),
            "extrasTexture": rec.get("extras"),
            "body": {k: {"centre": v["centre"], "base_centre": v["base_centre"], "texture": rec[k]} for k, v in pieces["body"].items()},
            "extras": {k: {"attach": v["attach"], "offset": v["offset"], "neon": False} for k, v in pieces["extras"].items()},
        }
        json.dump(recipe, open(os.path.join(work, "recipes", f"{name}.json"), "w"), indent=1)
        print("uploaded", name, flush=True)


if __name__ == "__main__":
    main()
