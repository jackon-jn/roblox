"""Writes mesh ids into recipes that only name uploaded models (bodyModel / extrasModel).

Usage: python3 resolve_meshes.py "<Studio window name of a LOCAL scratch place>" <recipe.json> [...]
The shared Test place cannot load models owned by another account ("User is not authorized to access Asset"),
but a local place opened by that account can. Run this there first, then install.py into Test.
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models"))
from mcp import Studio  # noqa: E402

LUAU = """
local ids = {}
for _, id in { %s } do
	local model = game:GetService("InsertService"):LoadAsset(id)
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then ids[d.Name] = d.MeshId end
	end
	model:Destroy()
end
return game:GetService("HttpService"):JSONEncode(ids)
"""


def main():
    studio = Studio(sys.argv[1])
    for path in sys.argv[2:]:
        recipe = json.load(open(path))
        models = [m for m in (recipe.get("bodyModel"), recipe.get("extrasModel")) if m]
        ids = json.loads(studio.luau(LUAU % ", ".join(m.split("//")[1] for m in models)).strip())
        for section in ("body", "extras"):
            for name, entry in recipe[section].items():
                entry["mesh"] = ids[name]
        recipe.pop("bodyModel", None)
        recipe.pop("extrasModel", None)
        json.dump(recipe, open(path, "w"), indent=1)
        print("resolved", recipe["name"], flush=True)


if __name__ == "__main__":
    main()
