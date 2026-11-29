#!/usr/bin/env python3
"""Convertir la planche des accessoires avec python3 et Pillow."""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

from gen_environment import MATERIALS, horizontal_seam

ROOT = Path(__file__).resolve().parents[1] / "art" / "props"
NEAREST = Image.Resampling.NEAREST
INK = "#25232b"


def cutout(image, size, colors=12, tint=None):
    alpha = image.getchannel("A").point([0] * 185 + [255] * 71)
    box = alpha.getbbox()
    if box is None:
        raise ValueError("Cellule sans silhouette opaque")
    cropped = image.crop(box)
    rgb = cropped.convert("RGB").resize(size, NEAREST)
    if tint:
        shadow, light = tint
        rgb = Image.blend(rgb, ImageOps.colorize(rgb.convert("L"), shadow, light), 0.4)
    rgb = rgb.quantize(colors=colors, dither=Image.Dither.NONE).convert("RGB")
    mask = alpha.crop(box).resize(size, NEAREST)
    result = Image.new("RGBA", size)
    result.paste(rgb, mask=mask)
    result.putalpha(mask)
    return result


def save(name, frames, anchor, footprint, states, usage, manifest, **details):
    width, height = frames[0].size
    strip = Image.new("RGBA", (width * len(frames), height))
    for index, frame in enumerate(frames):
        strip.paste(frame, (index * width, 0))
    filename = f"{name}.png"
    strip.save(ROOT / filename)
    manifest[filename] = {
        "emprise": footprint,
        "ancre": anchor,
        "taille_png": list(strip.size),
        "découpage": [[width * index, 0, width, height] for index in range(len(frames))],
        "états": states,
        "usage": usage,
        **details,
    }


def faction_frames(cells, width, height, role, faction):
    tint = ("#141f28", "#87bec3") if faction == "puits" else ("#211a2a", "#c0a0c9")
    frames = []
    for index, cell in enumerate(cells):
        equipment = {"defender": 4, "raider": 8, "carrier": 6}[role]
        visible_width = width + equipment
        if role == "raider":
            visible_width = width + (9 if index == 3 else 1)
        frame = Image.new("RGBA", (32, 32))
        offset = -2 if role == "carrier" else 2
        if role == "raider" and index == 3:
            offset = 3
        sprite = cutout(cell, (visible_width, height), tint=tint)
        frame.paste(sprite, (16 - visible_width // 2 + offset, 32 - height))
        frames.append(frame)
    return frames


def cracks():
    branches = [
        ((2, 3), (5, 5), (5, 7), (9, 9), (10, 13)),
        ((5, 7), (3, 9), (2, 12)),
        ((9, 9), (12, 7), (13, 3)),
        ((10, 13), (13, 14), (14, 12)),
        ((5, 5), (8, 4), (9, 2)),
    ]
    frames = []
    for count in (1, 3, 5):
        frame = Image.new("RGBA", (16, 16))
        draw = ImageDraw.Draw(frame)
        for branch in branches[:count]:
            draw.line([(x + 1, y) for x, y in branch], fill=(155, 143, 150, 125))
        for branch in branches[:count]:
            draw.line(branch, fill=INK)
        frames.append(frame)
    return frames


def material(cell, name):
    bounds = cell.getchannel("A").point([0] * 222 + [255] * 34).getbbox()
    left, top, right, bottom = bounds
    rgb = cell.crop((left + 12, top + 12, right - 12, bottom - 12))
    rgb = rgb.convert("RGB").resize((16, 16), NEAREST)
    rgb = horizontal_seam(rgb, 2)
    rgb = horizontal_seam(rgb.transpose(Image.Transpose.TRANSPOSE), 2)
    rgb = rgb.transpose(Image.Transpose.TRANSPOSE)
    palette = list(bytes.fromhex("".join(color[1:] for color in MATERIALS[name])))
    rgb = ImageOps.autocontrast(rgb.convert("L")).convert("RGB")
    # Affectation directe par valeur pour préserver les veinures sur toute la palette.
    pixels = sorted(tuple(palette[i:i + 3]) for i in range(0, len(palette), 3))
    rgb.putdata([pixels[min(value * len(pixels) // 256, len(pixels) - 1)] for value, _, _ in rgb.get_flattened_data()])
    return rgb.convert("RGBA")


def gate(opened):
    frame = Image.new("RGBA", (24, 24))
    draw = ImageDraw.Draw(frame)
    stone = "#4b5558" if opened else "#4e4652"
    light = "#718078" if opened else "#756976"
    if not opened:
        draw.rectangle((3, 4, 20, 23), fill="#302a35")
        for x in (5, 9, 13, 17):
            draw.line((x, 5, x, 23), fill="#45404a")
    for left in (0, 21):
        draw.rectangle((left, 3, left + 2, 23), fill=INK)
        draw.line((left + 1, 4, left + 1, 23), fill=stone)
    draw.rectangle((0, 0, 23, 2), fill=INK)
    draw.line((1, 1, 22, 1), fill=light)
    for x, inward in ((1, 1), (22, -1)):
        draw.line(((x, 2), (x + inward * 3, 2), (x + inward * 2, 3),
                   (x + inward, 4), (x, 5)), fill=stone)
        draw.point((x, 4), fill=light)
        draw.point((x, 21), fill=light)
        draw.point((x, 23), fill=stone)
    draw.line((5, 2, 18, 2), fill=stone)
    if not opened:
        draw.line((3, 19, 20, 19), fill=INK)
        for x in (4, 19):
            draw.point((x, 20), fill=light)
    return frame


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("atlas", type=Path, help="planche ImageGen détourée")
    args = parser.parse_args()
    atlas = Image.open(args.atlas).convert("RGBA")
    w, h = atlas.size
    boxes = [
        [(x * w // 4, y * h // 8, (x + 1) * w // 4, (y + 1) * h // 8) for x in range(4)]
        for y in range(8)
    ]
    cells = [[atlas.crop(box) for box in row] for row in boxes]
    ROOT.mkdir(exist_ok=True)
    manifest = {}
    for faction_index, faction in enumerate(("puits", "cretes")):
        for role_index, (role, width, height) in enumerate(
            (("defender", 18, 26), ("raider", 15, 22), ("carrier", 14, 20))
        ):
            frames = faction_frames(cells[3 * faction_index + role_index], width, height, role, faction)
            last = "eau_transportée" if role == "carrier" else "attaque"
            save(f"{faction}_{role}", frames, [16, 32], [width, height],
                 ["repos", "marche_A", "marche_B", last],
                 "Profil vers la droite. Inverser horizontalement autour de l’ancre selon facing.",
                 manifest, source="scripts/world/faction_unit.gd", faction=faction, rôle=role)

    reserve, basin, pedestal, jar = cells[6]
    tank = cutout(reserve, (52, 38))
    # Garantir le dégagement de la lèvre au-delà du corps.
    empty = Image.new("RGBA", tank.size)
    empty.paste(tank.crop((0, 0, 52, 4)), (0, 0))
    empty.paste(tank.crop((0, 4, 52, 38)).resize((46, 34), NEAREST), (3, 4))
    draw = ImageDraw.Draw(empty)
    draw.rectangle((5, 6, 46, 35), fill="#30323c", outline=INK)
    draw.line((6, 35, 45, 35), fill="#5d6363")
    level = Image.new("RGBA", tank.size)
    draw = ImageDraw.Draw(level)
    draw.rectangle((6, 7, 45, 34), fill="#486473")
    draw.rectangle((8, 8, 43, 33), fill="#4c6f7c")
    draw.line((13, 14, 37, 14), fill="#587d86")
    draw.line((20, 28, 40, 28), fill="#557781")
    save("water_reserve", [empty, level], [26, 38], [46, 34], ["cadre_vide", "masque_eau"],
         "Afficher le cadre, puis rogner le masque par le haut entre y=7 et y=35 selon water/capacity. "
         "Le corps commence en (3,4), la lèvre déborde de 3 px de chaque côté.",
         manifest, source="scripts/world/water_reserve.gd")

    for index, name in enumerate(("escarpement", "basses_terres", "carrefour", "repaire")):
        save(f"breakable_{name}", [material(cells[7][index], name)], [0, 0], [16, 16], ["bloc"],
             "Répéter selon les deux axes depuis rect.position et rogner à rect.end.", manifest,
             source="scripts/world/breakable.gd")
    save("breakable_cracks", cracks(), [0, 0], [16, 16], ["légère", "moyenne", "forte"],
         "Superposer au bloc. Propositions de seuils de résistance : ≥ 3, 2, ≤ 1.",
         manifest, source="scripts/world/breakable.gd")

    save("heal_source", [cutout(basin, (22, 9))], [11, 9], [22, 8], ["vasque"],
         "Dessus d’eau à y=-9. Appliquer un alpha de 0,35 si déjà utilisée.",
         manifest, source="scripts/world/heal_source.gd")
    icon = Image.new("RGBA", (9, 9))
    draw = ImageDraw.Draw(icon)
    draw.polygon(((3, 0), (5, 0), (5, 3), (8, 3), (8, 5), (5, 5),
                  (5, 8), (3, 8), (3, 5), (0, 5), (0, 3), (3, 3)), fill="#729989", outline=INK)
    draw.line((4, 2, 4, 6), fill="#a4bcae")
    draw.line((2, 4, 6, 4), fill="#a4bcae")
    save("heal_icon", [icon], [4.5, 9], [9, 9], ["disponible"],
         "Afficher uniquement si disponible, ancre à y=-24 par rapport à celle de la vasque.",
         manifest, source="scripts/world/heal_source.gd")
    save("reward_pedestal", [cutout(pedestal, (18, 8))], [9, 8], [18, 8], ["socle"],
         "Le cristal, le numéro de joueur et la progression sont des éléments dynamiques.",
         manifest, source="scripts/world/reward_pedestal.gd")

    empty = cutout(jar, (8, 10))
    full = empty.copy()
    draw = ImageDraw.Draw(full)
    draw.polygon(((2, 2), (5, 2), (6, 3), (5, 5), (2, 5), (1, 3)), fill="#4b6c7b", outline=INK)
    draw.line((2, 3, 5, 3), fill="#70929b")
    save("lair_decor", [empty, full], [4, 10], [8, 10], ["vide", "pleine"],
         "Jarre sur l’encoche de stockage, une case pleine par charge d’eau.",
         manifest, source="scripts/world/lair_decor.gd")

    niche = Image.new("RGBA", (8, 10))
    draw = ImageDraw.Draw(niche)
    draw.polygon(((0, 9), (0, 3), (2, 0), (5, 0), (7, 3), (7, 9)), fill="#4d4055", outline=INK)
    draw.line(((1, 4), (1, 3), (3, 1), (4, 1)), fill="#706173")
    draw.polygon(((2, 8), (2, 4), (3, 3), (4, 3), (5, 4), (5, 8)), fill="#2c2636")
    draw.line((1, 8, 6, 8), fill="#5b4c5e")
    save("lair_notch", [niche], [4, 10], [8, 10], ["encoche"],
         "Variante décorative de pierre pour un emplacement libre, sur la même grille que les jarres.",
         manifest, source="scripts/world/lair_decor.gd")

    save("sector_gate", [gate(False), gate(True)], [12, 24], [24, 24], ["fermée", "ouverte"],
         "Neuf-patch à marges fixes de 6 px. Destination à rect.position − (3,4), de taille rect.size + (6,4). "
         "Le cadre déborde sur les côtés et au-dessus. Conserver le libellé et la jauge hors du sprite.",
         manifest, source="scripts/world/sector_gate.gd", marges=[6, 6, 6, 6])
    if args.atlas.resolve() == (ROOT / "_sources" / "atlas.png").resolve():
        manifest["_sources/atlas.png"] = {
            "emprise": None,
            "ancre": None,
            "taille_png": [w, h],
            "découpage": [[x0, y0, x1 - x0, y1 - y0] for row in boxes for x0, y0, x1, y1 in row],
            "états": [],
            "usage": "Planche ImageGen pour le générateur. Source de travail hors jeu.",
        }
    (ROOT / "MANIFEST.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
