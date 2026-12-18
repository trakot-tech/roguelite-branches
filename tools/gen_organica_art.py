#!/usr/bin/env python3
"""Exporte les planches sources vers les textures nearest d’Organica (Pillow)."""
from pathlib import Path
from PIL import Image, ImageDraw

ENV = Path(__file__).resolve().parents[1] / "art/environment"
SOURCES = ENV / "_sources"
OUT = ENV / "organica"
NEAREST = Image.Resampling.NEAREST


def alpha_binary(image, threshold=152, colors=23):
    alpha = image.getchannel("A").point(lambda x: 255 if x >= threshold else 0)
    # Les pixels transparents ne laissent pas de frange ni de RVB caché.
    rgb = image.convert("RGB").quantize(colors=colors, dither=Image.Dither.NONE).convert("RGB")
    result = Image.new("RGBA", image.size)
    result.paste(rgb.convert("RGBA"), mask=alpha)
    return result


def far_texture(img):
    img = img.convert("RGB").resize((640, 360), NEAREST)
    # Filet de raccord progressif à la couture, puis quantification sans trame.
    for y in range(360):
        at_l, at_r = img.getpixel((0, y)), img.getpixel((639, y))
        target = tuple((l + r) // 2 for l, r in zip(at_l, at_r))
        for x in range(37):
            t = (1 - x / 37) ** 2
            for i in (x, 639 - x):
                src = img.getpixel((i, y))
                img.putpixel((i, y), tuple(round(c * (1 - t) + d * t) for c, d in zip(src, target)))
    return img.quantize(colors=28, dither=Image.Dither.NONE).convert("RGB")


def mid_texture(img):
    img = alpha_binary(img.convert("RGBA").resize((640, 360), NEAREST))
    # Les bourrelets aux deux fins se résorbent avant les marges transparentes.
    for x in range(40):
        y_cut = 360 if x < 16 else round(360 - 112 * ((x - 16) / 24) ** 1.6)
        for i in (x, 639 - x):
            img.paste((0, 0, 0, 0), (i, 0, i + 1, y_cut))
    return img


def heart_texture(src):
    src = src.convert("RGBA")
    box = src.getchannel("A").point(lambda a: 255 if a >= 152 else 0).getbbox()
    src = alpha_binary(src.crop(box).resize((48, 57), NEAREST), colors=25)
    sheet = Image.new("RGBA", (256, 64))
    for f, (width, height) in enumerate(((48, 57), (54, 51), (47, 59), (51, 56))):
        pose = src.resize((width, height), NEAREST)
        sheet.paste(pose, (f * 64 + (64 - width) // 2, (64 - height) // 2))
    return sheet


def terrain_sheet():
    """Grille dessinée à la main : une lèvre sans décalage d'appui, puis fibres."""
    out = Image.new("RGBA", (48, 16))
    d = ImageDraw.Draw(out)
    fill = ["#2b1928", "#362132", "#472637", "#532f3c", "#643b48", "#83596a", "#9d7580"]
    d.rectangle((0, 0, 31, 15), fill=fill[2])
    for y in range(16):
        for x in range(16):
            p = (2 * x - (y % 4) + (y // 4) * 4) % 16
            grain = 1 if (x + 2 * y) % 11 < 3 else 0
            d.point((16 + x, y), fill=fill[(2 if p < 7 else 1) + grain])
            if y > 3:
                d.point((x, y), fill=fill[(3 if p < 6 else 2) - int(y > 9) + grain])
    for x in range(16):
        thickness = (3, 3, 4, 4, 5, 6, 5, 4, 3, 3, 4, 4, 5, 4, 3, 3)[x]
        d.line((x, 0, x, thickness), fill=fill[4])
        d.point((x, 0), fill=fill[5 if x % 7 not in (2, 3) else 6])
        d.point((x, thickness), fill=fill[2])
        d.point((x, 1 + x % 2), fill=fill[5])
        d.point((x, 10 + (x // 2 + 1) % 5), fill=fill[4 if x % 6 < 3 else 3])
        xx = x + 32
        d.line((xx, 0, xx, 6 - int(x % 7 < 2)), fill=fill[3])
        d.line((xx, 0, xx, 1 + ((x + 1) % 5 < 3)), fill=fill[5])
        d.point((xx, 0), fill=fill[6])
        d.point((xx, 6 - int(x % 7 < 2)), fill=fill[0])
    return out


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for kind, function in (("far", far_texture), ("mid", mid_texture), ("heart", heart_texture)):
        with Image.open(SOURCES / f"organica_{kind}.png") as src:
            function(src).save(OUT / f"{kind}.png", optimize=True)
    terrain_sheet().save(OUT / "tiles.png", optimize=True)
