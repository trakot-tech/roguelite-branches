#!/usr/bin/env python3
"""Assemble the painted J8 materials into TerrainSkin's atlas layout."""

from enum import IntEnum
from math import hypot
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageEnhance, ImageOps

ROOT = Path(__file__).resolve().parents[1]
ENV = ROOT / "art" / "environment"
SOURCES = ENV / "_sources"
T = 8
SIZE = (31 * T, 11 * T)
NEAREST = Image.Resampling.NEAREST


class Row(IntEnum):
    ROCK, MASONRY, BACK, PLANK, PILLAR, POST, ROCK_B, ROCK_C, BACK_EDGE, ROCK_LEG, CRAG = range(11)


# Roche, maçonnerie, dessus de roche, ombre, fond, crête, bois.
# Rampes accordées aux panoramas et aux tuiles de STYLE.md.
PALETTES = {
    "escarpement": "455561 59606a 748476 252e39 303c48 404d5a 6b6050",
    "basses_terres": "655344 796b5c 857b5e 332a25 38332b 49463a 78614d",
    "refuge": "544343 62504a 7b6758 2b2429 342c32 453a3e 695345",
    "carrefour": "495563 60626a 78828e 272a35 343945 424a58 62565a",
    "repaire": "45394f 53445a 706173 221b29 2b2334 372c43 5b4857",
}

# Chaque fenêtre est centrée dans un échantillon peint. ROCK_C prélève
# une autre zone de la planche, avec le même sens général de strates.
SWATCHES = {
    Row.ROCK: (5, 5, 43, 43),
    Row.ROCK_B: (55, 5, 93, 43),
    Row.ROCK_C: (12, 12, 34, 34),
    Row.MASONRY: (5, 55, 43, 93),
}


def swatch(sheet, box):
    w, h = sheet.size
    x0, y0, x1, y1 = box
    gray = sheet.crop((w*x0//100, h*y0//100, w*x1//100, h*y1//100)).convert("L")
    pixels = sorted(gray.tobytes())
    lo, hi = pixels[len(pixels)//10], pixels[len(pixels)*9//10]
    gray = gray.resize((T, T), Image.Resampling.BOX)
    span = max(hi - lo, 8)
    return [round(4 * min(1, max(0, (p - lo) / span))) - 2 for p in gray.tobytes()]


def shade(rgb, delta):
    return tuple(max(0, min(255, c + delta)) for c in rgb) + (255,)


def corners(x, y):
    return ((x, y), (7-x, y), (x, 7-y), (7-x, 7-y))


def solid_tile(atlas, row, col, tone, lip, under, grain):
    rim = col < 16
    mask = col if rim else 0
    depth, vein = divmod(col - 16, 3) if not rim else (0, 0)
    masonry = row == Row.MASONRY
    for y in range(T):
        for x in range(T):
            texel = grain[y*T + x]
            value = texel * 3 - (3 if rim else 10 + 5*depth)
            value += (0, -4, 3)[vein]
            if masonry and (y % 4 == 3 or (x + 4*(y//4)) % T == 0):
                value -= 12
            pixel = shade(tone, value)
            if (mask & 2 and x == 7) or (mask & 8 and x == 0):
                pixel = shade(tone, value - 15)
            if mask & 4 and y >= 6:
                pixel = shade(under, 5*(7-y))
            if mask & 1 and (y <= 1 or (y == 2 and texel > 0)):
                pixel = shade(lip, (5, -3, -11)[y] + texel)
            for bits, (u, v) in zip((9, 3, 12, 6), corners(x, y)):
                radius = 1.5 if masonry else (4 if bits & 1 else 5.5)
                if mask & bits != bits or u >= radius or v >= radius:
                    continue
                distance = hypot(radius-u-0.5, radius-v-0.5)
                if distance > radius:
                    pixel = (0, 0, 0, 0)
                    break
                if distance > radius - 1.4:
                    pixel = shade(lip if bits & 1 else under, texel)
            atlas.putpixel((col*T+x, row*T+y), pixel)


def background_tile(atlas, row, col, tone, grain, corner_mask=0):
    for y in range(T):
        for x in range(T):
            if any(corner_mask & bit and hypot(5.5-u, 5.5-v) > 6
                   for bit, (u, v) in zip((1, 2, 4, 8), corners(x, y))):
                continue
            value = grain[(y*T+x+col) % (T*T)] * 2
            atlas.putpixel((col*T+x, row*T+y), shade(tone, value))


def wood_tiles(atlas, wood):
    for ends in range(4):
        for x in range(T):
            tip = (ends & 1 and x == 0) or (ends & 2 and x == 7)
            for y, value in enumerate((13, 1-(x % 3)*2, -5+(x % 4), -21)):
                atlas.putpixel((ends*T+x, Row.PLANK*T+y), shade(wood, -23 if tip else value))
            if (ends & 1 and x <= 1) or (ends & 2 and x >= 6):
                for y in (4, 5):
                    atlas.putpixel((ends*T+x, Row.PLANK*T+y), shade(wood, -28))
    for y in range(T):
        for x, value in ((3, -17), (4, -28)):
            atlas.putpixel((x, Row.POST*T+y), shade(wood, value))


def build_atlas(name, palette):
    rock, masonry, lip, under, back, crag, wood = [ImageColor.getrgb("#" + c) for c in palette.split()]
    with Image.open(SOURCES / f"j8_{name}_matieres.png") as sheet:
        grains = {row: swatch(sheet, box) for row, box in SWATCHES.items()}
    atlas = Image.new("RGBA", SIZE)
    for row, grain in grains.items():
        base = masonry if row == Row.MASONRY else rock
        cap = shade(masonry, 17)[:3] if row == Row.MASONRY else lip
        for col in range(1, 31):
            solid_tile(atlas, row, col, base, cap, under, grain)
    for cols, shade_delta in ((range(4), 0), ((6, 7), -9), ((8, 9), -5)):
        for col in cols:
            background_tile(atlas, Row.BACK, col, shade(back, shade_delta)[:3], grains[Row.ROCK])
    for col in range(4):
        background_tile(atlas, Row.PILLAR, col, shade(back, 4)[:3], grains[Row.MASONRY])
    for row, tone in ((Row.BACK_EDGE, shade(back, -3)[:3]),
                      (Row.ROCK_LEG, shade(back, 7)[:3]), (Row.CRAG, crag)):
        for col in range(16):
            background_tile(atlas, row, col, tone, grains[Row.ROCK_B], col)
    wood_tiles(atlas, wood)
    return atlas


def build_cave(name):
    with Image.open(SOURCES / f"j8_{name}_cave.png") as source:
        # Recadrage au format du jeu, aplats quantifiés sans tramage.
        cave = ImageOps.fit(source.convert("RGB"), (640, 360), method=NEAREST)
    cave = ImageEnhance.Color(cave).enhance(0.65)
    cave = Image.blend(Image.new("RGB", cave.size, (29, 29, 39)), cave, 0.58)
    return cave.quantize(colors=32, dither=Image.Dither.NONE).convert("RGB")


def sample_tiling(atlas):
    """Use the same edge and end selectors as the game on a small cross-section."""
    layout = (
        "RRRRRRRR............RRRRRRRRRRR",
        "RRRRRR................RRRRRRRRR",
        "RRR######..............#####RRR",
        "RRR##::::..............::::#RRR",
        "RRR#::::========......:::::#RRR",
        "RRR#::::p::::::p......:::::#RRR",
        "RR##::::p::::::p......:::::#RRR",
        "RRR##:::::::::::::::::::::##RRR",
        "RRRR##:::::::::::::::::::##RRRR",
        "RRRRRRRRRRRR::::::::RRRRRRRRRRR",
        "RRRRRRRRRRRRRRRRRRRRRRRRRRRRRRR",
        "RRRRRRRRRRRRRRRRRRRRRRRRRRRRRRR",
    )
    w, h = len(layout[0]), len(layout)

    def get(x, y):
        return layout[y][x] if 0 <= x < w and 0 <= y < h else "."

    image = Image.new("RGBA", (w*T, h*T), (28, 31, 42, 255))
    for y, line in enumerate(layout):
        for x, ch in enumerate(line):
            adj = (get(x, y-1), get(x+1, y), get(x, y+1), get(x-1, y))
            if ch in "R#":
                row = Row.MASONRY if ch == "#" else (Row.ROCK, Row.ROCK_B, Row.ROCK_C)[(x+2*y) % 3]
                col = sum(bit for bit, other in zip((1, 2, 4, 8), adj) if other not in "R#")
                if col == 0:
                    depth = min(4, min(abs(x-u)+abs(y-v) for v, line2 in enumerate(layout)
                                       for u, cell in enumerate(line2) if cell not in "R#") - 2)
                    col = 16 + max(0, depth)*3 + (x+y) % 3
            elif ch == "=":
                row, col = Row.PLANK, (adj[3] != "=") + 2*(adj[1] != "=")
            elif ch == "p":
                row, col = Row.POST, 0
            elif ch == ":":
                top, right, bottom, left = adj
                pairs = ((top, left), (top, right), (bottom, left), (bottom, right))
                corner_mask = sum(1 << i for i, pair in enumerate(pairs) if pair == (".", "."))
                row = Row.BACK_EDGE if corner_mask else Row.BACK
                if corner_mask:
                    col = corner_mask
                elif any(c in "R#" for c in adj):
                    col = 6 + x % 2
                else:
                    col = (x+y) % 4
            else:
                continue
            tile = atlas.crop((col*T, row*T, (col+1)*T, (row+1)*T))
            image.alpha_composite(tile, (x*T, y*T))
    return image


def control_board(atlases):
    board = Image.new("RGB", (1112, 2400), "#181b24")
    draw = ImageDraw.Draw(board)
    for i, (name, atlas) in enumerate(atlases.items()):
        y = 24 + i*388
        draw.text((24, y), f"{name.upper()}   |   x4", fill="#c9cbd2")
        draw.text((24, y+14), "00 - 15  Masques             16 - 30  Profondeur / veine", fill="#9499a8")
        for c in range(31):
            draw.text((31 + T*4*c, y+28), f"{c:02d}", fill="#9499a8")
        backdrop = Image.new("RGB", atlas.size)
        swatch_draw = ImageDraw.Draw(backdrop)
        for r in range(11):
            for c in range(31):
                swatch_draw.rectangle((c*T, r*T, c*T+7, r*T+7),
                                      fill=("#222632", "#2a2f3b")[(r+c) % 2])
        backdrop.paste(atlas, mask=atlas.getchannel("A"))
        board.paste(backdrop.resize((992, 352), NEAREST), (24, y+40))
        for row in Row:
            draw.text((1022, y+50+32*row), row.name, fill="#9499a8")
    draw.text((24, 1976), "BASSES TERRES   |   Exemple de pavage x4", fill="#c9cbd2")
    sample = sample_tiling(atlases["basses_terres"])
    board.paste(sample.resize((sample.width*4, sample.height*4), NEAREST), (24, 1992))
    return board


def main():
    atlases = {name: build_atlas(name, palette) for name, palette in PALETTES.items()}
    caves = {name: build_cave(name) for name in ("carrefour", "repaire")}
    board = control_board(atlases)
    for name, atlas in atlases.items():
        atlas.save(ENV / name / "terrain_j8.png")
    for name, cave in caves.items():
        cave.save(ENV / name / "cave_far.png")
    board.save(ROOT / "docs" / "controles" / "atlas_j8_planche.png")


if __name__ == "__main__":
    main()
