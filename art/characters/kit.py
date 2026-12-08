"""Builds the customisation kit: every hair style and every signature piece as a separate, untextured mesh (tinted
in Roblox with MeshPart.Color), exported as one Kit.fbx, plus kit.json with each piece's body part and offset.

Run: /Applications/Blender.app/Contents/MacOS/Blender -b --python art/characters/kit.py -- <out folder>
Pieces come from the library in build.py. Names: Hair_<style>, and the signature pieces listed in SIGNATURE below.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402

import build as lib  # noqa: E402  (library only: build.py runs nothing when imported)

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
os.makedirs(OUT, exist_ok=True)
WHITE = (0.92, 0.92, 0.92)
HAIR = ["short", "spiky", "long", "ponytail", "bun", "swept", "slick"]
SIGNATURE = {  # piece name -> builder; colours are applied in Roblox
    "HornsSmall": lambda: lib.horns("demon", WHITE),
    "HornsBig": lambda: lib.horns_big(WHITE),
    "HornCrown": lambda: lib.horn_crown(WHITE),
    "TailSpade": lambda: lib.tail("spade", WHITE, WHITE),
    "WingsBat": lambda: lib.wings_bat(WHITE),
    "ShoulderSpike": lambda: lib.shoulder_spike(WHITE),
    "EarsPointed": lambda: lib.ears("pointed", WHITE),
    "EarsElf": lambda: lib.ears("elf", WHITE),
    "Halo": lambda: lib.halo(WHITE),
    "WingsFeather": lambda: lib.wings_feather(WHITE),
    "Antlers": lambda: lib.antlers(WHITE),
    "Hood": lambda: lib.hood(WHITE),
    "HornsDragon": lambda: lib.horns("dragon", WHITE),
    "TailDragon": lambda: lib.tail("dragon", WHITE, WHITE),
}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pieces = []
    for style in HAIR:
        ob, attach = lib.hair(style, WHITE)
        ob.name = ob.data.name = f"Hair_{style}"
        pieces.append((ob, attach))
    for name, make in SIGNATURE.items():
        ob, attach = make()
        ob.name = ob.data.name = name
        pieces.append((ob, attach))
    meta = {}
    for ob, attach in pieces:
        c, _ = lib.bounds(ob)
        pc = lib.BODY[attach][0]
        meta[ob.name] = {"attach": attach, "offset": [round(c[i] - pc[i], 4) for i in range(3)],
                         "tris": sum(len(p.vertices) - 2 for p in ob.data.polygons)}
    bpy.ops.object.select_all(action="DESELECT")
    for ob, _ in pieces:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0][0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "Kit.fbx"), use_selection=True, apply_scale_options="FBX_SCALE_UNITS",
                             add_leaf_bones=False, bake_anim=False, axis_forward="-Y", axis_up="Z")
    json.dump(meta, open(os.path.join(OUT, "kit.json"), "w"), indent=1)
    print("KIT", len(meta), "pieces")


main()
