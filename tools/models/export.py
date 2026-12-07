"""Saves recipes/<Name>.json for models in ServerStorage.AffinityModels of AbilityTest.rbxl.
Usage: python3 export.py all | python3 export.py Demon_Girl ..."""
import json, os, sys
from mcp import Studio

HERE = os.path.dirname(os.path.abspath(__file__))
EXTRAS = json.load(open(os.path.join(HERE, "extras.json")))
SCRIPT = open(os.path.join(HERE, "export.luau")).read()

s = Studio("AbilityTest.rbxl")
names = sys.argv[1:]
if names == ["all"]:
    names = json.loads(s.luau('local t = {} for _, c in game.ServerStorage.AffinityModels:GetChildren() do table.insert(t, c.Name) end return game:GetService("HttpService"):JSONEncode(t)'))
for name in sorted(names):
    extras = EXTRAS["extras"][name.rsplit("_", 1)[0]]
    code = SCRIPT.replace('local NAME = "Demon_Girl"', f"local NAME = {json.dumps(name)}", 1)
    code = code.replace("local EXTRAS = {}", "local EXTRAS = { " + ", ".join(json.dumps(e) for e in extras) + " }", 1)
    recipe = json.loads(s.luau(code))  # fails loudly if Studio returned an error instead of JSON
    assert len(recipe["Parts"]) == 15, f"{name}: {len(recipe['Parts'])} parts"
    json.dump(recipe, open(os.path.join(HERE, "recipes", name + ".json"), "w"), indent=1)
    print("exported", name, len(recipe["Extras"]), "extras")
