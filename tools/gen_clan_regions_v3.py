"""Masques de régions des clans pour les planches V3 (ImageGen découpées).

Les planches V3 réutilisent les mêmes teintes sombres dans plusieurs zones : un
masque par couleur exacte (gen_clan_regions_v2.py) éparpille les régions pixel
par pixel et la recoloration paraît bruitée. Ici, chaque pixel est classé par
teinte, puis un filtre majoritaire 3×3 rend les régions continues.
Contrat inchangé : rouge = peau, vert = cheveux, bleu = tenue, jaune = accessoires.
Usage : python3 tools/gen_clan_regions_v3.py sabreur [mage]
"""
import colorsys
import sys
from collections import Counter
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CELL_W, CELL_H = 96, 64
COLORS = {1: (255, 0, 0, 255), 2: (0, 255, 0, 255), 3: (0, 0, 255, 255), 4: (255, 255, 0, 255)}
NONE, SKIN, HAIR, CLOTH, ACCENT = 0, 1, 2, 3, 4


def classify(r, g, b, accent_hues, clan="sabreur"):
    h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    deg = h * 360
    if v < 0.16:                       # contour
        return NONE
    if s < 0.12 and v > 0.62:          # acier, reflets, liseré clair
        return NONE
    skin_v = 0.62 if clan == "mage" else 0.45
    if 8 <= deg <= 42 and 0.22 <= s <= 0.75 and v >= skin_v:
        return SKIN
    if clan == "mage" and (deg <= 45 or deg >= 340) and s >= 0.18:
        return HAIR if v < 0.36 else ACCENT   # cheveux bruns sombres / bois du bâton
    lo, hi = accent_hues
    if lo <= deg <= hi and s >= 0.14:
        return ACCENT
    return CLOTH


def cell_labels(px, ox, oy, accent_hues, clan="sabreur"):
    lab = {}
    top = None
    for y in range(CELL_H):
        for x in range(CELL_W):
            r, g, b, a = px[ox + x, oy + y]
            if a:
                lab[(x, y)] = classify(r, g, b, accent_hues, clan)
                top = y if top is None else top
    if top is None:
        return lab
    # Cheveux (Sabreur) : tenue sombre dans le haut de la tête. Le Mage porte un chapeau : cheveux par teinte.
    for (x, y), k in list(lab.items()):
        if clan == "sabreur" and k == CLOTH and y <= top + 5:
            lab[(x, y)] = HAIR
    smooth = {}
    for (x, y), k in lab.items():
        if k == NONE:
            smooth[(x, y)] = NONE
            continue
        votes = Counter(lab.get((x + dx, y + dy)) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        votes.pop(None, None)
        votes.pop(NONE, None)
        best, n = votes.most_common(1)[0]
        smooth[(x, y)] = best if n >= 4 and best != k and votes[k] <= 2 else k
    return smooth


def mask_for(sheet, clan):
    accent_hues = (140, 205) if clan == "sabreur" else (400, 400)  # Mage : accents = bois (par teinte, ci-dessus)
    px = sheet.load()
    mask = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
    mp = mask.load()
    for oy in range(0, sheet.height, CELL_H):
        for ox in range(0, sheet.width, CELL_W):
            for (x, y), k in cell_labels(px, ox, oy, accent_hues, clan).items():
                if k:
                    mp[ox + x, oy + y] = COLORS[k]
    return mask


def build(clan):
    path = ROOT / "art" / "heroes" / clan / f"{clan}_sheet.png"
    with Image.open(path) as src:
        mask = mask_for(src.convert("RGBA"), clan)
    mask.save(path.with_name(f"{clan}_sheet_regions.png"))
    print(clan, "masque écrit")


if __name__ == "__main__":
    for name in sys.argv[1:] or ["sabreur"]:
        build(name)
