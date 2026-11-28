#!/usr/bin/env python3
"""Générateur de la planche pixel art V1 (unité 9) — Roguelite Branches.

Tout est dessiné pixel par pixel par ce script (aucune image source, aucune IA, aucune reprise
d'un autre jeu). Relancer le script régénère à l'identique :
  - art/<groupe>/<id>/<id>_sheet.png       (une rangée par animation, cadres de taille fixe)
  - art/<groupe>/<id>/<id>_sheet_mask.png  (silhouette blanche, pour les éclairs/clignotements codés)
  - scripts/visual/sprite_catalog.gd       (métadonnées : cadre, pivot, animations)
  - docs/media_v1/planche_v1_x4.png        (planche de revue agrandie x4, hors jeu)

Convention : coordonnées relatives au pivot (pieds), x vers l'avant (sources tournées à droite),
y négatif vers le haut ; la rangée de pixels des pieds est y = -1.

Usage : python3 tools/gen_sprites.py   (nécessite Pillow)
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent

# ----------------------------------------------------------------------------- palette
# Héros : couleurs froides. Ennemis : bruns / violets. Aucun rouge/orange (réservé au danger),
# aucun jaune vif (couleur du danger en mode daltonisme), aucun blanc pur en grande surface.
OUT_HERO = (18, 20, 34, 255)
OUT_ENEMY = (32, 18, 26, 255)

S = {  # Sabreur
    "tun_d": (30, 104, 92), "tun_m": (48, 156, 128), "tun_l": (104, 210, 174),
    "band": (172, 242, 218), "band_d": (104, 186, 166),
    "pant_d": (38, 46, 70), "pant_m": (58, 70, 102), "boot": (26, 28, 42),
    "belt": (28, 32, 50), "buckle": (168, 178, 196),
    "skin_d": (190, 146, 122), "skin": (230, 194, 164),
    "hair": (24, 28, 44), "hair_l": (54, 60, 86),
    "blade": (228, 236, 246), "hilt": (44, 42, 74), "tsuba": (118, 128, 150),
    "swoosh": (214, 242, 255),
}
M = {  # Mage
    "robe_d": (38, 60, 146), "robe_m": (66, 112, 216), "robe_l": (118, 166, 252),
    "hood_d": (28, 42, 112), "hood_m": (48, 80, 176), "rim": (138, 188, 255),
    "trim": (188, 230, 255), "skin": (238, 218, 202), "skin_d": (200, 172, 158),
    "hair": (218, 226, 240), "eye": (22, 30, 60),
    "book": (34, 58, 108), "book_l": (62, 98, 164), "page": (226, 232, 240), "glyph": (140, 232, 255),
    "glow": (176, 240, 255), "foot": (28, 32, 58),
}
G = {  # Grunt
    "fur_d": (82, 60, 42), "fur_m": (126, 96, 68), "fur_l": (166, 130, 92),
    "leath": (58, 42, 34), "bone": (212, 202, 178), "bone_d": (156, 144, 120),
    "eye": (214, 198, 255), "wood": (94, 66, 42), "wood_d": (60, 40, 26), "stud": (128, 122, 118),
    "swoosh": (236, 228, 214),
}
L = {  # Lanceur
    "clk_d": (64, 56, 88), "clk_m": (100, 92, 126), "clk_l": (140, 132, 166),
    "mask": (218, 210, 194), "mask_d": (160, 150, 140), "eye": (198, 168, 255),
    "leg": (48, 42, 58), "stone": (92, 88, 98), "stone_l": (130, 126, 136), "strap": (78, 58, 46),
}
P = {  # Chef du Puits
    "arm_d": (66, 60, 54), "arm_m": (106, 97, 86), "arm_l": (146, 136, 122),
    "cloth": (62, 50, 44), "cloth_l": (88, 72, 62), "gem": (72, 122, 126), "eye": (208, 188, 255),
    "leg": (52, 46, 42),
}
C = {  # Chef des Crêtes
    "lea_d": (72, 46, 62), "lea_m": (104, 72, 90), "lea_l": (138, 104, 122),
    "crest": (224, 216, 198), "crest_d": (166, 156, 138), "helm": (118, 110, 120), "helm_l": (158, 150, 160),
    "sash": (118, 88, 58), "eye": (212, 194, 255), "leg": (54, 40, 50), "skin": (176, 138, 120),
}


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


# ----------------------------------------------------------------------------- cadre
class Frame:
    def __init__(self, w: int, h: int, px: int, py: int):
        self.w, self.h, self.px, self.py = w, h, px, py
        self.pix = [[None] * w for _ in range(h)]

    def put(self, x, y, c, a=255):
        X, Y = self.px + int(x), self.py + int(y)
        if 0 <= X < self.w and 0 <= Y < self.h:
            self.pix[Y][X] = rgba(c, a) if len(c) == 3 else c

    def get(self, x, y):
        X, Y = self.px + int(x), self.py + int(y)
        if 0 <= X < self.w and 0 <= Y < self.h:
            return self.pix[Y][X]
        return None

    def rect(self, x0, y0, x1, y1, c, a=255):
        for y in range(min(y0, y1), max(y0, y1) + 1):
            for x in range(min(x0, x1), max(x0, x1) + 1):
                self.put(x, y, c, a)

    def line(self, x0, y0, x1, y1, c, w=1, a=255):
        x0, y0, x1, y1 = round(x0), round(y0), round(x1), round(y1)
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        o = w // 2
        while True:
            for yy in range(w):
                for xx in range(w):
                    self.put(x0 + xx - o, y0 + yy - o, c, a)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def poly(self, pts, c, a=255):
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        for y in range(math.floor(min(ys)), math.ceil(max(ys)) + 1):
            for x in range(math.floor(min(xs)), math.ceil(max(xs)) + 1):
                if _inside(x + 0.5, y + 0.5, pts):
                    self.put(x, y, c, a)

    def outline(self, c):
        add = []
        for Y in range(self.h):
            for X in range(self.w):
                if self.pix[Y][X] is not None:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    XX, YY = X + dx, Y + dy
                    if 0 <= XX < self.w and 0 <= YY < self.h:
                        p = self.pix[YY][XX]
                        if p is not None and p[3] == 255 and p != c:
                            add.append((X, Y))
                            break
        for X, Y in add:
            self.pix[Y][X] = c

    def ghost(self, shift_x, c, a):
        """Image rémanente (esquive) : silhouette décalée, dessinée seulement sur le vide."""
        src = [row[:] for row in self.pix]
        for Y in range(self.h):
            for X in range(self.w):
                XX = X - shift_x
                if 0 <= XX < self.w and src[Y][XX] is not None and self.pix[Y][X] is None:
                    self.pix[Y][X] = rgba(c, a)

    def image(self) -> Image.Image:
        img = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        for Y in range(self.h):
            for X in range(self.w):
                p = self.pix[Y][X]
                if p is not None:
                    img.putpixel((X, Y), p)
        return img


def _inside(x, y, pts):
    n, ins, j = len(pts), False, len(pts) - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi + 1e-9) + xi:
            ins = not ins
        j = i
    return ins


def arc(f, cx, cy, rx, ry, a0, a1, w, a, c, steps=40):
    """Traînée de coup : arc d'ellipse (angles en degrés, 0 = avant, positif = vers le haut)."""
    for i in range(steps + 1):
        t = math.radians(a0 + (a1 - a0) * i / steps)
        for k in range(w):
            r = 1.0 - k / max(rx, 1)
            x = cx + math.cos(t) * rx * r
            y = cy - math.sin(t) * ry * r
            if f.get(x, y) is None:
                f.put(x, y, c, a)


def vec(ang, length):
    t = math.radians(ang)
    return math.cos(t) * length, -math.sin(t) * length


def leg(f, hip, knee, foot, cm, cboot, w=3, toe=1):
    f.line(hip[0], hip[1], knee[0], knee[1], cm, w)
    f.line(knee[0], knee[1], foot[0], foot[1] - 1, cm, w)
    f.rect(foot[0] - 1, foot[1] - 1, foot[0] + 1 + toe, foot[1], cboot)


def knee_of(hip, foot, bend=2):
    return ((hip[0] + foot[0]) / 2 + bend, (hip[1] + foot[1]) / 2)


# ----------------------------------------------------------------------------- Sabreur
def sabreur(f: Frame, p: dict):
    hy = p.get("hip", -12) + p.get("bob", 0)
    lean = p.get("lean", 0)
    bf, ff = p.get("bf", (-3, -1)), p.get("ff", (3, -1))
    hip_b, hip_f = (-1, hy + 1), (1, hy + 1)
    # bras arrière (derrière le corps)
    if "bhand" in p:
        sh = (-2 + lean, hy - 9)
        bh = p["bhand"]
        f.line(sh[0], sh[1], bh[0], bh[1], S["tun_d"], 2)
        f.rect(bh[0], bh[1], bh[0] + 1, bh[1] + 1, S["skin_d"])
    # jambes
    leg(f, hip_b, p.get("bk", knee_of(hip_b, bf)), bf, S["pant_d"], S["boot"])
    leg(f, hip_f, p.get("fk", knee_of(hip_f, ff)), ff, S["pant_m"], S["boot"])
    # tunique + jupe fendue
    for y in range(hy - 10, hy + 1):
        sh = round(lean * (hy - y) / 10)
        for x in range(-4, 4):
            col = S["tun_d"] if x == -4 else (S["tun_l"] if x >= 2 else S["tun_m"])
            f.put(x + sh, y, col)
    # revers croisé de la tunique
    for i in range(5):
        f.put(2 - i + round(lean * (10 - i) / 10), hy - 10 + i, S["tun_d"])
    f.rect(-4, hy - 1, 3, hy, S["belt"])
    f.put(2, hy - 1, S["buckle"])
    sk = p.get("skirt", 0)
    f.rect(-4, hy + 1, 3, hy + 2, S["tun_m"])
    f.rect(-4 + sk, hy + 3, -1 + sk, hy + 3, S["tun_d"])
    f.rect(1, hy + 3, 3 + max(sk, 0), hy + 3, S["tun_m"])
    # tête
    hx, top = lean + p.get("head_dx", 0), hy - 18
    f.rect(hx - 3, top, hx + 3, top + 7, S["skin"])
    f.rect(hx - 3, top, hx + 3, top + 1, S["hair"])
    f.rect(hx - 3, top + 2, hx - 1, top + 6, S["hair"])
    f.put(hx - 2, top + 7, S["hair"])
    f.put(hx + 1, top, S["hair_l"])
    f.rect(hx - 2, top - 2, hx - 1, top - 1, S["hair"])  # chignon
    f.put(hx - 3, top - 1, S["hair"])
    f.rect(hx - 3, top + 2, hx + 3, top + 2, S["band"])  # bandeau
    f.put(hx + 2, top + 4, S["hair"])  # œil
    f.put(hx + 4, top + 5, S["skin"])  # nez
    f.rect(hx - 1, top + 6, hx - 1, top + 7, S["skin_d"])
    if p.get("ouch"):
        f.put(hx + 3, top + 6, S["hair"])
    # pans du bandeau qui flottent
    tails = [
        [(-4, 2), (-5, 2), (-6, 3), (-7, 3), (-8, 4)],
        [(-4, 2), (-5, 2), (-6, 2), (-7, 3), (-8, 3)],
        [(-4, 2), (-5, 3), (-6, 3), (-7, 4), (-8, 4)],
        [(-4, 2), (-5, 2), (-6, 1), (-7, 1), (-8, 0), (-9, 0)],  # vitesse
        [(-4, 2), (-5, 3), (-5, 4), (-6, 5)],  # retombés
    ][p.get("scarf", 0)]
    for i, (tx, ty) in enumerate(tails):
        f.put(hx + tx, top + ty, S["band"] if i < 3 else S["band_d"])
        if i in (1, 2):
            f.put(hx + tx, top + ty + 1, S["band_d"])
    # bras avant + katana
    hand = p.get("hand", (5, hy - 3))
    sh = (1 + lean, hy - 9)
    el = ((sh[0] + hand[0]) / 2, max(sh[1], hand[1]) + 1) if hand[1] > sh[1] - 2 else ((sh[0] + hand[0]) / 2 - 1, (sh[1] + hand[1]) / 2)
    f.line(sh[0], sh[1], el[0], el[1], S["tun_m"], 2)
    f.line(el[0], el[1], hand[0], hand[1], S["tun_l"], 2)
    if p.get("blade") is not None:
        ang, ln = p["blade"]
        dx, dy = vec(ang, 1.0)
        hx0, hy0 = hand[0] + 0.5, hand[1] + 0.5
        f.line(hx0 - dx * 3, hy0 - dy * 3, hx0, hy0, S["hilt"], 1)
        px_, py_ = -dy, dx
        f.line(hx0 + dx + px_ * 1.5, hy0 + dy + py_ * 1.5, hx0 + dx - px_ * 1.5, hy0 + dy - py_ * 1.5, S["tsuba"], 1)
        f.line(hx0 + dx * 2, hy0 + dy * 2, hx0 + dx * ln, hy0 + dy * ln, S["blade"], 1)
    f.rect(hand[0], hand[1], hand[0] + 1, hand[1] + 1, S["skin"])
    f.outline(OUT_HERO)
    if "arc" in p:
        arc(f, *p["arc"], S["swoosh"])


def sabreur_downed(f: Frame, p: dict):
    b = p.get("breath", 0)
    f.line(-6, -1, 14, -1, S["blade"])  # katana tombé
    f.rect(-8, -1, -6, -1, S["hilt"])
    f.rect(4, -4, 12, -2, S["pant_m"])
    f.rect(4, -2, 12, -2, S["pant_d"])
    f.rect(13, -5, 14, -2, S["boot"])
    f.rect(-7, -6 - b, 3, -2, S["tun_m"])
    f.rect(-7, -6 - b, 3, -6 - b, S["tun_l"])
    f.rect(-7, -2, 3, -2, S["tun_d"])
    f.rect(2, -6 - b, 2, -2, S["belt"])
    f.rect(-15, -7, -9, -2, S["skin"])
    f.rect(-15, -3, -9, -2, S["hair"])
    f.rect(-16, -6, -15, -2, S["hair"])
    f.rect(-11, -7, -11, -2, S["band"])
    f.put(-13, -6, S["hair"])
    f.line(-12, -8, -16, -10, S["band"])
    f.line(-3, -7 - b, 1, -9 - b, S["tun_l"], 2)
    f.rect(1, -10 - b, 2, -9 - b, S["skin"])
    f.outline(OUT_HERO)


def build_sabreur():
    ID = "sabreur"
    idle = [dict(blade=(35, 14), hand=(5, -15), scarf=i % 3, bob=(0, -1, -1, 0)[i]) for i in range(4)]
    for i, d in enumerate(idle):
        d["hand"] = (5, -15 + d["bob"])
    run_feet = [((-5, -2), (5, -1), 0), ((-3, -4), (3, -1), -1), ((0, -5), (0, -1), -1),
                ((5, -1), (-5, -2), 0), ((3, -1), (-3, -4), -1), ((0, -1), (0, -5), -1)]
    run = []
    for i, (bf, ff, bob) in enumerate(run_feet):
        run.append(dict(bf=bf, ff=ff, bob=bob, lean=1, scarf=3, skirt=(1 if i < 3 else -1),
                        hand=(4 + (i % 3 == 1), -14 + bob), blade=(196, 14)))
    jump = [dict(bf=(-2, -2), ff=(4, -5), fk=(5, -9), lean=1, scarf=4, hand=(5, -16), blade=(50, 14))]
    fall = [dict(bf=(-4, -1), ff=(4, -2), lean=0, scarf=3, hand=(6, -17), blade=(25, 14), bhand=(-6, -18))]
    hy = -12
    a1 = [
        dict(bf=(-4, -1), ff=(5, -1), lean=1, hand=(9, -16), blade=(0, 24), scarf=3, bhand=(-5, -15),
             arc=(9, -15, 26, 9, -70, 70, 2, 170)),
        dict(bf=(-4, -1), ff=(5, -1), lean=1, hand=(9, -15), blade=(-28, 22), scarf=3, bhand=(-5, -15),
             arc=(9, -15, 25, 9, -70, -10, 1, 110)),
        dict(bf=(-3, -1), ff=(4, -1), lean=1, hand=(7, -14), blade=(-10, 16), scarf=0, bhand=(-5, -15)),
    ]
    a2 = [
        dict(bf=(-4, -1), ff=(5, -1), lean=1, hand=(9, -16), blade=(20, 24), scarf=3, bhand=(-5, -14),
             arc=(9, -15, 28, 10, -55, 50, 2, 170)),
        dict(bf=(-4, -1), ff=(5, -1), lean=1, hand=(8, -18), blade=(48, 20), scarf=3, bhand=(-5, -14),
             arc=(9, -15, 27, 10, 10, 60, 1, 110)),
        dict(bf=(-3, -1), ff=(4, -1), lean=0, hand=(6, -17), blade=(60, 15), scarf=0),
    ]
    a3 = [
        dict(hip=-10, bf=(-8, -1), ff=(8, -1), lean=3, hand=(11, -14), blade=(0, 30), scarf=3, bhand=(-7, -13),
             arc=(10, -15, 33, 12, -80, 80, 3, 175)),
        dict(hip=-10, bf=(-8, -1), ff=(8, -1), lean=3, hand=(11, -13), blade=(-12, 28), scarf=3, bhand=(-7, -13),
             arc=(10, -15, 32, 12, -80, -20, 2, 110)),
        dict(hip=-11, bf=(-6, -1), ff=(7, -1), lean=2, hand=(9, -12), blade=(-25, 20), scarf=1, bhand=(-6, -14)),
        dict(bf=(-4, -1), ff=(5, -1), lean=1, hand=(7, -14), blade=(-8, 16), scarf=0),
    ]
    air = [
        dict(bf=(-3, -3), ff=(4, -5), fk=(5, -9), lean=2, hand=(8, -14), blade=(-25, 26), scarf=3,
             arc=(8, -12, 30, 15, -65, 75, 2, 170)),
        dict(bf=(-3, -3), ff=(4, -5), fk=(5, -9), lean=2, hand=(7, -11), blade=(-55, 22), scarf=3,
             arc=(8, -12, 29, 15, -65, 0, 1, 110)),
        dict(bf=(-3, -2), ff=(4, -4), fk=(5, -8), lean=1, hand=(6, -13), blade=(-20, 16), scarf=4),
    ]
    zone = [
        dict(hip=-11, bf=(-5, -1), ff=(5, -1), lean=-1, hand=(-6, -15), blade=(175, 22), scarf=2, head_dx=0),
        dict(hip=-11, bf=(-5, -1), ff=(5, -1), lean=1, hand=(8, -15), blade=(5, 22), scarf=3),
    ]
    upcut = [
        dict(hip=-10, bf=(-5, -1), ff=(5, -1), lean=1, hand=(6, -12), blade=(-40, 18), scarf=1),
        dict(bf=(-3, -2), ff=(3, -1), lean=0, hand=(3, -26), blade=(85, 22), scarf=4),
    ]
    dodge = [
        dict(hip=-9, bf=(-9, -1), ff=(5, -1), lean=4, hand=(2, -11), blade=(190, 16), scarf=3),
        dict(hip=-9, bf=(-8, -2), ff=(6, -1), lean=4, hand=(2, -11), blade=(190, 16), scarf=3),
    ]
    hurt = [dict(bf=(-4, -1), ff=(3, -1), lean=-2, hand=(2, -20), blade=(125, 14), scarf=4, ouch=True)]
    revive = [
        dict(hip=-7, bf=(-8, -1), bk=(-4, -1), ff=(5, -1), fk=(5, -6), lean=3, hand=(9, -6), blade=None,
             bhand=(-4, -9), scarf=b) for b in (0, 2)
    ]
    anims = [
        ("idle", idle, 5.0, True, sabreur), ("run", run, 14.0, True, sabreur),
        ("jump", jump, 1.0, False, sabreur), ("fall", fall, 1.0, True, sabreur),
        ("attack_1", a1, 15.0, False, sabreur), ("attack_2", a2, 15.0, False, sabreur),
        ("attack_3", a3, 13.4, False, sabreur), ("air_attack", air, 13.7, False, sabreur),
        ("zone_wave", zone, 7.2, False, sabreur), ("zone_upcut", upcut, 7.2, False, sabreur),
        ("dodge", dodge, 11.2, False, sabreur), ("hurt", hurt, 4.0, False, sabreur),
        ("downed", [dict(breath=0), dict(breath=1)], 1.5, True, sabreur_downed),
        ("reviving", revive, 3.0, True, sabreur),
    ]
    return ID, "heroes", (96, 64, 48, 56), anims


# ----------------------------------------------------------------------------- Mage
def mage(f: Frame, p: dict):
    hy = -13 + p.get("bob", 0) + p.get("drop", 0)
    lean = p.get("lean", 0)
    sway = p.get("sway", 0)
    hem_w = p.get("hem", 6)
    hem_y = p.get("hem_y", -1)
    for fx_, fy_ in p.get("feet", []):
        f.rect(fx_ - 1, fy_, fx_ + 1, fy_, M["foot"])
    if p.get("raise"):
        # bras arrière levé aussi (incantation de zone)
        f.line(-2 + lean, hy - 7, -4 + lean, hy - 15, M["robe_d"], 3)
    # robe : buste puis jupe en trapèze
    top = hy - 8
    for y in range(top, hem_y + 1):
        if y <= hy:
            sh = round(lean * (hy - y) / 8)
            x0, x1 = -4 + sh, 3 + sh
        else:
            k = (y - hy) / max(hem_y - hy, 1)
            x0 = round(-4 + (-hem_w + 4 + sway) * k)
            x1 = round(3 + (hem_w - 4 + sway) * k)
        for x in range(x0, x1 + 1):
            col = M["robe_d"] if x <= x0 + 1 else (M["robe_l"] if x >= x1 - 1 else M["robe_m"])
            f.put(x, y, col)
        if y > hy:
            f.put(round(1 + sway * (y - hy) / max(hem_y - hy, 1)), y, M["trim"])  # ouverture de la robe
    for x in range(-hem_w + sway, hem_w + sway):
        if f.get(x, hem_y) is not None:
            f.put(x, hem_y, M["trim"])
    f.rect(-4, hy, 3, hy, M["trim"])  # ceinture de corde
    f.put(-1, hy + 1, M["trim"])
    f.put(-1, hy + 2, M["trim"])
    # capuche pointue rabattue vers l'arrière
    hx, ht = lean + p.get("head_dx", 0), hy - 16
    tip = p.get("tip", (-8, -3))
    f.poly([(hx + 4.5, ht + 1), (hx + 4.5, ht + 9), (hx - 4.5, ht + 9.5), (hx - 5, ht + 3),
            (hx + tip[0], ht + tip[1]), (hx - 2, ht - 0.5), (hx + 2, ht - 0.5)], M["hood_m"])
    f.line(hx - 4, ht + 8, hx - 4, ht + 3, M["hood_d"])
    f.rect(hx + 1, ht + 3, hx + 3, ht + 7, M["skin"])
    f.rect(hx + 0, ht + 2, hx + 0, ht + 8, M["rim"])
    f.rect(hx + 1, ht + 2, hx + 3, ht + 2, M["rim"])
    f.put(hx + 2, ht + 5, M["eye"])
    f.put(hx + 4, ht + 3, M["skin"])  # pointe d'oreille elfique qui dépasse
    f.put(hx + 1, ht + 7, M["skin_d"])
    f.rect(hx + 1, ht + 8, hx + 1, ht + 10, M["hair"])  # mèche argentée
    f.put(hx + 2, ht + 8, M["hair"])
    if p.get("ouch"):
        f.put(hx + 3, ht + 6, M["eye"])
    # bras avant + grimoire
    hand = p.get("hand", (6, -17))
    sh = (1 + lean, hy - 7)
    f.line(sh[0], sh[1], hand[0] - 1, hand[1], M["robe_m"], 3)
    f.put(hand[0] - 1, hand[1] + 1, M["trim"])
    if p.get("book", True):
        bx, by = hand[0] - 1, hand[1] - 3
        f.rect(bx, by, bx + 4, by + 5, M["book"])
        f.rect(bx, by, bx + 4, by, M["book_l"])
        f.rect(bx + 4, by + 1, bx + 4, by + 4, M["page"])
        f.put(bx + 2, by + 2, M["glyph"])
        f.put(bx + 2, by + 3, M["glyph"] if p.get("glyph", True) else M["book_l"])
    f.rect(hand[0], hand[1], hand[0] + 1, hand[1] + 1, M["skin"])
    if p.get("ghost"):
        f.outline(OUT_HERO)
        f.ghost(-p["ghost"], M["glow"], 70)
        return
    f.outline(OUT_HERO)
    g = p.get("glow")
    if g:
        gx, gy, r = g
        for dx in range(-r, r + 1):
            for dy in range(-r, r + 1):
                if abs(dx) + abs(dy) <= r and f.get(gx + dx, gy + dy) is None:
                    f.put(gx + dx, gy + dy, M["glow"], 230 if abs(dx) + abs(dy) < r else 120)


def mage_downed(f: Frame, p: dict):
    b = p.get("breath", 0)
    f.rect(-8, -5 - b, 9, -1, M["robe_m"])
    f.rect(-8, -5 - b, 9, -5 - b, M["robe_l"])
    f.rect(10, -4, 12, -1, M["robe_d"])
    f.rect(8, -5, 12, -5, M["trim"])
    f.rect(-16, -7, -9, -1, M["hood_m"])
    f.rect(-13, -7, -10, -5, M["skin"])
    f.rect(-14, -6, -14, -4, M["rim"])
    f.put(-11, -6, M["eye"])
    f.line(-17, -3, -20, -1, M["hood_d"])
    f.rect(1, -3, 5, -1, M["book"])  # grimoire posé
    f.rect(1, -3, 5, -3, M["page"])
    f.rect(-8, -6, -2, -6, M["hair"])
    f.outline(OUT_HERO)


def build_mage():
    ID = "mage"
    idle = [dict(bob=b, sway=s, glyph=g, hand=(6, -17 + b)) for b, s, g in
            ((0, 0, True), (-1, 0, True), (-1, 1, False), (0, 1, True))]
    run = []
    feet = [[(4, -1)], [(2, -1)], [], [(-3, -1)], [(-1, -1)], []]
    for i in range(6):
        bob = (0, -1, -1, 0, -1, -1)[i]
        run.append(dict(bob=bob, lean=1, sway=(-1, -2, -1, -1, -2, -1)[i], hem_y=-2, feet=feet[i],
                        hand=(6, -17 + bob), tip=(-9, -2)))
    jump = [dict(lean=0, drop=-1, hem=8, hem_y=-3, sway=-1, feet=[(-1, -2), (2, -1)], hand=(6, -18), tip=(-7, -1))]
    fall = [dict(lean=0, hem=8, hem_y=-4, sway=0, feet=[(-2, -2), (2, -2)], hand=(7, -19), tip=(-6, -5))]
    cast = [dict(lean=1, hand=(8, -17), glow=(12, -17, 2), sway=-1),
            dict(lean=1, hand=(8, -17), glow=(12, -17, 1), sway=-1)]
    zone = [dict(lean=0, raise_=True, hand=(5, -27), glow=(7, -32, 2), hem=7, sway=-1, glyph=True),
            dict(lean=1, hand=(9, -24), glow=(13, -27, 3), hem=7, sway=-1)]
    for z in zone:
        z["raise"] = True
    dodge = [dict(lean=3, sway=-3, hem=7, hem_y=-2, hand=(6, -16), ghost=6, tip=(-9, -1)),
             dict(lean=3, sway=-3, hem=7, hem_y=-2, hand=(6, -16), ghost=3, tip=(-9, -1))]
    hurt = [dict(lean=-2, sway=1, hand=(4, -21), ouch=True, tip=(-7, -5))]
    revive = [dict(lean=3, drop=4, hem=8, sway=1, hand=(9, -8), tip=(-8, -2), glow=(12, -8, g), head_dx=1)
              for g in (1, 2)]
    anims = [
        ("idle", idle, 4.0, True, mage), ("run", run, 13.0, True, mage),
        ("jump", jump, 1.0, False, mage), ("fall", fall, 1.0, True, mage),
        ("cast", cast, 25.0, False, mage), ("zone_cast", zone, 16.7, False, mage),
        ("dodge", dodge, 13.4, False, mage), ("hurt", hurt, 4.0, False, mage),
        ("downed", [dict(breath=0), dict(breath=1)], 1.5, True, mage_downed),
        ("reviving", revive, 3.0, True, mage),
    ]
    return ID, "heroes", (96, 64, 48, 56), anims


# ----------------------------------------------------------------------------- Grunt
def grunt(f: Frame, p: dict):
    by = p.get("bob", 0)
    lean = p.get("lean", 0)
    bf, ff = p.get("bf", (-4, -1)), p.get("ff", (3, -1))
    leg(f, (-3, -6 + by), knee_of((-3, -6 + by), bf, 1), bf, G["leath"], G["fur_d"], 3, 1)
    if p.get("club_back"):
        _club(f, p)
    # tronc en tonneau, voûté
    rows = {-18: (-5, 3), -17: (-6, 4), -16: (-7, 5), -15: (-7, 6), -14: (-7, 6), -13: (-7, 6), -12: (-7, 6),
            -11: (-7, 6), -10: (-7, 6), -9: (-6, 6), -8: (-6, 5), -7: (-5, 5), -6: (-5, 4)}
    for y, (x0, x1) in rows.items():
        sh = round(lean * (-6 - y) / 12)
        for x in range(x0, x1 + 1):
            col = G["fur_d"] if x <= x0 + 1 else (G["fur_l"] if x >= x1 - 2 and y > -14 else G["fur_m"])
            f.put(x + sh, y + by, col)
    for y in (-17, -15, -13):
        f.put(-8 + round(lean * (-6 - y) / 12), y + by, G["bone_d"])  # piquants dorsaux
    f.rect(-5, -7 + by, 4, -6 + by, G["leath"])
    leg(f, (2, -6 + by), knee_of((2, -6 + by), ff, 1), ff, G["leath"], G["fur_d"], 3, 1)
    # tête basse en avant, casque d'os à cornes
    hx, hy = 2 + lean + p.get("head_dx", 0), -22 + by + p.get("head_dy", 0)
    f.rect(hx, hy + 2, hx + 6, hy + 6, G["fur_m"])
    f.rect(hx, hy, hx + 5, hy + 2, G["bone"])
    f.rect(hx, hy + 2, hx + 1, hy + 2, G["bone_d"])
    # cornes recourbées vers l'avant (pas des oreilles : pointes sombres, orientées)
    for cx, cy, col in ((0, -1, "bone"), (-1, -2, "bone"), (-1, -3, "bone_d"), (0, -4, "bone_d"),
                        (5, -1, "bone"), (6, -2, "bone"), (7, -2, "bone_d"), (8, -1, "bone_d")):
        f.put(hx + cx, hy + cy, G[col])
    f.rect(hx + 2, hy + 1, hx + 5, hy + 1, G["bone_d"])
    f.put(hx + 5, hy + 3, G["eye"])
    f.rect(hx + 3, hy + 6, hx + 6, hy + 6, G["fur_d"])
    f.put(hx + 6, hy + 5, G["bone"])  # défense
    if not p.get("club_back"):
        _club(f, p)
    f.outline(OUT_ENEMY)
    if "arc" in p:
        arc(f, *p["arc"], G["swoosh"])


def _club(f, p):
    by = p.get("bob", 0)
    lean = p.get("lean", 0)
    hand = p.get("hand", (7, -10 + by))
    sh = (2 + lean, -15 + by)
    f.line(sh[0], sh[1], hand[0], hand[1], G["fur_m"], 3)
    ang, ln = p.get("club", (-60, 8))
    dx, dy = vec(ang, 1.0)
    end = (hand[0] + dx * ln, hand[1] + dy * ln)
    f.line(hand[0] - dx, hand[1] - dy, end[0], end[1], G["wood"], 2)
    f.line(end[0] - dx * 3, end[1] - dy * 3, end[0], end[1], G["wood_d"], 4)
    f.put(end[0] - dx * 2 + 1, end[1] - dy * 2 - 1, G["stud"])
    f.rect(hand[0], hand[1], hand[0] + 1, hand[1] + 1, G["fur_l"])


def build_grunt():
    idle = [dict(bob=0), dict(bob=1, hand=(7, -9))]
    walk = [dict(bf=(-5, -1), ff=(4, -1)), dict(bf=(-3, -2), ff=(2, -1), bob=-1, hand=(7, -11)),
            dict(bf=(-1, -1), ff=(0, -2), hand=(6, -10)), dict(bf=(-4, -2), ff=(3, -1), bob=-1, hand=(7, -11))]
    windup = [dict(lean=-1, hand=(-1, -20), club=(120, 9), club_back=True, head_dy=1),
              dict(lean=-2, hand=(-3, -21), club=(140, 10), club_back=True, head_dy=1)]
    active = [dict(lean=2, ff=(5, -1), bf=(-5, -1), hand=(10, -13), club=(5, 12),
                   arc=(8, -12, 26, 10, -60, 70, 2, 160)),
              dict(lean=2, ff=(5, -1), bf=(-5, -1), hand=(10, -11), club=(-30, 12),
                   arc=(8, -12, 25, 10, -60, 0, 1, 100))]
    recovery = [dict(lean=1, ff=(5, -1), bf=(-5, -1), hand=(9, -8), club=(-55, 11))]
    stagger = [dict(lean=-2, head_dx=-1, head_dy=-1, hand=(4, -14), club=(150, 8), bf=(-5, -1), ff=(2, -1))]
    anims = [("idle", idle, 2.5, True, grunt), ("walk", walk, 8.0, True, grunt),
             ("windup", windup, 4.0, False, grunt), ("active", active, 16.0, False, grunt),
             ("recovery", recovery, 1.0, False, grunt), ("stagger", stagger, 1.0, False, grunt)]
    return "grunt", "enemies", (80, 48, 40, 48), anims


# ----------------------------------------------------------------------------- Lanceur
def lanceur(f: Frame, p: dict):
    by = p.get("bob", 0)
    lean = p.get("lean", 0)
    f.line(-1, -11 + by, -2, -1, L["leg"], 2)
    f.line(1, -11 + by, 2, -1, L["leg"], 2)
    f.rect(-3, -1, -1, -1, L["strap"])
    f.rect(1, -1, 3, -1, L["strap"])
    if p.get("arm_back"):
        _sling_arm(f, p)
    # cape longue jusqu'aux genoux, bords effilochés
    for y in range(-22 + by, -6 + by):
        sh = round(lean * (-6 + by - y) / 16)
        k = (y - (-22 + by)) / 16
        x0, x1 = round(-3 - 2 * k), round(2 + 1 * k)
        for x in range(x0, x1 + 1):
            col = L["clk_d"] if x <= x0 else (L["clk_l"] if x >= x1 else L["clk_m"])
            f.put(x + sh, y, col)
    for x in (-5, -3, 0, 2):
        f.put(x, -6 + by, L["clk_d"])
    f.rect(-2, -14 + by, 2, -14 + by, L["strap"])  # bandoulière
    f.rect(-5, -13 + by, -3, -10 + by, L["strap"])  # sacoche de pierres
    f.put(-4, -14 + by, L["stone"])
    # tête encapuchonnée, masque d'os
    hx, hy = lean, -28 + by
    f.poly([(hx - 3.5, hy + 7), (hx - 3.5, hy + 2), (hx - 1, hy - 0.5), (hx + 3.5, hy + 1), (hx + 3.5, hy + 7)], L["clk_m"])
    f.put(hx - 4, hy + 3, L["clk_d"])
    f.put(hx - 5, hy + 4, L["clk_d"])
    f.rect(hx + 1, hy + 2, hx + 3, hy + 6, L["mask"])
    f.rect(hx + 1, hy + 6, hx + 3, hy + 6, L["mask_d"])
    f.rect(hx + 2, hy + 3, hx + 3, hy + 3, L["eye"])
    if not p.get("arm_back"):
        _sling_arm(f, p)
    f.outline(OUT_ENEMY)


def _sling_arm(f, p):
    by = p.get("bob", 0)
    lean = p.get("lean", 0)
    hand = p.get("hand", (3, -12 + by))
    sh = (1 + lean, -19 + by)
    f.line(sh[0], sh[1], hand[0], hand[1], L["clk_m"], 2)
    f.rect(hand[0], hand[1], hand[0] + 1, hand[1] + 1, L["mask_d"])
    if p.get("stone"):
        sx, sy = p["stone"]
        f.rect(sx, sy, sx + 2, sy + 2, L["stone"])
        f.put(sx, sy, L["stone_l"])


def build_lanceur():
    idle = [dict(bob=0), dict(bob=1)]
    windup = [dict(lean=-1, hand=(-3, -24), stone=(-6, -27), arm_back=True),
              dict(lean=-2, hand=(-5, -25), stone=(-8, -28), arm_back=True)]
    active = [dict(lean=2, hand=(8, -20))]
    recovery = [dict(lean=1, hand=(6, -15))]
    stagger = [dict(lean=-2, hand=(1, -9))]
    anims = [("idle", idle, 2.0, True, lanceur), ("windup", windup, 3.0, False, lanceur),
             ("active", active, 1.0, False, lanceur), ("recovery", recovery, 1.0, False, lanceur),
             ("stagger", stagger, 1.0, False, lanceur)]
    return "lanceur", "enemies", (48, 48, 24, 48), anims


# ----------------------------------------------------------------------------- Chef du Puits
def boss_puits(f: Frame, p: dict):
    by = p.get("bob", 0)
    lean = p.get("lean", 0)
    kneel = p.get("kneel", False)
    if kneel:
        by += 10
    bf, ff = p.get("bf", (-8, -1)), p.get("ff", (7, -1))
    if kneel:
        f.rect(-13, -6, -3, -1, P["leg"])
        f.rect(4, -10, 9, -1, P["leg"])
        f.rect(4, -2, 11, -1, P["arm_d"])
    else:
        leg(f, (-6, -14 + by), knee_of((-6, -14 + by), bf, 1), bf, P["leg"], P["arm_d"], 6, 2)
    # tronc massif en armure de pierre taillée
    for y in range(-36 + by, -12 + by):
        sh = round(lean * (-12 + by - y) / 24)
        k = abs(y - (-24 + by)) / 12
        half = round(15 - 3 * k * k)
        for x in range(-half, half):
            col = P["arm_d"] if x <= -half + 2 else (P["arm_l"] if x >= half - 3 else P["arm_m"])
            if (y - by) % 6 == 0 and x > -half + 1:
                col = P["arm_d"]  # joints des plaques
            f.put(x + sh, y, col)
    # tabard de cuir au centre, gemme de la communauté (sarcelle sourde)
    f.rect(-3 + lean // 2, -22 + by, 4 + lean // 2, -9 + by, P["cloth"])
    f.rect(-3 + lean // 2, -22 + by, -3 + lean // 2, -9 + by, P["cloth_l"])
    f.rect(0 + lean // 2, -20 + by, 1 + lean // 2, -19 + by, P["gem"])
    if not kneel:
        leg(f, (5, -14 + by), knee_of((5, -14 + by), ff, 1), ff, P["leg"], P["arm_d"], 6, 2)
    # épaulières
    f.rect(-17 + lean, -38 + by, -9 + lean, -32 + by, P["arm_m"])
    f.rect(-17 + lean, -38 + by, -9 + lean, -38 + by, P["arm_l"])
    f.rect(8 + lean, -38 + by, 16 + lean, -32 + by, P["arm_m"])
    f.rect(8 + lean, -38 + by, 16 + lean, -38 + by, P["arm_l"])
    # heaume en seau, fente lumineuse
    hx, hy = 1 + lean, -44 + by
    f.rect(hx - 4, hy, hx + 5, hy + 8, P["arm_m"])
    f.rect(hx - 4, hy, hx + 5, hy, P["arm_l"])
    f.rect(hx - 4, hy, hx - 3, hy + 8, P["arm_d"])
    f.rect(hx + 1, hy + 3, hx + 5, hy + 3, P["eye"] if not p.get("dim") else P["arm_d"])
    f.rect(hx - 1, hy + 6, hx + 5, hy + 6, P["arm_d"])
    # bras avant : la main tient la masse dessinée par le code en (10, -24)
    hand = p.get("hand", (10, -25 + by))
    f.line(13 + lean, -33 + by, hand[0] + 1, hand[1], P["arm_d"], 7)
    f.line(13 + lean, -33 + by, hand[0] + 1, hand[1], P["arm_l"], 4)
    f.rect(hand[0] - 1, hand[1] - 1, hand[0] + 2, hand[1] + 2, P["arm_l"])
    f.outline(OUT_ENEMY)


def build_boss_puits():
    idle = [dict(bob=0), dict(bob=1, hand=(10, -24))]
    walk = [dict(bf=(-10, -1), ff=(8, -1)), dict(bf=(-7, -2), ff=(6, -1), bob=-1),
            dict(bf=(-5, -1), ff=(4, -2)), dict(bf=(-8, -2), ff=(7, -1), bob=-1)]
    windup = [dict(lean=-3, bob=0)]
    active = [dict(lean=3, ff=(9, -1), bf=(-10, -1), hand=(11, -23))]
    stagger = [dict(lean=-2, dim=True)]
    dead = [dict(kneel=True, dim=True, lean=2, hand=(10, -9))]
    anims = [("idle", idle, 2.0, True, boss_puits), ("walk", walk, 6.0, True, boss_puits),
             ("windup", windup, 1.0, False, boss_puits), ("active", active, 1.0, False, boss_puits),
             ("stagger", stagger, 1.0, False, boss_puits), ("dead", dead, 1.0, False, boss_puits)]
    return "boss_puits", "enemies", (64, 64, 32, 64), anims


# ----------------------------------------------------------------------------- Chef des Crêtes
def boss_cretes(f: Frame, p: dict):
    by = p.get("bob", 0) + p.get("crouch", 0)
    lean = p.get("lean", 0)
    kneel = p.get("kneel", False)
    if kneel:
        by += 12
    bf, ff = p.get("bf", (-5, -1)), p.get("ff", (5, -1))
    if kneel:
        f.rect(-9, -4, -2, -1, C["leg"])
        f.rect(3, -8, 6, -1, C["leg"])
    else:
        leg(f, (-2, -15 + by), knee_of((-2, -15 + by), bf, 2), bf, C["leg"], C["lea_d"], 3, 1)
    for y in range(-27 + by, -14 + by):
        sh = round(lean * (-14 + by - y) / 13)
        x0, x1 = (-6, 5) if y < -22 + by else (-5, 4)
        for x in range(x0, x1 + 1):
            col = C["lea_d"] if x <= x0 + 1 else (C["lea_l"] if x >= x1 - 1 else C["lea_m"])
            f.put(x + sh, y, col)
    f.rect(-5, -16 + by, 4, -15 + by, C["sash"])
    f.rect(-6, -14 + by, -4, -10 + by, C["sash"])  # pan d'écharpe
    if not kneel:
        leg(f, (2, -15 + by), knee_of((2, -15 + by), ff, 2), ff, C["leg"], C["lea_d"], 3, 1)
    # heaume à crête d'os (le trait qui nomme les Crêtes)
    hx, hy = lean, -34 + by
    f.rect(hx - 3, hy, hx + 3, hy + 6, C["helm"])
    f.rect(hx - 3, hy, hx + 3, hy, C["helm_l"])
    f.rect(hx + 1, hy + 2, hx + 3, hy + 5, C["skin"])
    f.rect(hx + 1, hy + 3, hx + 3, hy + 3, C["helm"])
    f.put(hx + 2, hy + 3, C["eye"] if not p.get("dim") else C["helm"])
    for i, (cx, cy) in enumerate([(-4, -1), (-3, -2), (-2, -3), (-1, -3), (0, -2), (-5, 0), (-6, 1), (-7, 2)]):
        f.put(hx + cx, hy + cy, C["crest"] if i % 3 else C["crest_d"])
        f.put(hx + cx, hy + cy + 1, C["crest_d"])
    # deux mains sur la hampe (lance dessinée par le code à y = -15)
    back = p.get("back", 0)
    ly = -15 + p.get("hand_dy", 0)
    f.line(-1 + lean, -25 + by, -3 + back, ly, C["lea_d"], 2)
    f.line(3 + lean, -25 + by, 6 + back, ly, C["lea_m"], 2)
    f.rect(-4 + back, ly - 1, -3 + back, ly, C["skin"])
    f.rect(6 + back, ly - 1, 7 + back, ly, C["skin"])
    f.outline(OUT_ENEMY)


def build_boss_cretes():
    idle = [dict(bob=0), dict(bob=1)]
    walk = [dict(bf=(-6, -1), ff=(6, -1)), dict(bf=(-4, -2), ff=(4, -1), bob=-1),
            dict(bf=(-1, -1), ff=(1, -3)), dict(bf=(-5, -2), ff=(5, -1), bob=-1)]
    windup = [dict(lean=-2, crouch=3, back=-8, bf=(-7, -1), ff=(5, -1))]
    active = [dict(lean=3, back=2, bf=(-8, -1), ff=(8, -1))]
    stagger = [dict(lean=-2, dim=True, back=-2)]
    dead = [dict(kneel=True, dim=True, lean=1, back=0, hand_dy=6)]
    anims = [("idle", idle, 2.0, True, boss_cretes), ("walk", walk, 8.0, True, boss_cretes),
             ("windup", windup, 1.0, False, boss_cretes), ("active", active, 1.0, False, boss_cretes),
             ("stagger", stagger, 1.0, False, boss_cretes), ("dead", dead, 1.0, False, boss_cretes)]
    return "boss_cretes", "enemies", (48, 48, 24, 48), anims


# ----------------------------------------------------------------------------- sortie
BUILDERS = [build_sabreur, build_mage, build_grunt, build_lanceur, build_boss_puits, build_boss_cretes]


def render(builder):
    sid, group, (fw, fh, px, py), anims = builder()
    cols = max(len(a[1]) for a in anims)
    sheet = Image.new("RGBA", (fw * cols, fh * len(anims)), (0, 0, 0, 0))
    meta = []
    for row, (name, frames, fps, loop, fn) in enumerate(anims):
        for col, pose in enumerate(frames):
            fr = Frame(fw, fh, px, py)
            fn(fr, pose)
            sheet.paste(fr.image(), (col * fw, row * fh))
        meta.append((name, row, len(frames), fps, loop))
    mask = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
    src = sheet.load()
    dst = mask.load()
    for y in range(sheet.height):
        for x in range(sheet.width):
            a = src[x, y][3]
            if a:
                dst[x, y] = (255, 255, 255, a)
    out = ROOT / "art" / group / sid
    out.mkdir(parents=True, exist_ok=True)
    sheet.save(out / f"{sid}_sheet.png")
    mask.save(out / f"{sid}_sheet_mask.png")
    return sid, group, (fw, fh, px, py), meta, sheet


def write_catalog(entries):
    lines = [
        "class_name SpriteCatalog",
        "extends RefCounted",
        "## GÉNÉRÉ par tools/gen_sprites.py — ne pas modifier à la main (relancer le script).",
        "## Planches pixel art V1 : cadre (taille), pivot (pieds, en pixels dans le cadre), animations.",
        "",
        "const SHEETS: Dictionary = {",
    ]
    for sid, group, (fw, fh, px, py), meta, _ in entries:
        base = f"res://art/{group}/{sid}/{sid}_sheet"
        lines.append(f'\t&"{sid}": {{')
        lines.append(f'\t\t"tex": "{base}.png", "mask": "{base}_mask.png",')
        lines.append(f'\t\t"frame": Vector2i({fw}, {fh}), "pivot": Vector2i({px}, {py}),')
        lines.append('\t\t"anims": {')
        for name, row, n, fps, loop in meta:
            lines.append(f'\t\t\t&"{name}": {{"row": {row}, "frames": {n}, "fps": {fps}, "loop": {str(loop).lower()}}},')
        lines.append("\t\t},")
        lines.append("\t},")
    lines.append("}")
    p = ROOT / "scripts" / "visual" / "sprite_catalog.gd"
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_review(entries):
    """Planche de revue (docs, hors jeu) : premières images de chaque animation sur fond neutre, x4."""
    bg = (58, 62, 74, 255)
    tiles = []
    for sid, group, (fw, fh, px, py), meta, sheet in entries:
        row_imgs = []
        for name, row, n, fps, loop in meta:
            for c in range(n):
                row_imgs.append(sheet.crop((c * fw, row * fh, (c + 1) * fw, (row + 1) * fh)))
        tiles.append((fw, fh, row_imgs))
    width = max(fw * min(len(imgs), 16) for fw, fh, imgs in tiles)
    height = sum(fh * math.ceil(len(imgs) / 16) for fw, fh, imgs in tiles)
    review = Image.new("RGBA", (width, height), bg)
    y = 0
    for fw, fh, imgs in tiles:
        for i, im in enumerate(imgs):
            review.alpha_composite(im, ((i % 16) * fw, y + (i // 16) * fh))
        y += fh * math.ceil(len(imgs) / 16)
    out = ROOT / "docs" / "media_v1"
    out.mkdir(parents=True, exist_ok=True)
    review.resize((width * 4, height * 4), Image.NEAREST).save(out / "planche_v1_x4.png")


def main():
    entries = [render(b) for b in BUILDERS]
    write_catalog(entries)
    write_review(entries)
    for sid, group, fr, meta, sheet in entries:
        print(f"{sid}: {len(meta)} animations, {sum(m[2] for m in meta)} images, cadre {fr[0]}x{fr[1]}")


if __name__ == "__main__":
    main()
