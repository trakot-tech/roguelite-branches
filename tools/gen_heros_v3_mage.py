#!/usr/bin/env python3
"""Exporte les cels du Mage ImageGen au format de SpriteCatalog."""

import argparse
import json
import re
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

from gen_clan_regions_v2 import ACCENT, CLOTH, HAIR, NONE, SKIN, pixels, rgb
from gen_clan_regions_v3 import mask_for as clan_mask_for
from gen_npc_sprites import largest_cluster, mask_for

ROOT = Path(__file__).resolve().parents[1]
HEROES = ROOT / "art/heroes"
SOURCES = HEROES / "_sources/mage"
CONTROL = ROOT / "docs/controles/heros_v3_mage.png"
CELL = (96, 64)
PIVOT = (48, 56)
BOLT_ORIGIN = (PIVOT[0] + 10, PIVOT[1] - 17)
# Embout du deuxième cel, à 2 px du bord nominal de la zone (60 - 36).
ZONE_TIP = (PIVOT[0] + 22, PIVOT[1] - 15)
WAND_TIP = "#7c8fa3"
NEAREST = Image.Resampling.NEAREST
V4_ROWS = ("shot_up", "shot_down", "shot_dash_exit", "beam_cast", "beam_up", "beam_down")
ROWS = (
    ("idle", 4), ("run", 6), ("jump", 1), ("fall", 1), ("cast", 2),
    ("zone_cast", 2), ("dodge", 2), ("hurt", 1), ("downed", 2), ("reviving", 2),
    ("land", 1), ("get_up", 2),
) + tuple((name, 2) for name in V4_ROWS)
SHEET_SIZE = (6 * CELL[0], len(ROWS) * CELL[1])

REGIONS = {
    SKIN: ("#795650", "#ac8070", "#ceaa94"),
    HAIR: ("#493947", "#604d58"),
    CLOTH: ("#222d56", "#293b77", "#374f9b", "#4b68b4", "#6787bc", "#a9bdc6"),
    ACCENT: ("#473a35", "#67544d", "#8c7363", "#ac9684", WAND_TIP),
}
PALETTE = ("#17131A", "#302633", "#2d2e39", "#3d4050", *(h for hexes in REGIONS.values() for h in hexes))


def read(path):
    with Image.open(path) as image:
        return image.convert("RGBA")


def tile(sheet, row, col):
    x, y = col * CELL[0], row * CELL[1]
    return sheet.crop((x, y, x + CELL[0], y + CELL[1]))


def reduce_colors(image):
    # Le contour de la source est déjà dessiné. Préserver les couleurs du bâton
    # jusque sur les bords, où son fût peut ne mesurer qu'un pixel.
    palette = Image.new("P", (1, 1))
    palette.putpalette([channel for color in PALETTE for channel in rgb(color)])
    pixels = image.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE)
    sprite = Image.new("RGBA", image.size)
    sprite.paste(pixels.convert("RGBA"), mask=largest_cluster(mask_for(image)))
    return sprite


def poses():
    # Un rectangle source et une ancre relevée sur la silhouette pour chaque cel.
    layout = json.loads((SOURCES / "cadrage.json").read_text(encoding="utf-8"))
    atlas = None
    current = None
    for row, (name, count) in enumerate(ROWS):
        source, frames = layout[name]
        if source != current:
            atlas = read(SOURCES / source)
            current = source
        if len(frames) != count:
            raise ValueError(f"{name} : {len(frames)} images au lieu de {count}")
        for col, (box, anchor, height, offset) in enumerate(frames):
            piece = atlas.crop(box)
            bounds = mask_for(piece).getbbox()
            if bounds is None:
                raise ValueError(f"{name}[{col}] : découpe source vide")
            left, top, right, bottom = bounds
            scale = height / (bottom - top)
            size = (max(1, round((right - left) * scale)), height)
            sprite = reduce_colors(piece.crop(bounds).resize(size, NEAREST))
            visible = sprite.getbbox()
            if visible is None:
                raise ValueError(f"{name}[{col}] : silhouette vide après réduction")
            x = PIVOT[0] - round((anchor - box[0] - left) * scale) + offset[0]
            y = PIVOT[1] - visible[3] + offset[1]
            yield row, col, sprite, (x, y)


def build_sheet():
    sheet = Image.new("RGBA", SHEET_SIZE)
    for row, col, sprite, (x, y) in poses():
        left, top, right, bottom = sprite.getbbox()
        if not (0 < x + left < x + right < CELL[0] and 0 < y + top < y + bottom <= PIVOT[1]):
            raise ValueError(f"{ROWS[row][0]}[{col}] : silhouette hors cadre")
        sheet.paste(sprite, (col * CELL[0] + x, row * CELL[1] + y))
    return sheet


def masks(sheet):
    white = Image.new("RGBA", sheet.size)
    white.paste("white", (0, 0, *sheet.size), sheet.getchannel("A"))
    return white, clan_mask_for(sheet, "mage")


def review(v2, v3):
    environment = ROOT / "art/environment/carrefour"
    decor = read(environment / "far.png")
    decor.alpha_composite(read(environment / "mid.png"))
    width = SHEET_SIZE[0]
    panel_w, panel_h = width * 3, CELL[1] * 3
    stride = 2 * panel_h + 26
    # La comparaison couvre les rangées de la V2. Les ajouts sont dans finition_planche.png.
    compared_rows = ROWS[:v2.height // CELL[1]]
    result = Image.new("RGB", (2 * panel_w, len(compared_rows) * stride), "#222123")
    draw = ImageDraw.Draw(result)

    for row, (name, count) in enumerate(compared_rows):
        for side, label in enumerate(("Aplat #222123", "Carrefour")):
            x, y = side * panel_w, row * stride
            draw.text((x + 8, y + 4), f"{name} ({count}) | {label} | V2 haut / V3 bas",
                      fill="white", font_size=16)
            for version, sheet in enumerate((v2, v3)):
                panel = Image.new("RGBA", (width, CELL[1]), "#222123")
                if side:
                    top = (decor.height - CELL[1]) // 2
                    panel.alpha_composite(decor.crop((0, top, width, top + CELL[1])))
                top = row * CELL[1]
                panel.alpha_composite(sheet.crop((0, top, width, top + CELL[1])))
                result.paste(panel.resize((panel_w, panel_h), NEAREST),
                             (x, y + 26 + version * panel_h))
    return result


def check_catalog():
    catalog = (ROOT / "scripts/visual/sprite_catalog.gd").read_text(encoding="utf-8")
    mage = catalog.split('&"mage": {', 1)[1].split('&"faucheuse": {', 1)[0]
    rows = re.findall(r'&"(\w+)": \{"row": (\d+), "frames": (\d+)', mage)
    expected = [(name, str(row), str(count)) for row, (name, count) in enumerate(ROWS)]
    if rows != expected:
        raise ValueError("Le cadrage du Mage ne correspond pas à SpriteCatalog")


def verify(sheet, white, regions):
    allowed = {rgb(h) for h in PALETTE}
    alpha = sheet.getchannel("A")
    assert set(alpha.tobytes()) == {0, 255}
    assert alpha.tobytes() == white.getchannel("A").tobytes()
    assert not ImageChops.subtract(regions.getchannel("A"), alpha).getbbox()
    assert set(pixels(regions)) == {SKIN, HAIR, CLOTH, ACCENT, NONE}
    assert all((r, g, b) in allowed for r, g, b, a in pixels(sheet) if a)
    for row, (name, count) in enumerate(ROWS):
        previous = set()
        for col in range(6):
            frame = tile(sheet, row, col)
            bounds = frame.getbbox()
            assert bool(bounds) == (col < count), (name, col)
            if bounds:
                assert bounds[3] <= PIVOT[1], (name, col, bounds)
                assert frame.tobytes() not in previous, (name, col, "doublon")
                previous.add(frame.tobytes())
                if name == "cast":
                    assert frame.getpixel(BOLT_ORIGIN) == (*rgb(WAND_TIP), 255), (name, col, BOLT_ORIGIN)
                if name == "zone_cast" and col == 1:
                    assert frame.getpixel(ZONE_TIP) == (*rgb(WAND_TIP), 255), (name, col, ZONE_TIP)
                if name == "idle":
                    assert 31 <= bounds[3] - bounds[1] <= 34
                if name in ("idle", "land", "get_up") or name in V4_ROWS:
                    assert bounds[3] == PIVOT[1]
                if name in V4_ROWS:
                    assert bounds[0] <= PIVOT[0] < bounds[2], (name, col, bounds)


def same_pixels(actual, expected):
    if actual.mode != expected.mode or actual.size != expected.size:
        return False
    # La planche comparative agrandie est volumineuse. Comparer par bandes
    # évite de matérialiser deux copies intégrales des pixels en Python.
    for top in range(0, actual.height, 128):
        box = (0, top, actual.width, min(top + 128, actual.height))
        if actual.crop(box).tobytes() != expected.crop(box).tobytes():
            return False
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Contrôle sans réécriture")
    args = parser.parse_args()
    check_catalog()
    sheet = build_sheet()
    white, regions = masks(sheet)
    verify(sheet, white, regions)
    mage = HEROES / "mage"
    exports = {
        mage / "mage_sheet.png": sheet,
        mage / "mage_sheet_mask.png": white,
        mage / "mage_sheet_regions.png": regions,
        CONTROL: review(read(HEROES / "_v2/mage/mage_sheet.png"), sheet),
    }
    for path, expected in exports.items():
        if args.check:
            with Image.open(path) as actual:
                if not same_pixels(actual, expected):
                    raise ValueError(f"Export divergent : {path.relative_to(ROOT)}")
        else:
            expected.save(path)
    print(f"Mage V3 : {sheet.width} × {sheet.height}, {sum(n for _, n in ROWS)} cels.")


if __name__ == "__main__":
    main()
