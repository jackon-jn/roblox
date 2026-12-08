"""Cuts per-body-part textures for a blocky R15 character from a front view and a back view of its concept art.

Usage: python paint_parts.py <crops.json> <front.png> <back.png> <out folder>   (needs Pillow)
crops.json: {"Head": {"front": [x0, y0, x1, y1], "back": [x0, y0, x1, y1], "cell": 256}, ...} in image pixels.
In the front view the character's right is on the image's LEFT; in the back view it is on the image's RIGHT.

Each part gets <Part>.png: a 3 x 2 grid of square cells, laid out
    row 0: front | back | right side (+X)
    row 1: left side (-X) | top | bottom
Background pixels are filled with skin colour. Sides blend the front's and back's vertical shading
(or the back's only, with "sides": "back", for a face whose eyes and mouth would streak); top and bottom take the
mean colour of the nearest rows.
art/demon/body_paint.py maps the box faces onto these cells with the same layout. Also writes skin.json with the
mean colour of the UpperTorso front and the hair colour (top band of the head front), used to colour 3D pieces.
"""
import json
import os
import sys

from PIL import Image, ImageStat


BG_DISTANCE = 48  # pixels this close to the background colour are filled with skin


def clean(crop, bg):
    """Replace background pixels inside a crop with the mean colour of the non-background pixels on the same row."""
    px = crop.load()
    w, h = crop.size
    for y in range(h):
        keep = [px[x, y] for x in range(w) if sum((px[x, y][i] - bg[i]) ** 2 for i in range(3)) > BG_DISTANCE**2]
        if not keep:
            continue
        mean = tuple(sum(c[i] for c in keep) // len(keep) for i in range(3))
        for x in range(w):
            if sum((px[x, y][i] - bg[i]) ** 2 for i in range(3)) <= BG_DISTANCE**2:
                px[x, y] = mean
    return crop


def shade_column(crop, size):
    """Vertical shading of a crop: the mean of its middle 40% on each row, as a 1-pixel-wide column."""
    w, h = crop.size
    middle = crop.crop((int(w * 0.3), 0, int(w * 0.7), h)).resize((1, h), Image.BOX)
    return middle.resize((1, size))


def side_cell(front_crop, back_crop, size, front_at_u1):
    """A side face: the front's and back's vertical shading blended across the face (no edge streaks)."""
    fc, bc = shade_column(front_crop, size), shade_column(back_crop, size)
    cell = Image.new("RGB", (size, size))
    for u in range(size):
        t = u / (size - 1)
        cell.paste(Image.blend(bc, fc, t if front_at_u1 else 1 - t), (u, 0))
    return cell


def end_cell(crop, size, top):
    """Top or bottom face: mean colour of the middle of the crop's first or last rows."""
    w, h = crop.size
    band = crop.crop((int(w * 0.2), 0 if top else h - 8, int(w * 0.8), 8 if top else h))
    return Image.new("RGB", (size, size), tuple(int(c) for c in ImageStat.Stat(band).mean))


def main():
    crops_path, front_path, back_path, out = sys.argv[1:5]
    os.makedirs(out, exist_ok=True)
    front = Image.open(front_path).convert("RGB")
    back = Image.open(back_path).convert("RGB")
    crops = json.load(open(crops_path))
    bg = tuple(int(c) for c in ImageStat.Stat(front.crop((10, 10, 60, 60))).mean)
    for part, c in crops.items():
        n = c.get("cell", 256)
        f = clean(front.crop(c["front"]), bg)
        b = clean(back.crop(c["back"]), bg)
        sheet = Image.new("RGB", (3 * n, 2 * n))
        sheet.paste(f.resize((n, n), Image.LANCZOS), (0, 0))
        sheet.paste(b.resize((n, n), Image.LANCZOS), (n, 0))
        sf = b if c.get("sides") == "back" else f  # what the sides take their front-edge shading from
        sheet.paste(side_cell(sf, b, n, True), (2 * n, 0))  # right side (+X): back edge left, front edge right
        sheet.paste(side_cell(sf, b, n, False), (0, n))  # left side (-X): front edge left, back edge right
        sheet.paste(end_cell(f, n, True), (n, n))
        sheet.paste(end_cell(f, n, False), (2 * n, n))
        sheet.save(os.path.join(out, f"{part}.png"))
    t = crops["UpperTorso"]["front"]
    skin = ImageStat.Stat(front.crop((t[0] + 20, t[1] + 40, t[0] + 60, t[1] + 80))).mean
    h = crops["Head"]["front"]  # hair colour: the upper band of the head, minus background and skin pixels
    w, hh = h[2] - h[0], h[3] - h[1]
    face = ImageStat.Stat(front.crop((h[0] + w // 3, h[1] + hh * 11 // 20, h[2] - w // 3, h[1] + hh * 13 // 20))).mean
    band = front.crop((h[0] + w // 8, h[1] + hh // 14, h[2] - w // 8, h[1] + hh // 4)).getdata()
    far = lambda p, c: sum((p[i] - c[i]) ** 2 for i in range(3)) > 45**2
    picked = sorted((p for p in band if far(p, bg) and far(p, face)), key=sum)
    hair = picked[len(picked) * 3 // 10] if picked else face  # a bit below the median: hair highlights skew light
    json.dump({"skin": [round(v / 255, 3) for v in skin], "hair": [round(v / 255, 3) for v in hair]},
              open(os.path.join(out, "skin.json"), "w"))
    print("wrote", len(crops), "part textures to", out)


if __name__ == "__main__":
    main()
