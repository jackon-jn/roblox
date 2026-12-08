"""Generates front and back concept art for every character in designs.json, painted image-to-image onto the
mannequin renders from template.py, so each body part sits where crops.json expects it. Runs fully offline with
FLUX.2 klein through mflux (Apache 2.0; already downloaded; HF_HUB_OFFLINE=1 so it never contacts Hugging Face).

Usage: python3 concepts.py <designs.json> <template folder> <out folder> [Name ...]
Writes <out>/<Name>/front.png and back.png and skips names that already have both. Then makes <out>/sheet.png.
"""
import json
import os
import subprocess
import sys

STRENGTH = "0.4"  # how much of the mannequin survives: lower = more painted detail, higher = exact block shapes
SEED = "7"
STYLE = ("high quality stylized 3D render of a blocky Roblox avatar character made of rectangular blocks, plain dark "
         "purple background, soft studio lighting with gentle shadows, detailed painted textures with fabric folds, "
         "seams and shading. ")


def generate(prompt, init, out):
    env = dict(os.environ, HF_HUB_OFFLINE="1")
    cmd = ["mflux-generate-flux2", "-m", "flux2-klein-4b", "--steps", "4", "--seed", SEED, "--width", "1024",
           "--height", "1024", "--image", init, STRENGTH, "--output", out, "--prompt", prompt]
    subprocess.run(cmd, check=True, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def sheet(out, names):
    from PIL import Image, ImageDraw  # only needed for the review sheet

    cols = 6
    rows = (len(names) + cols - 1) // cols
    s = Image.new("RGB", (cols * 300, rows * 330), (20, 18, 24))
    d = ImageDraw.Draw(s)
    for i, name in enumerate(names):
        x, y = (i % cols) * 300, (i // cols) * 330
        for j, view in enumerate(("front", "back")):
            path = os.path.join(out, name, f"{view}.png")
            if os.path.exists(path):
                s.paste(Image.open(path).convert("RGB").resize((150, 150)) if j else
                        Image.open(path).convert("RGB").resize((300, 300)), (x + (150 if j else 0), y + (180 if j else 0)))
        d.text((x + 6, y + 306), name, fill=(255, 230, 120))
    s.save(os.path.join(out, "sheet.png"))


def main():
    designs = json.load(open(sys.argv[1]))
    template, out = sys.argv[2], sys.argv[3]
    names = [n for n in designs if not n.startswith("_") and (not sys.argv[4:] or n in sys.argv[4:])]
    for name in names:
        folder = os.path.join(out, name)
        os.makedirs(folder, exist_ok=True)
        desc = designs[name]["desc"]
        if name.endswith("_Girl"):  # the generator ignores "girl" unless the face is described
            desc += ", clearly a girl: a soft feminine face with long eyelashes, gentle eyes, rosy cheeks and pink lips"
        for view, words in (("front", "front view. "), ("back", "back view, seen from directly behind: the back of the head and the back of the clothes. ")):
            target = os.path.join(folder, f"{view}.png")
            if not os.path.exists(target):
                generate(STYLE + words + desc.capitalize() + ".", os.path.join(template, f"template_{view}.png"), target)
        print("done", name, flush=True)
    sheet(out, names)


if __name__ == "__main__":
    main()
