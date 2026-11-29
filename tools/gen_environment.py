#!/usr/bin/env python3
"""Build the environment PNGs from the original illustration plates."""

from pathlib import Path
from random import Random

from PIL import Image, ImageColor, ImageDraw, ImageEnhance, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1] / "art" / "environment"
SOURCES = ROOT / "_sources"
SIZE = (640, 360)
NEAREST = Image.Resampling.NEAREST

# Shadow, substrate, facet, crevice, surface and surface accent.
MATERIALS = {
    "refuge": ("#2a282b", "#373032", "#463b3b", "#312a2d", "#58564c", "#6d6858"),
    "escarpement": ("#232c35", "#313c46", "#43515b", "#2b343e", "#56656a", "#6b7778"),
    "basses_terres": ("#292a29", "#383730", "#484639", "#30312c", "#5d6049", "#71725a"),
    "carrefour": ("#282c35", "#363942", "#4a4a51", "#30323c", "#5f5b5a", "#706966"),
    "repaire": ("#292432", "#382e40", "#483a4e", "#312837", "#5b4c5e", "#706173"),
}


def subdued(image):
    rgb = ImageEnhance.Color(image.convert("RGB")).enhance(0.72)
    rgb = ImageEnhance.Brightness(rgb).enhance(0.85)
    if image.mode == "RGBA":
        rgb.putalpha(image.getchannel("A"))
    return rgb


def horizontal_seam(image, span=18):
    """Bring opposing edges to the same midpoint over a narrow overlap."""
    original_mode = image.mode
    if original_mode == "RGBA":
        image = image.convert("RGBa")
    width, height = image.size
    left = image.crop((0, 0, span, height))
    right = ImageOps.mirror(image.crop((width - span, 0, width, height)))
    for x in range(span):
        overlap = (span - 1 - x) / (2 * (span - 1))
        a = left.crop((x, 0, x + 1, height))
        b = right.crop((x, 0, x + 1, height))
        image.paste(Image.blend(a, b, overlap), (x, 0))
        image.paste(Image.blend(b, a, overlap), (width - 1 - x, 0))
    return image.convert(original_mode)


def terrain(name):
    shadow, base, facet, crevice, surface, accent = MATERIALS[name]
    fill = Image.new("RGBA", (16, 16), base)
    draw = ImageDraw.Draw(fill)
    rng = Random(name)
    # Continue diagonal seams and mineral flecks across the periodic boundary.
    for x, y in ((1, 2), (9, 6), (4, 11), (14, 15)):
        for dx, dy in ((0, 0), (-16, 0), (-16, -16), (0, -16)):
            u, v = x + dx, y + dy
            draw.polygon(((u, v + 1), (u + 3, v), (u + 6, v + 1),
                          (u + 4, v + 2), (u + 1, v + 3)), fill=facet)
            draw.line(((u + 1, v + 4), (u + 4, v + 3), (u + 6, v + 2)), fill=crevice)
    for _ in range(11):
        draw.point((rng.randrange(16), rng.randrange(16)), fill=shadow)

    fill = horizontal_seam(fill, 2)
    fill = horizontal_seam(fill.transpose(Image.Transpose.TRANSPOSE), 2)
    fill = fill.transpose(Image.Transpose.TRANSPOSE)
    # Re-map overlap pixels to the material colours so the atlas fits the budget.
    material = Image.new("P", (1, 1))
    entries = [channel for color in MATERIALS[name] for channel in ImageColor.getrgb(color)]
    material.putpalette(entries + entries[:3] * (256 - len(MATERIALS[name])))
    fill = fill.convert("RGB").quantize(palette=material, dither=Image.Dither.NONE).convert("RGBA")

    cap = fill.copy()
    draw = ImageDraw.Draw(cap)
    draw.rectangle((0, 0, 15, 2), fill=surface)
    draw.line((0, 0, 15, 0), fill=accent)
    if name in {"refuge", "basses_terres"}:
        for x, depth in ((2, 3), (6, 5), (10, 3), (13, 4)):
            draw.line((x, 2, x, depth), fill=surface)
            draw.point((x + 1, 1), fill=accent)
    else:
        draw.polygon(((2, 2), (7, 2), (5, 5), (2, 4)), fill=surface)
        draw.line(((9, 1), (10, 2), (9, 4)), fill=crevice)
        draw.line((11, 2, 13, 2), fill=accent)

    platform = Image.new("RGBA", (16, 16))
    draw = ImageDraw.Draw(platform)
    draw.rectangle((0, 0, 15, 7), fill=shadow)
    draw.rectangle((0, 1, 15, 5), fill=facet)
    draw.line((0, 0, 15, 0), fill=accent)
    if name in {"refuge", "basses_terres"}:
        draw.line((1, 2, 11, 2), fill=surface)
        draw.line((5, 4, 14, 4), fill=crevice)
        for x in (3, 12):
            draw.point((x, 5), fill=shadow)
    else:
        draw.polygon(((5, 1), (11, 1), (9, 3), (4, 4)), fill=surface)
        draw.line(((5, 2), (5, 4), (3, 6)), fill=crevice)
        draw.line((10, 5, 14, 5), fill=base)

    atlas = Image.new("RGBA", (48, 16))
    for x, tile in enumerate((cap, fill, platform)):
        atlas.paste(tile, (16 * x, 0))
    return atlas


def paint_accents(name, mid):
    """Keep small narrative accents legible after palette reduction."""
    if name == "refuge":
        draw = ImageDraw.Draw(mid)
        ember = "#725348"
        light = "#91725a"
        for x, y in ((132, 179), (281, 237), (541, 274)):
            draw.rectangle((x - 2, y - 3, x + 2, y + 3), fill=ember)
            draw.line((x, y - 2, x, y + 2), fill=light)
        draw.line(((430, 306), (433, 307), (437, 303), (440, 307),
                   (445, 305), (449, 307)), fill=ember)
        draw.line((438, 305, 439, 307), fill=light)
    elif name == "carrefour":
        for box, low, high in (
            ((57, 82, 84, 145), "#31464c", "#40585d"),
            ((177, 202, 193, 235), "#31464c", "#40585d"),
            ((571, 101, 626, 124), "#4c3d4b", "#62505e"),
            ((425, 227, 456, 241), "#4c3d4b", "#62505e"),
        ):
            patch = mid.crop(box)
            light = patch.convert("L").point([0] * 58 + [255] * 198)
            fabric = ImageOps.colorize(light, low, high).convert("RGBA")
            fabric.putalpha(patch.getchannel("A"))
            mid.paste(fabric, box[:2])


def indexed_layers(name, far, mid):
    # Train one palette for both layers. Give transparent pixels no vote.
    opaque_mid = [rgb[:3] for rgb in mid.get_flattened_data() if rgb[3] >= 128]
    if not opaque_mid:
        raise ValueError("Intermediate plate contains no opaque scenery")
    samples = Image.new("RGB", (SIZE[0] * SIZE[1] + len(opaque_mid), 1))
    samples.putdata(far.get_flattened_data() + tuple(opaque_mid))
    reserved = {"refuge": 2, "carrefour": 4}.get(name, 0)
    palette = samples.quantize(colors=24 - reserved, dither=Image.Dither.NONE)

    far = far.quantize(palette=palette, dither=Image.Dither.NONE).convert("RGB")
    alpha = mid.getchannel("A").point([0] * 128 + [255] * 128)
    mid = mid.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE)
    cutout = Image.new("RGBA", SIZE)
    cutout.paste(mid.convert("RGB"), mask=alpha)
    cutout.putalpha(alpha)
    paint_accents(name, cutout)
    return far, cutout


# Bounds of the five isolated silhouettes in the second source atlas, with
# native output heights chosen to keep each location distinct in the parallax.
MID_ROWS = {
    "refuge": (0, 367, 293),
    "escarpement": (367, 652, 270),
    "basses_terres": (652, 962, 275),
    "carrefour": (962, 1254, 249),
    "repaire": (1254, 1536, 240),
}


def rebuilt_mid(name, atlas):
    top, bottom, height = MID_ROWS[name]
    crop = atlas.crop((0, top, atlas.width, bottom))
    alpha = crop.getchannel("A").point([0] * 185 + [255] * 71)
    bounds = alpha.getbbox()
    dimensions = (608, height)
    cutout = subdued(crop.crop(bounds).resize(dimensions, NEAREST))
    mask = alpha.crop(bounds).resize(dimensions, NEAREST)
    # Train on visible colours only, to keep the transparent ground out of
    # the palette. A small clear margin lets the far layer link the islands.
    rgb = cutout.convert("RGB")
    pixels = [color for color, opacity in zip(rgb.get_flattened_data(), mask.get_flattened_data()) if opacity]
    samples = Image.new("RGB", (len(pixels), 1))
    samples.putdata(pixels)
    palette = samples.quantize(colors=24, dither=Image.Dither.NONE)
    rgb = rgb.quantize(palette=palette, dither=Image.Dither.NONE).convert("RGBA")
    result = Image.new("RGBA", SIZE)
    rgb.putalpha(mask)
    result.paste(rgb, (16, SIZE[1] - height))
    return result


def seam_preview():
    preview = Image.new("RGB", (646, 670), "#1d1d25")
    draw = ImageDraw.Draw(preview)
    for index, name in enumerate(MATERIALS):
        y = index * 134
        draw.text((5, y + 2), name, fill="#d9d4cf")
        target = ROOT / name
        with Image.open(target / "far.png") as far, Image.open(target / "mid.png") as mid:
            layered = far.convert("RGBA")
            layered.alpha_composite(mid)
        tile = layered.resize((212, 119), NEAREST).convert("RGB")
        for column in range(3):
            preview.paste(tile, (5 + 212 * column, y + 14))
    preview.save(ROOT / "_controle_raccords.png")


def cavern_seam(far):
    """Let soft cave haze bridge the rock silhouettes at the repeat."""
    width, height = far.size
    span = 108
    edges = Image.new("RGB", (span * 2, height))
    edges.paste(far.crop((width - span, 0, width, height)), (0, 0))
    edges.paste(far.crop((0, 0, span, height)), (span, 0))
    haze = horizontal_seam(far.copy(), span).filter(ImageFilter.GaussianBlur(24))
    seam = Image.new("RGB", (1, height))
    seam.paste(Image.blend(haze.crop((0, 0, 1, height)),
                            haze.crop((width - 1, 0, width, height)), 0.5))
    for index in range(span * 2):
        distance = min(abs(index - span), abs(index - (span - 1))) / (span - 1)
        blend = distance * distance * (3 - 2 * distance)
        column = edges.crop((index, 0, index + 1, height))
        far.paste(Image.blend(seam, column, blend), ((width - span + index) % width, 0))
    return far.quantize(colors=24, dither=Image.Dither.NONE).convert("RGB")


def build_location(name, atlas):
    with Image.open(SOURCES / f"{name}.png") as source:
        plate = source.convert("RGBA")
    width, height = plate.size
    split = height // 2
    far = subdued(plate.crop((0, 0, width, split)).convert("RGB").resize(SIZE, NEAREST))
    mid = subdued(plate.crop((0, split, width, height)).resize(SIZE, NEAREST))
    far, _ = indexed_layers(name, horizontal_seam(far), horizontal_seam(mid))
    if name == "repaire":
        far = cavern_seam(far)
    mid = rebuilt_mid(name, atlas)
    target = ROOT / name
    target.mkdir(exist_ok=True)
    far.save(target / "far.png")
    mid.save(target / "mid.png")
    terrain(name).save(target / "tiles.png")


def main():
    with Image.open(SOURCES / "mid_v2.png") as source:
        atlas = source.convert("RGBA")
    for name in MATERIALS:
        build_location(name, atlas)
    seam_preview()
    with Image.open(SOURCES / "title.png") as source:
        title = ImageOps.fit(source.convert("RGB"), SIZE, method=NEAREST)
    title.quantize(colors=32, dither=Image.Dither.NONE).save(ROOT / "title.png")


if __name__ == "__main__":
    main()
