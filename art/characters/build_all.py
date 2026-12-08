"""Builds every character that has concept art: cuts part textures (tools/looks/paint_parts.py with the template
crops), builds the 3D body and extras in Blender (build.py), then makes a review sheet of concept vs 3D preview.

Usage: python3 build_all.py <designs.json> <work folder> [Name ...]
<work folder> holds template/ (from template.py) and concepts/<Name>/front.png, back.png (from concepts.py).
Writes parts/<Name>/, built/<Name>/ and built/sheet.png. The PIL calls need a Python with Pillow.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(os.path.dirname(HERE))
BLENDER = "/Applications/Blender.app/Contents/MacOS/Blender"


def main():
    designs_path, work = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    designs = json.load(open(designs_path))
    names = [n for n in designs if not n.startswith("_") and (not sys.argv[3:] or n in sys.argv[3:])]
    built = []
    for name in names:
        concept = os.path.join(work, "concepts", name)
        if not (os.path.exists(os.path.join(concept, "front.png")) and os.path.exists(os.path.join(concept, "back.png"))):
            continue
        parts, out = os.path.join(work, "parts", name), os.path.join(work, "built", name)
        subprocess.run([sys.executable, os.path.join(GAME, "tools", "looks", "paint_parts.py"),
                        os.path.join(work, "template", "crops.json"), os.path.join(concept, "front.png"),
                        os.path.join(concept, "back.png"), parts], check=True, stdout=subprocess.DEVNULL)
        r = subprocess.run([BLENDER, "-b", "--python", os.path.join(HERE, "build.py"), "--", designs_path, name, parts, out],
                           capture_output=True, text=True)
        ok = os.path.exists(os.path.join(out, "Body.fbx"))
        print(("built " if ok else "FAILED ") + name, flush=True)
        if not ok:
            print(r.stdout[-1500:] + r.stderr[-1500:])
        else:
            built.append(name)
    from PIL import Image, ImageDraw

    cols = 4
    rows = (len(built) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 480, max(rows, 1) * 330), (20, 18, 24))
    d = ImageDraw.Draw(sheet)
    for i, name in enumerate(built):
        x, y = (i % cols) * 480, (i // cols) * 330
        sheet.paste(Image.open(os.path.join(work, "concepts", name, "front.png")).convert("RGB").resize((240, 240)), (x, y + 30))
        sheet.paste(Image.open(os.path.join(work, "built", name, "preview.png")).convert("RGB").resize((240, 300)), (x + 240, y))
        d.text((x + 6, y + 6), name, fill=(255, 230, 120))
    sheet.save(os.path.join(work, "built", "sheet.png"))


if __name__ == "__main__":
    main()
