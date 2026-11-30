#!/usr/bin/env python3
"""Compile les décors natifs à partir des planches et recettes dans _sources.

Les rectangles suivent l'ordre x, y, largeur, hauteur. Les pivots locaux
utilisent les bords de pixels. La largeur de surface est en pixels natifs
et le poids est relatif aux autres décors compatibles avec le placement.
"""

import argparse
import json
import re
from pathlib import Path

from PIL import Image, ImageChops, ImageColor

from decor_planche import render_planche


ROOT = Path(__file__).resolve().parents[1]
ENV = ROOT / "art/environment"
SOURCES = ENV / "_sources"
PLANCHE = ROOT / "docs/controles/decor_planche.png"
LIEUX = ("refuge", "escarpement", "basses_terres", "carrefour", "repaire")
COLONNES = 5
CASE = 64
ANCRES = {
    "sol": lambda w, h: (w // 2, h),
    "plafond": lambda w, h: (w // 2, 0),
    "mur_gauche": lambda w, h: (0, h // 2),
    "mur_droit": lambda w, h: (w, h // 2),
    "fond": lambda w, h: (w // 2, h // 2),
}
ACCENTS = {
    "refuge": "261d21 47302c 5c4035 785748 976c54 a98266 8f8273 b7a18a 536166 657779",
    "escarpement": "202631 33343e 42434b 53606a 687676 85877e 615446 7f6c59",
    "basses_terres": "262721 464234 5b5240 716451 86765f a9977d 515748 686d58 52656a",
    "carrefour": "22232c 343742 45434b 635764 796578 927a8c 32464b 405a60 536c71 706657 8a7c67",
    "repaire": "18141e 322630 503848 644c57 805e65 947a79 424c50 58696a 726653",
}


def require(condition, context):
    if not condition:
        raise ValueError(context)


def allowed(rgb):
    r, g, b = rgb
    chroma = max(rgb) - min(rgb)
    # Accents réservés : cyan/bleu saturé et rouges/jaunes vifs.
    return not ((chroma > 54 and (g > r + 22 or b > r + 25))
                or (r >= 150 and chroma > 75 and r > b + 45))


def palette(lieu):
    with Image.open(ENV / lieu / "terrain_j8.png") as terrain:
        rock = sorted(terrain.convert("RGBA").getcolors(terrain.width * terrain.height),
                      reverse=True)
    colors = [rgb[:3] for _, rgb in rock if rgb[3] == 255 and allowed(rgb[:3])][:16]
    colors.extend(ImageColor.getrgb("#" + code) for code in ACCENTS[lieu].split())
    colors = list(dict.fromkeys(colors))
    require(all(map(allowed, colors)), f"{lieu}: palette interdite")
    indexed = Image.new("P", (1, 1))
    indexed.putpalette([v for rgb in colors for v in rgb] + list(colors[0]) * (256 - len(colors)))
    return indexed


def source_sprite(source, crop, size, indexed):
    x, y, w, h = crop
    require(w > 0 and h > 0 and x >= 0 and y >= 0
            and x + w <= source.width and y + h <= source.height, f"Découpe invalide {crop}")
    sprite = source.crop((x, y, x + w, y + h))
    binary = [0] * 128 + [255] * 128
    sprite.putalpha(sprite.getchannel("A").point(binary))
    box = sprite.getbbox()
    require(box is not None, f"Découpe vide {crop}")
    sprite = sprite.crop(box)
    factor = size / max(sprite.size)
    sprite = sprite.resize(tuple(max(1, round(n * factor)) for n in sprite.size),
                           Image.Resampling.NEAREST)
    alpha = sprite.getchannel("A")
    sprite = sprite.convert("RGB").quantize(palette=indexed, dither=Image.Dither.NONE).convert("RGBA")
    sprite.putalpha(alpha)
    box = alpha.getbbox()
    require(box is not None, f"Sprite disparu à la réduction {crop}")
    return sprite.crop(box)


def build(lieu):
    path = SOURCES / f"decor_{lieu}"
    recipe = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
    with Image.open(path.with_suffix(".png")) as raw:
        source = raw.convert("RGBA")
        require(not raw.info, f"{lieu}: métadonnées PNG dans la source")
    rows, crops = recipe["elements"], recipe["crops"]
    require(16 <= len(rows) <= 24 and len(crops) == len(rows), f"{lieu}: recette incomplète")
    indexed = palette(lieu)
    atlas = Image.new("RGBA", (COLONNES * CASE, ((len(rows) + COLONNES - 1) // COLONNES) * CASE))
    elements = []
    for i, ((name, size, anchor, layer, surface, weight), crop) in enumerate(zip(rows, crops)):
        require(0 < size <= CASE - 4, f"{lieu}/{name}: échelle invalide")
        sprite = source_sprite(source, crop, size, indexed)
        x, y = (i % COLONNES) * CASE + 2, (i // COLONNES) * CASE + 2
        w, h = sprite.size
        atlas.paste(sprite, (x, y), sprite.getchannel("A"))
        elements.append(dict(id=name, rect=[x, y, w, h], ancrage=anchor, couche=layer,
                             pivot=list(ANCRES[anchor](w, h)), surface_min=surface, poids=weight))
    return atlas, dict(largeur=atlas.width, hauteur=atlas.height, elements=elements)


def validate(lieu, atlas, manifest):
    dimensions = manifest["largeur"], manifest["hauteur"]
    require(atlas.mode == "RGBA" and all(type(n) is int for n in dimensions)
            and atlas.size == dimensions,
            f"{lieu}: mode ou dimensions invalides")
    require(all(a in (0, 255) and (not a or allowed((r, g, b)))
                for _, (r, g, b, a) in atlas.getcolors(atlas.width * atlas.height)),
            f"{lieu}: alpha ou couleur interdite")
    elements = manifest["elements"]
    require(16 <= len(elements) <= 24, f"{lieu}: nombre d’éléments invalide")
    require(sum(item["couche"] == "avant" for item in elements) <= 4,
            f"{lieu}: trop d’éléments au premier plan")
    occupancy = Image.new("L", atlas.size)
    names = set()
    for item in elements:
        name, anchor, layer = item["id"], item["ancrage"], item["couche"]
        where = f"{lieu}/{name}"
        require(re.fullmatch(r"[a-z][a-z0-9_]*", name) and name not in names, f"{where}: ID invalide")
        names.add(name)
        require(anchor in ANCRES and layer in ("arriere", "avant"), f"{where}: placement invalide")
        x, y, w, h = item["rect"]
        require(all(type(n) is int for n in (x, y, w, h)) and x >= 0 and y >= 0
                and w > 0 and h > 0 and x + w <= atlas.width and y + h <= atlas.height,
                f"{where}: rectangle hors atlas")
        box = (x, y, x + w, y + h)
        require(not occupancy.crop(box).getbbox(), f"{where}: recouvrement")
        occupancy.paste(255, box)
        require(atlas.crop(box).getbbox() == (0, 0, w, h), f"{where}: rectangle mal ajusté")
        require(all(type(n) is int for n in item["pivot"])
                and item["pivot"] == list(ANCRES[anchor](w, h)), f"{where}: pivot invalide")
        require(layer != "avant" or h <= 24, f"{where}: trop haut au premier plan")
        require(type(item["poids"]) is int and item["poids"] > 0 and
                type(item["surface_min"]) is int and item["surface_min"] >= 0,
                f"{where}: fréquence ou surface invalide")
    require(not ImageChops.subtract(atlas.getchannel("A"), occupancy).getbbox(),
            f"{lieu}: pixels opaques hors des rectangles")


def verify_png(path, expected):
    with Image.open(path) as actual:
        require(actual.mode == expected.mode and actual.size == expected.size
                and actual.tobytes() == expected.tobytes(), f"{path.name}: PNG différent de la régénération")
        require(not actual.info, f"{path.name}: métadonnées PNG inattendues")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Vérifie les fichiers sans les réécrire.")
    args = parser.parse_args()
    collections = {}
    for lieu in LIEUX:
        atlas, manifest = build(lieu)
        validate(lieu, atlas, manifest)
        collections[lieu] = (atlas, manifest)
        png = ENV / lieu / "decor.png"
        metadata = png.with_suffix(".json")
        content = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
        if args.check:
            actual = json.loads(metadata.read_text(encoding="utf-8"))
            with Image.open(png) as image:
                validate(lieu, image, actual)
            require(actual == manifest, f"{lieu}: manifeste différent de la régénération")
            verify_png(png, atlas)
        else:
            atlas.save(png)
            metadata.write_text(content, encoding="utf-8")
        print(f"{lieu}: {len(manifest['elements'])} éléments, {atlas.width}×{atlas.height}")
    planche = render_planche(ROOT, collections)
    if args.check:
        verify_png(PLANCHE, planche)
        print("Planche et atlas conformes à la régénération.")
    else:
        planche.save(PLANCHE)


if __name__ == "__main__":
    main()
