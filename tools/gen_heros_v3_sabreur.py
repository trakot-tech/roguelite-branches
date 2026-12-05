#!/usr/bin/env python3
"""Découpe les poses ImageGen du Sabreur et reconstruit les PNG avec Pillow."""
import argparse
import re
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

from gen_clan_regions_v2 import ACCENT, CLOTH, HAIR, NONE, SKIN
from gen_clan_regions_v3 import mask_for
from gen_npc_sprites import largest_cluster

ROOT = Path(__file__).resolve().parents[1]
HEROES = ROOT / "art/heroes"
SOURCE = HEROES / "_sources/sabreur"
V2 = HEROES / "_v2/sabreur"
LIVE = HEROES / "sabreur"
CONTROL = ROOT / "docs/controles/heros_v3_sabreur.png"
CELL = (96, 64)
PIVOT = (48, 56)
NEAREST = Image.Resampling.NEAREST
NAME = "sabreur_sheet"

# Coupures mesurées entre les silhouettes sources et abscisses
# du centre des appuis, en pixels source. Les poses aériennes gardent l'axe du bassin.
MOVEMENT = (
    (0, 350, (0, 256, 512, 768, 1024), (131, 385, 641, 892), (33, 33, 33, 33)),
    (350, 665, (0, 256, 512, 768, 1024, 1280, 1536),
     (111, 369, 627, 883, 1143, 1400), (31, 31, 30, 31, 31, 31)),
    (665, 1024, (0, 256, 480, 752, 1024, 1280),
     (132, 398, 624, 884, 1152), (25, 30, 21, 23, 30)),
)
COMBAT = (
    (0, 270, (0, 256, 535, 768), (133, 364, 630), (32, 30, 31)),
    (270, 530, (0, 256, 535, 768), (125, 360, 628), (28, 32, 31)),
    (530, 780, (0, 224, 535, 790, 1024), (121, 325, 622, 887), (30, 29, 31, 31)),
    (780, 1020, (0, 256, 535, 768), (132, 345, 631), (27, 30, 29)),
    (1020, 1270, (0, 234, 768), (119, 342), (33, 31)),
    (1270, 1536, (0, 250, 768), (112, 347), (29, 37)),
)
RECOVERY = (
    (0, 512, (0, 768, 1536), (337, 1053), (23, 22)),
    (512, 1024, (0, 768, 1536), (350, 1127), (25, 32)),
)
FINISH = ((0, 512, (0, 512, 1024, 1536), (218, 711, 1277), (24, 21, 29)),)
# Planche ImageGen V4 : contact en haut, reprise en bas. Ancres relevées entre les appuis.
V4_POSES = (
    (0, 450, (0, 440, 880, 1320, 1774), (232, 613, 1040, 1465), (41, 28, 24, 29)),
    (450, 887, (0, 440, 880, 1320, 1774), (232, 613, 1060, 1484), (37, 30, 31, 33)),
)
UPCUT = ((0, 1536, (0, 1024), (496,), (56,)),)

# Une seule rampe par matière. Les teintes d'acier, de cuir et de contour
# restent fixes dans le shader de clan.
RAMPS = (
    (NONE, "17131A", "211923 342832 382F39"),
    (NONE, "41343A", "47373C 47343A 4C3F41"),
    (NONE, "58454A", "594649 614B4C"),
    (NONE, "705750", "785D56 8E7063"),
    (NONE, "77727F", "77707B 8A848C 97939E"),
    (NONE, "AAA8AE", "A6A1AB B6B3BD C5C3C9"),
    (NONE, "D4D3D0", "D0CDD3 E3E1E3 F8F6F4"),
    (SKIN, "88605A", "A27265 B58071"),
    (SKIN, "B48771", "C6917D D0A28A E2AB90"),
    (SKIN, "D2AC92", "EAC5A9 FBD5BC FFE4C9"),
    (HAIR, "352937", "432D43 493848"),
    (HAIR, "4D3A4B", "534053 604759"),
    (HAIR, "685261", "6A5266 795F72"),
    (CLOTH, "30313F", "343241 3D3B4D 45414F"),
    (CLOTH, "494B5A", "4B4A58 595767 646171"),
    (CLOTH, "626579", "6C7382 797B8A 888899"),
    (ACCENT, "253F42", "36454C 414D52"),
    (ACCENT, "3E605F", "485255 50595E 566870"),
    (ACCENT, "60837D", "5C676A 69808A 707B82"),
)

def poses(name, row, *columns):
    return tuple((name, row, column) for column in columns)


# Les indices source sont de gauche à droite. Les dégâts sont instantanés.
# La pose de contact ouvre chaque animation d'attaque.
ROWS = (
    ("idle", poses("mouvement", 0, 0, 1, 2, 3)),
    ("run", poses("mouvement", 1, 0, 1, 2, 3, 4, 5)),
    ("jump", poses("mouvement", 2, 0)),
    ("fall", poses("mouvement", 2, 1)),
    ("attack_1", poses("combat", 0, 1, 2, 0)),
    ("attack_2", poses("combat", 1, 1, 2, 0)),
    ("attack_3", poses("combat", 2, 1, 2, 3, 0)),
    ("air_attack", poses("combat", 3, 1, 2, 0)),
    ("zone_wave", poses("combat", 4, 1, 0)),
    ("zone_upcut", (("taillade", 0, 0), ("combat", 5, 0))),
    ("dodge", poses("mouvement", 2, 2, 3)),
    ("hurt", poses("mouvement", 2, 4)),
    ("downed", poses("relevement", 0, 0, 1)),
    ("reviving", poses("relevement", 1, 0, 1)),
    ("land", poses("../finition", 0, 0)),
    ("get_up", poses("../finition", 0, 1, 2)),
)

ROWS_V4 = ROWS + tuple(
    (name, (("poses_v4", 0, col), ("poses_v4", 1, col)))
    for col, name in enumerate(("slash_up", "slash_down", "dash_exit", "precision_cut"))
)

# Coupe après la garde, sur une colonne dont la seule matière est l'acier.
# Seule cette extrémité de lame horizontale est remise à l'échelle.
# La dernière valeur est le bord droit cible de la silhouette, en pixels de case.
BLADE = {
    "attack_1": (444, 85),
    "attack_2": (441, 87),
    "attack_3": (453, 93),
    "air_attack": (443, 89),
    "zone_wave": (437, 96),
}


def read(path):
    with Image.open(path) as image:
        return image.convert("RGBA")


def rgb(hex_color):
    return tuple(bytes.fromhex(hex_color))


REFERENCE_COLORS = tuple(
    (rgb(swatch), (*rgb(output), 255))
    for _, output, swatches in RAMPS for swatch in swatches.split()
)
pixels = getattr(Image.Image, "get_flattened_data", Image.Image.getdata)


def palette_color(pixel):
    red, green, blue = pixel[:3]
    return min(REFERENCE_COLORS, key=lambda match: (
        (red - match[0][0]) ** 2 + (green - match[0][1]) ** 2 + (blue - match[0][2]) ** 2
    ))[1]


def cut(image, bounds, col, attack="", quantize=palette_color):
    top, bottom, edges, anchors, heights = bounds
    left = edges[col]
    source = image.crop((left, top, edges[col + 1], bottom))
    alpha = source.getchannel("A").point(lambda value: 255 if value >= 170 else 0)
    box = alpha.getbbox()
    if box is None:
        raise ValueError(f"Case source vide ({top}, {left})")
    source.putalpha(alpha)
    source = source.crop(box)
    scale = heights[col] / source.height
    origin = PIVOT[0] - round((anchors[col] - left - box[0]) * scale)
    size = (round(source.width * scale), heights[col])
    sprite = source.resize(size, NEAREST)
    if attack in BLADE:
        split, tip = BLADE[attack]
        split = round((split - left - box[0]) * scale)
        steel = sprite.crop((split, 0, sprite.width, sprite.height))
        length = tip - origin - split
        extended = Image.new("RGBA", (split + length, sprite.height))
        extended.paste(sprite.crop((0, 0, split, sprite.height)))
        extended.paste(steel.resize((length, sprite.height), NEAREST), (split, 0))
        sprite = extended

    mask = largest_cluster(sprite.getchannel("A"))
    sprite.putdata([
        quantize(pixel) if visible else NONE
        for pixel, visible in zip(pixels(sprite), mask.tobytes())
    ])
    frame = Image.new("RGBA", CELL)
    if origin < 0 or origin + sprite.width > CELL[0]:
        raise ValueError(f"Pose hors cadre en x ({top}, {left}, {origin}, {sprite.width})")
    frame.paste(sprite, (origin, PIVOT[1] - sprite.height))
    return frame


def atlas():
    size = (6 * CELL[0], len(ROWS_V4) * CELL[1])
    sheet = Image.new("RGBA", size)
    layouts = {"mouvement": MOVEMENT, "combat": COMBAT, "relevement": RECOVERY, "taillade": UPCUT, "../finition": FINISH,
               "poses_v4": V4_POSES}
    # Une source de 1,6 mégapixel au maximum est décodée à la fois.
    for source_name, layout in layouts.items():
        with Image.open(SOURCE / f"{source_name}.png") as image:
            for row, (attack, frames) in enumerate(ROWS_V4):
                for col, (name, source_row, source_col) in enumerate(frames):
                    if name != source_name:
                        continue
                    sprite = cut(image, layout[source_row], source_col, attack if col == 0 else "")
                    offset = (col * CELL[0], row * CELL[1])
                    sheet.paste(sprite, offset)
    white = Image.new("RGBA", size)
    white.paste("white", (0, 0, *size), sheet.getchannel("A"))
    return sheet, white, mask_for(sheet, "sabreur")


def review(v2, v3):
    flat = "#222123"
    backdrop = read(ROOT / "art/environment/carrefour/mid.png")
    width, height = v3.width, CELL[1]
    top = (backdrop.height - height) // 2
    crop = backdrop.crop((0, top, width, top + height))
    stride = 6 * height + 24
    gap = 12
    panel_width = width * 3
    comparison = Image.new("RGB", (2 * panel_width + 3 * gap, len(ROWS) * stride + 40), flat)
    caption = ImageDraw.Draw(comparison)
    for panel, title in enumerate(("Aplat #222123", "Décor du Carrefour")):
        x = gap + panel * (gap + panel_width)
        caption.text((x, 7), title, fill="white", font_size=16)
        for row, (animation, _) in enumerate(ROWS):
            y = 33 + row * stride
            caption.text((x, y), f"{animation}   V2 en haut · V3 en bas", fill="white", font_size=15)
            for version, sheet in enumerate((v2, v3)):
                tile = Image.new("RGBA", (width, height), flat)
                if panel:
                    tile.alpha_composite(crop)
                tile.alpha_composite(sheet.crop((0, row * height, width, (row + 1) * height)))
                comparison.paste(tile.resize((panel_width, 3 * height), NEAREST),
                                 (x, y + 22 + version * height * 3))
    return comparison


def check_catalog():
    catalog = (ROOT / "scripts/visual/sprite_catalog.gd").read_text()
    entry = catalog.split('&"sabreur": {', 1)[1].split("\n\t},", 1)[0]
    contract = f'"frame": Vector2i{CELL}, "pivot": Vector2i{PIVOT}'
    rows = re.findall(r'&"(\w+)": \{"row": (\d+), "frames": (\d+),', entry)
    expected = [(name, str(row), str(len(frames))) for row, (name, frames) in enumerate(ROWS_V4)]
    if contract not in entry or rows != expected:
        raise ValueError("Grille ou animations différentes du catalogue Sabreur")


def check_frames(sheet, regions):
    # Bords des zones au rang de maîtrise de base. L'onde est mesurée
    # au bord extérieur du dernier pixel visible (borne exclusive du PNG).
    reach = {"attack_1": 36, "attack_2": 38, "attack_3": 44,
             "air_attack": 40, "zone_wave": 52}
    for row, (name, frames) in enumerate(ROWS_V4):
        for col in range(6):
            w, h = CELL
            tile = sheet.crop((col * w, row * h, (col + 1) * w, (row + 1) * h))
            bounds = tile.getbbox()
            if bool(bounds) != (col < len(frames)):
                raise ValueError(f"{name}[{col}] : occupation de la case")
            if bounds and bounds[3] != PIVOT[1]:
                raise ValueError(f"{name}[{col}] : appui hors de la ligne du pivot")
            if name == "idle" and bounds and not 31 <= PIVOT[1] - bounds[1] <= 34:
                raise ValueError(f"{name}[{col}] : hauteur hors intervalle 31–34 px")
            if col == 0 and name in reach and abs(bounds[2] - PIVOT[0] - reach[name]) > 4:
                raise ValueError(f"{name} : contact hors tolérance de 4 px")
    if {color for _, color in regions.getcolors(5) or ()} != {SKIN, HAIR, CLOTH, ACCENT, NONE}:
        raise ValueError("Une région de clan manque")
    if set(sheet.getchannel("A").tobytes()) != {0, 255}:
        raise ValueError("Alpha non binaire")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Contrôle sans réécriture")
    args = parser.parse_args()
    check_catalog()
    sheet, white, regions = atlas()
    check_frames(sheet, regions)
    exports = {
        LIVE / f"{NAME}.png": sheet,
        LIVE / f"{NAME}_mask.png": white,
        LIVE / f"{NAME}_regions.png": regions,
        CONTROL: review(read(V2 / f"{NAME}.png"), sheet),
    }
    for path, expected in exports.items():
        if args.check:
            with Image.open(path) as actual:
                if (actual.size != expected.size or actual.mode != expected.mode
                        or ImageChops.difference(actual, expected).getbbox(alpha_only=False)):
                    raise ValueError(f"Export divergent : {path.relative_to(ROOT)}")
        else:
            expected.save(path)
    print(f"Sabreur V3 · {sheet.width} × {sheet.height} · {len(ROWS_V4)} rangées · "
          f"{sum(len(frames) for _, frames in ROWS_V4)} images")


if __name__ == "__main__":
    main()
