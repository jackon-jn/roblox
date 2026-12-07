"""Draws the toon Demon's classic clothing and face with painted shading (style reference: image 10 in
references/ideas/characters-and-outfits/character designs.png). The 3D pieces (hair, horns, shoulder plates, cape,
belt, boot tops) are built by art/demon/build.py; these templates cover the blocky body under them.

Usage: python demon.py <output folder>   (needs Pillow)
Writes shirt.png and pants.png (Roblox 585x559 clothing templates), face.png and grin.png (512x512, transparent).
"""
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

random.seed(3)

COAT = (40, 33, 44)
COAT_DARK = (18, 14, 22)
COAT_LIGHT = (72, 60, 80)
CRIMSON = (168, 20, 48)
CRIMSON_LIGHT = (214, 52, 78)
BLOOD = (88, 10, 30)
WHITE = (236, 232, 242)
LAVENDER = (150, 140, 175)
SILVER = (196, 200, 212)
GLOW = (255, 70, 90)

# Face rectangles of the 585x559 template: (x, y, width, height).
TORSO = {"front": (231, 74, 128, 128), "back": (427, 74, 128, 128), "right": (165, 74, 64, 128),
         "left": (361, 74, 64, 128), "up": (231, 8, 128, 64), "down": (231, 204, 128, 64)}
# The limb on the image's left is the character's right arm/leg.
RIGHT_LIMB = {"left": (19, 355, 64, 128), "back": (85, 355, 64, 128), "right": (151, 355, 64, 128),
              "front": (217, 355, 64, 128), "up": (217, 289, 64, 64), "down": (217, 485, 64, 64)}
LEFT_LIMB = {"front": (308, 355, 64, 128), "left": (374, 355, 64, 128), "back": (440, 355, 64, 128),
             "right": (506, 355, 64, 128), "up": (308, 289, 64, 64), "down": (308, 485, 64, 64)}
SIDES = ("front", "back", "left", "right")


def box(r, inset=0):
    x, y, w, h = r
    return (x + inset, y + inset, x + w - 1 - inset, y + h - 1 - inset)


def shade_face(img, r, light=0.18, ao=0.55, ao_width=7):
    """Painted shading on one face: lighter at the top, soft dark edges (baked ambient occlusion)."""
    x, y, w, h = r
    face = img.crop((x, y, x + w, y + h)).convert("RGBA")
    grad = Image.new("L", (w, h))
    gd = ImageDraw.Draw(grad)
    for j in range(h):
        gd.line((0, j, w, j), fill=int(255 * light * (1 - j / h)))
    face = Image.composite(Image.new("RGBA", (w, h), (255, 255, 255, 255)), face, grad)
    edge = Image.new("L", (w, h), 0)
    ImageDraw.Draw(edge).rectangle((ao_width, ao_width, w - 1 - ao_width, h - 1 - ao_width), fill=255)
    edge = ImageChops.invert(edge.filter(ImageFilter.GaussianBlur(ao_width * 0.8)))
    edge = edge.point(lambda v: int(v * ao))
    face = Image.composite(Image.new("RGBA", (w, h), (0, 0, 0, 255)), face, edge)
    img.paste(face, (x, y))


def strokes(d, r, colour, count, length, slant, width=2):
    """Painted fold strokes inside a face (a few, kept subtle)."""
    x, y, w, h = r
    for _ in range(max(1, count // 2)):
        sx, sy = random.uniform(x + 6, x + w - 6), random.uniform(y + 8, y + h - 8)
        d.line((sx, sy, sx + slant * length, sy + length), fill=colour, width=width)


def thick_x(d, r, colour, width, margin=0, outline=None):
    x0, y0, x1, y1 = box(r, margin)
    if outline:
        d.line((x0, y0, x1, y1), fill=outline, width=width + 4)
        d.line((x0, y1, x1, y0), fill=outline, width=width + 4)
    d.line((x0, y0, x1, y1), fill=colour, width=width)
    d.line((x0, y1, x1, y0), fill=colour, width=width)


def filigree(d, x, y, w, colour):
    """A small repeating embroidered motif along a trim."""
    for i in range(0, w - 8, 12):
        d.arc((x + i, y, x + i + 10, y + 8), 200, 340, fill=colour, width=2)
        d.point((x + i + 5, y + 6), fill=colour)


def shirt():
    img = Image.new("RGBA", (585, 559), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for r in TORSO.values():
        d.rectangle(box(r), fill=COAT)
    fx, fy, fw, fh = TORSO["front"]
    # open coat over a darker inner shirt, crimson lapels with embroidery
    d.rectangle((fx + 46, fy, fx + 82, fy + fh), fill=COAT_DARK)
    d.polygon([(fx + 30, fy), (fx + 50, fy), (fx + 48, fy + 60), (fx + 40, fy + 66)], fill=CRIMSON)
    d.polygon([(fx + 98, fy), (fx + 78, fy), (fx + 80, fy + 60), (fx + 88, fy + 66)], fill=CRIMSON)
    d.line((fx + 33, fy + 2, fx + 41, fy + 62), fill=CRIMSON_LIGHT, width=2)
    d.line((fx + 95, fy + 2, fx + 87, fy + 62), fill=CRIMSON_LIGHT, width=2)
    # white X straps with a shadow, stitched edges and a silver ring
    thick_x(d, (fx + 12, fy + 12, 104, 96), WHITE, 17, outline=COAT_DARK)
    for t in range(0, 96, 9):
        d.point((fx + 14 + t, fy + 14 + t), fill=LAVENDER)
        d.point((fx + 114 - t, fy + 14 + t), fill=LAVENDER)
    d.ellipse((fx + 52, fy + 48, fx + 76, fy + 72), outline=SILVER, width=5)
    d.rectangle((fx, fy + fh - 12, fx + fw, fy + fh), fill=BLOOD)
    filigree(d, fx + 4, fy + fh - 11, fw - 8, CRIMSON_LIGHT)
    strokes(d, (fx, fy + 70, fw, 50), COAT_DARK, 6, 14, 0.4)
    # back: crimson X with darker edge, embroidered hem
    bx, by, bw, bh = TORSO["back"]
    thick_x(d, TORSO["back"], CRIMSON, 22, margin=16, outline=BLOOD)
    d.rectangle((bx, by + bh - 12, bx + bw, by + bh), fill=BLOOD)
    filigree(d, bx + 4, by + bh - 11, bw - 8, CRIMSON_LIGHT)
    for side in ("left", "right"):
        sx, sy, sw, sh = TORSO[side]
        d.rectangle((sx, sy + sh - 12, sx + sw, sy + sh), fill=BLOOD)
        strokes(d, TORSO[side], COAT_DARK, 3, 18, 0.2)
    for name, r in TORSO.items():
        shade_face(img, r, ao=0.5 if name != "front" else 0.42)
    # arms: black coat sleeves, crimson diamond pattern band, red cuff with filigree
    for limb in (RIGHT_LIMB, LEFT_LIMB):
        for face in SIDES:
            x, y, w, h = limb[face]
            d.rectangle((x, y, x + w - 1, y + h - 1), fill=COAT)
            d.rectangle((x, y, x + w - 1, y + 36), fill=CRIMSON)  # mostly under the 3D shoulder plate
            for k in range(3):
                cx = x + 10 + k * 22
                d.polygon([(cx, y + 50), (cx + 8, y + 58), (cx, y + 66), (cx - 8, y + 58)], fill=BLOOD)
            d.rectangle((x, y + h - 22, x + w - 1, y + h - 1), fill=CRIMSON)
            d.line((x, y + h - 22, x + w, y + h - 22), fill=CRIMSON_LIGHT, width=2)
            filigree(d, x + 3, y + h - 16, w - 6, BLOOD)
            strokes(d, (x, y + 70, w, 30), COAT_DARK, 3, 10, 0.6)
        x, y, w, h = limb["up"]
        d.rectangle((x, y, x + w - 1, y + h - 1), fill=CRIMSON)
        x, y, w, h = limb["down"]
        d.rectangle((x, y, x + w - 1, y + h - 1), fill=COAT_DARK)
        for r in limb.values():
            shade_face(img, r)
    return img


def pants():
    img = Image.new("RGBA", (585, 559), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for r in TORSO.values():
        d.rectangle(box(r), fill=COAT_DARK)
    for name, r in TORSO.items():
        shade_face(img, r)
    for limb, mark in ((RIGHT_LIMB, "x"), (LEFT_LIMB, "wrap")):
        for face in SIDES:
            x, y, w, h = limb[face]
            d.rectangle((x, y, x + w - 1, y + h - 1), fill=COAT)
            strokes(d, (x, y + 10, w, 50), COAT_DARK, 4, 12, -0.5)  # knee folds
            d.rectangle((x, y + h - 26, x + w - 1, y + h - 1), fill=COAT_DARK)  # boot
            d.line((x, y + h - 26, x + w, y + h - 26), fill=COAT_LIGHT, width=2)
            if mark == "wrap":  # white bandage wrap with red stitched Xs on the left shin
                for k in range(4):
                    yy = y + 62 + k * 9
                    d.polygon([(x, yy), (x + w, yy - 4), (x + w, yy + 6), (x, yy + 10)], fill=WHITE, outline=LAVENDER)
                thick_x(d, (x + 10, y + 66, 18, 20), CRIMSON, 4)
                thick_x(d, (x + 36, y + 66, 18, 20), CRIMSON, 4)
        for end in ("up", "down"):
            x, y, w, h = limb[end]
            d.rectangle((x, y, x + w - 1, y + h - 1), fill=COAT_DARK)
        if mark == "x":  # big red X on the right shin
            fx, fy = limb["front"][:2]
            thick_x(d, (fx + 8, fy + 50, 48, 50), CRIMSON, 10, outline=BLOOD)
        for r in limb.values():
            shade_face(img, r)
    return img


def face(eyes_on=True):
    """The grin (and, unless eyes_on is False, the glowing eyes). The 3D Demon head uses the grin only: its eyes are
    Neon geometry (art/demon/build.py)."""
    img = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    glow = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    eyes = ([(78, 160), (228, 206), (210, 252), (98, 224)], [(434, 160), (284, 206), (302, 252), (414, 224)])
    d = ImageDraw.Draw(img)
    if eyes_on:
        for eye in eyes:
            g.polygon(eye, fill=(*GLOW, 200))
        img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(14)))
        d = ImageDraw.Draw(img)
        for eye in eyes:  # white slanted eyes with a red glowing core
            d.polygon(eye, fill=WHITE)
        d.polygon([(140, 198), (204, 216), (196, 236), (146, 222)], fill=GLOW)
        d.polygon([(372, 198), (308, 216), (316, 236), (366, 222)], fill=GLOW)
    # huge grin: dark mouth, two rows of sharp teeth, outlined
    mouth = [(48, 292), (464, 292), (430, 380), (256, 440), (82, 380)]
    d.polygon(mouth, fill=(60, 8, 22))
    teeth_top = 14
    for i in range(teeth_top):
        x0 = 48 + i * (416 / teeth_top)
        x1 = x0 + 416 / teeth_top
        depth = 58 + (i % 2) * 12 - abs(i - teeth_top / 2) * 2
        d.polygon([(x0, 292), (x1, 292), ((x0 + x1) / 2, 292 + depth)], fill=WHITE, outline=LAVENDER)
    for i in range(12):
        x0 = 92 + i * 27.5
        base = 384 + 46 * (1 - abs((i + 0.5) / 12 - 0.5) * 2) ** 0.8 - 40
        d.polygon([(x0, base + 30), (x0 + 27.5, base + 30), (x0 + 13.75, base - 22 - (i % 2) * 8)], fill=WHITE,
                  outline=LAVENDER)
    d.line(mouth + [mouth[0]], fill=(10, 6, 12), width=7)
    return img


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    for name, make in (("shirt", shirt), ("pants", pants), ("face", face), ("grin", lambda: face(False))):
        make().save(os.path.join(out, f"{name}.png"))
        print("wrote", os.path.join(out, f"{name}.png"))
