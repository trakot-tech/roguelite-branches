#!/usr/bin/env python3
"""Découpe les sources ImageGen de la brume et compose la planche de contrôle."""
from pathlib import Path

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
PROPS = ROOT / "art/props"
SOURCES = PROPS / "_sources"
BOARD = ROOT / "docs/controles/brume_planche.png"
# Roche du Refuge, ardoises de l'Escarpement, cuivre du Refuge et ombres.
COLORS = (
    "#222123", "#2C2C2D", "#31333A", "#39383D", "#3D3F48",
    "#424551", "#474552", "#524E5A", "#5E5560", "#675A63",
    "#725348", "#91725A", "#515E6C", "#63707D", "#6F7B88", "#788390",
)
PALETTE = Image.new("P", (1, 1))
PALETTE.putpalette([channel for color in COLORS for channel in ImageColor.getrgb(color)])
NEAREST = Image.Resampling.NEAREST


def crop_source(name, threshold):
    with Image.open(SOURCES / f"brume_{name}.png") as source:
        rgba = source.convert("RGBA")
    mask = rgba.getchannel("A").point(lambda value: 255 if value >= threshold else 0)
    box = mask.getbbox()
    if box is None:
        raise ValueError(f"Source vide : {name}")
    return rgba.crop(box)


def colorize(rgba):
    indexed = rgba.convert("RGB").quantize(palette=PALETTE, dither=Image.Dither.NONE)
    result = indexed.convert("RGBA")
    result.putalpha(rgba.getchannel("A"))
    return result


def make_props():
    atlas = Image.new("RGBA", (155, 40))
    neutral = Image.new("RGBA", (37, 30))
    stone = colorize(crop_source("piquet", 128).resize((10, 30), Image.Resampling.BOX))
    neutral.paste(stone, (9, 0))

    examinable = neutral.copy()
    ImageDraw.Draw(examinable).line((11, 16, 14, 16), fill="#788390")
    threaded = neutral.copy()
    thread = ImageDraw.Draw(threaded)
    thread.line((0, 21, 9, 17, 18, 17, 36, 20), fill="#788390")
    thread.point((35, 20), fill="#91725A")
    for cell, peg in enumerate((neutral, examinable, threaded)):
        atlas.paste(peg, (37 * cell, 0))

    net = colorize(crop_source("filet", 128).resize((44, 40), Image.Resampling.BOX))
    atlas.paste(net, (111, 0))
    return atlas


def make_veil():
    ribbon = crop_source("voile", 16)
    veil = Image.new("RGBA", (192, 48))
    for layer, height in enumerate((24, 16)):
        sample = ImageOps.mirror(ribbon) if layer == 1 else ribbon
        sample = colorize(sample.resize((192, height), Image.Resampling.BOX))
        alpha = sample.getchannel("A")
        # Fondre aux bords avant la répétition de chaque couche.
        edge = Image.new("L", (192, 1))
        edge.putdata([min(255, min(x, 191 - x) * 32) for x in range(192)])
        sample.putalpha(ImageChops.multiply(alpha, edge.resize(sample.size, NEAREST)))
        veil.paste(sample, (0, layer * 24 + (24 - height) // 2))
    return veil


def make_board(atlas, veil):
    board = Image.new("RGBA", (640, 380), "#222123")
    draw = ImageDraw.Draw(board)
    draw.text((20, 12), "BRUME DES FILETS   /   SPRITES x3", fill="#DACFC7")
    variants = (
        ("Neutre", (0, 0, 37, 30)),
        ("Examinable", (37, 0, 74, 30)),
        ("Avec brin", (74, 0, 111, 30)),
        ("Filet du Refuge", (111, 0, 155, 40)),
    )
    for index, (label, box) in enumerate(variants):
        x = 20 + index * 151
        sprite = atlas.crop(box)
        draw.rectangle((x, 36, x + 145, 172), fill="#39383D")
        board.alpha_composite(sprite.resize((sprite.width * 3, sprite.height * 3), NEAREST),
                              (x + (146 - sprite.width * 3) // 2, 166 - sprite.height * 3))
        draw.text((x, 178), label, fill="#DACFC7")

    draw.text((20, 207), "NAPPES   /   COMPOSITION A L'OPACITE DU JEU", fill="#DACFC7")
    with Image.open(ROOT / "art/environment/escarpement/far.png") as far:
        strip = far.convert("RGBA").crop((20, 170, 620, 250))
    for layer, opacity in enumerate((0.16, 0.10)):
        layer_image = veil.crop((0, layer * 24, 192, (layer + 1) * 24))
        layer_image.putalpha(layer_image.getchannel("A").point(lambda value: round(value * opacity)))
        for y in (16, 50):
            for x in range(-60 + layer * 70, strip.width, layer_image.width):
                strip.alpha_composite(layer_image, (x, y + layer * 9))
    board.alpha_composite(strip, (20, 228))
    for layer in range(2):
        layer_image = veil.crop((0, layer * 24, 192, (layer + 1) * 24))
        x = 20 + layer * 300
        board.alpha_composite(layer_image, (x, 322))
        draw.text((x, 350), f"Nappe {layer + 1} - texture seule", fill="#DACFC7")
    return board.convert("RGB")


def main():
    atlas = make_props()
    veil = make_veil()
    atlas.save(PROPS / "brume_decors.png")
    veil.save(PROPS / "brume_voile.png")
    make_board(atlas, veil).save(BOARD)


if __name__ == "__main__":
    main()
