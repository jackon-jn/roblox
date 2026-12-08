"""Draws the affinity eye overlays: glowing slanted eyes as transparent 512 px decals, placed where the face stickers
put their eyes. Usage: python eyes.py <out folder>   (needs Pillow). Writes eyes_<colour>.png.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from custom_layers import head_atlas  # noqa: E402  (the decal follows the head UVs: front = top-left cell)

COLOURS = {"yellow": (255, 220, 70), "red": (255, 40, 50), "cyan": (90, 240, 255), "violet": (190, 110, 255),
           "gold": (255, 200, 90)}
EYES = [[(84, 190), (196, 222), (190, 268), (98, 250)], [(428, 190), (316, 222), (322, 268), (414, 250)]]

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
for name, (r, g, b) in COLOURS.items():
    img = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    glow = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for eye in EYES:
        gd.polygon(eye, fill=(r, g, b, 220))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(16)))
    d = ImageDraw.Draw(img)
    for eye in EYES:
        d.polygon(eye, fill=(min(255, r + 40), min(255, g + 40), min(255, b + 40), 255), outline=(30, 10, 14, 255))
    head_atlas(img).save(os.path.join(out, f"eyes_{name}.png"))
print("eyes ->", out)
