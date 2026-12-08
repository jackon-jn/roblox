"""Assembles the character kit recipe and installs it (install_kit.luau) into open Studio places.

Usage:
  python3 install_kit.py recipe <kit.json> <kit model id> <body recipe.json> <outfit uploads...> <scratch Studio> <out.json>
      kit.json from art/characters/kit.py; the kit model id from upload.py (Kit.fbx); the body recipe is any character
      recipe with mesh ids (its 15 body meshes are shared by every character); each outfit upload is the
      upload.py output for one outfit folder, named up_<id>.json. The scratch Studio must be a LOCAL place (it reads
      the kit's mesh ids from the uploaded model; Test cannot load another account's models).
  python3 install_kit.py install "<Studio window>" <kit recipe.json> [more windows...]
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "models"))
from mcp import Studio  # noqa: E402

READ = """
local ids = {}
local model = game:GetService("InsertService"):LoadAsset(%s)
for _, d in model:GetDescendants() do if d:IsA("MeshPart") then ids[d.Name] = d.MeshId end end
model:Destroy()
return game:GetService("HttpService"):JSONEncode(ids)
"""


def recipe(args):
    kit_json, kit_model, body_recipe = args[0], args[1], args[2]
    outfit_files, scratch, out = args[3:-2], args[-2], args[-1]
    meshes = json.loads(Studio(scratch).luau(READ % kit_model).strip())
    pieces = {name: {"mesh": meshes[name], "attach": p["attach"], "offset": p["offset"]}
              for name, p in json.load(open(kit_json)).items()}
    body = {k: {"mesh": v["mesh"], "centre": v["centre"], "base_centre": v["base_centre"]}
            for k, v in json.load(open(body_recipe))["body"].items()}
    outfits = {}
    for path in outfit_files:
        oid = os.path.basename(path)[len("up_"):-len(".json")]
        outfits[oid] = {part: "rbxassetid://" + asset for part, asset in json.load(open(path)).items()}
    json.dump({"body": body, "outfits": outfits, "pieces": pieces}, open(out, "w"), indent=1)
    print("kit recipe ->", out, len(pieces), "pieces,", len(outfits), "outfits")


def install(args):
    windows, path = [args[0]] + args[2:], args[1]
    code = open(os.path.join(HERE, "install_kit.luau")).read().replace("[==[RECIPE]==]", "[==[" + open(path).read() + "]==]", 1)
    for window in windows:
        print(window, Studio(window).luau(code))


if __name__ == "__main__":
    {"recipe": recipe, "install": install}[sys.argv[1]](sys.argv[2:])
