#!/usr/bin/env python3
"""Dessine les icônes à l'unité de pixel et compose la planche de contrôle."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
ICONS = ROOT / "art/icons/loadout"
HEROES = ROOT / "art/heroes"
PLAN = ROOT / "docs/controles/finition_planche.png"
NEAREST = Image.Resampling.NEAREST

# Douze pixels utiles, avec une marge de deux pixels dans la case 16 × 16.
PIXELS = {
    "echo_frappe": ("Écho de frappe", "55748b 9edee4 e6fffc", """
        .........+.. ........+... .......+.... ..++++.+.+.. .+xxxx++..+.
        +xx++xx+...+ +x+##+x+...+ +x+##+x+..+. .+xxxx+..+.. ..++++..+... """),
    "fer_leste": ("Fer lesté", "53515f 9997a4 e5dcad", """
        .....++..... ....+##+.... ....+##+.... ..+++xx+++.. .+########+.
        .+##++++xx+. +###xxxxxxx+ +###xxxxxxx+ +xxxxxxxxxx+ .++++++++++. """),
    "braise_captive": ("Braise captive", "91446b d27372 f9d49a", """
        .....+...... ....+#+..... ....+x#+.... ..+.+xx#+... ..+#+xxx#+..
        .+##xxxx#+.. +##xxx#xx#+. +#xxx###x#+. .+#x#####++. ..++++++++.. """),
    "sang_froid": ("Sang-froid", "5a5687 92afdb deeaff", """
        .....+...... ....+#+..... ....+x+..... ...+#x#+.... ..+#xxx#+...
        .+#xxxxx#+.. .+xx+#+xx+.. .+x+###+x+.. ..+x+#+x+... ...+++++.... """),
    "pas_de_vent": ("Pas de vent", "497a82 78c5b7 d5f8ee", """
        ........++.. .....++++#+. ..++##xxx+.. .+#xxxx++... ...++++..++.
        .....+++###+ .++##xxxx++. .+xxxxx++... ..++++...... ....++++.... """),
    "lame_remanente": ("Lame rémanente", "635783 a593c7 eadffc", """
        ..........++ .........+#+ ........+#+. .......+#+.. ......+#+..+
        .....+#+..+. ..+.+#+..+.. ..+xx+..+... .+x+xx+..... +x+.+++..... """),
    "grimoire_reactions": ("Grimoire des réactions", "444b86 8398d0 f1d6a5", """
        .....+...... ..+++++++... .+#xxxx#x++. .+#xx#xxx+x+ .+#x###xx+x+
        .+#xx#xxx+x+ .+#xxxxxx+x+ .+########x+ ..+xxxxxxx+. ...+++++++.. """),
    "sceau_cooperation": ("Sceau de coopération", "4d7864 91b678 e0ecc3", """
        ..++++++.... .+#xxxxx+... +#x++xx#x++. +xx+.++#xx#+ +xx++x#x+x#+
        .+xxx#x+xx#+ ..+x#xx++xx+ ..+xxxxx#x+. ...++++++... ............ """),
    "taillade_montante": ("Taillade montante", "486f78 7cb5b6 e1f5ee", """
        .....+++.... ....+###+... ...+#####... ..+##+#+++.. ...+xx#+....
        ...+xx#+.... ...+x#+..... ..+x#+...... .+x#+....... +xx+........ """),
    "prison_givre": ("Prison de givre", "465e8a 7fb1d9 e6f8ff", """
        .....++..... ....+##+.... .+..+##+..+. +#++xxxx++#+ +##x#xx#x##+
        .+xx####xx+. ..+x####x+.. .+##x##x##+. ..+++xx+++.. .....++..... """),
    "onde_de_conduite": ("Onde de conduite", "8a6649 b99558 fce3aa", """
        ........++.. .....+++##+. ..++##xxx+.. .+#xxx+++... +xx+++...++.
        +x+...+++##+ +x+++##xxx+. .+##xxxx++.. ..++++++.... ............ """),
    "sel_des_cretes": ("Sel des Crêtes", "6d7f96 c9dbe8 f4fbff", """
        .....++..... ....+##+.... ...+#xx#+... ..+#xxxx#+.. .+#xx##xx#+.
        .+xx####xx+. ..+xx##xx+.. ...+xxxx+... ....+xx+.... .....++..... """),
    "lentille_du_puits": ("Lentille du Puits", "38506e 6f9fc4 d8f1ff", """
        ....++++.... ..++xxxx++.. .+x##xxxxx+. +x##xxxxxxx+ +x#xxxxxxxx+
        +xxxxxxxxxx+ +xxxxxxxx#x+ .+xxxxxxxx+. ..++xxxx++.. ....++++.... """),
}


def icons():
    ICONS.mkdir(parents=True, exist_ok=True)
    for item, (_, colors, pattern) in PIXELS.items():
        swatches = dict(zip("+x#", colors.split()))
        image = Image.new("RGBA", (16, 16))
        for y, row in enumerate(pattern.split(), 3):
            if len(row) != 12:
                raise ValueError(f"{item}: {row!r} doit faire 12 pixels")
            for x, symbol in enumerate(row, 2):
                if symbol != ".":
                    image.putpixel((x, y), (*bytes.fromhex(swatches[symbol]), 255))
        image.save(ICONS / f"{item}.png")


def plan():
    panel = Image.new("RGB", (880, 694), "#1c2028")
    ink = ImageDraw.Draw(panel)
    font_path = ROOT / "art/fonts/taille_deau_texte.ttf"
    title = ImageFont.truetype(font_path, 36)
    caption = ImageFont.truetype(font_path, 24)
    ink.text((24, 16), "Héros · atterrissage et relevé", fill="white", font=title)
    ink.text((160, 53), "Atterrissage", fill="white", font=caption)
    ink.text((385, 53), "Relevé · appui", fill="white", font=caption)
    ink.text((609, 53), "Relevé · redressement", fill="white", font=caption)
    with Image.open(ROOT / "art/environment/carrefour/mid.png") as source:
        ground = source.convert("RGB").crop((90, 110, 186, 174)).resize((192, 128), NEAREST)
    for index, (hero, row) in enumerate((("sabreur", 14), ("mage", 10))):
        y = 81 + index * 148
        ink.text((24, y + 31), hero.capitalize(), fill="white", font=caption)
        with Image.open(HEROES / hero / f"{hero}_sheet.png") as sheet:
            for i, (r, c) in enumerate(((row, 0), (row + 1, 0), (row + 1, 1))):
                x = 160 + i * 224
                tile = sheet.crop((96 * c, 64 * r, 96 * (c + 1), 64 * (r + 1)))
                large = tile.resize((192, 128), NEAREST)
                panel.paste(ground, (x, y))
                ink.line((x, y + 112, x + 191, y + 112), fill="#a18b64")
                panel.paste(large, (x, y), large)
                panel.paste(tile, (x + 112, y + 56), tile)
    ink.text((24, 383), "Équipement · 16 × 16 et agrandissement ×3", fill="white", font=title)
    for i, (item, (name, _, _)) in enumerate(PIXELS.items()):
        col, row = i % 4, i // 4
        x, y = 24 + col * 214, 430 + row * 80
        with Image.open(ICONS / f"{item}.png") as sprite:
            large = sprite.resize((48, 48), NEAREST)
            panel.paste(sprite, (x, y + 14), sprite)
            panel.paste(large, (x + 25, y), large)
        ink.text((x, y + 50), name, fill="white", font=caption)
    panel.save(PLAN)


if __name__ == "__main__":
    icons()
    plan()
