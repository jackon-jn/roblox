"""Rebuilds models from recipes/ into another open Studio place (Edit mode).
Usage: python3 build.py "<Studio place name>" <TargetFolder> all | <Name> ...
e.g.   python3 build.py "omivie dev" AffinityModels all"""
import json, os, sys
from mcp import Studio

HERE = os.path.dirname(os.path.abspath(__file__))
place, target, names = sys.argv[1], sys.argv[2], sys.argv[3:]
if names == ["all"]:
    names = sorted(f[:-5] for f in os.listdir(os.path.join(HERE, "recipes")) if f.endswith(".json"))
s = Studio(place)
script = open(os.path.join(HERE, "build.luau")).read()
for i in range(0, len(names), 5):  # 5 models per call keeps each call short
    recipes = [json.load(open(os.path.join(HERE, "recipes", n + ".json"))) for n in names[i : i + 5]]
    code = script.replace("[==[[]]==]", "[==[" + json.dumps(recipes) + "]==]", 1)
    code = code.replace('local TARGET = "AffinityModels"', f"local TARGET = {json.dumps(target)}", 1)
    print(s.luau(code))
