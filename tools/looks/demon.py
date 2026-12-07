"""Draws the toon Demon's classic clothing and face (style reference: image 10 in
references/ideas/characters-and-outfits/character designs.png).

Usage: python demon.py <output folder>   (needs Pillow)
Writes shirt.png and pants.png (Roblox 585x559 clothing templates) and face.png (512x512, transparent).
Upload them with Studio MCP upload_image and put the ids in src/shared/Affinity/Looks.luau (toon.Demon).
"""
import os
import sys

from PIL import Image, ImageDraw

BLACK = (22, 18, 24)
COAT = (34, 28, 36)
SHADE = (14, 11, 16)
CRIMSON = (176, 22, 52)
DARK_RED = (98, 14, 34)
WHITE = (238, 234, 240)
SILVER = (196, 200, 210)
LEATHER = (46, 30, 28)

# Face rectangles of the 585x559 template: (x, y, width, height).
TORSO = {"front": (231, 74, 128, 128), "back": (427, 74, 128, 128), "right": (165, 74, 64, 128),
         "left": (361, 74, 64, 128), "up": (231, 8, 128, 64), "down": (231, 204, 128, 64)}
# The limb on the image's left is the character's right arm/leg.
RIGHT_LIMB = {"left": (19, 355, 64, 128), "back": (85, 355, 64, 128), "right": (151, 355, 64, 128),
              "front": (217, 355, 64, 128), "up": (217, 289, 64, 64), "down": (217, 485, 64, 64)}
LEFT_LIMB = {"front": (308, 355, 64, 128), "left": (374, 355, 64, 128), "back": (440, 355, 64, 128),
             "right": (506, 355, 64, 128), "up": (308, 289, 64, 64), "down": (308, 485, 64, 64)}


def box(r, inset=0):
    x, y, w, h = r
    return (x + inset, y + inset, x + w - 1 - inset, y + h - 1 - inset)


def fill(d, rects, color):
    for r in rects.values():
        d.rectangle(box(r), fill=color)


def thick_x(d, r, color, width, margin=0):
    x0, y0, x1, y1 = box(r, margin)
    d.line((x0, y0, x1, y1), fill=color, width=width)
    d.line((x0, y1, x1, y0), fill=color, width=width)


def trim(d, r, color, width=4):
    x0, y0, x1, y1 = box(r)
    d.rectangle((x0, y0, x1, y0 + width - 1), fill=color)
    d.rectangle((x0, y1 - width + 1, x1, y1), fill=color)


def shirt():
    img = Image.new("RGBA", (585, 559), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    fill(d, TORSO, COAT)
    fx, fy, fw, fh = TORSO["front"]
    # open coat: dark inner shirt down the middle, crimson lapels, white X straps across the chest
    d.rectangle((fx + 44, fy, fx + 84, fy + fh), fill=SHADE)
    d.polygon([(fx + 34, fy), (fx + 50, fy), (fx + 46, fy + 54)], fill=CRIMSON)
    d.polygon([(fx + 94, fy), (fx + 78, fy), (fx + 82, fy + 54)], fill=CRIMSON)
    thick_x(d, (fx + 14, fy + 14, 100, 92), WHITE, 18)
    d.rectangle((fx + 55, fy + 51, fx + 73, fy + 69), fill=SILVER)  # strap ring
    d.rectangle((fx, fy + fh - 10, fx + fw, fy + fh), fill=DARK_RED)  # hem
    # back: big crimson X, as in the back view of image 10
    thick_x(d, TORSO["back"], CRIMSON, 22, margin=18)
    trim(d, TORSO["back"], DARK_RED, 6)
    for side in ("left", "right"):
        trim(d, TORSO[side], DARK_RED, 6)
    # arms: crimson pauldron blocks with a dark diamond, black sleeves, red cuffs
    for limb in (RIGHT_LIMB, LEFT_LIMB):
        fill(d, limb, COAT)
        for face in ("front", "back", "left", "right"):
            x, y, w, h = limb[face]
            d.rectangle((x, y, x + w - 1, y + 44), fill=CRIMSON)
            d.polygon([(x + w // 2, y + 6), (x + w - 12, y + 22), (x + w // 2, y + 38), (x + 12, y + 22)], fill=DARK_RED)
            d.rectangle((x, y + 44, x + w - 1, y + 48), fill=SHADE)
            d.rectangle((x, y + h - 14, x + w - 1, y + h - 1), fill=DARK_RED)
        d.rectangle(box(limb["up"]), fill=CRIMSON)
    return img


def pants():
    img = Image.new("RGBA", (585, 559), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    fill(d, TORSO, BLACK)
    # belt all round the hips, silver buckle and a hanging chain at the front
    for face in ("front", "back", "left", "right"):
        x, y, w, h = TORSO[face]
        d.rectangle((x, y + 96, x + w - 1, y + 114), fill=LEATHER)
        d.rectangle((x, y + 96, x + w - 1, y + 97), fill=SHADE)
    fx, fy = TORSO["front"][:2]
    d.rectangle((fx + 50, fy + 92, fx + 78, fy + 118), outline=SILVER, width=5)
    for i in range(4):
        d.ellipse((fx + 60, fy + 118 + i * 3, fx + 66, fy + 124 + i * 3), outline=SILVER, width=2)
    for limb, mark in ((RIGHT_LIMB, "x"), (LEFT_LIMB, "cuff")):
        fill(d, limb, BLACK)
        for face in ("front", "back", "left", "right"):
            x, y, w, h = limb[face]
            d.rectangle((x, y + h - 18, x + w - 1, y + h - 1), fill=SHADE)  # boots
            d.rectangle((x, y + h - 20, x + w - 1, y + h - 18), fill=DARK_RED)
            if mark == "cuff":  # white wrap with red stitches on the left shin
                d.rectangle((x, y + 66, x + w - 1, y + 100), fill=WHITE)
                thick_x(d, (x + 8, y + 72, 20, 22), CRIMSON, 5)
                thick_x(d, (x + 36, y + 72, 20, 22), CRIMSON, 5)
        if mark == "x":  # big red X on the right shin
            thick_x(d, (limb["front"][0] + 8, limb["front"][1] + 56, 48, 48), CRIMSON, 10)
    return img


def face():
    img = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # angry eyes: white slants with a red core, sloping down to the middle
    d.polygon([(92, 170), (226, 212), (210, 246), (108, 222)], fill=WHITE)
    d.polygon([(420, 170), (286, 212), (302, 246), (404, 222)], fill=WHITE)
    d.polygon([(150, 204), (204, 220), (196, 236), (156, 222)], fill=CRIMSON)
    d.polygon([(362, 204), (308, 220), (316, 236), (356, 222)], fill=CRIMSON)
    # wide grin: crescent of jagged teeth
    mouth = [(70, 300), (442, 300), (400, 400), (256, 432), (112, 400)]
    d.polygon(mouth, fill=WHITE)
    d.line(mouth + [mouth[0]], fill=SHADE, width=8)
    top = [(70 + i * 31, 300) for i in range(13)]
    for i, (x, y) in enumerate(top[:-1]):
        d.polygon([(x, y), (x + 31, y), (x + 15, y + 46 + (i % 2) * 10)], outline=SHADE, fill=WHITE)
    for i in range(11):
        x = 100 + i * 29
        y = 404 - abs(i - 5) * 6
        d.polygon([(x, y), (x + 29, y), (x + 14, y - 40 - (i % 2) * 8)], outline=SHADE, fill=WHITE)
    d.line((84, 352, 428, 352), fill=SHADE, width=6)  # mouth gap
    return img


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    for name, make in (("shirt", shirt), ("pants", pants), ("face", face)):
        make().save(os.path.join(out, f"{name}.png"))
        print("wrote", os.path.join(out, f"{name}.png"))
