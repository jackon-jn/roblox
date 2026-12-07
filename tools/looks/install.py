"""Installs a Blender-built affinity look (recipe JSON) into an open Studio place, in Edit mode.

Usage: python3 install.py "<Studio window name>" <recipe.json>
e.g.   python3 install.py "Test (placeId: 119765752663302)" demon.json
The window name is as Studio MCP list_roblox_studios shows it. In Test, the folders it writes
(ServerStorage.AffinityModels / AffinityExtras) belong to omivie; tell jackon-jn before installing there.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "models"))
from mcp import Studio  # noqa: E402  (the small Studio MCP client in tools/models)


def main():
    place, recipe = sys.argv[1], sys.argv[2]
    with open(recipe if os.path.isabs(recipe) else os.path.join(HERE, recipe)) as f:
        data = f.read()
    with open(os.path.join(HERE, "install.luau")) as f:
        code = f.read().replace("[==[RECIPE]==]", "[==[" + data + "]==]", 1)
    print(Studio(place).luau(code))


if __name__ == "__main__":
    main()
