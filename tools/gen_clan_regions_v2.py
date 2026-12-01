"""Masques de régions des clans pour les planches V2 (Sabreur et Mage redessinés).

Même contrat que tools/gen_clan_regions.py : rouge = peau, vert = cheveux,
bleu = tenue, jaune = accessoires, transparent = couleur d'origine.
Les couleurs viennent des palettes fermées de tools/gen_heros_v2_*.py.
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SKIN = (255, 0, 0, 255)
HAIR = (0, 255, 0, 255)
CLOTH = (0, 0, 255, 255)
ACCENT = (255, 255, 0, 255)
NONE = (0, 0, 0, 0)

SKIN_V2 = ("#815345", "#bb8061", "#e3b58b")
REGIONS = {
    "sabreur": {
        SKIN: SKIN_V2,
        HAIR: ("#282639", "#443846", "#68505a"),
        CLOTH: ("#51404a", "#86614f", "#ba9170"),        # tunique
        ACCENT: ("#167767", "#24b595", "#9ae8cb"),       # bandeau et écharpe sarcelle
    },
    "mage": {
        SKIN: SKIN_V2,
        CLOTH: ("#253677", "#394fc5", "#7d9af5"),        # robe et capuche bleu roi
        ACCENT: ("#6d5449", "#ab8c69", "#e4c7a0"),       # laiton (fermoirs, bâton)
    },
}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def main():
    for clan, groups in REGIONS.items():
        colors = {rgb(h): region for region, hexes in groups.items() for h in hexes}
        path = ROOT / "art" / "heroes" / clan / f"{clan}_sheet.png"
        with Image.open(path) as source:
            sprite = source.convert("RGBA")
        data = list(sprite.getdata())
        mask = Image.new("RGBA", sprite.size)
        mask.putdata([colors.get((r, g, b), NONE) if a else NONE for r, g, b, a in data])
        mask.save(path.with_name(f"{clan}_sheet_regions.png"))
        opaque = sum(1 for p in data if p[3])
        covered = sum(1 for r, g, b, a in data if a and (r, g, b) in colors)
        print(f"{clan}: {covered}/{opaque} pixels opaques couverts ({100 * covered // max(opaque, 1)} %)")


if __name__ == "__main__":
    main()
