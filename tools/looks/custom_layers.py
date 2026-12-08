"""Makes the player-customisation layers from concept art:
  outfit <crops.json> <front.png> <back.png> <out>  per-part outfit textures with transparent skin (for SurfaceAppearance
      Overlay: the part's Color, i.e. the player's skin tone, shows through). Skin is keyed out by hue where the front
      concept painted it chroma green; the back reuses the front mask, mirrored. Head and hands are fully transparent.
  face <crops.json> <front.png> <out.png>  a face sticker: the head front with skin keyed out and the hair band removed.
Needs Pillow. Part textures use the same 3 x 2 cell layout as paint_parts.py.
"""
import os
import sys

from PIL import Image, ImageStat

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import paint_parts  # noqa: E402

SKIN_ONLY = {"Head", "LeftHand", "RightHand"}


def skin_alpha(crop):
    """Alpha for a front crop: 0 where green skin (also saturation/value gated), 255 elsewhere."""
    h, s_, v = crop.convert("HSV").split()
    hp, sp, vp = h.load(), s_.load(), v.load()
    alpha = Image.new("L", crop.size, 255)
    ap = alpha.load()
    w, hh = crop.size
    for y in range(hh):
        for x in range(w):
            if 40 <= hp[x, y] <= 120 and sp[x, y] > 45 and vp[x, y] > 60:  # Pillow hue 0..255: green is about 60..110
                ap[x, y] = 0
    return alpha


def fill_skin(img, alpha):
    """Copy of img with keyed (skin) pixels replaced by the mean cloth colour of their row, so the side and end
    cells, which are averaged from the crop, carry no green."""
    out = img.copy()
    px, ap = out.load(), alpha.load()
    w, h = out.size
    for y in range(h):
        cloth = [px[x, y] for x in range(w) if ap[x, y] > 0]
        if cloth:
            mean = tuple(sum(c[i] for c in cloth) // len(cloth) for i in range(3))
            for x in range(w):
                if ap[x, y] == 0:
                    px[x, y] = mean
    return out


def with_alpha(img, alpha):
    out = img.convert("RGBA")
    out.putalpha(alpha)
    return out


def outfit(crops_path, front_path, back_path, out):
    import json

    from PIL import ImageOps

    os.makedirs(out, exist_ok=True)
    crops = json.load(open(crops_path))
    front, back = Image.open(front_path).convert("RGB"), Image.open(back_path).convert("RGB")
    for part, c in crops.items():
        n = c.get("cell", 256)
        sheet = Image.new("RGBA", (3 * n, 2 * n), (0, 0, 0, 0))
        if part not in SKIN_ONLY:
            fc, bc = front.crop(c["front"]), back.crop(c["back"]).resize(front.crop(c["front"]).size)
            a = skin_alpha(fc)  # the back view's skin is not green: reuse the front mask, mirrored
            f, b = with_alpha(fc, a), with_alpha(bc, ImageOps.mirror(a))
            sheet.paste(f.resize((n, n), Image.LANCZOS), (0, 0))
            sheet.paste(b.resize((n, n), Image.LANCZOS), (n, 0))
            fc, bc = fill_skin(fc, a), fill_skin(bc, ImageOps.mirror(a))
            side_r = paint_parts.side_cell(fc, bc, n, True).convert("RGBA")
            side_l = paint_parts.side_cell(fc, bc, n, False).convert("RGBA")
            col_r = a.crop((0, 0, max(1, a.size[0] // 10), a.size[1])).resize((1, n)).resize((n, n))
            col_l = a.crop((a.size[0] * 9 // 10, 0, a.size[0], a.size[1])).resize((1, n)).resize((n, n))
            side_r.putalpha(col_r)
            side_l.putalpha(col_l)
            sheet.paste(side_r, (2 * n, 0))
            sheet.paste(side_l, (0, n))
            for top, x in ((True, n), (False, 2 * n)):
                cell = paint_parts.end_cell(fc, n, top).convert("RGBA")
                band = a.crop((0, 0, a.size[0], 6) if top else (0, a.size[1] - 6, a.size[0], a.size[1]))
                cell.putalpha(255 if ImageStat.Stat(band).mean[0] > 127 else 0)
                sheet.paste(cell, (x, n))
        sheet.save(os.path.join(out, f"{part}.png"))
    print("outfit layers ->", out)


def face(crops_path, front_path, out_png):
    import json

    h = json.load(open(crops_path))["Head"]["front"]
    head = Image.open(front_path).convert("RGB").crop(h)
    w, hh = head.size
    skin = tuple(int(c) for c in ImageStat.Stat(head.crop((w // 4, hh * 13 // 20, w * 7 // 20, hh * 3 // 4))).mean)  # cheek
    sticker = head.convert("RGBA")
    px = sticker.load()
    for y in range(hh):
        for x in range(w):
            r, g, b, _ = px[x, y]
            edge = y < hh * 3 // 10 or y > hh * 9 // 10 or x < w // 9 or x > w * 8 // 9  # hair band, neck, sides
            if edge or sum((v - skin[i]) ** 2 for i, v in enumerate((r, g, b))) < 58 * 58:
                px[x, y] = (r, g, b, 0)
    sticker.resize((512, 512), Image.LANCZOS).save(out_png)
    print("face ->", out_png)


if __name__ == "__main__":
    {"outfit": lambda a: outfit(*a), "face": lambda a: face(*a)}[sys.argv[1]](sys.argv[2:])
